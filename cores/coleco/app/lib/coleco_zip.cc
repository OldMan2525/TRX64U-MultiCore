// Zip reading for the ColecoVision file hook. The central directory names the members; inflate is miniz tinfl (raw deflate).
#include "coleco_zip.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>

extern "C" {
size_t tinfl_decompress_mem_to_mem(void *out, size_t out_len, const void *in, size_t in_len, int flags);
}
#define COLECO_TINFL_FAILED ((size_t)-1)
#define COLECO_TINFL_FULL   4

static uint16_t ru16(const uint8_t *p) { return (uint16_t)(p[0] | (p[1] << 8)); }
static uint32_t ru32(const uint8_t *p) { return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24); }

static void fail(char *err, int errlen, const char *s)
{
    if (err && errlen > 0) snprintf(err, errlen, "%s", s);
}

static const char *base_name(const char *name)
{
    const char *base = name;
    for (const char *p = name; *p; p++) if (*p == '/' || *p == '\\') base = p + 1;
    return base;
}

static const char *ext_of(const char *name)
{
    const char *base = base_name(name);
    const char *dot = strrchr(base, '.');
    return dot ? dot : "";
}

static bool cart_name(const char *name)
{
    const char *base = base_name(name);
    if (!base[0] || base[0] == '.') return false;
    const char *dot = ext_of(name);
    return !strcasecmp(dot, ".col") || !strcasecmp(dot, ".rom") || !strcasecmp(dot, ".bin") || !strcasecmp(dot, ".sg");
}

static bool name_sg(const char *name)
{
    return !strcasecmp(ext_of(name), ".sg");
}

static uint32_t crc32_bytes(const uint8_t *p, uint32_t n)
{
    uint32_t c = 0xFFFFFFFFu;
    for (uint32_t i = 0; i < n; i++) {
        c ^= p[i];
        for (int b = 0; b < 8; b++) c = (c >> 1) ^ (0xEDB88320u & (uint32_t)-(int)(c & 1));
    }
    return ~c;
}

static bool read_all(CoreFile *f, uint32_t off, uint8_t *dst, uint32_t n)
{
    return n == 0 || f->read(off, dst, n);
}

int coleco_zip_list(CoreFile *f, ColecoMember *m, int *n, char *err, int errlen)
{
    *n = 0;
    uint64_t sz = f->size();
    if (sz < 22 || sz > 0xFFFFFFFFu) { fail(err, errlen, "not a zip file"); return 1; }
    uint32_t size = (uint32_t)sz;
    uint32_t tail_n = size < 22u + 65535u ? size : 22u + 65535u;
    uint8_t *tail = new uint8_t[tail_n];
    bool ok = read_all(f, size - tail_n, tail, tail_n);
    int eocd = -1;
    if (ok) {
        for (int i = (int)tail_n - 22; i >= 0; i--) {
            if (ru32(tail + i) == 0x06054b50u && (uint32_t)i + 22u + ru16(tail + i + 20) == tail_n) { eocd = i; break; }
        }
    }
    if (!ok || eocd < 0) { delete[] tail; fail(err, errlen, "not a zip file"); return 1; }
    uint16_t entries = ru16(tail + eocd + 10);
    uint32_t cd_size = ru32(tail + eocd + 12);
    uint32_t cd_off = ru32(tail + eocd + 16);
    delete[] tail;
    if (entries == 0xFFFFu || cd_size == 0xFFFFFFFFu) { fail(err, errlen, "a zip64 archive is not supported"); return 1; }
    if (cd_size > 256u * 1024u || cd_off > size || cd_size > size - cd_off) { fail(err, errlen, "the zip directory is unusable"); return 1; }
    uint8_t *cd = new uint8_t[cd_size ? cd_size : 1];
    ok = read_all(f, cd_off, cd, cd_size);
    if (!ok) { delete[] cd; fail(err, errlen, "cannot read the zip directory"); return 1; }
    uint32_t at = 0;
    int count = 0;
    for (int i = 0; i < entries; i++) {
        if (at + 46 > cd_size || ru32(cd + at) != 0x02014b50u) { delete[] cd; fail(err, errlen, "the zip directory is unusable"); return 1; }
        uint16_t method = ru16(cd + at + 10);
        uint16_t flags = ru16(cd + at + 8);
        uint32_t crc = ru32(cd + at + 16);
        uint32_t comp = ru32(cd + at + 20);
        uint32_t raw = ru32(cd + at + 24);
        uint16_t nlen = ru16(cd + at + 28);
        uint16_t elen = ru16(cd + at + 30);
        uint16_t clen = ru16(cd + at + 32);
        uint32_t local = ru32(cd + at + 42);
        if (at + 46u + nlen + elen + clen > cd_size) { delete[] cd; fail(err, errlen, "the zip directory is unusable"); return 1; }
        char name[56];
        int copy = nlen < 55 ? nlen : 55;
        memcpy(name, cd + at + 46, copy);
        name[copy] = 0;
        for (int k = 0; name[k]; k++) if (name[k] == '\t' || name[k] == '\n' || name[k] == '\r') name[k] = ' ';
        bool dir = nlen > 0 && (cd[at + 46 + nlen - 1] == '/' || cd[at + 46 + nlen - 1] == '\\');
        at += 46u + nlen + elen + clen;
        if (dir || !cart_name(name)) continue;
        if (count >= COLECO_MEMBERS) { delete[] cd; fail(err, errlen, "the zip has more than 40 cartridge images"); return 1; }
        ColecoMember &d = m[count++];
        memset(&d, 0, sizeof(d));
        snprintf(d.name, sizeof(d.name), "%s", name);
        d.local_off = local; d.comp = comp; d.raw = raw; d.crc = crc; d.method = method; d.flags = flags;
    }
    delete[] cd;
    *n = count;
    return 0;
}

