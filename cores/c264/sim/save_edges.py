#!/usr/bin/env python3
"""T214: turns the .edges file of tb_c264_save.v into pulse statistics, a TAP v1 file and the READ replay list (ns per level, starting at level 1).
   python3 save_edges.py save.edges [out.tap [replay.txt]]
Edge file: "W <ps> <level> <motor>" = WRITE pin edge, "M <ps> <on>" = MOTOR pin edge.
A TAP pulse is one full period (falling edge to falling edge) in units of 8 PAL C16 cycles (886724 Hz)."""
import sys, struct, collections

CPU_HZ = 886724.0          # C16/Plus4 PAL CPU clock (TED double-clock off); TAP unit = 8 cycles
edges = []                 # (time_ns, level, motor)
motor = []
for l in open(sys.argv[1]):
    f = l.split()
    if f[0] == 'W':
        edges.append((int(f[1]) / 1000.0, int(f[2]), int(f[3])))
    elif f[0] == 'M':
        motor.append((int(f[1]) / 1000.0, int(f[2])))
# the first W edge at t=16 ns is the reset level, not a pulse
edges = [e for e in edges if e[0] > 1000]
print("WRITE edges %d, MOTOR edges %s" % (len(edges), [(round(t / 1e6, 1), v) for t, v in motor]))
if not edges:
    sys.exit(0)
half = [(edges[i + 1][0] - edges[i][0], edges[i][1]) for i in range(len(edges) - 1)]   # (ns, level held)
us = lambda ns: ns / 1000.0
print("first edge at %.1f ms, last at %.1f ms, duration %.2f s" % (edges[0][0] / 1e6, edges[-1][0] / 1e6, (edges[-1][0] - edges[0][0]) / 1e9))
print("edges with motor off: %d" % sum(1 for e in edges if not e[2]))

def hist(vals, binw, label):
    h = collections.Counter(int(v // binw) * binw for v in vals)
    print(label)
    for k in sorted(h):
        print("  %7.1f us  %6d" % (k, h[k]))

hi = [us(n) for n, lv in half if lv == 1]
lo = [us(n) for n, lv in half if lv == 0]
hist(hi, 10, "high (level 1) times, us, bins of 10:")
hist(lo, 10, "low  (level 0) times, us, bins of 10:")
print("shortest half %.1f us, longest %.1f us" % (min(us(n) for n, _ in half), max(us(n) for n, _ in half)))
# full periods, falling edge to falling edge
fall = [e[0] for e in edges if e[1] == 0]
per = [(fall[i + 1] - fall[i]) for i in range(len(fall) - 1)]
units = [int(round(p / 1e9 * CPU_HZ / 8)) for p in per]
hist([us(p) for p in per], 25, "periods (falling to falling), us, bins of 25:")
c = collections.Counter(units)
print("TAP units (8 cycles) histogram, top 12:", c.most_common(12))
# leader: the first run of periods within 5 % of the first
lead = 0
for p in per:
    if abs(p - per[0]) < per[0] * 0.05: lead += 1
    else: break
print("leader: %d periods of %.1f us (%.2f s)" % (lead, per[0] / 1000, lead * per[0] / 1e9))
odd = [(round(e[0] / 1e6, 3), round(us(n), 1)) for e, (n, _) in zip(edges, half) if us(n) < 100 or us(n) > 2000]
print("halves < 100 us or > 2000 us: %d %s" % (len(odd), odd[:10]))
if len(sys.argv) > 2:
    data = bytearray()
    for u in units:
        if u < 256 and u > 0: data.append(u)
        else:
            data += b"\x00" + struct.pack("<I", u * 8)[:3]
    open(sys.argv[2], "wb").write(b"C16-TAPE-RAW" + bytes([1, 2, 0, 0]) + struct.pack("<I", len(data)) + bytes(data))
    print("TAP %s: %d pulses, %d data bytes" % (sys.argv[2], len(units), len(data)))
if len(sys.argv) > 3:
    with open(sys.argv[3], "w") as f:
        for n, _ in half: f.write("%d\n" % int(round(n)))
    print("replay list %s: %d half periods (the WRITE wave level by level, first level 1)" % (sys.argv[3], len(half)))
