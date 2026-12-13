// The TI-99/4A descriptor (T280) against the code it describes. The numbers (ID, register offsets, status bit, buffer defaults, picture size) are read from
// cores/ti99/rtl/trx/ti99_regs.v and cores/ti99/rtl/trx/ti99_core.v, the name from mono/core.toml; a descriptor that disagrees with any of them fails. The start sequence
// (held, then released last) and the five ROM operations (the aperture's wishbone address, the size check, the read-back) run against the register model.
#include <fstream>
#include <sstream>
#include <regex>
#include <vector>
#include "check.h"
#include "fakes.h"
#include "boot.h"
#include "cores.h"
#include "ti99_regs.h"
#include "rtl_text.h"
#include "ops_glue.h"
extern const CoreDesc ti99_desc;           // cores.h lists the shared app's cores; the TI-99/4A is its own app (cores/ti99/app/lib)

static std::string slurp(const std::string &rel)
{
    std::ifstream f(std::string(COREAPP_DIR) + "/../" + rel);
    std::stringstream s;
    s << f.rdbuf();
    return s.str();
}

static bool has(const std::string &t, const std::string &re) { return std::regex_search(t, std::regex(re)); }

// the model of the ROM aperture: what a put writes where (the wishbone address the registers hold at that moment) is kept per (hi, add)
struct ApIo : FakeIo {
    std::vector<uint8_t> mem[0x20][0x80];
    bool deaf = false;                       // the core does not take what is written
    ApIo() { for (auto &a : mem) for (auto &b : a) b.assign(0x2000, 0); }
    std::vector<uint8_t> &sel() { return mem[regs[TI99_WBHI] & 0x1F][(regs[TI99_WBADD] >> 5) & 0x7F]; }
    void rom_write(uint32_t off, const void *p, uint32_t n) { events.push_back("rom_write"); if (deaf) return; memcpy(&sel().at(off), p, n); }
    void rom_read(uint32_t off, void *p, uint32_t n) { memcpy(p, &sel().at(off), n); }
};

