// The ColecoVision descriptor (T281: the tables are the same as desc.toml's, which the generic application builds the record from; the code is here). The BIOS (8 KB, from the stick, never in the repository) goes through the 16 KB ROM aperture
// with BANK 0; a cartridge image (.col / .rom / .bin, up to 64 KB; an image of more than 48 KB is a MegaCart, its header is in the last 16 KB) or an SG-1000 image (.sg, up to 48 KB),
// loose or as a member of a .zip, goes
// through BANK 4-7, padded with 0xFF, read back, then the machine is reset. Settings: RAM size (1 KB, 8 KB, 32 KB for the Super Game Module),
// the joystick ports, the USB pads' map, and the BIOS title screen (skipped by default: the loader turns the cartridge's AA 55 header into 55 AA,
// the test-cartridge header the BIOS starts at once; the image file is not changed). USB pads (pad.h): a 16-bit word per player in CV_PAD1/2. The register block is cores/coleco/rtl/trx/coleco_regs.v.
#include "hk_defaults.h"
#include "ctx.h"
#include "memops.h"
#include "boot.h"
#include "engines.h"
#include "coleco_regs.h"
#include "coleco_zip.h"
#include "cores.h"
#include "ops_glue.h"
#include "pad.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>

struct ColecoState {
    bool show_title;                           // setting "Title screen": 0 Skip (default), 1 Show
    bool cart;
    bool sg;
    char cart_name[56];
    char cart_path[FS_PATH_MAX];               // the mount spec of the cartridge that is loaded: a loose path, or "<zip>|<member>"
    char pending[FS_PATH_MAX];                 // the zip a choice list is asking about; not a mount spec until a member is committed
    ColecoMember mem[COLECO_MEMBERS];          // cartridge members of the zip the choice list is asking about
    int nmem;
    char list[COLECO_MEMBERS * 64];
};

static ColecoState *cv_state(CoreCtx *c)
{
    if (!c->state) {
        c->state = new ColecoState();
        memset(c->state, 0, sizeof(ColecoState));
    }
    return (ColecoState *)c->state;
}

// ---- settings ------------------------------------------------------------------------------------------------------------------
#define KEY_RAM "RAM (at next reset)"
static const char *const ram_names[] = { "1 KB (ColecoVision)", "8 KB", "32 KB (Super Game Module)" };
static const char *const joy_names[] = { "Normal", "Swapped" };   // T157 D1: Normal = player 1 on the C64 port 2
static const RegBind b_ram = { CV_RAM_MODE, 0, 3, 0 };
static const RegBind b_joy = { CV_JOY_SWAP, 0, 1, 0 };
static const char *const padmap_names[] = { "Default", "Custom" };
static const char *const title_names[] = { "Skip", "Show" };
static const ArgSpec int01_arg[] = { ARG_INT("value", 0, 1) };
static int op_title(CoreCtx *c, const OpArgs &a, OpOut &) { cv_state(c)->show_title = a.i(0) == 1; return OPE_OK; }
static const Setting settings[4] = {
    { KEY_RAM, ram_names, 3, 0, WHEN_RESET, 0, &b_ram, 0, 0, 0, 0, "RAM" },
    { "Joystick ports", joy_names, 2, 0, WHEN_LIVE, 0, &b_joy, 0, "input" },
    { "Pad map", padmap_names, 2, 0, WHEN_LIVE, "pad.set_map", 0, 0, "input" },
    { "Title screen", title_names, 2, 0, WHEN_LIVE, "coleco.set_title" },
};

// ---- the USB pads (pad.h) ----------------------------------------------------------------------------------------------------------
// bit n of CV_PAD1/2 (cores/coleco/rtl/trx/coleco_ctrl.v). Default map, by position (an Xbox pad: A left fire, B right fire, X 1, Y 2, LB 3,
// RB 4, Start *, Back #); 5..8 have no default and can be given buttons with "Map buttons"; 9 and 0 are on the C64 keyboard.
static const char *const pad_names[16] = { "Up", "Down", "Left", "Right", "Left fire", "Right fire", "*", "#",
                                           "1", "2", "3", "4", "5", "6", "7", "8" };
static const uint8_t pad_def[16] = { PAD_SRC_UP, PAD_SRC_DOWN, PAD_SRC_LEFT, PAD_SRC_RIGHT, PAD_D3_BOTTOM, PAD_D3_RIGHT, PAD_D3_START, PAD_D3_SELECT,
                                     PAD_D3_LEFT, PAD_D3_TOP, PAD_D3_L, PAD_D3_R, PAD_SRC_NONE, PAD_SRC_NONE, PAD_SRC_NONE, PAD_SRC_NONE };
