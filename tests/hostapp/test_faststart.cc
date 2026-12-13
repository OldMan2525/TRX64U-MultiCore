// T290: the fast-start record (host/app/lib/faststart.cc) and the header patch of a stock bitstream (bitpatch.cc), over synthetic data.
// No vendor bitstream, ROM or firmware byte is in this file. The CRC reference below is an independent bit-by-bit model of UG470's rule
// (the table-driven code under test was also checked against the check words of two real bitstreams, by hand: --real).
//   test_faststart                       the vectors
//   test_faststart --real <in> <out>     patches a real .bit by hand (not in CI) and writes the result; check it with a CRC walk
#include "faststart.h"
#include "bitpatch.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <vector>

typedef std::vector<uint8_t> Buf;
static int fails, checks;
#define CHECK(c) do { checks++; if (!(c)) { printf("FAIL %s:%d %s\n", __FILE__, __LINE__, #c); fails++; } } while (0)

// ---- the independent model: the 37-bit word {reg[4:0], data[31:0]} shifted in LSB first into a reflected CRC-32C
static uint32_t ref_step(uint32_t c, uint32_t w, uint32_t reg)
{
    uint64_t v = ((uint64_t)(reg & 31) << 32) | w;
    for (int i = 0; i < 37; i++) {
        uint32_t b = (uint32_t)(v >> i) & 1;
        uint32_t fb = (c ^ b) & 1;
        c >>= 1;
        if (fb) c ^= 0x82F63B78u;
    }
    return c;
}

static void be32(Buf &b, uint32_t v) { b.push_back(v >> 24); b.push_back(v >> 16); b.push_back(v >> 8); b.push_back(v); }
static uint32_t rd32(const Buf &b, size_t o) { return ((uint32_t)b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3]; }

// a stream builder that keeps the model CRC: writes go through w1(); a check word through crc_check()
struct Gen {
    Buf b;
    uint32_t crc = 0;
    void t1(uint32_t reg, uint32_t cnt) { be32(b, (1u << 29) | (2u << 27) | (reg << 13) | cnt); }
    void w1(uint32_t reg, uint32_t v) { t1(reg, 1); be32(b, v); if (reg == 4 && v == 7) crc = 0; else crc = ref_step(crc, v, reg); }
    void nop() { be32(b, 0x20000000); }
    void crc_check() { t1(0, 1); be32(b, crc); crc = 0; }
};

// the header order measured on the stock bitstreams (BSPI before RCRC, COR0 after), a type-2 FDRI block, two check words
static Buf make_stream(uint32_t cor0, uint32_t frames)
{
    Gen g;
    for (int i = 0; i < 8; i++) be32(g.b, 0xFFFFFFFF);
    be32(g.b, 0x000000BB); be32(g.b, 0x11220044);
    be32(g.b, 0xFFFFFFFF); be32(g.b, 0xFFFFFFFF);
    be32(g.b, 0xAA995566);
    g.nop();
    g.w1(0x1F, 0x0000000B);           // BSPI
    g.w1(4, 0x13);                    // CMD BSPI_READ
    g.w1(0x11, 0x40000000);           // TIMER
    g.w1(0x10, 0);                    // WBSTAR
    g.w1(4, 0);                       // CMD NULL
    g.w1(4, 7);                       // CMD RCRC
    g.nop();
    g.w1(0x0D, 0x1234ABCD);           // AXSS
    g.w1(0x09, cor0);                 // COR0
    g.w1(0x0E, 0);                    // COR1
    g.w1(0x0C, 0x0362C093);           // IDCODE
    g.w1(4, 9);                       // CMD SWITCH
    g.w1(0x06, 0x00200000); g.w1(0x05, 0x00200000);
    g.w1(0x01, 0);                    // FAR
    g.w1(4, 1);                       // CMD WCFG
    g.t1(2, 0);                       // FDRI, count 0, then a type-2 header
    be32(g.b, (2u << 29) | (2u << 27) | frames);
    uint32_t x = 0x6D2B79F5;
    for (uint32_t i = 0; i < frames; i++) {
        x ^= x << 13; x ^= x >> 17; x ^= x << 5;
        be32(g.b, x);
        g.crc = ref_step(g.crc, x, 2);
    }
    g.crc_check();
    g.w1(4, 0x0A);                    // GRESTORE
    g.w1(4, 3);                       // LFRM
    g.nop(); g.nop();
    g.w1(4, 5);                       // START
    g.w1(0x0A, 0x00000000);           // a few more writes before the second check
    g.crc_check();
    g.w1(4, 0x0D);                    // DESYNC
    g.nop(); g.nop();
    return g.b;
}

