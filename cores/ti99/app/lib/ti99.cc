// The TI-99/4A core's library for the generic application (T280; first written by OldMan2525 as PR #102, moved to its own app). The machine is zeldin/Mega99 (cores/ti99/rtl/NOTICE).
// ROMs are put through the aperture and read back; the register block is ti99_regs.h; the menu data is desc.toml.
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <strings.h>
#include <stdlib.h>
#include "hk_defaults.h"
#include "ctx.h"
#include "memops.h"
#include "boot.h"
#include "desc.h"
#include "cores.h"
#include "ti99_regs.h"
#include "engines.h"

// ---- ROMs: the console ROM (two files, high and low bytes) and GROM 0..2, as MAME's ti99_4a set names them ---------------------------------------
// The host's ROM aperture hands the core block-relative addresses (CHAR 0x0000, KERNAL 0x2000, BASIC 0x4000); ti99_win undoes that, so an image is written through
// the 8 KB BASIC block at offset 0 (the console ROM: high bytes at 0, low bytes at 0x1000). TI99_WBHI is the upper wishbone address byte, TI99_WBADD (n * 0x20)
// picks the GROM slot. Every image is read back; a mismatch fails the load and the message says what came back.
static int put_at(CoreCtx *c, const OpArgs &a, uint8_t hi, uint8_t wadd, uint32_t ofs, uint32_t size, const char *role, OpOut &o)
{
    static uint8_t back[TI99_GROM_BYTES];
    if (a.len(0) != size) {
        snprintf(o.msg, o.msglen, "%s: %u bytes, the machine takes %u", role, (unsigned)a.len(0), (unsigned)size);
        return OPE_FAILED;
    }
    c->io->wr(TI99_WBHI, hi);
    c->io->wr(TI99_WBADD, wadd);
    c->io->rom_write(ofs, a.p(0), size);
    c->io->rom_read(ofs, back, size);
    if (memcmp(back, a.p(0), size) != 0) {
        const uint8_t *want = a.p(0);
        uint32_t first = 0, nd = 0;
        for (uint32_t i = 0; i < size; i++)
            if (back[i] != want[i]) { if (!nd) first = i; nd++; }
        snprintf(o.msg, o.msglen, "%s: read-back differs, %u of %u bytes, first at +%04X (got %02X want %02X), start %02X%02X%02X%02X",
                 role, (unsigned)nd, (unsigned)size, (unsigned)first, back[first], want[first], back[0], back[1], back[2], back[3]);
        return OPE_FAILED;
    }
    return OPE_OK;
}
static int op_put_hb(CoreCtx *c, const OpArgs &a, OpOut &o)    { return put_at(c, a, TI99_HI_CONSOLE, 0x00, TI99_ROM_HB, TI99_ROM_BYTES, "console ROM (high bytes)", o); }
static int op_put_lb(CoreCtx *c, const OpArgs &a, OpOut &o)    { return put_at(c, a, TI99_HI_CONSOLE, 0x00, TI99_ROM_LB, TI99_ROM_BYTES, "console ROM (low bytes)", o); }
static int op_put_grom0(CoreCtx *c, const OpArgs &a, OpOut &o) { return put_at(c, a, TI99_HI_GROM, 0x00, 0x0000, TI99_GROM_BYTES, "GROM 0", o); }
static int op_put_grom1(CoreCtx *c, const OpArgs &a, OpOut &o) { return put_at(c, a, TI99_HI_GROM, 0x20, 0x0000, TI99_GROM_BYTES, "GROM 1", o); }
static int op_put_grom2(CoreCtx *c, const OpArgs &a, OpOut &o) { return put_at(c, a, TI99_HI_GROM, 0x40, 0x0000, TI99_GROM_BYTES, "GROM 2", o); }
// the disk controller's DSR (MAME's ti99_fdc: two 4 KB halves) into the 8 KB DSR ROM of Mega99's peb_fdc, wishbone 0x800000
static int op_put_dsr0(CoreCtx *c, const OpArgs &a, OpOut &o)  { return put_at(c, a, TI99_HI_FDC, 0x00, 0x0000, TI99_ROM_BYTES, "disk controller DSR (u26)", o); }
static int op_put_dsr1(CoreCtx *c, const OpArgs &a, OpOut &o)  { return put_at(c, a, TI99_HI_FDC, 0x00, 0x1000, TI99_ROM_BYTES, "disk controller DSR (u27)", o); }
static const ArgSpec rom_arg[] = { ARG_BLOB("data") };

static const RomSpec roms[7] = {
    { "Console ROM (high bytes)", { "994a_rom_hb.u610", "994a_rom_hb.bin", "994a_rom_hb", 0 }, { TI99_ROM_BYTES, 0 }, true, 0, "ti99.put_hb" },
    { "Console ROM (low bytes)",  { "994a_rom_lb.u611", "994a_rom_lb.bin", "994a_rom_lb", 0 }, { TI99_ROM_BYTES, 0 }, true, 0, "ti99.put_lb" },
    { "GROM 0 (system)",   { "994a_grom0.u500", "994a_grom0.bin", "994a_grom0", 0 }, { TI99_GROM_BYTES, 0 }, true, 0, "ti99.put_grom0" },
    { "GROM 1 (BASIC)",    { "994a_grom1.u501", "994a_grom1.bin", "994a_grom1", 0 }, { TI99_GROM_BYTES, 0 }, true, 0, "ti99.put_grom1" },
    { "GROM 2 (BASIC)",    { "994a_grom2.u502", "994a_grom2.bin", "994a_grom2", 0 }, { TI99_GROM_BYTES, 0 }, true, 0, "ti99.put_grom2" },
    // optional: without them the disk controller has no DSR and the console does not see it (DSK1-3 do not exist)
    { "Disk controller DSR (low)",  { "fdc_dsr.u26", "fdc_dsr_u26.bin", 0 }, { TI99_ROM_BYTES, 0 }, false, 0, "ti99.put_dsr0" },
    { "Disk controller DSR (high)", { "fdc_dsr.u27", "fdc_dsr_u27.bin", 0 }, { TI99_ROM_BYTES, 0 }, false, 0, "ti99.put_dsr1" },
};

// ---- settings: the bits of CFG ------------------------------------------------------------------------------------------------------------------
static const char *const onoff_names[] = { "Off", "On" };
static const char *const cpu_names[]   = { "Normal (3 MHz)", "Fast" };
static const char *const joy_names[]   = { "Normal", "Swapped" };
static const RegBind b_turbo = { TI99_CFG, 0, 1, 0 };
static const RegBind b_swap  = { TI99_CFG, 1, 1, 0 };
static const RegBind b_ram   = { TI99_CFG, 2, 1, 0 };
static const RegBind b_fdc   = { TI99_CFG, 3, 1, 0 };
static const Setting settings[4] = {
    { "32K RAM card", onoff_names, 2, 1, WHEN_RESET, 0, &b_ram },
    { "CPU speed", cpu_names, 2, 0, WHEN_LIVE, 0, &b_turbo },
    { "Joystick ports", joy_names, 2, 0, WHEN_LIVE, 0, &b_swap, 0, "input" },        // T273: the joystick row of every core, in the Input tab
    { "Disk controller", onoff_names, 2, 1, WHEN_RESET, 0, &b_fdc },                  // CFG b3 (reset value 0x0C with the 32K card): Mega99's TI disk controller card
};

// ---- the media: three disk drives, the cassette, the cartridge ---------------------------------------------------------------------------------
// Everything reaches the machine through the ROM aperture's wishbone window (TI99_WBHI / TI99_WBADD), as Mega99's service processor does through its own
// bus (zeldin/Mega99 spsrc/main/fdc.c, tape.c): the disk controller asks for a sector in its registers, the service moves 256 bytes between the .dsk file
// and the controller's sector buffer; the cassette deck (rtl/trx/ti99_tape.v) takes the file's bytes into a 2 KB ring and hands the bytes it decoded
// from the cassette output to the service, which keeps them until they are saved as a .tap.