static const PadSpec pad_spec = { { CV_PAD1, CV_PAD2 }, 16, pad_names, pad_def };

// ---- the 16 KB aperture ----------------------------------------------------------------------------------------------------------
static int put_bank(CoreCtx *c, int bank, const uint8_t *data, uint32_t n, const char *role, char *msg, int msglen)
{
    static uint8_t back[CV_BANK_BYTES];
    c->io->wr(CV_BANK, (uint8_t)bank);
    if (c->io->rd(CV_BANK) != bank) {
        snprintf(msg, msglen, "ColecoVision: the core did not take BANK %d for the %s", bank, role);
        c->io->wr(CV_BANK, 0);
        return 1;
    }
    c->io->rom_write(0, data, n);
    c->io->rom_read(0, back, n);
    c->io->wr(CV_BANK, 0);
    if (memcmp(back, data, n) != 0) {
        snprintf(msg, msglen, "ColecoVision: the core did not take the %s (read-back differs)", role);
        return 1;
    }
    return 0;
}

static int op_put_bios(CoreCtx *c, const OpArgs &a, OpOut &o)
{
    if (a.len(0) != CV_BIOS_BYTES) {
        snprintf(o.msg, o.msglen, "BIOS: %u bytes, the machine takes %u", (unsigned)a.len(0), (unsigned)CV_BIOS_BYTES);
        return OPE_FAILED;
    }
    return put_bank(c, CV_BANK_BIOS, a.p(0), CV_BIOS_BYTES, "BIOS", o.msg, o.msglen) ? OPE_FAILED : OPE_OK;
}
static const ArgSpec rom_arg[] = { ARG_BLOB("data") };

static const RomSpec roms[1] = {
    { "BIOS", { "coleco.rom", "colecovision.rom", "bios.col", "colecobios.rom", "boot.rom", 0 }, { CV_BIOS_BYTES, 0 }, true, 0, "coleco.put_bios" },
};

// ---- control -------------------------------------------------------------------------------------------------------------------
static int cv_init(CoreCtx *c, char *, int)
{
    c->io->mode_reset(true);
    return 0;
}

static int cv_release(CoreCtx *c, char *, int)
{
    c->io->mode_reset(false);
    return 0;
}

// ---- cartridges ------------------------------------------------------------------------------------------------------------------
// The whole 64 KB array is written (the image, then 0xFF), so a smaller image never sees the bytes of the one before.
static int cart_put(CoreCtx *c, const uint8_t *img, uint32_t n, char *msg, int msglen)
{
    static uint8_t chunk[CV_BANK_BYTES];
    for (uint32_t b = 0; b < CV_CART_MAX / CV_BANK_BYTES; b++) {
        uint32_t o = b * CV_BANK_BYTES;
        memset(chunk, 0xFF, sizeof(chunk));
        if (o < n) {
            memcpy(chunk, img + o, n - o < CV_BANK_BYTES ? n - o : CV_BANK_BYTES);
        }
        if (put_bank(c, CV_BANK_CART + (int)b, chunk, CV_BANK_BYTES, "cartridge image", msg, msglen)) {
            return 1;
        }
    }
    return 0;
}

static bool ext_is(const char *path, const char *ext)
{
    const char *base = strrchr(path, '/');
    base = base ? base + 1 : path;
    const char *dot = strrchr(base, '.');
    return dot && !strcasecmp(dot, ext);
}

// A stored zip mount is "<zip path>|<member name>". The member is everything after the first '|'. A loose file, and a zip path with no '|', stay as they are.
static void split_spec(const char *spec, char *path, int pathn, const char **member)
{
    *member = 0;
    const char *bar = strchr(spec, '|');
    if (bar && bar > spec) {
        int n = (int)(bar - spec);
        if (n >= pathn) {
            n = pathn - 1;
        }
        memcpy(path, spec, (size_t)n);
        path[n] = 0;
        if (ext_is(path, ".zip") && bar[1]) {
            *member = bar + 1;
            return;
        }
    }
    snprintf(path, pathn, "%s", spec);
}

static uint8_t *cart_buf()
{
    static uint8_t img[CV_CART_MAX];
    return img;
}