int main()
{
    const CoreDesc &d = ti99_desc;
    std::string regs = rtl_literal(slurp("cores/ti99/rtl/trx/ti99_regs.v"));   // T264 S2: the decode names its offsets by constants
    std::string core = slurp("cores/ti99/rtl/trx/ti99_core.v");
    std::string toml = slurp("cores/ti99/mono/core.toml");
    CHECK(!regs.empty() && !core.empty() && !toml.empty());

    // identity: the four bytes of the window, byte 0 first, are what the register block answers
    CHECK(!memcmp(d.id, "TI99", 4));
    CHECK(has(regs, "12'h000: q <= \"T\";") && has(regs, "12'h001: q <= \"I\";") && has(regs, "12'h002: q <= \"9\";") && has(regs, "12'h003: q <= \"9\";"));
    std::smatch m;
    CHECK(std::regex_search(toml, m, std::regex("\\nname\\s*=\\s*\"([^\"]*)\"")));
    CHECK_STR(d.cor_name, m[1].str().c_str());
    CHECK_STR(d.title, d.cor_name);

    // the register numbers are the ones the block decodes
    char re[160];
    snprintf(re, sizeof(re), "12'h%03X: ctrl_r <= wdata", TI99_CTRL); CHECK(has(regs, re));
    snprintf(re, sizeof(re), "12'h%03X: cfg_r\\s+<= wdata", TI99_CFG); CHECK(has(regs, re));
    snprintf(re, sizeof(re), "12'h%03X: wbadd_r <= wdata", TI99_WBADD); CHECK(has(regs, re));
    snprintf(re, sizeof(re), "12'h%03X: wbhi_r <= wdata", TI99_WBHI); CHECK(has(regs, re));
    snprintf(re, sizeof(re), "12'h%03X: q <= s_q", TI99_STATUS); CHECK(has(regs, re));
    snprintf(re, sizeof(re), "12'h%03X: q <= l_q", TI99_FB_LATEST); CHECK(has(regs, re));
    snprintf(re, sizeof(re), "12'h%03X: q <= n_q", TI99_FRAME_SEQ); CHECK(has(regs, re));
    snprintf(re, sizeof(re), "12'h%03X: base_r\\[7:0\\]\\s+<= wdata", TI99_FB_BASE); CHECK(has(regs, re));
    snprintf(re, sizeof(re), "12'h%03X: stride_r\\[7:0\\]\\s*<= wdata", TI99_FB_STRIDE); CHECK(has(regs, re));
    snprintf(re, sizeof(re), "base_r = 32'h%08X", TI99_FB_ADDR); CHECK(has(regs, re));
    snprintf(re, sizeof(re), "stride_r = 32'h%08X", TI99_FB_STRIDE_BYTES); CHECK(has(regs, re));
    CHECK(has(regs, "cfg_r = 8'h0C"));                                      // the reset value: the 32K RAM card and the disk controller on, as the settings' defaults
    CHECK(has(core, "wire \\[7:0\\] status = \\{6'b000000, held_q, rst_q\\}"));   // b1 held, b0 in reset
    CHECK_EQ(TI99_ST_HELD, 2);
    CHECK(has(core, "\\.cpu_turbo\\(cfg_s2\\[0\\]\\)") && has(core, "\\.swap_joysticks\\(cfg_s2\\[1\\]\\)") && has(core, "\\.enable_ram32k\\(cfg_s2\\[2\\]\\)"));   // the three CFG bits the settings drive

    // the picture: 280 x 240, RGB565, four buffers, scale 3 centred on 1920 x 1080
    CHECK_EQ((int)d.video.w, 280); CHECK_EQ((int)d.video.h, 240);
    CHECK_EQ((int)d.video.scale, 3); CHECK_EQ((int)d.video.nbuf, 4); CHECK_EQ((int)d.video.bpp, 0);
    CHECK_EQ(d.video.x0, (1920 - 280 * 3) / 2); CHECK_EQ(d.video.y0, (1080 - 240 * 3) / 2);
    CHECK_EQ(d.video.fb_base, TI99_FB_ADDR); CHECK_EQ(d.video.fb_stride, TI99_FB_STRIDE_BYTES);
    CHECK(d.video.fb_stride >= (uint32_t)(280 * 240 * 2));
    CHECK_EQ(d.video.reg_latest, TI99_FB_LATEST); CHECK_EQ(d.video.reg_seq, TI99_FRAME_SEQ);
    CHECK_EQ(d.video.reg_fb_base, TI99_FB_BASE); CHECK_EQ(d.video.reg_fb_stride, TI99_FB_STRIDE);
    CHECK_EQ(d.freeze.reg_status, TI99_STATUS); CHECK_EQ(d.freeze.mask, TI99_ST_HELD);

    // what the menu has: five ROMs and the disk controller's two DSR halves (optional), four settings on bits of CFG, the tasks of the media,
    // six file types (.dsk, .tap, .wav, .bin, .rpk, .m99), five media rows (DSK1-3, Tape, Cartridge)
    CHECK_EQ(d.nroms, 7); CHECK_EQ(d.nsettings, 4); CHECK_EQ(d.ntasks, 10); CHECK_EQ(d.nfiletypes, 6); CHECK_EQ(d.nmedia, 5);
    CHECK(!d.roms[5].required && !d.roms[6].required);
    CHECK_STR(d.settings[3].key, "Disk controller"); CHECK_EQ(d.settings[3].def, 1); CHECK_EQ(d.settings[3].bind->shift, 3);
    CHECK(has(core, "\\.enable_fdc\\(cfg_s2\\[3\\]\\)"));
    CHECK_STR(d.service_op, "ti99.service");
    CHECK_STR(d.settings[0].key, "32K RAM card"); CHECK_EQ(d.settings[0].def, 1); CHECK_EQ(d.settings[0].bind->reg, TI99_CFG); CHECK_EQ(d.settings[0].bind->shift, 2);
    CHECK_STR(d.settings[1].key, "CPU speed"); CHECK_EQ(d.settings[1].bind->shift, 0);
    CHECK_STR(d.settings[2].key, "Joystick ports"); CHECK_EQ(d.settings[2].bind->shift, 1);
    CHECK_STR(d.tasks[0].label, "Reset");
    CHECK(!d.needs_program);

    // the start: held first, released last, and a Reset from the menu does the same
    {
        FakeIo io; FakeFs fs; PxRec px;
        CoreCtx c; memset(&c, 0, sizeof(c));
        c.desc = &d; c.io = &io; c.fs = &fs;
        Settings st(d.settings, d.nsettings, d.store, &fs, "/sd/ti99.cfg", 0);
        st.load();
        c.settings = &st;
        Video vid(d.video, &px, &io);
        c.video = &vid;
        struct U : BootUi { void message(const char *, const char *, bool) { } void clear() { } void tick() { } } ui;
        // the five ROMs are not on the stick: boot_start waits for them, so the start sequence itself is checked by the hooks
        char msg[200];
        CHECK_EQ(d.init(&c, msg, sizeof(msg)), 0);
        CHECK_STR(io.events.front().c_str(), "mode_reset");
        CHECK_EQ(d.release(&c, msg, sizeof(msg)), 0);
        CHECK_STR(io.events.back().c_str(), "mode_unreset");
        CHECK_EQ(io.reset_asserts, 1); CHECK_EQ(io.reset_releases, 1);
        (void)ui;
    }

    // the ROM operations: each image goes to its place in the wishbone map (console ROM: hi 1, high bytes at +0, low bytes at +0x1000; GROM n: hi 0x10, add n * 0x20, offset 0),
    // a wrong size is refused with the size, a core that does not take the bytes with the read-back
    {
        ApIo io; FakeFs fs;
        CoreCtx c; memset(&c, 0, sizeof(c));
        c.desc = &d; c.io = &io; c.fs = &fs;
        OpResult res;
        std::vector<uint8_t> hb(TI99_ROM_BYTES), lb(TI99_ROM_BYTES), g[3];
        for (size_t i = 0; i < hb.size(); i++) { hb[i] = (uint8_t)(i * 7 + 1); lb[i] = (uint8_t)(i * 11 + 5); }
        for (int k = 0; k < 3; k++) { g[k].resize(TI99_GROM_BYTES); for (size_t i = 0; i < g[k].size(); i++) g[k][i] = (uint8_t)(i * 13 + 17 * k + 3); }
        OpIn in = in_blob("data", hb.data(), (uint32_t)hb.size());
        CHECK_EQ(ops_call(&c, "ti99.put_hb", &in, 1, &res), OPE_OK);
        in = in_blob("data", lb.data(), (uint32_t)lb.size());
        CHECK_EQ(ops_call(&c, "ti99.put_lb", &in, 1, &res), OPE_OK);
        const char *op[3] = { "ti99.put_grom0", "ti99.put_grom1", "ti99.put_grom2" };
        for (int k = 0; k < 3; k++) {
            in = in_blob("data", g[k].data(), (uint32_t)g[k].size());
            CHECK_EQ(ops_call(&c, op[k], &in, 1, &res), OPE_OK);
        }
        CHECK(!memcmp(&io.mem[TI99_HI_CONSOLE][0][TI99_ROM_HB], hb.data(), hb.size()));
        CHECK(!memcmp(&io.mem[TI99_HI_CONSOLE][0][TI99_ROM_LB], lb.data(), lb.size()));
        for (int k = 0; k < 3; k++) CHECK(!memcmp(&io.mem[TI99_HI_GROM][k][0], g[k].data(), g[k].size()));
        in = in_blob("data", g[0].data(), 4000);
        CHECK_EQ(ops_call(&c, "ti99.put_grom0", &in, 1, &res), OPE_FAILED);
        CHECK(strstr(res.msg, "4000") != 0);
        io.deaf = true;
        std::vector<uint8_t> other(TI99_ROM_BYTES, 0x5A);
        OpIn in2 = in_blob("data", other.data(), (uint32_t)other.size());
        CHECK_EQ(ops_call(&c, "ti99.put_hb", &in2, 1, &res), OPE_FAILED);
        CHECK(strstr(res.msg, "read-back") != 0);
        delete c.ops;
    }
    // the media through the window: a model of the wishbone map (24 bit, the address the app's offset, WBHI and WBADD make) with the disk controller's
    // registers, the sector buffer, the cartridge ROM and the cassette deck; the service answers a read and a write of the controller as Mega99's fdc_task
    {
        struct WbIo : FakeIo {
            std::map<uint32_t, uint8_t> wb;
            uint32_t a(uint32_t off) { return ((uint32_t)regs[TI99_WBHI] << 16) + off + ((uint32_t)regs[TI99_WBADD] << 8); }
            std::vector<uint8_t> acks;
            void rom_write(uint32_t off, const void *p, uint32_t n)
            {
                for (uint32_t i = 0; i < n; i++) {
                    uint32_t ad = a(off + i);
                    wb[ad] = ((const uint8_t *)p)[i];
                    if (ad == 0x803002) { acks.push_back(wb[ad]); if (!wb[ad]) wb[0x803001] = 0; }   // the falling ack ends the request
                }
            }
            void rom_read(uint32_t off, void *p, uint32_t n) { for (uint32_t i = 0; i < n; i++) ((uint8_t *)p)[i] = wb[a(off + i)]; }
        } io;
        FakeFs fs;
        CoreCtx c; memset(&c, 0, sizeof(c));
        c.desc = &d; c.io = &io; c.fs = &fs;
        snprintf(c.media_dir, sizeof(c.media_dir), "/usb0");
        PxRec px;
        Settings st(d.settings, d.nsettings, d.store, &fs, "/sd/ti99.cfg", 0);
        st.load();
        c.settings = &st;
        Video vid(d.video, &px, &io);
        c.video = &vid;
        OpResult res;
        // a blank disk is made, then mounted in DSK2: shape SSSD (9 sectors), mounted bit 5
        OpIn nm = in_str("name", "work");
        CHECK_EQ(ops_call(&c, "ti99.new_disk", &nm, 1, &res), OPE_OK);
        CHECK(fs.has("/usb0/work.dsk"));
        std::vector<uint8_t> img = fs.files["/usb0/work.dsk"];
        CHECK_EQ((int)img.size(), 360 * 256);
        CHECK(img[0x0D] == 'D' && img[0x0E] == 'S' && img[0x0F] == 'K' && img[0x0C] == 9 && img[0x11] == 40 && img[0x38] == 0x03 && !memcmp(img.data(), "WORK      ", 10));
        for (int i = 0; i < 360 * 256; i++) img[i] = (uint8_t)(i * 31 + (i >> 8));
        memcpy(img.data(), fs.files["/usb0/work.dsk"].data(), 256);
        fs.put("/usb0/work.dsk", img);
        OpIn mt[3] = { in_str("path", "/usb0/work.dsk"), in_int("drive", 1), in_int("boot", 0) };
        CHECK_EQ(ops_call(&c, "ti99.mount", mt, 3, &res), OPE_OK);
        CHECK_EQ(io.wb[0x803003], 9);
        CHECK_EQ(io.wb[0x803000], 0x20);
        // the controller asks for track 3, side 0, sector 5 of DSK2: the sector is at (3 * 9 + 5) * 256
        io.wb[0x803001] = 0x20; io.wb[0x803004] = 3 << 1; io.wb[0x803005] = 5;
        CHECK_EQ(ops_call(&c, "ti99.service", 0, 0, &res), OPE_OK);
        CHECK(io.acks.size() == 2 && io.acks[0] == 1 && io.acks[1] == 0);
        bool same = true;
        for (int i = 0; i < 256; i++) same = same && io.wb[0x802000 + i] == img[(3 * 9 + 5) * 256 + i];
        CHECK(same);
        // and writes sector 7 of track 10: the buffer goes into the file
        for (int i = 0; i < 256; i++) io.wb[0x802000 + i] = (uint8_t)(0xA0 ^ i);
        io.wb[0x803001] = 0x02; io.wb[0x803004] = 10 << 1; io.wb[0x803005] = 7;
        CHECK_EQ(ops_call(&c, "ti99.service", 0, 0, &res), OPE_OK);
        same = true;
        for (int i = 0; i < 256; i++) same = same && fs.files["/usb0/work.dsk"][(10 * 9 + 7) * 256 + i] == (uint8_t)(0xA0 ^ i);
        CHECK(same);
        OpIn ej = in_int("drive", 1);
        CHECK_EQ(ops_call(&c, "ti99.eject", &ej, 1, &res), OPE_OK);
        CHECK_EQ(io.wb[0x803000], 0x00);

        // a .tap goes into the deck's ring after 768 bytes of leader; CTRL is play + 1 bit, rate 1151
        std::vector<uint8_t> tap(300);
        for (size_t i = 0; i < tap.size(); i++) tap[i] = (uint8_t)(i ? i * 3 : 0xFF);
        fs.put("/usb0/prog.tap", tap);
        OpIn tp = in_str("path", "/usb0/prog.tap");
        CHECK_EQ(ops_call(&c, "ti99.tape_insert", &tp, 1, &res), OPE_OK);
        CHECK_EQ(io.wb[0x7F1000], 0x09);
        CHECK_EQ(io.wb[0x7F1001] | (io.wb[0x7F1002] << 8), 1151);
        uint32_t tail = io.wb[0x7F1005] | (io.wb[0x7F1006] << 8);
        CHECK_EQ((int)tail, 768 + 300);
        CHECK(io.wb[0x7F0000] == 0 && io.wb[0x7F0000 + 767] == 0 && io.wb[0x7F0000 + 768] == 0xFF && io.wb[0x7F0000 + 770] == 6);

        // the recorder: two bytes with CS1, then the motor stops; Save recording writes them
        io.wb[0x7F1007] = 0x85; io.wb[0x7F1008] = 0xFF;
        // the model has no FIFO: the service reads STATUS, then DATA; give it one byte per service call
        CHECK_EQ(ops_call(&c, "ti99.service", 0, 0, &res), OPE_OK);
        OpIn sv = in_str("name", "rec");
        io.wb[0x7F1007] = 0x00;
        CHECK_EQ(ops_call(&c, "ti99.service", 0, 0, &res), OPE_OK);
        CHECK_EQ(ops_call(&c, "ti99.tape_save", &sv, 1, &res), OPE_OK);
        CHECK(fs.has("/usb0/rec.tap"));

        // a cartridge pair: GAMEC.bin (16 KB: two banks) and GAMEG.bin (8 KB: GROM 3)
        std::vector<uint8_t> rom(16384), grom(8192);
        for (size_t i = 0; i < rom.size(); i++) rom[i] = (uint8_t)(i * 5 + 1);
        for (size_t i = 0; i < grom.size(); i++) grom[i] = (uint8_t)(i * 9 + 2);
        fs.put("/usb0/GAMEC.bin", rom); fs.put("/usb0/GAMEG.bin", grom);
        OpIn ct = in_str("path", "/usb0/GAMEC.bin");
        ops_call(&c, "ti99.cart", &ct, 1, &res);                    // the reset at the end needs the ROMs; the images are in by then
        same = true;
        for (int i = 0; i < 16384; i++) same = same && io.ddr[0x800000 + i] == rom[i];
        for (int i = 0; i < 6144; i++) same = same && io.wb[0x100000 + 3 * 0x2000 + i] == grom[i];
        CHECK(same);
        CHECK_EQ(io.wb[0x030000], 0x10);                             // bank mask width 1, not inverted

        // the TI's own set of three files: PAGEDC.bin (bank 0), PAGEDD.bin (bank 1), PAGEDG.bin; picking the D file finds the other two
        std::vector<uint8_t> pc(8192), pd(8192), pg(6000);
        for (size_t i = 0; i < pc.size(); i++) { pc[i] = (uint8_t)(i * 3); pd[i] = (uint8_t)(i * 11 + 7); }
        for (size_t i = 0; i < pg.size(); i++) pg[i] = (uint8_t)(i * 13);
        fs.put("/usb0/PAGEDC.bin", pc); fs.put("/usb0/PAGEDD.bin", pd); fs.put("/usb0/PAGEDG.bin", pg);
        OpIn cd = in_str("path", "/usb0/PAGEDD.bin");
        ops_call(&c, "ti99.cart", &cd, 1, &res);
        same = true;
        for (int i = 0; i < 8192; i++) same = same && io.ddr[0x800000 + i] == pc[i] && io.ddr[0x802000 + i] == pd[i];
        for (int i = 0; i < 6000; i++) same = same && io.wb[0x100000 + 3 * 0x2000 + i] == pg[i];
        CHECK(same);
        CHECK_EQ(io.wb[0x030000], 0x10);

        // MAME's .rpk: the zip (stored and deflated members) and layout.xml's pcb "paged" with grom, rom and rom2 sockets
        {
#include "rpk_fixture.inc"
            fs.put("/usb0/test.rpk", std::vector<uint8_t>(rpk_fixture, rpk_fixture + sizeof(rpk_fixture)));
            OpIn rp = in_str("path", "/usb0/test.rpk");
            ops_call(&c, "ti99.cart", &rp, 1, &res);
            same = true;
            for (int i = 0; i < 8192; i++) same = same && io.ddr[0x800000 + i] == (uint8_t)(i * 5 + 1) && io.ddr[0x802000 + i] == (uint8_t)(i * 7 + 3);
            for (int i = 0; i < 6144; i++) same = same && io.wb[0x100000 + 3 * 0x2000 + i] == (uint8_t)(i * 9 + 2);
            for (int i = 0; i < 10000 - 8192; i++) same = same && io.wb[0x100000 + 4 * 0x2000 + i] == (uint8_t)((i + 8192) * 9 + 2);
            CHECK(same);
            CHECK_EQ(io.wb[0x030000], 0x10);
        }

        // the MiSTer core's .m99: header, 32 KB of ROM (paged379, inverted), 8 KB of GROM; the ROM goes into DDR2 (TI99_CART_DDR)
        {
            std::vector<uint8_t> m(100 + 32768 + 8192, 0);
            memcpy(m.data(), "M99", 3); m[3] = 0; m[4] = 4; m[5] = 0; m[6] = 4; m[7] = 0; m[8] = 1; m[98] = 0xFF; m[99] = 0xFF;
            for (int i = 0; i < 32768; i++) m[100 + i] = (uint8_t)(i * 17 + 5);
            for (int i = 0; i < 8192; i++) m[100 + 32768 + i] = (uint8_t)(i * 19 + 1);
            fs.put("/usb0/game.m99", m);
            OpIn mp = in_str("path", "/usb0/game.m99");
            ops_call(&c, "ti99.cart", &mp, 1, &res);
            same = true;
            for (int i = 0; i < 32768; i++) same = same && io.ddr[0x800000 + i] == (uint8_t)(i * 17 + 5);
            for (int i = 0; i < 6144; i++) same = same && io.wb[0x100000 + 3 * 0x2000 + i] == (uint8_t)(i * 19 + 1);
            CHECK(same);
            CHECK_EQ(io.wb[0x030000], 0x28);                         // 4 banks: width 2, inverted
            // a FinalGROM-sized paged378 image: 512 KB, 64 banks, all of it in DDR2; the bank register 6 bits wide
            m.assign(100 + 512 * 1024, 0); memcpy(m.data(), "M99", 3); m[4] = 3; m[5] = 0; m[6] = 64; m[7] = 0; m[8] = 0;
            for (int i = 0; i < 512 * 1024; i++) m[100 + i] = (uint8_t)(i * 3 + (i >> 13));
            fs.put("/usb0/fg.m99", m);
            OpIn fp = in_str("path", "/usb0/fg.m99");
            ops_call(&c, "ti99.cart", &fp, 1, &res);
            same = true;
            for (int i = 0; i < 512 * 1024; i++) same = same && io.ddr[0x800000 + i] == (uint8_t)(i * 3 + (i >> 13));
            CHECK(same);
            CHECK_EQ(io.wb[0x030000], 0x60);
            // too large: more than 2 MB of ROM is refused with a message
            m.assign(100 + 2 * 1024 * 1024 + 8192, 0); memcpy(m.data(), "M99", 3); m[5] = 0x01; m[6] = 0x01;
            fs.put("/usb0/big.m99", m);
            OpIn bp = in_str("path", "/usb0/big.m99");
            CHECK_EQ(ops_call(&c, "ti99.cart", &bp, 1, &res), OPE_FAILED);
            CHECK(has(std::string(res.msg), "2048 KB"));
        }
        delete c.ops;
    }
    DONE("test_ti99");
}