enum { NDRIVES = 3 };
struct Ti99Disk {
    CoreFile *file;
    bool mounted, wp, dirty;
    uint8_t shape, tracks;            // Mega99's dsk_shape (b7 double sided, b6 double density, b5:0 sectors per track) and dsk_tracks
    uint32_t last_ms;
    char name[56];
    char path[FS_PATH_MAX];
};
struct Ti99Tape {
    CoreFile *file;
    bool loaded;
    uint8_t ctrl;                     // play and format bits of the deck's CTRL
    uint16_t rate;
    uint32_t pos, end;                // the next byte of the file to go into the ring, the end of the data
    uint32_t leader;                  // zero bytes still to send before the data (a .tap has no leader of its own)
    uint16_t tail;                    // the deck's TAIL as written last
    char name[56];
    char path[FS_PATH_MAX];
};
enum { REC_MAX = 65536 };
struct Ti99Rec {
    uint8_t buf[REC_MAX];
    uint32_t len;
    bool active, done, told_full;
};
struct Ti99State {
    Ti99Disk d[NDRIVES];
    uint8_t mounted_wp;               // the controller's register 0 as last written: b4+n mounted, b0+n write protected
    Ti99Tape tape;
    Ti99Rec rec;
    bool cart;
    char cart_name[56];
};

static Ti99State *ti99_state(CoreCtx *c)
{
    if (!c->state) {
        c->state = new Ti99State();
        memset(c->state, 0, sizeof(Ti99State));
    }
    return (Ti99State *)c->state;
}

static void say(CoreCtx *c, const char *text)
{
    snprintf(c->notice, sizeof(c->notice), "%s", text);
    c->notice_pending = true;
}

static void win(CoreCtx *c, uint8_t hi) { c->io->wr(TI99_WBHI, hi); c->io->wr(TI99_WBADD, 0); }
static uint8_t win_rd(CoreCtx *c, uint32_t ofs) { uint8_t b = 0; c->io->rom_read(ofs, &b, 1); return b; }
static void win_wr(CoreCtx *c, uint32_t ofs, uint8_t v) { c->io->rom_write(ofs, &v, 1); }

static const char *base_name(const char *path) { const char *s = strrchr(path, '/'); return s ? s + 1 : path; }

// where a new file goes: the folder the menu is on, else the first medium that is not the flash (as the base's ctx_target_path, which the core's app does not link)
static bool target_path(CoreCtx *c, const char *name, const char *ext, char *out, int n)
{
    char dir[200];
    snprintf(dir, sizeof(dir), "%s", c->media_dir);
    if (!dir[0] && c->fs) {
        FsEntry r[4];
        int k = c->fs->list("/", r, 4);
        for (int i = 0; i < k; i++) {
            if (strcasecmp(r[i].name, "flash")) { snprintf(dir, sizeof(dir), "/%s", r[i].name); break; }
        }
    }
    if (!dir[0]) return false;
    const char *slash = strrchr(name, '/');
    const char *dot = strrchr(slash ? slash + 1 : name, '.');
    int dl = (int)strlen(dir);
    if (name[0] == '/') snprintf(out, n, "%s%s", name, dot ? "" : ext);                 // a full path (a folder picked first)
    else snprintf(out, n, "%s%s%s%s", dir, dl && dir[dl - 1] == '/' ? "" : "/", name, dot ? "" : ext);
    return true;
}

// ---- disks: V9T9 sector dumps (.dsk), 90 KB to 720 KB, read as Mega99's fdc_mount does --------------------------------------------------------
static void disk_sync(CoreCtx *c, Ti99Disk &d)
{
    if (d.mounted && d.dirty) {
        MediaSaving saving(c, true);
        if (d.file->sync()) d.dirty = false;
    }
}
static void disk_sync_all(CoreCtx *c, Ti99State *st) { for (int i = 0; i < NDRIVES; i++) disk_sync(c, st->d[i]); }

static void fdc_write_mounted(CoreCtx *c, Ti99State *st)
{
    win(c, TI99_HI_FDC);
    win_wr(c, TI99_FDC_REGS + 0, st->mounted_wp);
}

static int disk_eject(CoreCtx *c, int drive)
{
    Ti99State *st = ti99_state(c);
    Ti99Disk &d = st->d[drive];
    if (d.mounted) {
        disk_sync(c, d);
        st->mounted_wp &= (uint8_t)~(0x11 << drive);
        fdc_write_mounted(c, st);
        c->fs->close(d.file);
        memset(&d, 0, sizeof(d));
    }
    mount_notify(c, drive);
    return 0;
}

static int disk_mount(CoreCtx *c, int drive, const char *path, char *msg, int msglen)
{
    Ti99State *st = ti99_state(c);
    CoreFile *f = c->fs->open(path, true);
    bool ro = false;
    if (!f) { f = c->fs->open(path, false); ro = true; }
    if (!f) { snprintf(msg, msglen, "cannot open %s", path); return 1; }
    uint32_t size = (uint32_t)f->size();
    uint8_t hdr[20] = { 0 };
    uint8_t tracks = 0, sectors = 0;
    uint16_t nsec = 0;
    bool hdr_ok = size >= 20 && f->read(0, hdr, 20);
    if (hdr_ok && hdr[0xd] == 'D' && hdr[0xe] == 'S' && hdr[0xf] == 'K' && hdr[0xc] > 0 && hdr[0xc] < 32 && hdr[0x11] < 64 && hdr[0x12] <= 2 && hdr[0x13] <= 2 &&
        (nsec = (uint16_t)((hdr[0xa] << 8) | hdr[0xb])) % hdr[0xc] == 0 &&
        (!hdr[0x11] || nsec == hdr[0xc] * hdr[0x11] * (hdr[0x12] == 2 ? 2 : 1)) && size >= ((uint32_t)nsec << 8)) {
        sectors = hdr[0xc];
        tracks = hdr[0x11];
        if (!tracks) {
            tracks = (uint8_t)(nsec / sectors);
            if (hdr[0x12] == 2 || (hdr[0x12] == 0 && tracks >= 64)) sectors |= 0x80;
        } else if (hdr[0x12] == 2) {
            tracks <<= 1;
            sectors |= 0x80;
        }
        if (hdr[0x13] == 2 || (hdr[0x13] == 0 && hdr[0xc] >= 16)) sectors |= 0x40;
    } else {
        // not formatted: the shape from the size (SSSD 90 KB, DSSD 180 KB, DSDD 360 KB)
        tracks = 40;
        if (size == 9u * 40 * 256) sectors = 9;
        else if (size == 9u * 40 * 2 * 256) { sectors = 9; tracks = 80; }
        else if (size == 9u * 40 * 4 * 256) { sectors = 18; tracks = 80; }
        if (!sectors || size < ((uint32_t)(tracks * (sectors & 0x3F)) << 8)) {
            c->fs->close(f);
            snprintf(msg, msglen, "%s is not a TI disk image (no DSK volume header, size %u)", base_name(path), (unsigned)size);
            return 1;
        }
    }
    if (sectors & 0x10) sectors |= 0x40;
    if (tracks & 0x40) sectors |= 0x80;
    disk_eject(c, drive);
    Ti99Disk &d = st->d[drive];
    d.file = f;
    d.mounted = true;
    d.wp = ro || !f->writable();
    d.shape = sectors;
    d.tracks = tracks;
    fs_short_name(d.name, sizeof(d.name), base_name(path));
    snprintf(d.path, sizeof(d.path), "%s", path);
    // the shape is latched by the drive whose mounted bit changes (peb_fdc img_strobe)
    win(c, TI99_HI_FDC);
    win_wr(c, TI99_FDC_REGS + 3, d.shape);
    st->mounted_wp = (uint8_t)((st->mounted_wp & ~(0x11 << drive)) | (0x10 << drive) | (d.wp ? (0x01 << drive) : 0));
    fdc_write_mounted(c, st);
    printf("[ti99] DSK%d: %s, %u tracks %cS/%cD%s\n", drive + 1, d.name, (unsigned)((sectors & 0x80) ? tracks >> 1 : tracks),
           (sectors & 0x80) ? 'D' : 'S', (sectors & 0x40) ? 'D' : 'S', d.wp ? " (write protected)" : "");
    mount_notify(c, drive);
    return 0;
}