// walk with the model: every check word of the stream must be right (returns the number of checks verified, -1 on a wrong one)
static int model_verify(const Buf &b)
{
    size_t i = 0;
    while (i + 4 <= b.size() && rd32(b, i) != 0xAA995566) i += 4;
    i += 4;
    uint32_t crc = 0, reg = 0;
    int ok = 0;
    while (i + 4 <= b.size()) {
        uint32_t h = rd32(b, i); i += 4;
        uint32_t t = h >> 29, op = (h >> 27) & 3, cnt;
        if (t == 1) { reg = (h >> 13) & 0x3FFF; cnt = h & 0x7FF; } else if (t == 2) { cnt = h & 0x07FFFFFF; } else return -1;
        if (op != 2) continue;
        for (uint32_t k = 0; k < cnt; k++, i += 4) {
            uint32_t d = rd32(b, i);
            if (reg == 0) { if (d != crc) return -1; ok++; crc = 0; continue; }
            if (reg == 4 && d == 7) { crc = 0; continue; }
            crc = ref_step(crc, d, reg);
            if (reg == 4 && d == 0x0D) return ok;
        }
    }
    return ok;
}

static void t_crc_step(void)
{
    uint32_t c = 0, d = 0;
    for (uint32_t i = 0; i < 20000; i++) {
        uint32_t w = (i * 2654435761u) ^ (i << 7), reg = (i * 7) & 31;
        c = ref_step(c, w, reg);
        d = bitpatch_crc_step(d, w, reg);
        if (c != d) { CHECK(c == d); return; }
    }
    CHECK(c == d);
    printf("PASS crc: the table-driven CRC step equals the bit-by-bit model over 20000 writes (all 32 register values)\n");
}

static void t_patch(void)
{
    Buf orig = make_stream(0x02223FE5, 3000);
    CHECK(model_verify(orig) == 2);
    Buf p = orig;
    bp_result_t r = bitpatch_fast(p.data(), p.size());
    CHECK(r == BP_PATCHED);
    CHECK(model_verify(p) == 2);                                   // both check words of the patched stream are right
    // what changed: BSPI, COR0 and the check words, nothing else
    size_t bspi = 0, cor0 = 0, nchg = 0;
    for (size_t i = 0; i + 4 <= orig.size(); i += 4) {
        if (rd32(orig, i) != rd32(p, i)) {
            nchg++;
            if (rd32(orig, i) == 0x0000000B && !bspi) bspi = i;
            if (rd32(orig, i) == 0x02223FE5 && !cor0) cor0 = i;
        }
    }
    CHECK(bspi && rd32(p, bspi) == 0x0000013B);
    CHECK(cor0 && rd32(p, cor0) == 0x02423FE5);                      // only OSCFSEL (bits 22:17: 0x11 -> 0x21) moved
    CHECK(nchg == 2 + 1 || nchg == 2 + 2 || nchg == 2 + 3);         // BSPI + COR0 + only the CRC words that differ (the second check word follows a reset: unchanged)
    // BSPI lies before the first CRC reset, so the first check word changed because of COR0 alone, the second not at all
    size_t chk1 = 0, chk2 = 0;
    for (size_t i = 0; i + 4 <= orig.size(); i += 4) if (rd32(orig, i) != rd32(p, i) && i != bspi && i != cor0) (chk1 ? chk2 : chk1) = i;
    CHECK(chk1 && !chk2);
    // the same stream behind a .bit file's text header (not a multiple of 4 bytes long): the walk finds the sync word at any byte offset
    {
        Buf h(37, 'x'), hp = h, ho = h;
        hp.insert(hp.end(), orig.begin(), orig.end());
        ho.insert(ho.end(), p.begin(), p.end());
        CHECK(bitpatch_fast(hp.data(), hp.size()) == BP_PATCHED && hp == ho);
    }
    // idempotent, and the size is unchanged
    Buf p2 = p;
    CHECK(bitpatch_fast(p2.data(), p2.size()) == BP_ALREADY && p2 == p);
    CHECK(p.size() == orig.size());
    // a stream with another clock: only the OSCFSEL field is replaced
    Buf q = make_stream(0x02003FE5, 64);
    CHECK(bitpatch_fast(q.data(), q.size(), BP_OSC_33MHZ) == BP_PATCHED && model_verify(q) == 2);
    for (size_t i = 0; i + 4 <= q.size(); i += 4) if (rd32(q, i) == 0x02423FE5) { cor0 = i; }
    CHECK(rd32(q, cor0) == 0x02423FE5);
    printf("PASS patch: BSPI 0x0B -> 0x13B, OSCFSEL 0x11 -> 0x21 (COR0 0x02223FE5 -> 0x02423FE5), every check word right again by the independent model, second patch = already fast\n");
}

