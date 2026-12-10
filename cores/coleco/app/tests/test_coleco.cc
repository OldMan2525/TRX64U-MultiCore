// T281: the ColecoVision descriptor (cores/coleco/app/lib/coleco.cc) against what it describes. The numbers (ID, the register values of the frame buffers, the picture's size, the
// 16 KB aperture's bank map) are read from cores/coleco/rtl/trx/coleco_regs.v and layer2_coleco.v; the machine is a model of the register block and of the aperture's banks. Run: the BIOS
// (refused at another size, taken at 8192 bytes into BANK 0), a cartridge through BANK 4-7 (padded with 0xFF, read back, CART_PAGES, the title-screen header, the MegaCart's header in
// its last 16 KB, an SG-1000 image), the eject, the images the core refuses, the start sequence (held first, released last).
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <sstream>
#include <regex>
#include <vector>
#include "check.h"
#include "fakes.h"
#include "boot.h"
#include "cores.h"
#include "coleco_regs.h"
#include "rtl_text.h"
#include "pad_api.h"
#include "ops_glue.h"
extern const CoreDesc coleco_desc;       // cores.h lists the shared app's cores; the ColecoVision is its own app (cores/coleco/app/lib)

static std::string slurp(const std::string &rel)
{
    std::ifstream f(std::string(COREAPP_DIR) + "/../" + rel);
    std::stringstream s;
    s << f.rdbuf();
    return s.str();
}

static bool has(const std::string &t, const std::string &re) { return std::regex_search(t, std::regex(re)); }

// the aperture of coleco_win.v: 16 KB, the page is BANK
struct CvIo : FakeIo {
    std::vector<uint8_t> bank[16];
    bool corrupt = false;   // a read-back that differs (the aperture did not take the write)
    CvIo() { for (auto &b : bank) b.assign(CV_BANK_BYTES, 0); }
    void rom_write(uint32_t off, const void *p, uint32_t n) { memcpy(&bank[regs[CV_BANK] & 15].at(off), p, n); }
    void rom_read(uint32_t off, void *p, uint32_t n) { memcpy(p, &bank[regs[CV_BANK] & 15].at(off), n); if (corrupt) ((uint8_t *)p)[0] ^= 1; }
};

static std::vector<uint8_t> image(uint32_t n, uint32_t seed)
{
    std::vector<uint8_t> v(n);
    for (uint32_t i = 0; i < n; i++) v[i] = (uint8_t)((i * 7 + seed) | 1);        // never 0xFF at an even index, never the header bytes
    for (auto &b : v) if (b == 0xFF || b == 0xAA || b == 0x55) b = 0x11;
    return v;
}

struct Rig {
    CvIo io; FakeFs fs; PxRec px; CoreCtx c; Settings *st; Video *v;
    Rig(const char *cfg = 0)
    {
        memset(&c, 0, sizeof(c));
        c.desc = &coleco_desc; c.io = &io; c.fs = &fs;
        if (cfg) fs.put_text("/sd/cores/coleco.cfg", cfg);
        st = new Settings(coleco_desc.settings, coleco_desc.nsettings, coleco_desc.store, &fs, "/sd/cores/coleco.cfg", 0);
        st->load();
        v = new Video(coleco_desc.video, &px, &io);
        c.settings = st; c.video = v;
    }
    int op(const char *name, const OpIn *in, int n, OpResult *r) { return ops_call(&c, name, in, n, r); }
    bool bank_is(int b, const std::vector<uint8_t> &img, uint32_t off)
    {
        for (uint32_t i = 0; i < CV_BANK_BYTES; i++) {
            uint8_t want = off + i < img.size() ? img[off + i] : 0xFF;
            if (io.bank[b][i] != want) return false;
        }
        return true;
    }
    int cart(const char *path, OpResult *r) { OpIn in = in_str("path", path); return op("coleco.cart_load", &in, 1, r); }
};

struct Ui : BootUi {
    void message(const char *, const char *, bool) { }
    void clear() { }
    void tick() { }
};

