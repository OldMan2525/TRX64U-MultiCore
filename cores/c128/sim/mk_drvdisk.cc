// T170 F1/F2 bench support: what the application's own drive library (app/lib/cbm1541, the code the board runs) leaves in the drive of the C128 after
// it has put the 1571 ROM in and mounted a disk image: the drive's DDR2 areas (RAM/ROM image, the GCR tracks) and the writes into the drive's register window
// (drive type, device number, the parameter RAM, the sensor and the disk-inserted flags). tb_c128.v replays them into the real drive gateware.
// DRV_HOT=1 in the environment: the drive is powered before the mount and not reset after it (tb_drive71.vh replays the mount at +DRV71_INS_AT).
// Usage: mk_drvdisk <1571.rom> <image> <outdir> [1541]     the image is taken by path (never in a repository); a 4th argument "1541" mounts it in the 1541 (needs 1541.rom
// as the 5th argument).
// Files (outdir): drv_mem.hex (one line "addr byte" per non-zero byte of the whole DDR2 area the drive uses, addr relative to 0x00EE0000), drv_regs.txt (one line
// "off value" hex per register write, in order).
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <string>
#include <vector>
#include "io.h"
#include "fsif.h"
#include "d1541_drive.h"

struct Io : CoreIo {
    std::vector<uint8_t> area;                       // 0x00EA8000 .. 0x00F00000
    struct Buf { uint32_t phys; std::vector<uint8_t> mem; };
    std::vector<Buf *> bufs;
    uint32_t next_phys = 0x00100000;
    uint8_t type_latched = 0;
    FILE *regs;
    Io() : area(0x58000, 0), regs(0) { }
    uint8_t rd(uint32_t) override { return 0; }
    void wr(uint32_t, uint8_t) override { }
    void ddr_write(uint32_t, const void *, uint32_t) override { }
    void ddr_read(uint32_t, void *p, uint32_t n) override { memset(p, 0, n); }
    void rom_write(uint32_t, const void *, uint32_t) override { }
    void rom_read(uint32_t, void *p, uint32_t n) override { memset(p, 0, n); }
    void ram_write(uint32_t, const void *, uint32_t) override { }
    void ram_read(uint32_t, void *p, uint32_t n) override { memset(p, 0, n); }
    void stop(bool) override { }
    void mode_reset(bool) override { }
    uint32_t now_ms() override { return 0; }
    bool rec_delay = false;                          // DRV_SWAP: the waits of the app (swap delay, the 150 ms of the insert) go into the register file: "fffe <ms>", and "fffd" before the insert's wait (the new tracks are in the DDR2 by then)
    void delay_ms(uint32_t ms) override { if (rec_delay) { if (ms == 150) fprintf(regs, "fffd 0\n"); fprintf(regs, "fffe %x\n", ms); } }
    void delay_us(uint32_t) override { }
    bool drv_present() override { return true; }
    uint8_t drv_rd(uint32_t off) override
    {
        if (off == 13) return type_latched;          // the C128's gateware: bit 0 and bit 1 are kept
        if (off >= 0x800 && off < 0x880) return 0;
        return 0;
    }
    void drv_wr(uint32_t off, uint8_t v) override
    {
        if (off == 13) type_latched = v & 3;
        if (off >= 0x1800) return;                   // the WD177x block: the 1581 only
        fprintf(regs, "%x %x\n", off, v);
    }
    void ddr_abs_write(uint32_t addr, const void *p, uint32_t n) override
    {
        if (addr < 0x00EA8000u || addr >= 0x00F00000u || n > 0x00F00000u - addr) return;
        memcpy(&area[addr - 0x00EA8000u], p, n);
    }
    void ddr_abs_read(uint32_t addr, void *p, uint32_t n) override
    {
        if (addr < 0x00EA8000u || addr >= 0x00F00000u || n > 0x00F00000u - addr) { memset(p, 0, n); return; }
        memcpy(p, &area[addr - 0x00EA8000u], n);
    }
    uint8_t *drv_buffer(uint32_t bytes, uint32_t *phys) override
    {
        Buf *b = new Buf;
        b->phys = next_phys;
        next_phys += (bytes + 0xFFFu) & ~0xFFFu;
        b->mem.assign(bytes, 0);
        bufs.push_back(b);
        *phys = b->phys;
        return b->mem.data();
    }
};

struct OneFile : CoreFile {
    std::vector<uint8_t> d;
    uint64_t size() override { return d.size(); }
    bool rw = false;
    bool writable() override { return rw; }
    bool read(uint64_t off, void *buf, uint32_t len) override
    {
        if (off + len > d.size()) return false;
        memcpy(buf, &d[off], len);
        return true;
    }
    bool write(uint64_t, const void *, uint32_t) override { return rw; }
    bool sync() override { return true; }
};

struct Fs : CoreFs {
    std::string path, path2;
    OneFile f, f2;
    int list(const char *, FsEntry *, int) override { return -1; }
    bool stat(const char *, uint64_t *, bool *) override { return false; }
    int load(const char *, void *, uint32_t) override { return -1; }
    bool save(const char *, const void *, uint32_t) override { return false; }
    bool remove(const char *) override { return false; }
    CoreFile *open(const char *p, bool) override { return std::string(p) == path ? &f : std::string(p) == path2 ? &f2 : 0; }
    void close(CoreFile *) override { }
};

static std::vector<uint8_t> slurp(const char *p)
{
    std::vector<uint8_t> v;
    FILE *f = fopen(p, "rb");
    if (!f) { fprintf(stderr, "cannot read %s\n", p); exit(2); }
    uint8_t b[65536];
    size_t n;
    while ((n = fread(b, 1, sizeof(b), f)) > 0) v.insert(v.end(), b, b + n);
    fclose(f);
    return v;
}