static void t_refuse(void)
{
    // negative controls: a stream whose own CRC does not reproduce, no sync, no BSPI, truncated stream, no check word: untouched
    Buf s = make_stream(0x02223FE5, 500);
    Buf bad = s;
    bad[bad.size() / 2] ^= 0x10;                                   // a bit in the frame data
    Buf keep = bad;
    CHECK(bitpatch_fast(bad.data(), bad.size()) == BP_CRC_MISMATCH && bad == keep);
    Buf nosync = s;
    for (size_t i = 0; i + 4 <= nosync.size(); i += 4) if (rd32(nosync, i) == 0xAA995566) { nosync[i] = 0; break; }
    keep = nosync;
    CHECK(bitpatch_fast(nosync.data(), nosync.size()) == BP_NO_SYNC && nosync == keep);
    Buf cut(s.begin(), s.begin() + s.size() / 2);
    keep = cut;
    CHECK(bitpatch_fast(cut.data(), cut.size()) == BP_BAD_STREAM && cut == keep);
    // BSPI missing: the register number of its write becomes the unused 0x1E
    Buf nob = s;
    for (size_t i = 0; i + 4 <= nob.size(); i += 4) if (rd32(nob, i) == ((1u << 29) | (2u << 27) | (0x1F << 13) | 1)) { nob[i + 2] = 0xC0; break; }   // register 0x1E
    keep = nob;
    bp_result_t r = bitpatch_fast(nob.data(), nob.size());
    CHECK(r == BP_NO_BSPI && nob == keep);
    printf("PASS refuse: a bad CRC, no sync word, a cut stream and a missing BSPI write leave every byte as it was (result %s)\n", bitpatch_result_str(r));
}

// ---- the record
static FastStart sample(uint8_t kind)
{
    FastStart f;
    memset(&f, 0, sizeof(f));
    f.kind = kind;
    f.clocks = true;
    f.bit_addr = 0x450000; f.bit_len = 2192121;
    f.app_addr = 0x680000; f.app_len = 0x180000; f.app_dest = 0x30000;
    f.hand_len = 512;
    f.clk_chan[0] = 0; f.clk_chan[1] = 1;
    for (int i = 0; i < 8; i++) { f.clk[0][i] = 0x50 + i; f.clk[1][i] = 0x60 + i; }
    for (uint32_t i = 0; i < f.hand_len; i++) f.hand[i] = (uint8_t)(i * 7 + 3);
    return f;
}