// one request of the controller: the drive(s) selected, track and side, sector; the sector buffer is at TI99_FDC_BUF (Mega99 fdc_task)
static bool disk_service(CoreCtx *c, Ti99State *st)
{
    win(c, TI99_HI_FDC);
    uint8_t rd_wr = win_rd(c, TI99_FDC_REGS + 1);
    if (!rd_wr) return false;
    uint8_t track_side = win_rd(c, TI99_FDC_REGS + 4);
    uint8_t sector = win_rd(c, TI99_FDC_REGS + 5);
    win_wr(c, TI99_FDC_REGS + 2, 1);
    static uint8_t buf[256];
    for (int drive = 0; drive < NDRIVES; drive++) {
        Ti99Disk &d = st->d[drive];
        if (!((rd_wr >> drive) & 0x11) || !d.mounted) continue;
        uint8_t track = track_side;
        uint8_t sps = d.shape & 0x3F;
        if (!(d.shape & 0x80) || !(track & 1)) track >>= 1;           // single sided, or side 0
        else track = (uint8_t)(d.tracks + ~(track >> 1));             // side 1: the tracks counted back from the end of the image
        if (track >= d.tracks || sector >= sps) continue;
        uint32_t ofs = ((uint32_t)track * sps + sector) << 8;
        if (((rd_wr >> drive) & 0x01) && !d.wp) {
            c->io->rom_read(TI99_FDC_BUF, buf, 256);
            if (d.file->write(ofs, buf, 256)) { d.dirty = true; d.last_ms = c->io->now_ms(); }
            else say(c, "A disk could not be written (medium read only or gone)");
        }
        if ((rd_wr >> drive) & 0x10) {
            memset(buf, 0xFF, sizeof(buf));
            d.file->read(ofs, buf, 256);
            c->io->rom_write(TI99_FDC_BUF, buf, 256);
        }
    }
    win_wr(c, TI99_FDC_REGS + 2, 0);
    return true;
}

static int op_mount(CoreCtx *c, const OpArgs &a, OpOut &o)
{
    if (disk_mount(c, a.i(1), a.s(0), o.msg, o.msglen)) return OPE_FAILED;
    if (a.i(2) != 0) return boot_cold_reset(c, o.msg, o.msglen) ? OPE_FAILED : OPE_OK;
    return OPE_OK;
}
static int op_eject(CoreCtx *c, const OpArgs &a, OpOut &) { return disk_eject(c, a.i(0)) ? OPE_FAILED : OPE_OK; }

// a blank, initialised SSSD disk (360 sectors, 90 KB) in V9T9 sector-dump layout: volume header, empty file index, the rest 0xE5
static int op_new_disk(CoreCtx *c, const OpArgs &a, OpOut &o)
{
    static uint8_t img[360 * 256];
    char path[260];
    const char *nm = a.s(0)[0] ? a.s(0) : "blank";
    if (!target_path(c, nm, ".dsk", path, sizeof(path))) { snprintf(o.msg, o.msglen, "No medium to save to"); return OPE_FAILED; }
    memset(img, 0xE5, sizeof(img));
    memset(img, 0, 512);
    uint8_t *v = img;
    const char *b = base_name(path);
    for (int i = 0; i < 10; i++) v[i] = ' ';
    for (int i = 0; i < 10 && b[i] && b[i] != '.'; i++) { char ch = b[i]; v[i] = (uint8_t)((ch >= 'a' && ch <= 'z') ? ch - 32 : ch); }
    v[0x0A] = 0x01; v[0x0B] = 0x68;                                   // 360 sectors
    v[0x0C] = 9; v[0x0D] = 'D'; v[0x0E] = 'S'; v[0x0F] = 'K'; v[0x10] = ' ';
    v[0x11] = 40; v[0x12] = 1; v[0x13] = 1;                           // 40 tracks, one side, single density
    memset(v + 0x38, 0xFF, 0x100 - 0x38);                             // the allocation map: sectors past 360 are taken
    memset(v + 0x38, 0x00, 45);
    v[0x38] = 0x03;                                                   // sectors 0 and 1: the volume header and the file index
    if (!c->fs->save(path, img, sizeof(img))) { snprintf(o.msg, o.msglen, "Cannot write %s (read only, full or gone)", path); return OPE_FAILED; }
    c->job_pct = 100;
    snprintf(c->job_path, sizeof(c->job_path), "%s", path);
    snprintf(o.msg, o.msglen, "Created %s (SSSD, 90 KB)", path);
    return OPE_OK;
}

// ---- the cassette (CS1): .tap (the bytes Mega99's recorder writes, played as FM bits) and .wav (PCM, 8 / 16 bit, mono / stereo) -------------
static void deck_wr(CoreCtx *c, uint32_t reg, uint8_t v) { win(c, TI99_HI_TAPE); win_wr(c, reg, v); }

static void tape_stop(CoreCtx *c, Ti99State *st)
{
    deck_wr(c, TI99_TAPE_CTRL, 0x80);                                 // stop, ring empty
    st->tape.tail = 0;
    (void)st;
}

// the ring has 2048 bytes; it is filled up to HEAD + 2048 from the leader and the file
static void tape_fill(CoreCtx *c, Ti99State *st)
{
    Ti99Tape &t = st->tape;
    if (!t.loaded || (t.pos >= t.end && !t.leader)) return;
    win(c, TI99_HI_TAPE);
    uint16_t head = (uint16_t)(win_rd(c, TI99_TAPE_HEAD) | (win_rd(c, TI99_TAPE_HEAD + 1) << 8));
    uint32_t room = TI99_TAPE_RING - ((t.tail - head) & 0xFFF);
    static uint8_t buf[TI99_TAPE_RING];
    bool moved = false;
    while (room >= 64 && (t.leader || t.pos < t.end)) {
        uint32_t idx = t.tail & (TI99_TAPE_RING - 1);
        uint32_t n = room < TI99_TAPE_RING - idx ? room : TI99_TAPE_RING - idx;
        if (t.leader) {
            if (n > t.leader) n = t.leader;
            memset(buf, 0, n);
            t.leader -= n;
        } else {
            if (n > t.end - t.pos) n = t.end - t.pos;
            if (!t.file->read(t.pos, buf, n)) { t.end = t.pos; say(c, "The tape file could not be read (the medium is gone?)"); break; }
            t.pos += n;
        }
        c->io->rom_write(TI99_TAPE_DATA + idx, buf, n);
        t.tail = (uint16_t)((t.tail + n) & 0xFFF);
        room -= n;
        moved = true;
    }
    if (moved) {
        win_wr(c, TI99_TAPE_TAIL, (uint8_t)t.tail);
        win_wr(c, TI99_TAPE_TAIL + 1, (uint8_t)(t.tail >> 8));
    }
}

static int tape_start(CoreCtx *c, Ti99State *st, char *msg, int msglen)
{
    Ti99Tape &t = st->tape;
    tape_stop(c, st);
    t.pos = 0;
    t.end = (uint32_t)t.file->size();
    t.leader = 0;
    uint8_t h[44] = { 0 };
    uint32_t got = t.end < sizeof(h) ? t.end : (uint32_t)sizeof(h);
    if (!got || !t.file->read(0, h, got)) { snprintf(msg, msglen, "the tape file is empty or unreadable"); return 1; }
    if (h[0] == 0xFF) {                                               // .tap: Mega99's raw byte stream, 768 zero bytes of leader in front
        t.ctrl = 0x09; t.rate = 1151; t.leader = 768;
    } else if (got >= 12 && !memcmp(h, "RIFF", 4) && !memcmp(h + 8, "WAVE", 4)) {
        uint32_t p = 12, ch = 0, rate = 0, bits = 0;
        bool fmt = false, data = false;
        uint8_t ck[24];
        while (p + 8 <= t.end && t.file->read(p, ck, 8)) {
            uint32_t len = ck[4] | (ck[5] << 8) | (ck[6] << 16) | ((uint32_t)ck[7] << 24);
            if (!memcmp(ck, "fmt ", 4) && len >= 16 && t.file->read(p + 8, ck, 16)) {
                if ((ck[0] | (ck[1] << 8)) != 1) { snprintf(msg, msglen, "the WAV file is not PCM"); return 1; }
                ch = ck[2] | (ck[3] << 8);
                rate = ck[4] | (ck[5] << 8) | (ck[6] << 16) | ((uint32_t)ck[7] << 24);
                bits = ck[14] | (ck[15] << 8);
                fmt = true;
            } else if (!memcmp(ck, "data", 4)) {
                t.pos = p + 8;
                if (p + 8 + len < t.end) t.end = p + 8 + len;
                data = true;
                break;
            }
            p += 8 + len + (len & 1);
        }
        if (!fmt || !data) { snprintf(msg, msglen, "the WAV file has no fmt or data chunk"); return 1; }
        if (rate < 2000 || rate > 48000 || ch < 1 || ch > 2 || (bits != 8 && bits != 16)) {
            snprintf(msg, msglen, "the WAV file is %u Hz, %u channels, %u bit (the deck takes 2-48 kHz, mono or stereo, 8 or 16 bit)", (unsigned)rate, (unsigned)ch, (unsigned)bits);
            return 1;
        }
        t.rate = (uint16_t)((3000000u + rate / 2) / rate - 1);
        t.ctrl = (uint8_t)(0x01 | (bits == 16 ? 0x02 : 0) | (ch == 2 ? 0x04 : 0));
    } else {
        snprintf(msg, msglen, "not a .tap (first byte FF) or a RIFF WAVE file");
        return 1;
    }
    win(c, TI99_HI_TAPE);
    win_wr(c, TI99_TAPE_RATE, (uint8_t)t.rate);
    win_wr(c, TI99_TAPE_RATE + 1, (uint8_t)(t.rate >> 8));
    tape_fill(c, st);
    win_wr(c, TI99_TAPE_CTRL, t.ctrl);                                // the deck runs while the TI's motor (CS1) is on
    return 0;
}