// shown is the name the slot lists (a file's own name, or a zip member's). path is the mount spec: the loose file, or "<zip>|<member>".
static int cart_commit(CoreCtx *c, uint8_t *img, uint32_t n, bool sg, const char *shown, const char *path, char *msg, int msglen)
{
    ColecoState *st = cv_state(c);
    // the title screen: the BIOS reads the header at 8000h (AA 55 = title screen, 55 AA = start at once); a MegaCart's 8000h is its last 16 KB
    uint32_t pages = (n - 1) >> 14;
    bool mega = !sg && (pages == 3 || pages == 7 || pages == 15 || pages == 31 || pages == 63);
    uint32_t hdr = mega ? pages << 14 : 0;
    bool skipped = false;
    if (!sg && !st->show_title && hdr + 1 < n && img[hdr] == 0xAA && img[hdr + 1] == 0x55) {
        img[hdr] = 0x55;
        img[hdr + 1] = 0xAA;
        skipped = true;
    }
    if (cart_put(c, img, n, msg, msglen)) {
        // the array holds part of the new image and part of the old one: the old cartridge is gone, the slot is empty
        c->io->wr(CV_CART_PAGES, 1);
        c->io->wr(CV_SG1000, 0);
        st->cart = false;
        st->sg = false;
        st->cart_name[0] = 0;
        st->cart_path[0] = 0;
        st->pending[0] = 0;
        st->nmem = 0;
        c->program_loaded = false;
        mount_notify(c, 0);
        return 1;
    }
    c->io->wr(CV_CART_PAGES, (uint8_t)(((n - 1) >> 14) & 0x3F));
    c->io->wr(CV_SG1000, sg ? 1 : 0);
    st->cart = true;
    st->sg = sg;
    st->nmem = 0;
    st->pending[0] = 0;
    fs_short_name(st->cart_name, sizeof(st->cart_name), shown);
    snprintf(st->cart_path, sizeof(st->cart_path), "%s", path);
    c->program_loaded = true;
    mount_notify(c, 0);
    printf("[coleco] %s image %s, %u bytes, pages %u%s; reset\n", sg ? "SG-1000" : "cartridge", st->cart_name, (unsigned)n,
           (unsigned)pages, skipped ? ", title screen skipped" : "");
    return boot_cold_reset(c, msg, msglen);
}

static int cart_load_loose(CoreCtx *c, CoreFile *f, const char *path, bool sg, const char *shown, char *msg, int msglen)
{
    uint8_t *img = cart_buf();
    uint32_t n = fs_size32(f->size());
    uint32_t max = sg ? CV_SG_MAX : CV_CART_MAX;
    if (n == 0 || n > max) {
        snprintf(msg, msglen, "This core takes %s images of up to %u KB (this one is %u bytes).", sg ? "SG-1000" : "cartridge",
                 (unsigned)(max >> 10), (unsigned)n);
        return 1;
    }
    if (!f->read(0, img, n)) {
        snprintf(msg, msglen, "cannot read %s (the medium is gone?)", path);
        return 1;
    }
    return cart_commit(c, img, n, sg, shown, path, msg, msglen);
}

static int load_member(CoreCtx *c, CoreFile *f, const ColecoMember *m, const char *path, char *msg, int msglen)
{
    uint8_t *img = cart_buf();
    uint32_t got = 0;
    if (coleco_zip_load(f, m, img, &got, msg, msglen)) return 1;
    const char *dot = strrchr(m->name, '.');
    bool sg = dot && !strcasecmp(dot, ".sg");
    char spec[FS_PATH_MAX];
    if (snprintf(spec, sizeof(spec), "%s|%s", path, m->name) >= (int)sizeof(spec)) {
        snprintf(msg, msglen, "the cartridge name does not fit in the stored mount");
        return 1;
    }
    return cart_commit(c, img, got, sg, m->name, spec, msg, msglen);
}