static void t_record(void)
{
    uint8_t rec[FSR_MAX];
    FastStart f = sample(FSR_PERSISTENT), g;
    uint32_t n = faststart_encode(f, rec, sizeof(rec));
    CHECK(n == FSR_HDR + 512);
    bool used = true;
    CHECK(faststart_parse(rec, n, &g, &used) == FS_OK && !used);
    CHECK(g.kind == FSR_PERSISTENT && g.bit_addr == f.bit_addr && g.app_addr == f.app_addr && g.app_len == f.app_len && g.app_dest == f.app_dest &&
          g.hand_len == 512 && !memcmp(g.hand, f.hand, 512) && !memcmp(g.clk, f.clk, 16) && g.clk_chan[1] == 1 && g.clocks);
    // the file layout the boot ROM reads
    CHECK(rec[0] == 'T' && rec[1] == 'R' && rec[2] == 'X' && rec[3] == 'F' && rec[4] == 1 && rec[5] == FSR_PERSISTENT);
    CHECK(rec[FSR_OFF_USED] == 0xFF && rec[FSR_OFF_USED + 3] == 0xFF);
    // a one-shot: used by programming the used word to 0 (bits only go 1 -> 0), the CRC does not cover it
    FastStart o = sample(FSR_ONESHOT);
    n = faststart_encode(o, rec, sizeof(rec));
    CHECK(faststart_parse(rec, n, &g, &used) == FS_OK && !used);
    memset(rec + FSR_OFF_USED, 0, 4);
    CHECK(faststart_parse(rec, n, &g, &used) == FS_USED && used);
    // T290 D9 guard: an unused one-shot is still there (the boot ROM refused it) - also with a bad CRC; a used one, a persistent one and no record are not
    n = faststart_encode(o, rec, sizeof(rec));
    CHECK(faststart_oneshot_pending(rec, n));
    rec[16] ^= 1;
    CHECK(faststart_oneshot_pending(rec, n));
    rec[16] ^= 1;
    memset(rec + FSR_OFF_USED, 0, 4);
    CHECK(!faststart_oneshot_pending(rec, n));
    n = faststart_encode(f, rec, sizeof(rec));
    CHECK(!faststart_oneshot_pending(rec, n));
    memset(rec, 0xFF, sizeof(rec));
    CHECK(!faststart_oneshot_pending(rec, sizeof(rec)) && !faststart_oneshot_pending(rec, 10));
    // a persistent record ignores the used word (the boot ROM never programs it)
    n = faststart_encode(f, rec, sizeof(rec));
    memset(rec + FSR_OFF_USED, 0, 4);
    CHECK(faststart_parse(rec, n, &g, &used) == FS_OK);
    printf("PASS record: encode / parse round trip, one-shot used by programming the used word, a persistent record stays valid\n");

    // negative controls
    n = faststart_encode(f, rec, sizeof(rec));
    uint8_t bad[FSR_MAX];
    memcpy(bad, rec, n); bad[16] ^= 1;                                  // a header byte (application address)
    CHECK(faststart_parse(bad, n, &g) == FS_CRC);
    memcpy(bad, rec, n); bad[FSR_HDR + 100] ^= 0x80;                     // a hand-over byte
    CHECK(faststart_parse(bad, n, &g) == FS_CRC);
    memcpy(bad, rec, n); bad[FSR_OFF_CRC] ^= 1;                          // the CRC itself
    CHECK(faststart_parse(bad, n, &g) == FS_CRC);
    memcpy(bad, rec, n); bad[0] = 'X';
    CHECK(faststart_parse(bad, n, &g) == FS_MAGIC);
    memset(bad, 0xFF, n);                                               // an erased sector
    CHECK(faststart_parse(bad, n, &g) == FS_MAGIC);
    memcpy(bad, rec, n); bad[4] = 2;
    CHECK(faststart_parse(bad, n, &g) == FS_VERSION);
    CHECK(faststart_parse(rec, FSR_HDR - 1, &g) == FS_SHORT);
    CHECK(faststart_parse(rec, FSR_HDR + 100, &g) == FS_SHORT);           // the hand-over bytes are cut
    // ranges (the same rules the boot ROM applies), each with a valid CRC
    FastStart r;
    r = f; r.app_dest = 0x20000; CHECK(faststart_encode(r, rec, sizeof(rec)) == 0);
    r = f; r.app_len = 0x180001; CHECK(faststart_encode(r, rec, sizeof(rec)) == 0);
    r = f; r.app_addr = 0x3FF000; CHECK(faststart_encode(r, rec, sizeof(rec)) == 0);
    r = f; r.app_addr = 0xFE7000; CHECK(faststart_encode(r, rec, sizeof(rec)) == 0);   // runs into the config sectors
    r = f; r.bit_addr = 0x1000; CHECK(faststart_encode(r, rec, sizeof(rec)) == 0);
    r = f; r.hand_len = 1152; CHECK(faststart_encode(r, rec, sizeof(rec)) == 0);
    r = f; r.kind = 3; CHECK(faststart_encode(r, rec, sizeof(rec)) == 0);
    r = f; r.app_dest = 0x02F00000; r.app_len = 0x200000; CHECK(faststart_encode(r, rec, sizeof(rec)) == 0);   // would run into the staging area
    // a record with good CRC but a range break (written by something else) is refused by the parser too
    n = faststart_encode(f, rec, sizeof(rec));
    memcpy(bad, rec, n);
    bad[24] = 0; bad[25] = 0; bad[26] = 0x01; bad[27] = 0;                // app_dest 0x10000
    uint32_t c = faststart_crc(bad, 512);
    bad[FSR_OFF_CRC] = (uint8_t)c; bad[FSR_OFF_CRC + 1] = (uint8_t)(c >> 8); bad[FSR_OFF_CRC + 2] = (uint8_t)(c >> 16); bad[FSR_OFF_CRC + 3] = (uint8_t)(c >> 24);
    CHECK(faststart_parse(bad, n, &g) == FS_RANGE);
    printf("PASS record negatives: a flipped header byte, hand-over byte or CRC, wrong magic, an erased sector, another version, a short read, a used one-shot and nine range breaks are all refused\n");
}

int main(int argc, char **argv)
{
    if (argc == 4 && !strcmp(argv[1], "--real")) {
        FILE *f = fopen(argv[2], "rb");
        if (!f) { perror("open"); return 2; }
        Buf b;
        uint8_t tmp[65536];
        size_t n;
        while ((n = fread(tmp, 1, sizeof(tmp), f)) > 0) b.insert(b.end(), tmp, tmp + n);
        fclose(f);
        bp_result_t r = bitpatch_fast(b.data(), b.size());
        printf("%s: %s\n", argv[2], bitpatch_result_str(r));
        FILE *o = fopen(argv[3], "wb");
        fwrite(b.data(), 1, b.size(), o);
        fclose(o);
        return r == BP_PATCHED ? 0 : 1;
    }
    t_crc_step();
    t_patch();
    t_refuse();
    t_record();
    printf("%d checks, %d failed\n", checks, fails);
    return fails ? 1 : 0;
}