static void tape_eject(CoreCtx *c)
{
    Ti99State *st = ti99_state(c);
    tape_stop(c, st);
    if (st->tape.loaded) c->fs->close(st->tape.file);
    memset(&st->tape, 0, sizeof(st->tape));
    mount_notify(c, NDRIVES);
}

static int tape_insert(CoreCtx *c, const char *path, char *msg, int msglen)
{
    Ti99State *st = ti99_state(c);
    CoreFile *f = c->fs->open(path, false);
    if (!f) { snprintf(msg, msglen, "cannot open %s", path); return 1; }
    tape_eject(c);
    Ti99Tape &t = st->tape;
    t.file = f;
    t.loaded = true;
    fs_short_name(t.name, sizeof(t.name), base_name(path));
    snprintf(t.path, sizeof(t.path), "%s", path);
    if (tape_start(c, st, msg, msglen)) {
        c->fs->close(f);
        memset(&t, 0, sizeof(t));
        return 1;
    }
    mount_notify(c, NDRIVES);
    return 0;
}

static int op_tape_insert(CoreCtx *c, const OpArgs &a, OpOut &o) { return tape_insert(c, a.s(0), o.msg, o.msglen) ? OPE_FAILED : OPE_OK; }
static int op_tape_rewind(CoreCtx *c, const OpArgs &, OpOut &o)
{
    Ti99State *st = ti99_state(c);
    if (!st->tape.loaded) { snprintf(o.msg, o.msglen, "No tape is inserted"); return OPE_FAILED; }
    return tape_start(c, st, o.msg, o.msglen) ? OPE_FAILED : OPE_OK;
}
static int op_tape_eject(CoreCtx *c, const OpArgs &, OpOut &) { tape_eject(c); return OPE_OK; }

// the recorder: the bytes the deck decoded from the cassette output while CS1 ran; a recording ends when the motor stops
static void rec_service(CoreCtx *c, Ti99State *st)
{
    Ti99Rec &r = st->rec;
    win(c, TI99_HI_TAPE);
    uint8_t s = win_rd(c, TI99_TAPE_STATUS);
    for (int n = 0; (s & 0x80) && n < 256; n++) {
        uint8_t b = win_rd(c, TI99_TAPE_REC);
        if (s & 0x04) {                                               // the byte came while CS1 ran
            if (!r.active) { r.active = true; r.done = false; r.len = 0; r.told_full = false; }
            if (r.len < REC_MAX) r.buf[r.len++] = b;
            else if (!r.told_full) { r.told_full = true; say(c, "The tape recording is longer than 64 KB; the rest is lost"); }
        }
        if (s & 0x40) say(c, "The tape recorder lost bytes (the service was too slow)");
        s = win_rd(c, TI99_TAPE_STATUS);
    }
    if (r.active && !(s & 0x01)) {
        r.active = false;
        r.done = true;
        char t[120];
        snprintf(t, sizeof(t), "Tape recording of %u bytes ready: \"Tape: Save recording\" writes it as a .tap", (unsigned)r.len);
        say(c, t);
    }
}

static int op_tape_save(CoreCtx *c, const OpArgs &a, OpOut &o)
{
    Ti99Rec &r = ti99_state(c)->rec;
    if (!r.len || r.active) { snprintf(o.msg, o.msglen, r.active ? "The TI is still recording" : "Nothing recorded yet (SAVE CS1 in BASIC records)"); return OPE_FAILED; }
    char path[260];
    if (!target_path(c, a.s(0)[0] ? a.s(0) : "ti99tape", ".tap", path, sizeof(path))) { snprintf(o.msg, o.msglen, "No medium to save to"); return OPE_FAILED; }
    MediaSaving saving(c, true);
    if (!c->fs->save(path, r.buf, r.len)) { snprintf(o.msg, o.msglen, "Cannot write %s (read only, full or gone)", path); return OPE_FAILED; }
    c->job_pct = 100;
    snprintf(c->job_path, sizeof(c->job_path), "%s", path);
    snprintf(o.msg, o.msglen, "Saved %s (%u bytes)", path, (unsigned)r.len);
    return OPE_OK;
}

// ---- cartridges --------------------------------------------------------------------------------------------------------------------------------
// Three formats, one image in memory, one way into the core (cart_install):
//  - plain images (.bin) as the TI's cartridge tools name them: ...C.bin ROM bank 0, ...D.bin ROM bank 1 (the TI's own two-bank "paged" boards),
//    ...8.bin / ...9.bin ROM, banked from >6000 (9 = inverted bank order), ...G.bin GROMs 3-7 (8 KB per GROM in the file, 6 KB used). The other
//    files of the set (same name, another letter) are loaded with the one picked.
//  - MAME's .rpk: a zip with layout.xml (pcb type standard, paged, paged378, paged379i, paged377, minimem, mbx; sockets grom_socket, rom_socket,
//    rom2_socket), read as Mega99's spsrc/main/rpk.c reads it.
//  - the MiSTer core's .m99 (Tools/createImage.py): a 100-byte header ("M99", version, cartridge type, ROM size and GROM size in 8 KB units, big
//    endian), the ROM (C then D, padded to its size), the GROM.
// The ROM goes into DDR2 (TI99_CART_DDR, up to 256 banks = 2 MB, the core reads it through a line cache, ti99_crom_cache.v; Alex's cartridge
// path of TRX64-Ultimate), the GROMs into the core's GROMs 3-7.
enum { CART_ROM_MAX = TI99_CROM_BANKS * 8192, CART_GROM_MAX = (TI99_NUM_GROMS - 3) * 8192 };
enum { CART_INV = 0x08, CART_MBX = 0x04, CART_MM = 0x02 };     // cartridge_rom.v control: b7:4 bank mask width, b3 inverted, b2 MBX, b1 MiniMemory
struct CartImg {
    uint8_t *rom;                              // CART_ROM_MAX bytes from the heap while a cartridge is loaded (cart_img / cart_img_free)
    uint8_t grom[CART_GROM_MAX];
    uint32_t romlen, gromlen;
    uint8_t flags;
};
static CartImg *cart_img()
{
    static CartImg *img;
    if (!img) img = new CartImg();
    uint8_t *rom = img->rom;
    memset(img, 0, sizeof(*img));
    img->rom = rom ? rom : (uint8_t *)malloc(CART_ROM_MAX);
    if (img->rom) memset(img->rom, 0, CART_ROM_MAX);
    return img;
}
static void cart_img_free(CartImg *img) { free(img->rom); img->rom = 0; }

static void cart_clear(CoreCtx *c)
{
    static uint8_t zero[TI99_GROM_BYTES];
    memset(zero, 0, sizeof(zero));
    // bank 0 of the image empty: no cartridge header at >6000 (the RAM of MiniMemory / MBX in it too)
    c->io->ddr_write(TI99_CART_DDR, zero, TI99_GROM_BYTES);
    c->io->ddr_write(TI99_CART_DDR + TI99_GROM_BYTES, zero, 8192 - TI99_GROM_BYTES);
    c->io->ddr_write(TI99_CART_DDR + 0x4000, zero, 0x1000);
    c->io->wr(TI99_WBHI, TI99_HI_GROM);
    for (int g = 3; g < TI99_NUM_GROMS; g++) { c->io->wr(TI99_WBADD, (uint8_t)(g * 0x20)); c->io->rom_write(0, zero, TI99_GROM_BYTES); }
    win(c, TI99_HI_CROM_CTRL);
    win_wr(c, 0, 0);
    c->io->wr(TI99_WBADD, 0);
}