static int cart_load(CoreCtx *c, const char *path, char *msg, int msglen)
{
    ColecoState *st = cv_state(c);
    char file[FS_PATH_MAX];
    const char *member = 0;
    split_spec(path, file, sizeof(file), &member);
    MediaLoading loading(c);
    CoreFile *f = c->fs->open(file, false);
    if (!f) {
        snprintf(msg, msglen, "cannot open %s", file);
        return 1;
    }
    if (ext_is(file, ".zip")) {
        int n = 0;
        int rc = coleco_zip_list(f, st->mem, &n, msg, msglen);
        if (rc) { c->fs->close(f); return 1; }
        if (member) {
            const ColecoMember *found = 0;
            for (int i = 0; i < n; i++) {
                if (!strcmp(st->mem[i].name, member)) {
                    found = &st->mem[i];
                    break;
                }
            }
            if (!found) {
                c->fs->close(f);
                snprintf(msg, msglen, "the zip has no cartridge named %s", member);
                return 1;
            }
            ColecoMember chosen = *found;
            rc = load_member(c, f, &chosen, file, msg, msglen);
            c->fs->close(f);
            return rc;
        }
        if (n == 0) {
            c->fs->close(f);
            snprintf(msg, msglen, "the zip has no .col, .rom, .bin or .sg image");
            return 1;
        }
        if (n == 1) {
            rc = load_member(c, f, &st->mem[0], file, msg, msglen);
            c->fs->close(f);
            return rc;
        }
        c->fs->close(f);
        if (c->media_restoring) {
            snprintf(msg, msglen, "the zip has several cartridges and the stored mount does not name one");
            return 1;
        }
        st->nmem = n;
        snprintf(st->pending, sizeof(st->pending), "%s", file);
        ops_ask_list(c, "coleco.pick", 1, "Cartridge", "coleco.zip.members");
        return 0;
    }
    const char *dot = strrchr(path, '.');
    bool sg = dot && (strcmp(dot, ".sg") == 0 || strcmp(dot, ".SG") == 0);
    const char *slash = strrchr(path, '/');
    int rc = cart_load_loose(c, f, path, sg, slash ? slash + 1 : path, msg, msglen);
    c->fs->close(f);
    return rc;
}
static int op_cart_load(CoreCtx *c, const OpArgs &a, OpOut &o) { return cart_load(c, a.s(0), o.msg, o.msglen) ? OPE_FAILED : OPE_OK; }

static int cart_pick(CoreCtx *c, const char *answer, char *msg, int msglen)
{
    ColecoState *st = cv_state(c);
    char *end = 0;
    long idx = answer ? strtol(answer, &end, 10) : -1;
    if (!answer || end == answer || *end || idx < 0 || idx >= st->nmem || !st->pending[0]) {
        snprintf(msg, msglen, "that is not one of the cartridges in the zip");
        return 1;
    }
    MediaLoading loading(c);
    CoreFile *f = c->fs->open(st->pending, false);
    if (!f) {
        snprintf(msg, msglen, "cannot open %s", st->pending);
        return 1;
    }
    ColecoMember chosen = st->mem[idx];
    int rc = load_member(c, f, &chosen, st->pending, msg, msglen);
    c->fs->close(f);
    return rc;
}
static int op_cart_pick(CoreCtx *c, const OpArgs &a, OpOut &o) { return cart_pick(c, a.s(1), o.msg, o.msglen) ? OPE_FAILED : OPE_OK; }
static const ArgSpec pick_args[] = { ARG_INT("phase", 0, 9), ARG_STRING("answer", 8) };

static int cart_eject(CoreCtx *c, char *msg, int msglen)
{
    ColecoState *st = cv_state(c);
    bool failed = cart_put(c, 0, 0, msg, msglen) != 0;   // a failure leaves the array part erased: the slot is empty either way
    c->io->wr(CV_CART_PAGES, 1);
    c->io->wr(CV_SG1000, 0);
    st->cart = false;
    st->sg = false;
    st->cart_name[0] = 0;
    st->cart_path[0] = 0;
    st->pending[0] = 0;
    st->nmem = 0;
    c->program_loaded = false;
    mount_notify(c, 0);
    if (failed) {
        return 1;
    }
    return boot_cold_reset(c, msg, msglen);
}
static int op_cart_eject(CoreCtx *c, const OpArgs &, OpOut &o) { return cart_eject(c, o.msg, o.msglen) ? OPE_FAILED : OPE_OK; }

static const ArgSpec path_arg[] = { ARG_PATH("path") };

static const char *const slot_names[] = { "Cartridge" };
static const char *slot_spec(CoreCtx *c, int)
{
    ColecoState *st = cv_state(c);
    return st->cart && st->cart_path[0] ? st->cart_path : 0;
}
static int slot_mount(CoreCtx *c, int, const char *spec, char *msg, int msglen) { return cart_load(c, spec, msg, msglen); }
static int slot_eject(CoreCtx *c, int, char *msg, int msglen) { return cart_eject(c, msg, msglen); }
static const MountSlots mount_slots = { 1, slot_names, slot_spec, slot_mount, slot_eject };
static const char *cart_name(CoreCtx *c) { ColecoState *st = cv_state(c); return st->cart_name[0] ? st->cart_name : 0; }