int coleco_zip_load(CoreFile *f, const ColecoMember *m, uint8_t *dst, uint32_t *got, char *err, int errlen)
{
    *got = 0;
    if (m->flags & 1) { fail(err, errlen, "the cartridge in the zip is encrypted"); return 1; }
    if (m->method != 0 && m->method != 8) { fail(err, errlen, "the cartridge in the zip is not stored or deflated"); return 1; }
    bool sg = name_sg(m->name);
    uint32_t max = sg ? CV_SG_MAX : CV_CART_MAX;
    if (m->raw == 0 || m->raw > max) {
        if (err && errlen > 0) {
            snprintf(err, errlen, "This core takes %s images of up to %u KB (this one is %u bytes).", sg ? "SG-1000" : "cartridge",
                     (unsigned)(max >> 10), (unsigned)m->raw);
        }
        return 1;
    }
    if (m->comp > CV_CART_MAX) { fail(err, errlen, "the compressed cartridge is too large"); return 1; }
    uint8_t hdr[30];
    if (!read_all(f, m->local_off, hdr, 30) || ru32(hdr) != 0x04034b50u) { fail(err, errlen, "the zip member is unusable"); return 1; }
    uint32_t data = m->local_off + 30u + ru16(hdr + 26) + ru16(hdr + 28);
    if (data > f->size() || m->comp > (uint32_t)f->size() - data) { fail(err, errlen, "the zip member is unusable"); return 1; }
    uint8_t *comp = new uint8_t[m->comp ? m->comp : 1];
    bool got_in = read_all(f, data, comp, m->comp);
    if (!got_in) { delete[] comp; fail(err, errlen, "cannot read the cartridge in the zip"); return 1; }
    bool inflated = false;
    if (m->method == 0) {
        if (m->comp != m->raw) { delete[] comp; fail(err, errlen, "the stored cartridge size does not match"); return 1; }
        memcpy(dst, comp, m->raw);
        inflated = true;
    } else {
        size_t n = tinfl_decompress_mem_to_mem(dst, m->raw, comp, m->comp, COLECO_TINFL_FULL);
        inflated = n != COLECO_TINFL_FAILED && n == m->raw;
    }
    delete[] comp;
    if (!inflated) { fail(err, errlen, "the cartridge in the zip did not decompress"); return 1; }
    if (crc32_bytes(dst, m->raw) != m->crc) { fail(err, errlen, "the cartridge in the zip failed its checksum"); return 1; }
    *got = m->raw;
    return 0;
}