static int cart_install(CoreCtx *c, const CartImg *img, const char *name, char *msg, int msglen)
{
    static uint8_t back[8192];
    if (!img->romlen && !img->gromlen) { snprintf(msg, msglen, "%s: no ROM and no GROM in it", name); return 1; }
    cart_clear(c);
    // ROM: 8 KB per bank into DDR2; the RAM of a MiniMemory (>7000) and an MBX board (>6C00) starts empty (cart_clear)
    int banks = (int)((img->romlen + 8191) / 8192);
    for (int b = 0; b < banks; b++) {
        uint32_t len = img->romlen - b * 8192u; if (len > 8192) len = 8192;
        if ((img->flags & CART_MM) && len > 4096) len = 4096;
        c->io->ddr_write(TI99_CART_DDR + b * 8192u, img->rom + b * 8192, len);
        c->io->ddr_read(TI99_CART_DDR + b * 8192u, back, len);
        if (memcmp(back, img->rom + b * 8192, len)) { snprintf(msg, msglen, "%s: ROM bank %d read-back from DDR2 differs", name, b); return 1; }
    }
    c->io->wr(TI99_WBHI, TI99_HI_GROM);
    for (int g = 0; g * 8192u < img->gromlen; g++) {
        uint32_t len = img->gromlen - g * 8192u; if (len > TI99_GROM_BYTES) len = TI99_GROM_BYTES;
        c->io->wr(TI99_WBADD, (uint8_t)((3 + g) * 0x20));
        c->io->rom_write(0, img->grom + g * 8192, len);
        c->io->rom_read(0, back, len);
        if (memcmp(back, img->grom + g * 8192, len)) { snprintf(msg, msglen, "%s: GROM %d read-back differs", name, 3 + g); return 1; }
    }
    // bank mask width from the size (Mega99 narrows a paged board's register the same way): the smallest w with 2^w >= banks; MBX 2, MiniMemory 0.
    // The control write also empties the core's cartridge cache (ti99_crom_cache.v), so the new image is read from DDR2.
    uint8_t width = 0;
    while ((1 << width) < banks) width++;
    if (img->flags & CART_MBX) width = 2;
    if (img->flags & CART_MM) width = 0;
    win(c, TI99_HI_CROM_CTRL);
    win_wr(c, 0, (uint8_t)((width << 4) | img->flags));
    c->io->wr(TI99_WBADD, 0);
    return 0;
}

static int too_big(char *msg, int msglen, const char *name, const char *what, uint32_t n, uint32_t max)
{
    snprintf(msg, msglen, "%s: %s of %u bytes, the core keeps %u KB%s", name, what, (unsigned)n, (unsigned)(max >> 10),
             max == CART_ROM_MAX ? " (256 banks of 8 KB)" : "");
    return 1;
}

// .bin: one file of the set into the image (C at 0, D at 8 KB, 8/9 at 0, G into the GROMs)
static int bin_part(CoreCtx *c, CartImg *img, const char *path, char kind, char *msg, int msglen)
{
    uint64_t size = 0; bool dir = false;
    if (!c->fs->stat(path, &size, &dir) || dir) { snprintf(msg, msglen, "cannot open %s", path); return 1; }
    uint8_t *dst = kind == 'G' ? img->grom : (kind == 'D' ? img->rom + 8192 : img->rom);
    uint32_t max = kind == 'G' ? CART_GROM_MAX : (kind == 'D' ? 8192u : CART_ROM_MAX);
    if (size > max) return too_big(msg, msglen, base_name(path), kind == 'G' ? "GROM" : "ROM", (uint32_t)size, max);
    int n = c->fs->load(path, dst, max);
    if (n <= 0) { snprintf(msg, msglen, "cannot read %s", path); return 1; }
    if (kind == 'G') img->gromlen = (uint32_t)n;
    else if (kind == 'D') img->romlen = 8192 + (uint32_t)n;                  // bank 1; bank 0 is the C file (or empty)
    else { if ((uint32_t)n > img->romlen) img->romlen = (uint32_t)n; if (kind == '9') img->flags |= CART_INV; }   // C, 8, 9 from bank 0
    return 0;
}

// the letter before ".bin": C D 8 9 = ROM, G = GROM; anything else is taken as a ROM image
static char cart_kind(const char *path, int *at)
{
    int l = (int)strlen(path);
    *at = -1;
    if (l < 5) return 'C';
    char k = path[l - 5];
    if (k >= 'a' && k <= 'z') k = (char)(k - 32);
    if (k == 'C' || k == 'D' || k == '8' || k == '9' || k == 'G') { *at = l - 5; return k; }
    return 'C';
}

// the sibling with letter k (upper or lower case), if it is there
static bool sibling(CoreCtx *c, const char *path, int at, char k, char *out, int n)
{
    snprintf(out, n, "%s", path);
    uint64_t sz; bool dir;
    for (int lc = 0; lc < 2; lc++) {
        out[at] = lc ? (char)((k >= 'A' && k <= 'Z') ? k + 32 : k) : k;
        if (c->fs->stat(out, &sz, &dir) && !dir) return true;
    }
    return false;
}

static int load_bin(CoreCtx *c, CartImg *img, const char *path, char *msg, int msglen)
{
    int at;
    char kind = cart_kind(path, &at);
    if (bin_part(c, img, path, kind, msg, msglen)) return 1;
    if (at < 0) return 0;
    char p2[FS_PATH_MAX];
    // the ROM side of the set: C (+ D) or 8 or 9; the GROM side: G
    if (kind == 'G') {
        if (sibling(c, path, at, 'C', p2, sizeof(p2))) {
            if (bin_part(c, img, p2, 'C', msg, msglen)) return 1;
            if (sibling(c, path, at, 'D', p2, sizeof(p2)) && bin_part(c, img, p2, 'D', msg, msglen)) return 1;
        } else if (sibling(c, path, at, '8', p2, sizeof(p2))) { if (bin_part(c, img, p2, '8', msg, msglen)) return 1; }
        else if (sibling(c, path, at, '9', p2, sizeof(p2))) { if (bin_part(c, img, p2, '9', msg, msglen)) return 1; }
    } else {
        if (kind == 'C' && sibling(c, path, at, 'D', p2, sizeof(p2)) && bin_part(c, img, p2, 'D', msg, msglen)) return 1;
        if (kind == 'D' && sibling(c, path, at, 'C', p2, sizeof(p2)) && bin_part(c, img, p2, 'C', msg, msglen)) return 1;
        if (sibling(c, path, at, 'G', p2, sizeof(p2)) && bin_part(c, img, p2, 'G', msg, msglen)) return 1;
    }
    return 0;
}

// .m99 (MiSTer TI-99/4A core): type 0 normal, 1 MBX, 2 paged377, 3 paged378, 4 paged379 (inverted), 5 MiniMemory
static int load_m99(CoreCtx *c, CartImg *img, const char *path, char *msg, int msglen)
{
    const char *nm = base_name(path);
    CoreFile *f = c->fs->open(path, false);
    if (!f) { snprintf(msg, msglen, "cannot open %s", path); return 1; }
    uint8_t h[100];
    uint32_t size = (uint32_t)f->size();
    int r = 1;
    if (size < 100 || !f->read(0, h, 100) || memcmp(h, "M99", 3)) snprintf(msg, msglen, "%s: not an M99 image (no \"M99\" header)", nm);
    else if (h[4] > 5) snprintf(msg, msglen, "%s: M99 cartridge type %u is not known", nm, h[4]);
    else {
        uint32_t rom = (uint32_t)((h[5] << 8) | h[6]) * 8192u, grom = (uint32_t)((h[7] << 8) | h[8]) * 8192u;
        if (100 + rom > size) rom = size > 100 ? size - 100 : 0;
        if (100 + rom + grom > size) grom = size - 100 - rom;
        if (rom > CART_ROM_MAX) too_big(msg, msglen, nm, "ROM", rom, CART_ROM_MAX);
        else if (grom > CART_GROM_MAX) too_big(msg, msglen, nm, "GROM", grom, CART_GROM_MAX);
        else if ((rom && !f->read(100, img->rom, rom)) || (grom && !f->read(100 + rom, img->grom, grom))) snprintf(msg, msglen, "cannot read %s", nm);
        else {
            img->romlen = rom; img->gromlen = grom;
            img->flags = h[4] == 1 ? CART_MBX : (h[4] == 4 ? CART_INV : (h[4] == 5 ? CART_MM : 0));
            r = 0;
        }
    }
    c->fs->close(f);
    return r;
}