static const OpBind file_bind[] = { B_FILE("path") };
static const FileAction cart_actions[] = { { "Run cartridge", "coleco.cart_load", file_bind, 1, true, 0, 0 } };
static const FileAction sg_actions[] = { { "Run SG-1000 cartridge", "coleco.cart_load", file_bind, 1, true, 0, 0 } };
static const FileType filetypes[5] = {
    { ".col", cart_actions, 1 },
    { ".rom", cart_actions, 1 },
    { ".bin", cart_actions, 1 },
    { ".sg", sg_actions, 1 },
    { ".zip", cart_actions, 1 },
};

static const Task tasks[5] = {
    { "Reset", "machine.cold_reset", 0, 0, true },
    { "Reload ROMs, reset", "machine.reload_roms", 0, 0, true },
    { "Eject cartridge", "coleco.cart_eject", 0, 0, true },
    { "Map buttons, pad 1", "menu.pad_map_1", 0, 0, false, 0, 0, false, 0, "input" },
    { "Map buttons, pad 2", "menu.pad_map_2", 0, 0, false, 0, 0, false, 0, "input" },
};

static const MediaSlot media[] = {
    { "Cartridge", "coleco.cartridge", 0, 0, 0, 0, ".col,.rom,.bin,.zip", "Run cartridge", 0, "Eject cartridge" },
};

static const char *zip_members(CoreCtx *c)
{
    ColecoState *st = cv_state(c);
    char *w = st->list;
    int room = (int)sizeof(st->list);
    w[0] = 0;
    for (int i = 0; i < st->nmem && room > 1; i++) {
        int n = snprintf(w, room, "%d\t%s\n", i, st->mem[i].name);
        if (n < 0 || n >= room) break;
        w += n;
        room -= n;
    }
    return st->list;
}

static const MemRegion cv_mem_regions[] = { { 0, 0x10000, MK_RAM, 0, 0, "Z80 memory" } };
static const MemMap cv_mem = { cv_mem_regions, 1, false, 0 };   // no I/O under the RAM window: nothing to switch off

static void cv_register(OpRegistry &r)
{
    r.contributor("coleco");
    MEM_OPS(r, cv_mem, 0xFFFF);
    r.add_op("coleco.put_bios", rom_arg, 1, op_put_bios);
    r.add_op("coleco.cart_load", path_arg, 1, op_cart_load);
    r.add_op("coleco.cart_eject", 0, 0, op_cart_eject);
    r.add_op("coleco.pick", pick_args, 2, op_cart_pick);
    r.add_op("coleco.set_title", int01_arg, 1, op_title);
    r.add_state("coleco.cartridge", cart_name);
    r.add_state("coleco.zip.members", zip_members);
}

static const char *const caps[] = { "cartridge", "pad" };

extern const CoreDesc coleco_desc;
const CoreDesc coleco_desc = {
    { 'C', 'O', 'L', 'V' },
    "ColecoVision",
    "ColecoVision",
    "COLECO",
    "coleco",
    "ColecoVision Settings",
    1,
    roms, 1,
    settings, 4,
    tasks, 5,
    filetypes, 5,
    media, 1,
    // 272 x 236 (the VDP's 256 x 192 with its border) shown 3 x 3 (816 x 708), centred on 1920 x 1080
    { CV_FB_W, CV_FB_H, 3, 552, 186, CV_FB_ADDR, CV_FB_STRIDE_BYTES, 4, CV_FB_LATEST, CV_FRAME_SEQ, CV_FB_BASE, CV_FB_STRIDE },
    { CV_STATUS, CV_ST_HELD, 200 },
    cv_init, cv_release, 0, 20,
    "pad.poll", 16, false,                    // the USB pads' words every 16 ms (pad_ops.cc)
    0, 0,
    cv_register,
    caps, 2,
    false, false, 0, 0, 0, 0, 0, 0, 0,
    0,                                         // type_op
    "coleco.cart_load",                        // run_op
    0,                                         // cold_ram_bytes
    0, 0, 0, 0,                                // cold_start, id_feat_reg, id_feat_mask, id_feat_val
    0, 0,                                      // menu_rec, menu_rec_n
    0,                                         // core_id
    0, 0,                                      // report_regs, n
    0, false, &pad_spec, 0, false,             // rawkeys, own_volume, pad, live_ms, menu_first
    0, 0,                                      // media_flush, media_pending
    &mount_slots,
    &hk_console,
    0, false, 0,                               // alt_video, no_tone, rom_key
    "RAM",                                     // machine_info
};