int main()
{
    // ---- the descriptor against the gateware's text
    {
        std::string regs = rtl_literal(slurp("cores/coleco/rtl/trx/coleco_regs.v"));
        
        std::string toml = slurp("cores/coleco/core.toml");
        CHECK(!regs.empty() && !toml.empty());
        CHECK(!memcmp(coleco_desc.id, "COLV", 4));
        CHECK(has(regs, "id = 32'h564C4F43"));                                  // "COLV", byte 0 first
        std::smatch m;
        CHECK(std::regex_search(toml, m, std::regex("\\nname\\s*=\\s*\"([^\"]*)\"")));
        CHECK_STR(coleco_desc.cor_name, m[1].str().c_str());
        CHECK(has(regs, "base_r = 32'h01D00000") && has(regs, "stride_r = 32'h00100000"));
        CHECK_EQ(CV_FB_ADDR, 0x01D00000u); CHECK_EQ(CV_FB_STRIDE_BYTES, 0x00100000u);
        CHECK_EQ((int)coleco_desc.video.w, CV_FB_W); CHECK_EQ((int)coleco_desc.video.h, CV_FB_H);
        CHECK_EQ(coleco_desc.video.fb_base, CV_FB_ADDR); CHECK_EQ(coleco_desc.video.fb_stride, CV_FB_STRIDE_BYTES);
        CHECK(coleco_desc.video.fb_stride >= (uint32_t)(CV_FB_W * CV_FB_H * 2));
        CHECK_EQ((int)coleco_desc.video.scale, 3); CHECK_EQ((int)coleco_desc.video.nbuf, 4);
        CHECK_EQ(coleco_desc.video.x0, (1920 - CV_FB_W * 3) / 2); CHECK_EQ(coleco_desc.video.y0, (1080 - CV_FB_H * 3) / 2);
        CHECK_EQ(coleco_desc.freeze.reg_status, CV_STATUS); CHECK_EQ(coleco_desc.freeze.mask, CV_ST_HELD);
        // the aperture's bank map: BANK 0 BIOS, 1 VRAM, 2-3 RAM, 4-7 the cartridge (coleco_win.v)
        CHECK_EQ(CV_BANK_BIOS, 0); CHECK_EQ(CV_BANK_CART, 4); CHECK_EQ(CV_CART_MAX / CV_BANK_BYTES, 4u);
        // the menu: one BIOS, one cartridge slot, the pads
        CHECK_EQ(coleco_desc.nroms, 1); CHECK_STR(coleco_desc.roms[0].role, "BIOS"); CHECK(coleco_desc.roms[0].required);
        CHECK_EQ(coleco_desc.roms[0].sizes[0], CV_BIOS_BYTES);
        CHECK_EQ(coleco_desc.nmedia, 1); CHECK_EQ(coleco_desc.nfiletypes, 5);
        CHECK(coleco_desc.pad && coleco_desc.pad->nbuttons == 16);
    }
    // ---- the start: held first, the BIOS in BANK 0 (the aperture left on BANK 0), released last
    {
        Rig r;
        r.fs.put("/usb0/roms/coleco/coleco.rom", image(CV_BIOS_BYTES, 3));
        Ui ui;
        CHECK_EQ(boot_start(&r.c, &ui), BOOT_RUNNING);
        CHECK_STR(r.io.events.front().c_str(), "mode_reset");                  // held through the host's reset (the core's CTRL register is not used), the BIOS goes in, released last
        CHECK_STR(r.io.events.back().c_str(), "mode_unreset");
        CHECK_EQ(r.io.reset_releases, 1);
        CHECK_EQ(r.io.regs[CV_BANK], CV_BANK_BIOS);
        auto bios = image(CV_BIOS_BYTES, 3);
        CHECK(memcmp(r.io.bank[CV_BANK_BIOS].data(), bios.data(), CV_BIOS_BYTES) == 0);
    }
    // ---- the BIOS: the wrong size is refused and nothing is written, the right one is read back
    {
        Rig r;
        std::vector<uint8_t> bad = image(4096, 1), good = image(CV_BIOS_BYTES, 9);
        OpIn in = { "data", 0, 0, false, bad.data(), (uint32_t)bad.size() };
        OpResult res;
        CHECK_EQ(r.op("coleco.put_bios", &in, 1, &res), OPE_FAILED);
        CHECK(strstr(res.msg, "8192") != 0);
        CHECK(r.io.log.empty());
        OpIn in2 = { "data", 0, 0, false, good.data(), (uint32_t)good.size() };
        CHECK_EQ(r.op("coleco.put_bios", &in2, 1, &res), OPE_OK);
        CHECK(memcmp(r.io.bank[CV_BANK_BIOS].data(), good.data(), CV_BIOS_BYTES) == 0);
        CHECK_EQ(r.io.regs[CV_BANK], CV_BANK_BIOS);
    }
    // ---- a cartridge: 32 KB with the title-screen header AA 55. The first two banks hold it, the other two 0xFF, the title screen is skipped by default (55 AA), CART_PAGES = 1
    {
        Rig r;
        std::vector<uint8_t> cart = image(32768, 5);
        cart[0] = 0xAA; cart[1] = 0x55;
        r.fs.put("/usb0/g.col", cart);
        OpResult res;
        CHECK_EQ(r.cart("/usb0/g.col", &res), OPE_OK);
        std::vector<uint8_t> want = cart;
        want[0] = 0x55; want[1] = 0xAA;
        CHECK(r.bank_is(CV_BANK_CART, want, 0) && r.bank_is(CV_BANK_CART + 1, want, 16384));
        CHECK(r.bank_is(CV_BANK_CART + 2, want, 32768) && r.bank_is(CV_BANK_CART + 3, want, 49152));
        CHECK_EQ(r.io.regs[CV_CART_PAGES], 1); CHECK_EQ(r.io.regs[CV_SG1000], 0);
        CHECK_EQ(r.io.regs[CV_BANK], CV_BANK_BIOS);
        CHECK(r.c.program_loaded);
        CHECK_STR(ops_state(&r.c, "coleco.cartridge"), "g.col");
        CHECK_EQ(r.io.reset_releases, 1);                                        // the machine was reset once, with the cartridge in
        CHECK_STR(r.io.events.back().c_str(), "mode_unreset");
        // Title screen = Show keeps the header as the file has it
        r.st->set(r.st->find("Title screen"), 1); ops_set(&r.c, "coleco.set_title", 1);
        CHECK_EQ(r.cart("/usb0/g.col", &res), OPE_OK);
        CHECK(r.bank_is(CV_BANK_CART, cart, 0));
        // the eject: the cartridge array is 0xFF again, one page, no SG-1000, the slot is empty, one more reset
        std::vector<uint8_t> none;
        CHECK_EQ(r.op("coleco.cart_eject", 0, 0, &res), OPE_OK);
        for (int b = 0; b < 4; b++) CHECK(r.bank_is(CV_BANK_CART + b, none, 0));
        CHECK_EQ(r.io.regs[CV_CART_PAGES], 1); CHECK(!r.c.program_loaded);
        CHECK(ops_state(&r.c, "coleco.cartridge") == 0 || !ops_state(&r.c, "coleco.cartridge")[0]);
    }
    // ---- an image of more than 48 KB is a MegaCart: its header (AA 55) is in the last 16 KB, CART_PAGES = 3
    {
        Rig r;
        std::vector<uint8_t> cart = image(65536, 2);
        cart[49152] = 0xAA; cart[49153] = 0x55;
        r.fs.put("/usb0/mega.rom", cart);
        OpResult res;
        CHECK_EQ(r.cart("/usb0/mega.rom", &res), OPE_OK);
        CHECK_EQ(r.io.regs[CV_CART_PAGES], 3);
        CHECK_EQ(r.io.bank[CV_BANK_CART + 3][0], 0x55); CHECK_EQ(r.io.bank[CV_BANK_CART + 3][1], 0xAA);
        CHECK_EQ(r.io.bank[CV_BANK_CART][0], cart[0]);                           // the first bank's header is not touched
    }
    // ---- an SG-1000 image: SG1000 = 1, no title-screen rule; 48 KB is its limit
    {
        Rig r;
        std::vector<uint8_t> sg = image(49152, 4);
        sg[0] = 0xAA; sg[1] = 0x55;
        r.fs.put("/usb0/g.sg", sg);
        r.fs.put("/usb0/big.sg", image(49153, 4));
        OpResult res;
        CHECK_EQ(r.cart("/usb0/g.sg", &res), OPE_OK);
        CHECK_EQ(r.io.regs[CV_SG1000], 1); CHECK_EQ(r.io.regs[CV_CART_PAGES], 2);
        CHECK_EQ(r.io.bank[CV_BANK_CART][0], 0xAA);                              // an SG-1000 image keeps its bytes
        CHECK_EQ(r.cart("/usb0/big.sg", &res), OPE_FAILED);
        CHECK(strstr(res.msg, "48 KB") != 0);
    }
    // ---- what the core refuses: an empty file, a file over 64 KB, a file that is not there; the machine is not touched
    {
        Rig r;
        r.fs.put("/usb0/empty.col", std::vector<uint8_t>());
        r.fs.put("/usb0/huge.bin", image(65537, 1));
        OpResult res;
        CHECK_EQ(r.cart("/usb0/empty.col", &res), OPE_FAILED);
        CHECK_EQ(r.cart("/usb0/huge.bin", &res), OPE_FAILED);
        CHECK(strstr(res.msg, "64 KB") != 0);
        CHECK_EQ(r.cart("/usb0/none.col", &res), OPE_FAILED);
        CHECK(strstr(res.msg, "cannot open") != 0);
        CHECK(r.io.log.empty() && !r.c.program_loaded);
    }
    // ---- a zip: one deflated .col loads like the loose file; a zip with no image is refused; several images ask, and the chosen one loads
    {
        Rig r;
        CHECK_EQ(system("python3 - <<'PY'\n"
                        "import zipfile\n"
                        "img=bytes(((i*7+5)|1)&255 for i in range(32768))\n"
                        "img=bytes(0x11 if b in (0xFF,0xAA,0x55) else b for b in img)\n"
                        "img=bytes([0xAA,0x55])+img[2:]\n"
                        "z=zipfile.ZipFile('/tmp/coleco_one.zip','w',zipfile.ZIP_DEFLATED)\n"
                        "z.writestr('note.txt','hello')\n"
                        "z.writestr('carts/one.col', img)\n"
                        "z.close()\n"
                        "z=zipfile.ZipFile('/tmp/coleco_two.zip','w',zipfile.ZIP_STORED)\n"
                        "z.writestr('readme.txt','x')\n"
                        "z.writestr('a.col', b'AAA')\n"
                        "z.writestr('dir/b.sg', b'BBB')\n"
                        "z.close()\n"
                        "z=zipfile.ZipFile('/tmp/coleco_none.zip','w')\n"
                        "z.writestr('readme.txt','x')\n"
                        "z.close()\n"
                        "z=zipfile.ZipFile('/tmp/coleco_big.zip','w',zipfile.ZIP_STORED)\n"
                        "z.writestr('big.col', b'\\x11'*65537)\n"
                        "z.close()\n"
                        "PY"), 0);
        auto read_file = [](const char *path) {
            FILE *f = fopen(path, "rb");
            std::vector<uint8_t> v;
            if (!f) return v;
            int ch;
            while ((ch = fgetc(f)) != EOF) v.push_back((uint8_t)ch);
            fclose(f);
            return v;
        };
        r.fs.put("/usb0/one.zip", read_file("/tmp/coleco_one.zip"));
        r.fs.put("/usb0/two.zip", read_file("/tmp/coleco_two.zip"));
        r.fs.put("/usb0/none.zip", read_file("/tmp/coleco_none.zip"));
        r.fs.put("/usb0/big.zip", read_file("/tmp/coleco_big.zip"));
        CHECK(!read_file("/tmp/coleco_one.zip").empty());
        OpResult res;
        CHECK_EQ(r.cart("/usb0/one.zip", &res), OPE_OK);
        if (res.msg[0]) printf("zip: %s\n", res.msg);
        std::vector<uint8_t> cart = image(32768, 5);
        cart[0] = 0x55; cart[1] = 0xAA;
        CHECK(r.bank_is(CV_BANK_CART, cart, 0) && r.bank_is(CV_BANK_CART + 1, cart, 16384));
        CHECK_EQ(r.io.regs[CV_CART_PAGES], 1); CHECK_EQ(r.io.regs[CV_SG1000], 0);
        CHECK_STR(ops_state(&r.c, "coleco.cartridge"), "carts/one.col");
        CHECK_STR(coleco_desc.mount_slots->spec(&r.c, 0), "/usb0/one.zip|carts/one.col");
        int releases = r.io.reset_releases;
        CHECK_EQ(r.cart("/usb0/none.zip", &res), OPE_FAILED);
        CHECK(strstr(res.msg, "no .col") != 0);
        CHECK_EQ(r.io.reset_releases, releases);
        CHECK_STR(ops_state(&r.c, "coleco.cartridge"), "carts/one.col");
        CHECK_EQ(r.cart("/usb0/big.zip", &res), OPE_FAILED);
        CHECK(strstr(res.msg, "64 KB") != 0);
        CHECK_STR(ops_state(&r.c, "coleco.cartridge"), "carts/one.col");
        r.c.want_prompt.kind = 0;
        CHECK_EQ(r.cart("/usb0/two.zip", &res), OPE_OK);
        CHECK_EQ(r.c.want_prompt.kind, 3);
        CHECK_STR(r.c.want_prompt.op, "coleco.pick");
        CHECK_STR(coleco_desc.mount_slots->spec(&r.c, 0), "/usb0/one.zip|carts/one.col");
        CHECK_STR(ops_state(&r.c, "coleco.cartridge"), "carts/one.col");
        const char *rows = ops_state(&r.c, "coleco.zip.members");
        CHECK(rows && strstr(rows, "a.col") && strstr(rows, "dir/b.sg") && !strstr(rows, "readme"));
        OpIn bad[2] = { in_int("phase", 1), in_str("answer", "9") };
        CHECK_EQ(r.op("coleco.pick", bad, 2, &res), OPE_FAILED);
        CHECK_STR(coleco_desc.mount_slots->spec(&r.c, 0), "/usb0/one.zip|carts/one.col");
        CHECK_EQ(r.io.bank[CV_BANK_CART][0], 0x55);
        OpIn in[2] = { in_int("phase", 1), in_str("answer", "1") };
        CHECK_EQ(r.op("coleco.pick", in, 2, &res), OPE_OK);
        CHECK_EQ(r.io.regs[CV_SG1000], 1);
        CHECK_EQ(r.io.bank[CV_BANK_CART][0], 'B');
        CHECK_EQ(r.io.bank[CV_BANK_CART][1], 'B');
        CHECK_EQ(r.io.bank[CV_BANK_CART][2], 'B');
        CHECK_STR(ops_state(&r.c, "coleco.cartridge"), "dir/b.sg");
        CHECK_STR(coleco_desc.mount_slots->spec(&r.c, 0), "/usb0/two.zip|dir/b.sg");
        r.c.media_restoring = true;
        char why[160];
        CHECK_EQ(coleco_desc.mount_slots->mount(&r.c, 0, "/usb0/two.zip", why, sizeof(why)), 1);
        CHECK(strstr(why, "several") != 0);
        CHECK_STR(coleco_desc.mount_slots->spec(&r.c, 0), "/usb0/two.zip|dir/b.sg");
        CHECK_EQ(r.io.bank[CV_BANK_CART][0], 'B');
        CHECK_EQ(coleco_desc.mount_slots->mount(&r.c, 0, "/usb0/two.zip|nope.col", why, sizeof(why)), 1);
        CHECK(strstr(why, "nope.col") != 0);
        CHECK_EQ(r.io.bank[CV_BANK_CART][0], 'B');
        CHECK_EQ(coleco_desc.mount_slots->mount(&r.c, 0, "/usb0/two.zip|a.col", why, sizeof(why)), 0);
        CHECK_EQ(r.io.regs[CV_SG1000], 0);
        CHECK_EQ(r.io.bank[CV_BANK_CART][0], 'A');
        CHECK_STR(coleco_desc.mount_slots->spec(&r.c, 0), "/usb0/two.zip|a.col");
        r.c.media_restoring = false;
    }
    // ---- a bank that does not take the write: the slot is empty, the registers are back to PAGES 1 / SG 0, no reset
    {
        Rig r;
        r.fs.put("/usb0/g.col", image(32768, 5));
        r.fs.put("/usb0/mega.rom", image(65536, 6));
        OpResult res;
        CHECK_EQ(r.cart("/usb0/mega.rom", &res), OPE_OK);
        CHECK_EQ(r.io.regs[CV_CART_PAGES], 3);
        int releases = r.io.reset_releases;
        r.io.corrupt = true;
        CHECK_EQ(r.cart("/usb0/g.col", &res), OPE_FAILED);
        CHECK(strstr(res.msg, "read-back differs") != 0);
        CHECK(!r.c.program_loaded && ops_state(&r.c, "coleco.cartridge") == 0);
        CHECK_EQ(r.io.regs[CV_CART_PAGES], 1); CHECK_EQ(r.io.regs[CV_SG1000], 0);
        CHECK_EQ(r.io.reset_releases, releases);
    }
    DONE("test_coleco");
}
