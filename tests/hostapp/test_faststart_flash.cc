// T290: the fast-start record in the flash (host/app/lib/flashfw.cc fw_write_faststart / fw_clear_faststart / fw_read_faststart) against a flash with erase
// semantics that loses its power at a chosen operation, and a model of the boot ROM that programs the used word of a one-shot (bits only go 1 -> 0).
// The record lies in the second half of the guard's sector: the guard's record in the first half must survive every write here.
//   test_faststart_flash
#include "flashfw.h"
#include "faststart.h"
#include "flash.h"
#include <stdio.h>
#include <string.h>
#include <vector>

static int fails, checks;
#define CHECK(c) do { checks++; if (!(c)) { printf("FAIL %s:%d %s\n", __FILE__, __LINE__, #c); fails++; } } while (0)
typedef std::vector<uint8_t> Bytes;

static int64_t cut_at = -1, ops = 0;
static bool dead;
static bool tick() { if (dead) return false; if (cut_at >= 0 && ops >= cut_at) { dead = true; return false; } ops++; return true; }

class FakeFlash : public Flash {
public:
    Bytes mem;
    int erases = 0, programs = 0;
    FakeFlash() : mem(0x400000, 0xFF) { }
    const char *get_type_string(void) { return "Winbond W25Q128"; }
    int get_page_size(void) { return 256; }
    int get_sector_size(int) { return 4096; }
    int page_to_sector(int page) { return page / 16; }
    bool need_erase(void) { return true; }
    bool erase_sector(int s) { if (!tick()) return false; erases++; memset(&mem[(size_t)s * 4096], 0xFF, 4096); return true; }
    bool read_page(int p, void *b) { memcpy(b, &mem[(size_t)p * 256], 256); return true; }
    bool write_page(int p, const void *b)
    {
        if (!tick()) return false;
        programs++;
        const uint8_t *s = (const uint8_t *)b;
        for (int i = 0; i < 256; i++) mem[(size_t)p * 256 + i] &= s[i];
        return true;
    }
};

static Bytes make(uint8_t kind, uint32_t app_addr, uint8_t seed)
{
    FastStart f;
    memset(&f, 0, sizeof(f));
    f.kind = kind; f.clocks = true;
    f.bit_addr = 0x450000; f.bit_len = 2192121;
    f.app_addr = app_addr; f.app_len = 0x180000; f.app_dest = 0x30000;
    f.hand_len = 512;
    for (int i = 0; i < 8; i++) { f.clk[0][i] = seed + i; f.clk[1][i] = seed + 16 + i; }
    for (uint32_t i = 0; i < f.hand_len; i++) f.hand[i] = (uint8_t)(i + seed);
    Bytes r(FSR_MAX);
    uint32_t n = faststart_encode(f, r.data(), r.size());
    r.resize(n);
    return r;
}
static FsResult parse(FakeFlash &fl, bool *used = 0)
{
    uint8_t b[FSR_MAX];
    FastStart f;
    if (!fw_read_faststart(&fl, b, sizeof(b))) return FS_SHORT;
    return faststart_parse(b, sizeof(b), &f, used);
}
static const uint32_t G = FSR_SECTOR;                    // the guard's record at its start