int main(int argc, char **argv)
{
    if (argc < 4) { fprintf(stderr, "usage: mk_drvdisk <1571.rom> <image> <outdir> [1541 <1541.rom>]\n"); return 2; }
    bool as1541 = argc >= 6 && !strcmp(argv[4], "1541");
    std::string out = argv[3];
    Io io;
    Fs fs;
    fs.path = argv[2];
    fs.f.d = slurp(argv[2]);
    io.regs = fopen((out + "/drv_regs.txt").c_str(), "w");
    io.type_latched = 0;
    // a gateware that has the 1571 and the 1581 (the C128's): the app's probe finds it by the type register
    io.drv_wr(13, 0);
    CbmDrive d(&io, &fs);
    char msg[300] = "";
    std::vector<uint8_t> r71 = slurp(argv[1]);
    if (as1541) {
        std::vector<uint8_t> r41 = slurp(argv[5]);
        d.set_prefer_1541(true, msg, sizeof(msg));
        if (d.put_rom(DT_1541, r41.data(), (uint32_t)r41.size(), msg, sizeof(msg))) { fprintf(stderr, "put_rom 1541: %s\n", msg); return 1; }
    }
    if (d.put_rom(DT_1571, r71.data(), (uint32_t)r71.size(), msg, sizeof(msg))) { fprintf(stderr, "put_rom 1571: %s\n", msg); return 1; }
    d.set_bus_id(8);
    const char *swap = getenv("DRV_SWAP");            // a second image (path): the first goes in as on the board (disk, then power), after the line "ffff 0" the app swaps to the second (eject, 150 ms insert, the waits recorded), read-write
    if (swap) {
        fs.path2 = swap;
        fs.f2.d = slurp(swap);
        fs.f.rw = fs.f2.rw = true;
    }
    bool hot = getenv("DRV_HOT") != 0;                // the drive is powered first, the disk goes in later (what the board's mount does): the writes after the line "ffff 0" are the mount
    if (hot) {
        if (d.set_power(true, msg, sizeof(msg))) { fprintf(stderr, "power: %s\n", msg); return 1; }
        fprintf(io.regs, "ffff 0\n");
    }
    if (d.mount(argv[2], (hot || swap) ? MM_RW : MM_RO, msg, sizeof(msg))) { fprintf(stderr, "mount: %s\n", msg); return 1; }
    if (!hot && d.set_power(true, msg, sizeof(msg))) { fprintf(stderr, "power: %s\n", msg); return 1; }
    std::vector<uint8_t> snap_area;
    std::vector<std::vector<uint8_t>> snap_bufs;
    if (swap) {
        snap_area = io.area;
        for (Io::Buf *b : io.bufs) snap_bufs.push_back(b->mem);
        io.rec_delay = true;
        fprintf(io.regs, "ffff 0\n");
        size_t nb = io.bufs.size();
        if (d.mount(swap, MM_RW, msg, sizeof(msg))) { fprintf(stderr, "swap mount: %s\n", msg); return 1; }
        fprintf(stderr, "swap: drive A now %s, image %s, buffers %zu -> %zu\n", d.type_name(), d.image_name() ? d.image_name() : "(none)", nb, io.bufs.size());
        // drv_mem2.hex: every byte of the buffers that is different now (a byte that went to zero included), the buffers new since the first mount all of it
        FILE *m2 = fopen((out + "/drv_mem2.hex").c_str(), "w");
        for (size_t k = 0; k < io.bufs.size(); k++) {
            Io::Buf *b = io.bufs[k];
            for (uint32_t i = 0; i < b->mem.size(); i++) {
                uint8_t old = k < snap_bufs.size() && i < snap_bufs[k].size() ? snap_bufs[k][i] : 0;
                if (b->mem[i] != old) fprintf(m2, "%x %x\n", b->phys + i, b->mem[i]);
            }
        }
        for (uint32_t a = 0; a < 0x10000; a++) {
            uint8_t b = io.area[0x00EE0000u - 0x00EA8000u + a];
            if (b != snap_area[0x00EE0000u - 0x00EA8000u + a]) fprintf(m2, "%x %x\n", 0x00EE0000u + a, b);
        }
        fclose(m2);
    }
    fprintf(stderr, "drive A runs the %s, can_1571 %d, image %s\n", d.type_name(), (int)d.can_1571(), d.image_name() ? d.image_name() : "(none)");
    // the DDR2 contents: the drive area (RAM and ROM, 0x00EE0000 + 64 KB) and every track buffer
    fclose(io.regs);
    FILE *m = fopen((out + "/drv_mem.hex").c_str(), "w");
    const std::vector<uint8_t> &ar = swap ? snap_area : io.area;      // with DRV_SWAP: the state before the swap
    for (uint32_t a = 0; a < 0x10000; a++) {
        uint8_t b = ar[0x00EE0000u - 0x00EA8000u + a];
        if (b) fprintf(m, "%x %x\n", 0x00EE0000u + a, b);
    }
    for (size_t k = 0; k < io.bufs.size(); k++) {
        Io::Buf *b = io.bufs[k];
        if (swap && k >= snap_bufs.size()) continue;
        const std::vector<uint8_t> &mm = swap ? snap_bufs[k] : b->mem;
        for (uint32_t i = 0; i < mm.size(); i++) if (mm[i]) fprintf(m, "%x %x\n", b->phys + i, mm[i]);
    }
    fclose(m);
    return 0;
}