// ---- .rpk: the zip (central directory, stored or deflated members) and its layout.xml
extern "C" size_t tinfl_decompress_mem_to_mem(void *out, size_t out_len, const void *in, size_t in_len, int flags);
static uint16_t ru16(const uint8_t *p) { return (uint16_t)(p[0] | (p[1] << 8)); }
static uint32_t ru32(const uint8_t *p) { return (uint32_t)p[0] | ((uint32_t)p[1] << 8) | ((uint32_t)p[2] << 16) | ((uint32_t)p[3] << 24); }

// the member `want` (case ignored) into dst (at most max bytes): its size, or -1 with msg set
static int zip_get(CoreFile *f, const char *want, uint8_t *dst, uint32_t max, char *msg, int msglen)
{
    uint32_t size = (uint32_t)f->size();
    uint32_t tail_n = size < 22u + 65535u ? size : 22u + 65535u;
    if (size < 22) { snprintf(msg, msglen, "not a zip file"); return -1; }
    uint8_t *tail = new uint8_t[tail_n];
    int eocd = -1;
    if (f->read(size - tail_n, tail, tail_n))
        for (int i = (int)tail_n - 22; i >= 0; i--)
            if (ru32(tail + i) == 0x06054b50u) { eocd = i; break; }
    if (eocd < 0) { delete[] tail; snprintf(msg, msglen, "not a zip file"); return -1; }
    uint16_t entries = ru16(tail + eocd + 10);
    uint32_t cd_size = ru32(tail + eocd + 12), cd_off = ru32(tail + eocd + 16);
    delete[] tail;
    if (cd_size > 65536u || cd_off > size || cd_size > size - cd_off) { snprintf(msg, msglen, "the zip directory is unusable"); return -1; }
    uint8_t *cd = new uint8_t[cd_size ? cd_size : 1];
    if (!f->read(cd_off, cd, cd_size)) { delete[] cd; snprintf(msg, msglen, "cannot read the zip directory"); return -1; }
    int got = -2;
    uint32_t at = 0;
    for (int i = 0; i < entries && at + 46 <= cd_size && ru32(cd + at) == 0x02014b50u; i++) {
        uint16_t flags = ru16(cd + at + 8), method = ru16(cd + at + 10);
        uint32_t comp = ru32(cd + at + 20), raw = ru32(cd + at + 24), local = ru32(cd + at + 42);
        uint16_t nlen = ru16(cd + at + 28), elen = ru16(cd + at + 30), clen = ru16(cd + at + 32);
        if (at + 46u + nlen > cd_size) break;
        bool match = strlen(want) == nlen && !strncasecmp((const char *)cd + at + 46, want, nlen);
        at += 46u + nlen + elen + clen;
        if (!match) continue;
        if (flags & 1) { snprintf(msg, msglen, "%s in the zip is encrypted", want); got = -1; break; }
        if (method != 0 && method != 8) { snprintf(msg, msglen, "%s in the zip is not stored or deflated", want); got = -1; break; }
        if (raw > max) { snprintf(msg, msglen, "%s: %u bytes, the core keeps %u KB here", want, (unsigned)raw, (unsigned)(max >> 10)); got = -1; break; }
        uint8_t lh[30];
        if (!f->read(local, lh, 30) || ru32(lh) != 0x04034b50u) { snprintf(msg, msglen, "the zip member %s is unusable", want); got = -1; break; }
        uint32_t data = local + 30u + ru16(lh + 26) + ru16(lh + 28);
        if (data > size || comp > size - data) { snprintf(msg, msglen, "the zip member %s is unusable", want); got = -1; break; }
        uint8_t *in = new uint8_t[comp ? comp : 1];
        bool ok = f->read(data, in, comp);
        if (ok && method == 0) { if (comp != raw) ok = false; else memcpy(dst, in, raw); }
        else if (ok) ok = tinfl_decompress_mem_to_mem(dst, raw, in, comp, 4 /* TINFL_FLAG_USING_NON_WRAPPING_OUTPUT_BUF */) == raw;
        delete[] in;
        if (!ok) { snprintf(msg, msglen, "%s in the zip could not be unpacked", want); got = -1; break; }
        got = (int)raw;
        break;
    }
    delete[] cd;
    if (got == -2) { snprintf(msg, msglen, "%s is not in the zip", want); got = -1; }
    return got;
}

// the value of attribute `name` inside one tag (text between '<' and '>'), into out
static bool xml_attr(const char *tag, int taglen, const char *name, char *out, int n)
{
    int nl = (int)strlen(name);
    for (int i = 0; i + nl + 2 < taglen; i++) {
        if ((i == 0 || tag[i - 1] == ' ' || tag[i - 1] == '\t' || tag[i - 1] == '\n' || tag[i - 1] == '\r') && !strncmp(tag + i, name, nl)) {
            int j = i + nl;
            while (j < taglen && (tag[j] == ' ' || tag[j] == '\t')) j++;
            if (j >= taglen || tag[j] != '=') continue;
            j++;
            while (j < taglen && (tag[j] == ' ' || tag[j] == '\t')) j++;
            if (j >= taglen || (tag[j] != '"' && tag[j] != '\'')) continue;
            char q = tag[j++];
            int k = 0;
            while (j < taglen && tag[j] != q && k < n - 1) out[k++] = tag[j++];
            out[k] = 0;
            return true;
        }
    }
    return false;
}

static int load_rpk(CoreCtx *c, CartImg *img, const char *path, char *msg, int msglen)
{
    const char *nm = base_name(path);
    CoreFile *f = c->fs->open(path, false);
    if (!f) { snprintf(msg, msglen, "cannot open %s", path); return 1; }
    static char xml[16384];
    char err[120];
    int n = zip_get(f, "layout.xml", (uint8_t *)xml, sizeof(xml) - 1, err, sizeof(err));
    if (n < 0) { c->fs->close(f); snprintf(msg, msglen, "%s: %s", nm, err); return 1; }
    xml[n] = 0;
    enum { NRES = 8 };
    char res_id[NRES][24], res_file[NRES][64], pcb[24] = "", sock_rom[24] = "", sock_rom2[24] = "", sock_grom[24] = "";
    int nres = 0;
    for (const char *p = xml; (p = strchr(p, '<')) != 0; ) {
        const char *e = strchr(p, '>');
        if (!e) break;
        int len = (int)(e - p);
        char id[24], v[64];
        if (!strncmp(p, "<rom", 4) && (p[4] == ' ' || p[4] == '\t' || p[4] == '\n' || p[4] == '\r') && nres < NRES &&
            xml_attr(p, len, "id", id, sizeof(id)) && xml_attr(p, len, "file", v, sizeof(v))) {
            snprintf(res_id[nres], sizeof(res_id[nres]), "%s", id);
            snprintf(res_file[nres], sizeof(res_file[nres]), "%s", v);
            nres++;
        } else if (!strncmp(p, "<pcb", 4)) xml_attr(p, len, "type", pcb, sizeof(pcb));
        else if (!strncmp(p, "<socket", 7) && xml_attr(p, len, "id", id, sizeof(id)) && xml_attr(p, len, "uses", v, sizeof(v))) {
            if (!strcmp(id, "rom_socket")) snprintf(sock_rom, sizeof(sock_rom), "%s", v);
            else if (!strcmp(id, "rom2_socket")) snprintf(sock_rom2, sizeof(sock_rom2), "%s", v);
            else if (!strcmp(id, "grom_socket")) snprintf(sock_grom, sizeof(sock_grom), "%s", v);
        }
        p = e + 1;
    }
    int r = 1;
    if (!strcmp(pcb, "standard") || !strcmp(pcb, "paged") || !strcmp(pcb, "paged378") || !strcmp(pcb, "paged377")) img->flags = 0;
    else if (!strcmp(pcb, "paged379i")) img->flags = CART_INV;
    else if (!strcmp(pcb, "minimem")) img->flags = CART_MM;
    else if (!strcmp(pcb, "mbx")) img->flags = CART_MBX;
    else { c->fs->close(f); snprintf(msg, msglen, "%s: board type \"%s\" is not supported", nm, pcb[0] ? pcb : "(none)"); return 1; }
    const char *sockets[3] = { sock_rom, sock_rom2, sock_grom };
    for (int s = 0; s < 3; s++) {
        if (!sockets[s][0]) continue;
        int k = -1;
        for (int i = 0; i < nres; i++) if (!strcmp(res_id[i], sockets[s])) k = i;
        if (k < 0) { snprintf(msg, msglen, "%s: layout.xml names ROM \"%s\" but does not define it", nm, sockets[s]); goto out; }
        uint8_t *dst = s == 0 ? img->rom : (s == 1 ? img->rom + 8192 : img->grom);
        uint32_t max = s == 0 ? CART_ROM_MAX : (s == 1 ? 8192u : CART_GROM_MAX);
        int got = zip_get(f, res_file[k], dst, max, err, sizeof(err));
        if (got < 0) { snprintf(msg, msglen, "%s: %s", nm, err); goto out; }
        if (s == 0 && (uint32_t)got > img->romlen) img->romlen = (uint32_t)got;
        if (s == 1) img->romlen = 8192u + (uint32_t)got;
        if (s == 2) img->gromlen = (uint32_t)got;
    }
    r = 0;
out:
    c->fs->close(f);
    return r;
}