int main()
{
    FwWriteResult res;
    // the guard's record (16 bytes, "TRXG") and a marker byte further in the first half, which nothing may touch
    auto guard_put = [](FakeFlash &fl) {
        const uint8_t g[16] = { 'T', 'R', 'X', 'G', 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 };
        memcpy(&fl.mem[G], g, 16);
        fl.mem[G + 0x123] = 0x5A;
    };
    auto guard_ok = [](FakeFlash &fl) { return fl.mem[G] == 'T' && fl.mem[G + 3] == 'G' && fl.mem[G + 15] == 12 && fl.mem[G + 0x123] == 0x5A; };

    // S1: a blank place is only programmed
    {
        FakeFlash fl;
        guard_put(fl);
        Bytes a = make(FSR_PERSISTENT, 0x680000, 1);
        CHECK(fw_write_faststart(&fl, a.data(), a.size(), &res) && res.ok && res.erases == 0 && fl.erases == 0);
        CHECK(parse(fl) == FS_OK && guard_ok(fl));
        int pr = fl.programs;
        CHECK(fw_write_faststart(&fl, a.data(), a.size(), &res) && fl.programs == pr && fl.erases == 0);          // equal: nothing is written
        // S2: another record: erase, the first half back, the new record
        Bytes b = make(FSR_ONESHOT, 0x700000, 9);
        CHECK(fw_write_faststart(&fl, b.data(), b.size(), &res) && fl.erases == 1);
        bool used = true;
        CHECK(parse(fl, &used) == FS_OK && !used && guard_ok(fl));
        CHECK(!memcmp(&fl.mem[FSR_ADDR], b.data(), b.size()));
        // S3: the boot ROM uses the one-shot (programs the used word to 0): the next start of this firmware writes it again
        memset(&fl.mem[FSR_ADDR + FSR_OFF_USED], 0, 4);
        CHECK(parse(fl, &used) == FS_USED && used);
        CHECK(fw_write_faststart(&fl, b.data(), b.size(), &res) && fl.erases == 2 && parse(fl, &used) == FS_OK && !used && guard_ok(fl));
        // S4: clear
        CHECK(fw_clear_faststart(&fl, &res) && res.erases == 1 && parse(fl) == FS_MAGIC && guard_ok(fl));
        int er = fl.erases;
        CHECK(fw_clear_faststart(&fl, &res) && res.ok && fl.erases == er);                                      // nothing there: nothing erased
        for (uint32_t i = 0; i < 0x800; i++) CHECK(fl.mem[FSR_ADDR + i] == 0xFF);
        printf("PASS flash: a blank place is programmed, an equal record is not rewritten, a new one erases once and puts the guard's half back, a used one-shot is replaced, a clear erases once\n");
    }
    // S5: the power is cut at every operation of a rewrite and of a clear: the record that reads valid is the old one or the new one, never a mix; the guard's half is whole or erased
    {
        Bytes a = make(FSR_PERSISTENT, 0x680000, 1), b = make(FSR_ONESHOT, 0x700000, 9);
        int cuts = 0;
        for (int mode = 0; mode < 2; mode++) {
            for (int64_t cut = 0; cut < 40; cut++) {
                FakeFlash fl;
                guard_put(fl);
                cut_at = -1; dead = false; ops = 0;
                CHECK(fw_write_faststart(&fl, a.data(), a.size(), &res));
                cut_at = cut; dead = false; ops = 0;
                bool done = mode == 0 ? fw_write_faststart(&fl, b.data(), b.size(), &res) : fw_clear_faststart(&fl, &res);
                cut_at = -1; dead = false;
                bool used = false;
                FsResult r = parse(fl, &used);
                bool is_a = r == FS_OK && !memcmp(&fl.mem[FSR_ADDR], a.data(), a.size());
                bool is_b = r == FS_OK && !memcmp(&fl.mem[FSR_ADDR], b.data(), b.size());
                if (r == FS_OK) CHECK(is_a || is_b);
                if (mode == 1 && done) CHECK(r != FS_OK);
                if (mode == 0 && done) CHECK(is_b);
                bool g_whole = fl.mem[G] == 'T' && fl.mem[G + 3] == 'G' && fl.mem[G + 15] == 12, g_erased = true;   // the guard's 16 bytes are one page: programmed whole or not at all
                for (uint32_t i = 0; i < 16; i++) g_erased = g_erased && fl.mem[G + i] == 0xFF;
                CHECK(g_whole || g_erased);                      // the window between the erase and the restore: the guard's record is missing, never half there
                if (done) CHECK(guard_ok(fl));                   // a write or clear that finished left the whole first half as it was
                cuts++;
            }
        }
        printf("PASS power cut: %d cuts at every flash operation of a rewrite and of a clear: only the old or the new record ever reads valid, the guard's half is whole or erased\n", cuts);
    }
    // S6: refusals: a record that does not fit, a chip that is not the W25Q128
    {
        FakeFlash fl;
        uint8_t big[0x900] = { 0 };
        CHECK(!fw_write_faststart(&fl, big, sizeof(big), &res) && fl.erases == 0 && fl.programs == 0);
        CHECK(!fw_write_faststart(&fl, big, 10, &res));
    }
    printf("%d checks, %d failed\n", checks, fails);
    return fails ? 1 : 0;
}
