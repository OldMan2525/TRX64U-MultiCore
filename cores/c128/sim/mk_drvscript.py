#!/usr/bin/env python3
"""T170 F1/F2: the prgscript of tb_c128.v (+PRG_AT) that types BASIC lines into the C128's keyboard buffer ($034A, count $D0) and waits between them.
Usage: mk_drvscript.py <out> <step>...    step = "t:<ms>" (wait) or "k:<text>" (type; \\r = RETURN; at most 10 characters a key step, the buffer's size)"""
import sys
out = open(sys.argv[1], "w")
for st in sys.argv[2:]:
    kind, _, arg = st.partition(":")
    if kind == "t":
        out.write("5 %d\n" % int(arg))
    elif kind == "k":
        txt = arg.replace("\\r", "\r")
        if len(txt) > 10:
            sys.exit("a key step is at most 10 characters: %r" % txt)
        for i, ch in enumerate(txt):
            out.write("2 %04x %02x\n" % (0x034A + i, ord(ch)))
        out.write("2 %04x %02x\n" % (0x00D0, len(txt)))
    else:
        sys.exit("unknown step " + st)