static bool ext_is(const char *path, const char *ext)
{
    int l = (int)strlen(path), e = (int)strlen(ext);
    return l >= e && !strcasecmp(path + l - e, ext);
}

static int op_cart(CoreCtx *c, const OpArgs &a, OpOut &o)
{
    Ti99State *st = ti99_state(c);
    const char *path = a.s(0);
    CartImg *img = cart_img();
    if (!img->rom) { snprintf(o.msg, o.msglen, "No memory for the cartridge image (2 MB)"); return OPE_FAILED; }
    int r = ext_is(path, ".rpk") ? load_rpk(c, img, path, o.msg, o.msglen)
          : ext_is(path, ".m99") ? load_m99(c, img, path, o.msg, o.msglen)
          : load_bin(c, img, path, o.msg, o.msglen);
    if (!r) r = cart_install(c, img, base_name(path), o.msg, o.msglen);
    cart_img_free(img);
    if (r) {
        st->cart = false;
        st->cart_name[0] = 0;
        return OPE_FAILED;
    }
    st->cart = true;
    fs_short_name(st->cart_name, sizeof(st->cart_name), base_name(path));
    return boot_cold_reset(c, o.msg, o.msglen) ? OPE_FAILED : OPE_OK;
}
static int op_cart_remove(CoreCtx *c, const OpArgs &, OpOut &o)
{
    Ti99State *st = ti99_state(c);
    cart_clear(c);
    st->cart = false;
    st->cart_name[0] = 0;
    return boot_cold_reset(c, o.msg, o.msglen) ? OPE_FAILED : OPE_OK;
}

// ---- the service (every 10 ms, also while the menu is open): a sector request, the ring, the recorder, the disks' sync after a second of quiet ----
static int op_service(CoreCtx *c, const OpArgs &, OpOut &o)
{
    Ti99State *st = ti99_state(c);
    bool any = false;
    for (int i = 0; i < NDRIVES; i++) any |= st->d[i].mounted;
    if (any && disk_service(c, st)) o.more = true;
    tape_fill(c, st);
    rec_service(c, st);
    uint32_t now = c->io->now_ms();
    for (int i = 0; i < NDRIVES; i++)
        if (st->d[i].dirty && now - st->d[i].last_ms >= 1000) disk_sync(c, st->d[i]);
    c->io->wr(TI99_WBHI, 0);
    c->io->wr(TI99_WBADD, 0);
    return OPE_OK;
}

static int ti99_media_flush(CoreCtx *c, char *, int) { disk_sync_all(c, ti99_state(c)); return 0; }
static bool ti99_media_pending(CoreCtx *c)
{
    Ti99State *st = ti99_state(c);
    for (int i = 0; i < NDRIVES; i++) if (st->d[i].dirty) return true;
    return false;
}

static const char *dsk_name(CoreCtx *c, int i) { Ti99Disk &d = ti99_state(c)->d[i]; return d.mounted ? d.name : 0; }
static const char *dsk1_name(CoreCtx *c) { return dsk_name(c, 0); }
static const char *dsk2_name(CoreCtx *c) { return dsk_name(c, 1); }
static const char *dsk3_name(CoreCtx *c) { return dsk_name(c, 2); }
static const char *tape_name(CoreCtx *c) { Ti99Tape &t = ti99_state(c)->tape; return t.loaded ? t.name : 0; }
static const char *cart_name(CoreCtx *c) { Ti99State *st = ti99_state(c); return st->cart ? st->cart_name : 0; }
static const char *disk_suggest(CoreCtx *) { return "blank"; }
static const char *tape_suggest(CoreCtx *) { return "ti99tape"; }

// T180 D2, D5: DSK1-3 and the tape for the stored mounts and the media sets
static const char *const slot_names[] = { "DSK1", "DSK2", "DSK3", "Tape" };
static const char *slot_spec(CoreCtx *c, int i)
{
    Ti99State *st = ti99_state(c);
    const char *p = i < NDRIVES ? (st->d[i].mounted ? st->d[i].path : "") : (st->tape.loaded ? st->tape.path : "");
    return p[0] ? p : 0;
}
static int slot_mount(CoreCtx *c, int i, const char *spec, char *msg, int msglen)
{
    return i < NDRIVES ? disk_mount(c, i, spec, msg, msglen) : tape_insert(c, spec, msg, msglen);
}
static int slot_eject(CoreCtx *c, int i, char *, int)
{
    if (i < NDRIVES) return disk_eject(c, i);
    tape_eject(c);
    return 0;
}
static const MountSlots mount_slots = { 4, slot_names, slot_spec, slot_mount, slot_eject };

static const ArgSpec drive_arg[] = { ARG_INT("drive", 0, 2) };
static const ArgSpec mount_args[] = { ARG_PATH("path"), ARG_INT("drive", 0, 2), ARG_INT("boot", 0, 1) };
static const ArgSpec name_arg[] = { ARG_STRING("name", 255) };
static const ArgSpec insert_args[] = { ARG_PATH("path") };
static const ArgSpec cart_args[] = { ARG_PATH("path") };

static const OpBind drive0[] = { B_INT("drive", 0) }, drive1[] = { B_INT("drive", 1) }, drive2[] = { B_INT("drive", 2) };
static const OpBind mount0[] = { B_FILE("path"), B_INT("drive", 0), B_INT("boot", 0) }, mount1[] = { B_FILE("path"), B_INT("drive", 1), B_INT("boot", 0) },
                    mount2[] = { B_FILE("path"), B_INT("drive", 2), B_INT("boot", 0) }, mount0b[] = { B_FILE("path"), B_INT("drive", 0), B_INT("boot", 1) };
static const OpBind file_only[] = { B_FILE("path") };
static const OpBind name_text[] = { B_TEXT("name") };

static const Task tasks[] = {
    { "Reset", "machine.cold_reset", 0, 0, true },
    { "Reload ROMs, reset", "machine.reload_roms", 0, 0, true },
    { "Tape: Rewind", "ti99.tape_rewind", 0, 0, false },
    { "Tape: Eject", "ti99.tape_eject", 0, 0, false },
    { "Tape: Save recording", "ti99.tape_save", name_text, 1, false, "Name of the tape file", "ti99.tape.suggest" },
    { "Eject DSK1", "ti99.eject", drive0, 1, false },
    { "Eject DSK2", "ti99.eject", drive1, 1, false },
    { "Eject DSK3", "ti99.eject", drive2, 1, false },
    { "Create blank TI disk", "ti99.new_disk", name_text, 1, false, "Name of the new DSK", "ti99.disk.suggest", true },
    { "Remove cartridge", "ti99.cart_remove", 0, 0, true },
};

