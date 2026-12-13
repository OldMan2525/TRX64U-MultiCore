#include "atari_cart.h"
#include <stdio.h>
#include <string.h>

namespace {
struct Type { uint8_t car; uint16_t kb; uint8_t mode; };
// car = CAR type (atari800 cartridge_info.h), kb = the data size the file must hold in KB (the Corina types include their 8 KB EEPROM), mode = the cart_logic.vhd constant
const Type types[] = {
    {   1,    8, 0x01 }, {   2,   16, 0x21 }, {   3,   16, 0x06 }, {   5,   32, 0x70 }, {   8,   64, 0x0D }, {   9,   64, 0x0B },
    {  10,   64, 0x0A }, {  11,   64, 0x08 }, {  12,   32, 0x30 }, {  13,   64, 0x31 }, {  14,  128, 0x32 }, {  15,   16, 0x04 },
    {  17,  128, 0x0C }, {  18,   40, 0x73 }, {  21,    8, 0x14 }, {  22,   32, 0x0E }, {  23,  256, 0x33 }, {  24,  512, 0x34 },
    {  25, 1024, 0x35 }, {  26,   16, 0x28 }, {  27,   32, 0x29 }, {  28,   64, 0x2A }, {  29,  128, 0x2B }, {  30,  256, 0x2C },
    {  31,  512, 0x2D }, {  32, 1024, 0x2E }, {  33,   32, 0x38 }, {  34,   64, 0x39 }, {  35,  128, 0x3A }, {  36,  256, 0x3B },
    {  37,  512, 0x3C }, {  38, 1024, 0x3D }, {  39,    8, 0x40 }, {  40,   16, 0x23 }, {  41,  128, 0x02 }, {  42, 1024, 0x03 },
    {  43,  128, 0x09 }, {  44,    8, 0x05 }, {  45,   16, 0x06 }, {  46,    4, 0x12 }, {  47,   32, 0x41 }, {  48,   64, 0x43 },
    {  49,  128, 0x44 }, {  50,   64, 0x45 }, {  51,  128, 0x46 }, {  52,   32, 0x47 }, {  53,    8, 0x14 }, {  54,  128, 0x24 },
    {  55,  256, 0x25 }, {  56,  512, 0x26 }, {  57,    2, 0x16 }, {  58,    4, 0x17 }, {  59,    4, 0x15 }, {  60,   32, 0x13 },
    {  61, 2048, 0x22 }, {  63, 4096, 0x20 }, {  64, 2048, 0x2F }, {  67,   64, 0x36 }, {  68,  128, 0x42 }, {  69,   32, 0x48 },
    {  70,   64, 0x49 }, {  75, 1024, 0x10 }, {  76,   16, 0x0F }, {  80,   64, 0x4A }, {  83, 1024, 0x27 }, {  84, 1032, 0x72 },
    {  85,  520, 0x71 }, {  86,    8, 0x68 }, {  87,   16, 0x69 }, {  88,   32, 0x6A }, {  89,   64, 0x6B }, {  90,  128, 0x6C },
    {  91,  256, 0x6D }, {  92,  512, 0x6E }, {  93, 1024, 0x6F }, { 104,    8, 0x18 }, { 105,   16, 0x19 }, { 106,   32, 0x1A },
    { 107,   64, 0x1B }, { 108,  128, 0x1C }, { 109,  256, 0x1D }, { 110,  512, 0x1E }, { 111, 1024, 0x1F }, { 112,  512, 0x11 },
    { 160,   64, 0x4B },
};
}

uint32_t cart_checksum(const uint8_t *d, uint32_t n)
{
    uint32_t s = 0;
    for (uint32_t i = 0; i < n; i++) {
        s += d[i];
    }
    return s;
}

CartInfo cart_probe(const uint8_t *h, uint32_t file_size)
{
    CartInfo c;
    memset(&c, 0, sizeof(c));
    if (file_size >= 16 && !memcmp(h, "CART", 4)) {
        int t = (h[4] << 24) | (h[5] << 16) | (h[6] << 8) | h[7];
        c.data_off = 16;
        c.size = file_size - 16;
        c.car_type = t;
        for (const Type &e : types) {
            if (e.car == t) {
                if (c.size != (uint32_t)e.kb * 1024) {
                    snprintf(c.err, sizeof(c.err), "CAR type %d is %u KB but the file holds %u bytes", t, e.kb, (unsigned)c.size);
                    return c;
                }
                c.mode = e.mode;
                c.ok = true;
                return c;
            }
        }
        snprintf(c.err, sizeof(c.err), "CAR type %d is not one this core has", t);
        return c;
    }
    c.size = file_size;
    switch (file_size) {
    case 2048:  c.mode = 0x16; break;
    case 4096:  c.mode = 0x17; break;
    case 8192:  c.mode = 0x01; break;
    case 16384: c.mode = 0x21; break;
    default:
        snprintf(c.err, sizeof(c.err), "a raw image of %u bytes has no known type; use a .car file", (unsigned)file_size);
        return c;
    }
    c.ok = true;
    return c;
}

// The OSS 16 KB cartridges (CAR 3 = 034M, 45 = 043M) sit in the core as six 4 KB banks: the four of the file in the order of the scheme, then two
// banks AND-ed with bank 2 (the order MiSTer's loader writes). 034M reads the file as 0, 8K, 4K, 12K and 8K for the sixth; 043M reads it as it comes.
void cart_oss_banks(int car_type, const uint8_t *in, uint8_t *out)
{
    static const uint8_t pick034[6] = { 0, 2, 1, 3, 0, 2 };
    static const uint8_t pick043[6] = { 0, 1, 2, 3, 0, 1 };
    const uint8_t *pick = car_type == 3 ? pick034 : pick043;
    for (int b = 0; b < 6; b++) {
        memcpy(out + b * 4096, in + pick[b] * 4096, 4096);
    }
    for (int i = 0; i < 4096; i++) {
        out[4 * 4096 + i] &= out[2 * 4096 + i];
        out[5 * 4096 + i] &= out[2 * 4096 + i];
    }
}
