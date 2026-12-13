#!/usr/bin/env python3
"""T170 F1 (#278) board test: a reset from the C128 core's menu resets drive A, so the .d71 mounted after a .d64 lists its directory.

    tests/c128_f1_board.py [--host 192.0.2.189] [--core 192.0.2.44] [--dir /SD/C128/t170f1] [--running] [--stay] [--cor /SD/cores/c128.cor]

--host is the host menu's address (LAN), --core the C128 core application's (it has WiFi only); the defaults are placeholders.

What it does, over the host's and the core's REST and FTP (the tokens are read by FTP and never printed):
  1. makes two test disks with VICE's c1541 (t170a.d64 "T170 D64,AA" and t170b.d71 "T170 D71,BB", one small PRG each) and copies them to --dir
     (they are overwritten each run; nothing else on the card is written);
  2. starts /SD/cores/c128.cor from the host's file browser (--running: the core already runs);
  3. mounts the .d64, LOAD"$",8; mounts the .d71, puts the drive into a program's own code (M-W $0500: SEI, JMP $0501; M-E $0500), LOAD"$",8 (hangs);
  4. resets the machine from the menu (machine.cold_reset asks, the question opens the menu, answered yes, the menu closed), LOAD"$",8, SAVE"F1DIR",8;
  5. reads the .d71 back by FTP and lists F1DIR (c1541, petcat): PASS when it is the .d71's directory, as the machine loaded it;
  6. returns to the host menu (--stay: the core keeps running).
The machine's screen cannot be read over REST; the directory the machine loaded is the evidence (step 5), and the bug report's serial trace says how many
fast serial (SRQ) edges each load made. Exit status 0 on PASS.
"""
import argparse
import shutil
import glob
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request

VICE = sorted(glob.glob("/Applications/vice*/bin"))
C1541 = os.environ.get("C1541") or (os.path.join(VICE[-1], "c1541") if VICE else "c1541")
PETCAT = os.environ.get("PETCAT") or (os.path.join(VICE[-1], "petcat") if VICE else "petcat")
KEYS = {'"': ["left_shift", "2"], '$': ["left_shift", "4"], '#': ["left_shift", "3"], '(': ["left_shift", "8"], ')': ["left_shift", "9"],
        ',': ["comma"], ' ': ["space"], ':': ["colon"], '+': ["plus"], '-': ["minus"], '=': ["equals"], '.': ["period"], '\r': ["return"]}


class Board:
    def __init__(self, ip, tok):
        self.ip, self.tok = ip, tok

    def req(self, method, path, body=None, timeout=30):
        data = json.dumps(body).encode() if body is not None else None
        r = urllib.request.Request("http://%s%s" % (self.ip, path), data=data, method=method)
        r.add_header("X-Trx-Token", self.tok)
        if data is not None:
            r.add_header("Content-Type", "application/json")
        try:
            with urllib.request.urlopen(r, timeout=timeout) as f:
                return f.status, f.read().decode("latin-1")
        except urllib.error.HTTPError as e:
            return e.code, e.read().decode("latin-1")

    def intent(self, body):
        return json.loads(self.req("POST", "/v1/ui/intent", body)[1] or "{}")

    def ui(self):
        return json.loads(self.req("GET", "/v1/ui/state")[1] or "{}")


def ftp_get(ip, path, dst):
    return subprocess.run(["curl", "-s", "--max-time", "30", "-o", dst, "ftp://%s%s" % (ip, path)]).returncode == 0 and os.path.getsize(dst) > 0


def hello(ip):
    try:
        with urllib.request.urlopen("http://%s/v1/ui/hello" % ip, timeout=3) as f:
            return json.loads(f.read().decode()).get("app")
    except Exception:
        return None


def make_disks(tmp):
    prg = os.path.join(tmp, "hello.prg")
    line = bytes([0x99, 0x22, 0x48, 0x49, 0x22, 0x00])        # 10 PRINT"HI" at $1C01
    nxt = 0x1C01 + 4 + len(line)
    open(prg, "wb").write(bytes([0x01, 0x1C, nxt & 0xFF, nxt >> 8, 10, 0]) + line + bytes([0, 0]))
    out = []
    for name, fmt, label, f in (("t170a.d64", "d64", "t170 d64,aa", "hello64"), ("t170b.d71", "d71", "t170 d71,bb", "hello71")):
        p = os.path.join(tmp, name)
        subprocess.run([C1541, "-format", label, fmt, p, "-write", prg, f], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=True)
        out.append(p)
    return out


def edges(core):
    rep = core.req("GET", "/v1/report", timeout=60)[1]
    m = re.search(r"Edges the core heard: ATN (\d+), CLK (\d+), DATA (\d+), SRQ (\d+)", rep)
    now = re.search(r"Now: (bus \S+)", rep)
    return (int(m.group(4)) if m else -1), (now.group(1) if now else "?")


def type_text(core, text):
    ev = [{"kind": "keyboard", "inputs": KEYS.get(ch, [ch.lower()]), "transition": "tap"} for ch in text]
    for i in range(0, len(ev), 16):
        st, body = core.req("POST", "/v1/machine:input", {"events": ev[i:i + 16]})
        if st != 200:
            raise SystemExit("FAIL typing %r: %d %s" % (text, st, body[:200]))
        time.sleep(0.12 * len(ev[i:i + 16]) + 0.2)


def close_menu(core):
    for _ in range(3):
        if not core.ui().get("menu_open"):
            return
        core.intent({"do": "key", "key": "esc"})
        time.sleep(3)