static const FileAction disk_actions[] = {
    { "Mount DSK1", "ti99.mount", mount0, 3, false },
    { "Mount DSK1 and reset", "ti99.mount", mount0b, 3, true },
    { "Mount DSK2", "ti99.mount", mount1, 3, false },
    { "Mount DSK3", "ti99.mount", mount2, 3, false },
};
// OLD CS1 asks for PLAY: the deck runs while the TI's motor is on, so inserting is all
static const FileAction tape_actions[] = { { "Insert tape (CS1)", "ti99.tape_insert", file_only, 1, true } };
static const FileAction cart_actions[] = { { "Insert cartridge and reset", "ti99.cart", file_only, 1, true } };
static const FileType filetypes[] = {
    { ".dsk", disk_actions, 4 }, { ".tap", tape_actions, 1 }, { ".wav", tape_actions, 1 }, { ".bin", cart_actions, 1 }, { ".rpk", cart_actions, 1 },
    { ".m99", cart_actions, 1 },
};

static const MediaSlot media[] = {
    { "DSK1", "ti99.dsk1.image", "ti99.eject", drive0, 1, 0, ".dsk", "Mount DSK1", "Create blank TI disk" },
    { "DSK2", "ti99.dsk2.image", "ti99.eject", drive1, 1, 0, ".dsk", "Mount DSK2", "Create blank TI disk" },
    { "DSK3", "ti99.dsk3.image", "ti99.eject", drive2, 1, 0, ".dsk", "Mount DSK3", "Create blank TI disk" },
    { "Tape", "ti99.tape.image", "ti99.tape_eject", 0, 0, 0, ".tap,.wav", "Insert tape (CS1)", "Tape: Save recording", "Tape: Rewind,Tape: Save recording" },
    { "Cartridge", "ti99.cart.image", "ti99.cart_remove", 0, 0, 0, ".bin,.rpk,.m99", "Insert cartridge and reset", 0, 0, true },
};

// Three disk drives and a cassette recorder; no SIO, no IEC, no C64 cartridge port: a library of another machine's media is refused here.
static const char *const caps[] = { "floppy", "tape" };

// ---- control ------------------------------------------------------------------------------------------------------------------------------------
static int ti99_init(CoreCtx *c, char *, int)
{
    disk_sync_all(c, ti99_state(c));          // what the controller wrote is on the medium before the machine starts over
    c->io->mode_reset(true);
    static bool cart_ddr_cleared;
    if (!cart_ddr_cleared && !ti99_state(c)->cart) { cart_clear(c); cart_ddr_cleared = true; }   // DDR2 holds anything at power-up: no false cartridge header
    return 0;
}
static int ti99_release(CoreCtx *c, char *, int)
{
    c->io->mode_reset(false);
    return 0;
}

static const MemMap ti99_mem = { 0, 0, false, "The TI-99/4A core has no memory the application reaches (the aperture holds the console ROM and the GROMs from the stick, no RAM of the machine)" };

static void ti99_register(OpRegistry &r)
{
    r.contributor("ti99");
    MEM_OPS(r, ti99_mem, 0xFFFF);
    r.add_op("ti99.put_hb", rom_arg, 1, op_put_hb);
    r.add_op("ti99.put_lb", rom_arg, 1, op_put_lb);
    r.add_op("ti99.put_grom0", rom_arg, 1, op_put_grom0);
    r.add_op("ti99.put_grom1", rom_arg, 1, op_put_grom1);
    r.add_op("ti99.put_grom2", rom_arg, 1, op_put_grom2);
    r.add_op("ti99.put_dsr0", rom_arg, 1, op_put_dsr0);
    r.add_op("ti99.put_dsr1", rom_arg, 1, op_put_dsr1);
    r.add_op("ti99.mount", mount_args, 3, op_mount);
    r.add_op("ti99.eject", drive_arg, 1, op_eject);
    r.add_op("ti99.new_disk", name_arg, 1, op_new_disk);
    r.add_op("ti99.tape_insert", insert_args, 1, op_tape_insert);
    r.add_op("ti99.tape_rewind", 0, 0, op_tape_rewind);
    r.add_op("ti99.tape_eject", 0, 0, op_tape_eject);
    r.add_op("ti99.tape_save", name_arg, 1, op_tape_save);
    r.add_op("ti99.cart", cart_args, 1, op_cart);
    r.add_op("ti99.cart_remove", 0, 0, op_cart_remove);
    r.add_op("ti99.service", 0, 0, op_service);
    r.add_state("ti99.dsk1.image", dsk1_name);
    r.add_state("ti99.dsk2.image", dsk2_name);
    r.add_state("ti99.dsk3.image", dsk3_name);
    r.add_state("ti99.tape.image", tape_name);
    r.add_state("ti99.cart.image", cart_name);
    r.add_state("ti99.disk.suggest", disk_suggest);
    r.add_state("ti99.tape.suggest", tape_suggest);
}

// T162 D3: the state block of the bug report. Side-effect-free reads only. 0B0-0B9 are the diagnostic probes (CPU PC, ST, WP, GROM address, VDP address).
static const ReportReg report_regs[] = {
    { "CTRL (b0 reset, b1 halt)", TI99_CTRL, 1 }, { "CFG", TI99_CFG, 1 }, { "STATUS (b0 in reset, b1 held)", TI99_STATUS, 1 },
    { "FRAMES", TI99_FRAMES, 2 }, { "FB_LATEST", TI99_FB_LATEST, 1 }, { "FRAME_SEQ", TI99_FRAME_SEQ, 1 }, { "FB_OVERRUNS", TI99_FB_OVERRUNS, 2 },
    { "CPU PC", TI99_CPU_PC, 2 }, { "CPU ST", TI99_CPU_ST, 2 }, { "CPU WP", TI99_CPU_WP, 2 }, { "GROM address", TI99_GROM_ADDR, 2 }, { "VDP address", TI99_VDP_ADDR, 2 },
};

extern const CoreDesc ti99_desc;
const CoreDesc ti99_desc = {
    { 'T', 'I', '9', '9' },
    "TI-99/4A",
    "TI-99/4A",
    "TI-99/4A",
    "ti99",
    "TI-99/4A Settings",
    1,
    roms, 7,
    settings, 4,
    tasks, (int)(sizeof(tasks) / sizeof(tasks[0])),
    filetypes, (int)(sizeof(filetypes) / sizeof(filetypes[0])),   // .dsk (DSK1-3), .tap / .wav (CS1), .bin / .rpk / .m99 (cartridges)
    media, (int)(sizeof(media) / sizeof(media[0])),
    // 280 x 240 shown 3 x 3 (840 x 720, the generic application allows 1..3; the Scale setting of the video service fits or fills the screen from there),
    // centred on 1920 x 1080; the buffers are the core's reset values of FB_BASE / FB_STRIDE
    { 280, 240, 3, 540, 180, TI99_FB_ADDR, TI99_FB_STRIDE_BYTES, 4, TI99_FB_LATEST, TI99_FRAME_SEQ, TI99_FB_BASE, TI99_FB_STRIDE },
    { TI99_STATUS, TI99_ST_HELD, 200 },
    ti99_init, ti99_release, 0, 20,
    "ti99.service", 10, true,                  // the disk controller's sector requests, the tape's ring and recorder
    0, 0,
    ti99_register,
    caps, 2,                                   // floppy, tape
    false, false, 0, 0, 0, 0, 0, 0, 0,
    0,                                         // type script
    0,                                         // run
    0,                                         // memory size
    0, 0, 0, 0,                                // cold_start, id_feat_reg, id_feat_mask, id_feat_val
    0, 0,                                      // menu_rec, menu_rec_n
    0,                                         // core_id
    report_regs, (int)(sizeof(report_regs) / sizeof(report_regs[0])),
    0, false, 0, 0, false,                     // rawkeys, own_volume, pad, live_ms, menu_first
    ti99_media_flush, ti99_media_pending,      // T180 D4: the disks' writes are synced
    &mount_slots,                              // T180 D2, D5: DSK1, DSK2, DSK3, Tape
    &hk_typing,                                // the default hotkey map (hk_defaults.h): C= + CTRL, CTRL is a TI typing key (T280 D5)
    0, false, 0,                               // alt_video, no_tone, rom_key
    0,                                         // machine_info
};
