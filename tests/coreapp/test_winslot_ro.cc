// WindowMediaSpec::ro_reg / size_reg (optional, 0 = none): a core that needs the image's read-only flag and size before the mount is announced (the Atari ST's
// fdc1772 takes the geometry from the size) gets them written first, at the mount and at every win_reannounce; a core with neither (the Amiga's record) sees
// only the mount register, as before. The code under test is coreapp/src/winslot.cc (announce), with a record of its own: two slots, registers as the ST's.
#include "check.h"
#include "fakes.h"
#include "engines.h"
#include "winslot.h"

static std::vector<uint8_t> image(uint32_t n)
{
    std::vector<uint8_t> v(n);
    for (uint32_t i = 0; i < n; i++) v[i] = (uint8_t)(i * 7 + (i >> 9));
    return v;
}

// the index in io.log of the first write to reg at or after from, -1: none
static int first_wr(const FakeIo &io, uint32_t reg, size_t from = 0)
{
    for (size_t i = from; i < io.log.size(); i++) if (io.log[i].reg == reg) return (int)i;
    return -1;
}

// the announcement: the first write of 1 to the mount register at or after from (a mount ejects the slot first, a write of 0), -1: none
static int announced(const FakeIo &io, uint32_t reg, size_t from = 0)
{
    for (size_t i = from; i < io.log.size(); i++) if (io.log[i].reg == reg && io.log[i].v == 1) return (int)i;
    return -1;
}

int main()
{
    // the ST's: MOUNT 0x100 + 0x10 * n, RO 0x101 + 0x10 * n, SIZE 0x104..0x107 + 0x10 * n; window slots 1 MiB apart
    static const WindowMediaSpec st = { "DF", 2, 0x700000, 0x100000, 901120, 0x100, 0x10, 5632, 160, 0x1F0, 0x1F1, 0x1F2, 0x1F3, 1000, 5000, 0x101, 0x104 };
    static const WindowMediaSpec plain = { "DF", 2, 0x700000, 0x100000, 901120, 0x100, 0x10, 5632, 160, 0x1F0, 0x1F1, 0x1F2, 0x1F3, 1000, 5000 };
    const uint32_t size = 737280;                                          // a 720 KB disk: 0x000B4000
    char msg[160];

    // ---- a writable image in slot 1: RO = 0 and the four SIZE bytes, both before MOUNT; again at win_reannounce
    {
        FakeFs fs;
        fs.put("/usb0/a.st", image(size));
        FakeIo io;
        CoreDesc d;
        memset(&d, 0, sizeof(d));
        d.window_media = &st;
        CoreCtx c;
        memset(&c, 0, sizeof(c));
        c.desc = &d;
        c.io = &io;
        c.fs = &fs;
        CHECK_EQ(win_mount(&c, 1, "/usb0/a.st", msg, sizeof(msg)), 0);
        CHECK_EQ(io.regs[0x111], 0);                                       // writable
        CHECK_EQ(io.regs[0x114], 0x00);
        CHECK_EQ(io.regs[0x115], 0x40);
        CHECK_EQ(io.regs[0x116], 0x0B);
        CHECK_EQ(io.regs[0x117], 0x00);
        CHECK_EQ(io.regs[0x110], 1);
        int m = announced(io, 0x110), r = first_wr(io, 0x111), s = first_wr(io, 0x117);
        CHECK(r >= 0 && s >= 0 && m > r && m > s);                         // the flag and the size are in before the mount is announced
        CHECK_EQ(first_wr(io, 0x101), -1);                                 // slot 0 untouched
        size_t before = io.log.size();
        io.regs[0x111] = 0xEE;
        io.regs[0x114] = 0xEE;
        win_reannounce(&c);
        int m2 = announced(io, 0x110, before), r2 = first_wr(io, 0x111, before), s2 = first_wr(io, 0x114, before);
        CHECK(r2 >= 0 && s2 >= 0 && m2 > r2 && m2 > s2);
        CHECK_EQ(io.regs[0x111], 0);
        CHECK_EQ(io.regs[0x114], 0x00);
        delete c.eng;
    }
    // ---- a card that refuses writes: the image is mounted read only, RO = 1
    {
        FakeFs fs;
        fs.put("/usb0/a.st", image(size));
        fs.read_only = true;
        FakeIo io;
        CoreDesc d;
        memset(&d, 0, sizeof(d));
        d.window_media = &st;
        CoreCtx c;
        memset(&c, 0, sizeof(c));
        c.desc = &d;
        c.io = &io;
        c.fs = &fs;
        CHECK_EQ(win_mount(&c, 0, "/usb0/a.st", msg, sizeof(msg)), 0);
        CHECK_EQ(io.regs[0x101], 1);
        CHECK_EQ(io.regs[0x100], 1);
        delete c.eng;
    }
    // ---- a record without them (the Amiga's shape): only the mount register is written for the slot
    {
        FakeFs fs;
        fs.put("/usb0/a.st", image(size));
        FakeIo io;
        CoreDesc d;
        memset(&d, 0, sizeof(d));
        d.window_media = &plain;
        CoreCtx c;
        memset(&c, 0, sizeof(c));
        c.desc = &d;
        c.io = &io;
        c.fs = &fs;
        CHECK_EQ(win_mount(&c, 1, "/usb0/a.st", msg, sizeof(msg)), 0);
        CHECK_EQ(io.regs[0x110], 1);
        CHECK_EQ(first_wr(io, 0x111), -1);
        CHECK_EQ(first_wr(io, 0x114), -1);
        delete c.eng;
    }
    DONE("test_winslot_ro");
}