def asked(core, op, wait=6):
    st, body = core.req("POST", "/v1/ops/" + op, {})
    q = json.loads(body or "{}").get("q")
    if q:
        time.sleep(1.5)
        core.intent({"do": "answer", "q": q, "choice": "yes"})
    time.sleep(wait)
    close_menu(core)
    time.sleep(4)


def load_dir(core, wait=8):
    s0, _ = edges(core)
    type_text(core, 'LOAD"$",8\r')
    time.sleep(wait)
    s1, now = edges(core)
    return s1 - s0, now


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--host", default="192.0.2.189")
    ap.add_argument("--core", default="192.0.2.44")
    ap.add_argument("--dir", default="/SD/C128/t170f1")
    ap.add_argument("--running", action="store_true")
    ap.add_argument("--stay", action="store_true")
    ap.add_argument("--cor", default="/SD/cores/c128.cor")   # a test build elsewhere: its core folder (ui.token) is beside it
    a = ap.parse_args()
    tmp = tempfile.mkdtemp(prefix="c128f1_")
    ok = True

    def check(name, cond, detail=""):
        nonlocal ok
        ok = ok and cond
        print("%s %s %s" % ("PASS" if cond else "FAIL", name, detail))

    d64, d71 = make_disks(tmp)
    up = a.host if hello(a.host) == "host" else a.core
    for p in (d64, d71):
        subprocess.run(["curl", "-s", "--max-time", "30", "--ftp-create-dirs", "-T", p, "ftp://%s%s/%s" % (up, a.dir, os.path.basename(p))], check=True)
    if not a.running:
        tok = os.path.join(tmp, "host.token")
        if not ftp_get(a.host, "/Flash/trx/ui.token", tok):
            print("FAIL the host menu does not answer on %s" % a.host)
            return 1
        host = Board(a.host, open(tok).read().strip())
        host.intent({"do": "open", "target": "browse:" + os.path.dirname(a.cor)})
        host.intent({"do": "select", "item": "fs:" + os.path.basename(a.cor)})
        host.intent({"do": "key", "key": "s"})
        for _ in range(30):
            time.sleep(3)
            if hello(a.core) == "core":
                break
        time.sleep(8)                                           # the C128's boot attempt
    tok = os.path.join(tmp, "core.token")
    if hello(a.core) != "core" or not ftp_get(a.core, a.cor[:-4] + "/ui.token", tok):
        print("FAIL the C128 core does not answer on %s" % a.core)
        return 1
    core = Board(a.core, open(tok).read().strip())
    close_menu(core)
    drv = json.loads(core.req("GET", "/v1/state/hw.drive_a")[1]).get("value")
    print("drive A:", drv)
    check("drive A is the 1571 (its ROM in the core folder's roms/)", drv == "1571")

    core.req("PUT", "/v1/drives/a:mount?image=%s/t170a.d64&mode=readwrite" % a.dir)
    n, now = load_dir(core)
    check("d64 directory", n >= 16 * 90, "(%d SRQ edges, %s)" % (n, now))
    core.req("PUT", "/v1/drives/a:mount?image=%s/t170b.d71&mode=readwrite" % a.dir)
    type_text(core, 'OPEN15,8,15,"M-W"+CHR$(0)+CHR$(5)+CHR$(4)+CHR$(120)+CHR$(76)+CHR$(1)+CHR$(5)\r')
    time.sleep(2)
    type_text(core, 'PRINT#15,"M-E"+CHR$(0)+CHR$(5)\r')
    time.sleep(2)
    n, now = load_dir(core, 6)
    check("setup: drive A runs a program's code, LOAD\"$\",8 hangs", n < 16 * 10, "(%d SRQ edges, %s)" % (n, now))
    asked(core, "machine.cold_reset", 6)
    time.sleep(6)                                               # the boot attempt after the reset
    n, now = load_dir(core)
    check(".d71 directory after a reset from the menu", n >= 16 * 90, "(%d SRQ edges, %s)" % (n, now))
    type_text(core, 'SAVE"F1DIR",8\r')
    time.sleep(10)
    img = os.path.join(tmp, "back.d71")
    listing = ""
    if ftp_get(a.core, "%s/t170b.d71" % a.dir, img):
        prg = os.path.join(tmp, "f1dir.prg")
        subprocess.run([C1541, "-attach", img, "-read", "f1dir", prg], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if os.path.exists(prg):
            listing = subprocess.run([PETCAT, "-2", "--", prg], capture_output=True, text=True).stdout
    print("\n".join("     | " + l for l in listing.splitlines() if l.strip() and not l.startswith(";")))
    check("the loaded directory is the .d71's", "t170 d71" in listing and "hello71" in listing)
    if not a.stay:
        try:                                    # the core app leaves while it answers: a timeout here is the way back, not a failure
            core.intent({"do": "open", "target": "F8"})
            items = [i.get("id", "") for i in core.ui().get("items", [])]
            ret = [i for i in items if "return_to_host" in i]
            if ret:
                core.intent({"do": "select", "item": ret[0]})
                r = core.intent({"do": "activate", "item": ret[0]})
                if r.get("q"):
                    core.intent({"do": "answer", "q": r["q"], "choice": "yes"})
        except (urllib.error.URLError, TimeoutError, OSError):
            pass
        for _ in range(20):
            time.sleep(3)
            if hello(a.host) == "host":
                break
        print("host menu:", "back" if hello(a.host) == "host" else "not answering")
    print("PASS" if ok else "FAIL")
    shutil.rmtree(tmp, ignore_errors=True)          # the tokens fetched by FTP do not stay on disk
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
