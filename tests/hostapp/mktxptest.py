#!/usr/bin/env python3
"""The files of the .txp tests (T271): real patches from tools/txp_pack.py, the vendor-style firmware images they name, and the damaged ones.
   mktxptest.py <dir>"""
import hashlib, json, os, struct, sys
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(here, "..", "..", "tools"))
import cor_pack as C
import test_cor_pack as TC
import txp_pack as TP

d = sys.argv[1]
os.makedirs(d, exist_ok=True)

def put(name, data):
    open(os.path.join(d, name), "wb").write(data)

def ue2(bits, load=0x03000000):
    """a vendor .ue2: the updater's record first, then the .bit files, then the application record {0x30000, len, 0x30000}"""
    img = b"A" * 0x2000
    for b in bits:
        img += b
        img += b"\0" * (-len(img) % 8)
    app = bytes((i * 5) & 0xFF for i in range(int(os.environ.get("T271_FWAPP", 0x10100))))
    img += struct.pack("<III", 0x30000, len(app), 0x30000) + app
    return struct.pack("<III", load, len(img), load) + img

b50 = TC.full_bit(0x0362C093, 0x11111111, frames=300)
b100 = TC.full_bit(0x03631093, 0x22222222, frames=400)
b50x = TC.full_bit(0x0362C093, 0x33333333, frames=310)      # another firmware's bitstream for the 50T
b100x = TC.full_bit(0x03631093, 0x44444444, frames=410)
put("b50.bit", b50)
put("fw121.ue2", ue2([b50, b100]))
put("fw130.ue2", ue2([b50x, b100x]))
put("prkl-1.2.1s2p30.ue2", ue2([]))                           # T292 P2: a vendor-style file that holds an application only
open(os.path.join(d, "bits.txt"), "w").write("%s\n%s\n%s\n" % (hashlib.sha256(b50).hexdigest(), hashlib.sha256(b100).hexdigest(), hashlib.sha256(b50x).hexdigest()))

app = bytes((i * 7 + 3) & 0xFF for i in range(0x12345))      # 74,565 bytes: not a multiple of 128, as the staging has to cope with
def pack(name="prkl", ver="1.2.1s2p19", bits=(b50, b100), esp="1.14", tested="1.14", base="1.2.1", a=app):
    return TP.pack(name, ver, "jusii", "C64 Ultimate", base, list(bits), a, esp, tested, "7a056bf3")

good = pack()
put("good.txp", good)
put("good_p12.txp", pack(ver="1.2.1s2p12", a=app[:-100] + b"\x55" * 100))          # another application: its own SHA-256 (D16 keys the ESP32 answer by it)
put("nofit.txp", pack(ver="1.3.2s1p01", bits=(TC.full_bit(0x0362C093, 0x55555555, frames=320),), base="1.3.2"))
put("large121.cor", C.pack_large("c64u121", "C64 Ultimate 1.2.1", "1.2.1", b50, app[:0x10100]))
put("fits130.txp", pack(ver="1.3.0s1p01", bits=(b50x, b100x), base="1.3.0"))
put("esp130.txp", pack(ver="1.2.1s2p30", esp="1.30"))
put("esp09.txp", pack(ver="1.2.1s2p31", esp="0.9", tested="0.9"))

m, a = TP.parse(good)
def rebuild(**ch):
    mm = json.loads(json.dumps(m))
    for k, v in ch.items():
        if v is None:
            mm.pop(k, None)
        else:
            mm[k] = v
    return TP._build(mm, a)

# the same manifest with its keys in another order and with white space: the host reads any valid JSON
man = json.dumps(m, indent=2, sort_keys=False, ensure_ascii=True).encode()
body = C.rec(1, man) + C.rec(3, a)
put("unsorted.txp", TP.MAGIC + struct.pack("<I", len(body)) + body)
# a non-ASCII byte in the name (UTF-8 passes through the JSON escapes as \uXXXX: the host keeps text to printable ASCII)
mm = dict(m, name="präkl")
man = json.dumps(mm, ensure_ascii=True).encode()
body = C.rec(1, man) + C.rec(3, a)
put("nonascii.txp", TP.MAGIC + struct.pack("<I", len(body)) + body)

put("bad_magic.txp", b"TRXCOR01" + good[8:])
b = bytearray(good); b[-1] ^= 1; put("bad_app_sha.txp", bytes(b))
put("bad_nobits.txp", rebuild(bits=[]))
put("bad_nobits_key.txp", rebuild(bits=None))
put("bad_appsize.txp", rebuild(app_size=len(a) + 1))
put("bad_load.txp", rebuild(app_load=0x40000))
put("bad_entry.txp", rebuild(app_entry=0x30004))
put("bad_format.txp", rebuild(format=2))
put("bad_esp.txp", rebuild(esp_version="1.14.2"))
put("bad_name.txp", rebuild(name=""))
put("bad_idcode.txp", rebuild(bits=[{"idcode": "0x0362c093", "sha256": m["bits"][0]["sha256"]}]))
put("bad_trunc.txp", good[:len(good) - 7])
body = C.rec(1, json.dumps(m, sort_keys=True, separators=(",", ":")).encode()) + C.rec(3, a) + C.rec(4, b"\0" * 16)
put("bad_extra_record.txp", TP.MAGIC + struct.pack("<I", len(body)) + body)
man = json.dumps(m, sort_keys=True, separators=(",", ":")).encode()
man = man[:-1] + b',"name":"other"}'
body = C.rec(1, man) + C.rec(3, a)
put("bad_dup_key.txp", TP.MAGIC + struct.pack("<I", len(body)) + body)
body = C.rec(3, a) + C.rec(1, json.dumps(m, sort_keys=True, separators=(",", ":")).encode())
put("bad_order.txp", TP.MAGIC + struct.pack("<I", len(body)) + body)
