// A zip whose members are raw cartridge images. Stored and deflated members only.
// A ColecoVision image is at most CV_CART_MAX bytes; an SG-1000 image at most CV_SG_MAX.
#ifndef COREAPP_COLECO_ZIP_H
#define COREAPP_COLECO_ZIP_H

#include "coleco_regs.h"
#include "fsif.h"

#define COLECO_MEMBERS 40

struct ColecoMember {
    char name[56];
    uint32_t local_off;
    uint32_t comp;
    uint32_t raw;
    uint32_t crc;
    uint16_t method;
    uint16_t flags;
};

// Fills m[0..*n) with the cartridge members (.col, .rom, .bin, .sg). 0, or 1 and the reason in err.
// *n == 0 and a 0 return means the zip opened and holds no cartridge image.
int coleco_zip_list(CoreFile *f, ColecoMember *m, int *n, char *err, int errlen);

// Reads member m into dst, which has room for m->raw bytes. *got is the image size. 0, or 1 and the reason in err.
int coleco_zip_load(CoreFile *f, const ColecoMember *m, uint8_t *dst, uint32_t *got, char *err, int errlen);

#endif
