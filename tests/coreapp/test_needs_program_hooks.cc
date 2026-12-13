// T298 (docs/specs/T298-needs-program-hooks-core.md, S1-S8): a hooks core (CoreDesc::hooks_lib) that declares needs_program starts once its program slot holds a program. The slot's three
// calls and the operations that fill and empty it are the fixture's, as a library's are; the descriptor, the start, the configs and the operations are the real ones. S6: a core with its
// own code (no hooks library) sets program_loaded itself and the base leaves the flag alone.
#include <string>
#include <vector>
#include <unistd.h>
#include "hostos.h"
#include "check.h"
#include "fakes.h"
#include "boot.h"
#include "settings.h"
#include "ops_glue.h"
#include "mediamounts.h"

const CoreDesc *const core_table[] = { 0 };

static std::string g_slot[2];
static int g_holds, g_releases, g_spec_calls;
static int fx_init(CoreCtx *c, char *, int) { g_holds++; c->io->mode_reset(true); return 0; }
static int fx_release(CoreCtx *c, char *, int) { g_releases++; c->io->mode_reset(false); return 0; }
static const char *const names1[] = { "Cartridge" };
static const char *const names2[] = { "Cartridge", "Disk" };
static const char *fx_spec(CoreCtx *, int i) { g_spec_calls++; return g_slot[i].empty() ? 0 : g_slot[i].c_str(); }
static int fx_mount(CoreCtx *c, int i, const char *spec, char *, int) { g_slot[i] = spec; mount_notify(c, i); return 0; }
static int fx_eject(CoreCtx *c, int i, char *, int) { g_slot[i].clear(); mount_notify(c, i); return 0; }
static const MountSlots slots1 = { 1, names1, fx_spec, fx_mount, fx_eject };
static const MountSlots slots2 = { 2, names2, fx_spec, fx_mount, fx_eject };
static const MediaSlot media_cart[] = { { "Cartridge", "fx.cart", 0, 0, 0, 0, ".gb,.gbc", "Run", 0, 0 } };
static const MediaSlot media_other[] = { { "Disk", "fx.disk", 0, 0, 0, 0, ".dsk", "Mount", 0, 0 } };

static int op_run(CoreCtx *c, const OpArgs &a, OpOut &) { return fx_mount(c, 0, a.s(0), 0, 0); }       // the file action's operation: it fills the slot and tells the base
static int op_nop(CoreCtx *, const OpArgs &, OpOut &) { return 0; }
static int op_off(CoreCtx *c, const OpArgs &, OpOut &) { return fx_eject(c, 0, 0, 0); }
static const char *st_cart(CoreCtx *) { return 0; }
static const ArgSpec run_args[] = { ARG_PATH("path") };
static void contribute(OpRegistry &r)
{
    r.contributor("fx");
    r.add_op("fx.run", run_args, 1, op_run);
    r.add_op("fx.off", 0, 0, op_off);
    r.add_op("fx.nop", 0, 0, op_nop);
    r.add_state("fx.cart", st_cart);
    r.add_state("fx.disk", st_cart);
}

static CoreDesc make(bool hooks, bool needs, const MountSlots *ms, const MediaSlot *media)
{
    CoreDesc d;
    memset(&d, 0, sizeof(d));
    strcpy(d.id, "FXG_");
    d.cor_name = d.title = "Fixture";
    d.short_title = "FXG";
    d.folder = d.store = "fxg";
    d.init = fx_init;
    d.release = fx_release;
    d.reset_ms = 1;
    d.register_ops = contribute;
    d.mount_slots = ms;
    d.media = media;
    d.nmedia = 1;
    d.hooks_lib = hooks ? "fx" : 0;
    d.needs_program = needs ? "Choose a .gb file in Library (F3)" : 0;
    d.program_ext = needs ? ".gb" : 0;
    return d;
}

struct Ui : BootUi {
    void message(const char *, const char *, bool) { }
    void clear() { }
    void tick() { printf("FAIL boot_start waits for a ROM\n"); exit(1); }
};

struct Run {
    FakeFs &fs;
    FakeIo io;
    CoreDesc desc;
    Setting items[SETTINGS_MAX];
    CoreCtx c;
    Settings *st;
    Ui ui;
    Run(FakeFs &f, const CoreDesc &base) : fs(f)
    {
        memset(&c, 0, sizeof(c));
        const char *why = persist_extend(&base, &desc, items);
        CHECK(!why);
        c.desc = &desc;
        c.io = &io;
        c.fs = &fs;
        st = new Settings(desc.settings, desc.nsettings, desc.store, &fs, "/usb0/cores/fxg/fxg.cfg", 0);
        st->load();
        c.settings = st;
        snprintf(c.cfg_path, sizeof(c.cfg_path), "/usb0/cores/fxg/fxg.cfg");
        c.mount_changed = mounts_engine_changed;
        g_holds = g_releases = 0;
    }
    ~Run() { delete st; }
    BootResult boot() { return boot_start(&c, &ui); }
    int op(const char *name, const OpIn *in, int n, char *msg = 0, int msglen = 0)
    {
        OpResult res;
        int rc = ops_call(&c, name, in, n, &res);
        if (msg) snprintf(msg, msglen, "%s", res.msg);
        return rc;
    }
    int run_file(const char *path) { OpIn in = in_str("path", path); return op("fx.run", &in, 1); }
    int set(const char *key, const char *value)
    {
        OpIn in[2] = { in_str("key", key), in_str("value", value) };
        return op("settings.set", in, 2);
    }
    bool closable() const { return !(c.desc->needs_program && !c.program_loaded); }       // a COPY of MenuCtl::closable (menuctl.cc:344), not a call of it: no MenuCtl is built in this unit, so a change there is not seen here
};

// What fn prints to the console (stdout), for the one line S8 promises.
template <class F> static std::string console(F fn)
{
    fflush(stdout);
    int saved = dup(1);
    FILE *f = tmpfile();
    dup2(fileno(f), 1);
    fn();
    fflush(stdout);
    dup2(saved, 1);
    close(saved);
    std::string out;
    char buf[256];
    rewind(f);
    for (size_t n; (n = fread(buf, 1, sizeof(buf), f)) > 0;) {
        out.append(buf, n);
    }
    fclose(f);
    return out;
}

int main()
{
    setvbuf(stdout, 0, _IONBF, 0);
    char msg[240];
    const CoreDesc hooks = make(true, true, &slots1, media_cart);

    {   // S1, S2, S5: held, a program arrives by an operation, is ejected, comes again
        g_slot[0].clear();
        FakeFs fs;
        Run r(fs, hooks);
        CHECK_EQ(r.boot(), BOOT_WAITING_PROGRAM);
        CHECK(!r.c.program_loaded);
        CHECK(!r.c.started);
        CHECK(!r.closable());
        CHECK_STR(r.c.desc->needs_program, "Choose a .gb file in Library (F3)");           // the status text of the menu (MenuCtl::open_menu sets it from this member); no MenuCtl is built here
        CHECK_EQ(g_releases, 0);
        CHECK_EQ(r.run_file("/usb0/a.gb"), OPE_OK);
        CHECK(r.c.program_loaded);
        CHECK(r.c.started);
        CHECK(r.closable());
        CHECK_EQ(g_releases, 1);
        CHECK_EQ(r.op("machine.cold_reset", 0, 0), OPE_OK);                             // a reset is allowed now, and releases once more
        CHECK_EQ(g_releases, 2);
        int holds = g_holds;
        CHECK_EQ(r.op("fx.off", 0, 0), OPE_OK);
        CHECK(!r.c.program_loaded);
        CHECK(r.c.started);                                                             // as the NES's eject leaves it: held, not "not started"
        CHECK_EQ(g_holds - holds, 1);
        CHECK(!r.closable());
        CHECK(r.op("machine.cold_reset", 0, 0, msg, sizeof(msg)) != OPE_OK);            // need_program refuses
        CHECK_EQ(g_releases, 2);
        CHECK_EQ(r.run_file("/usb0/b.gb"), OPE_OK);
        CHECK(r.c.program_loaded);
        CHECK_EQ(g_releases, 3);
        CHECK_EQ(r.run_file("/usb0/c.gb"), OPE_OK);                                     // another program while one runs: the library's own business, no second start
        CHECK_EQ(g_releases, 3);
        printf("needs_program_hooks: S1 S2 S5 held, started by the mount, held again by the eject, started again\n");
    }
    {   // S3: a stored program starts the core running
        g_slot[0].clear();
        FakeFs fs;
        {
            Run a(fs, hooks);
            a.set(PERSIST_KEY, "Yes");
            CHECK_EQ(a.boot(), BOOT_WAITING_PROGRAM);
            CHECK_EQ(a.run_file("/usb0/a.gb"), OPE_OK);
            CHECK_EQ(g_releases, 1);
            CHECK(fs.text("/usb0/cores/fxg/fxg.cfg").find("Mount Cartridge=/usb0/a.gb") != std::string::npos);
        }
        g_slot[0].clear();                                                              // the library of a new run starts with an empty slot
        Run b(fs, hooks);
        CHECK_EQ(b.boot(), BOOT_RUNNING);
        CHECK(b.c.program_loaded);
        CHECK_EQ(g_releases, 1);
        CHECK_STR(g_slot[0].c_str(), "/usb0/a.gb");
        printf("needs_program_hooks: S3 a stored program starts the core once\n");
    }
    {   // S4: a config with a program resets into it, a config without one waits
        g_slot[0].clear();
        FakeFs fs;
        Run a(fs, hooks);
        a.set(PERSIST_KEY, "Yes");
        a.boot();
        OpIn empty = in_str("name", "Empty"), game = in_str("name", "Game");
        CHECK_EQ(a.op("config.save", &empty, 1, msg, sizeof(msg)), OPE_OK);
        CHECK_EQ(a.run_file("/usb0/a.gb"), OPE_OK);
        CHECK_EQ(a.op("config.save", &game, 1, msg, sizeof(msg)), OPE_OK);
        int holds = g_holds, rel = g_releases;
        CHECK_EQ(a.op("config.load", &empty, 1, msg, sizeof(msg)), OPE_OK);
        CHECK(!a.c.program_loaded);
        CHECK(strstr(msg, "no program") != 0);
        CHECK_EQ(g_releases - rel, 0);
        CHECK_EQ(g_holds - holds, 1);                                                   // the emptied slot holds the machine
        CHECK(!a.closable());
        rel = g_releases;
        CHECK_EQ(a.op("config.load", &game, 1, msg, sizeof(msg)), OPE_OK);
        CHECK(a.c.program_loaded);
        CHECK_STR(g_slot[0].c_str(), "/usb0/a.gb");
        CHECK_EQ(g_releases - rel, 1);                                                  // one reset, the config's
        CHECK(strstr(msg, "core reset") != 0);
        printf("needs_program_hooks: S4 a config with a program starts, one without waits\n");
    }
    {   // S6: a core with its own code sets the flag itself: a filled slot does not make it true
        g_slot[0] = "/usb0/a.gb";
        FakeFs fs;
        const CoreDesc own = make(false, true, &slots1, media_cart);
        Run r(fs, own);
        CHECK_EQ(r.boot(), BOOT_WAITING_PROGRAM);
        CHECK(!r.c.program_loaded);
        CHECK_EQ(r.run_file("/usb0/b.gb"), OPE_OK);
        CHECK(!r.c.program_loaded);
        CHECK_EQ(g_releases, 0);
        r.c.program_loaded = true;                                                      // the core's own doing (nes_run) ...
        CHECK_EQ(r.op("fx.off", 0, 0), OPE_OK);
        CHECK(r.c.program_loaded);                                                      // ... and the base does not take it back
        printf("needs_program_hooks: S6 a core with its own code keeps its flag\n");
    }
    {   // S7: a hooks core without needs_program is not asked about its slot
        g_slot[0].clear();
        FakeFs fs;
        const CoreDesc plain = make(true, false, &slots1, media_cart);
        Run r(fs, plain);
        CHECK_EQ(r.boot(), BOOT_RUNNING);
        int calls = g_spec_calls;
        CHECK_EQ(r.run_file("/usb0/a.gb"), OPE_OK);
        CHECK_EQ(r.op("fx.off", 0, 0), OPE_OK);
        CHECK_EQ(g_spec_calls, calls);
        CHECK(!r.c.program_loaded);
        CHECK_EQ(g_releases, 1);
        printf("needs_program_hooks: S7 no needs_program, no sync\n");
    }
    {   // M2: an operation on a task without the core lock (a direct key row on the menu task) does not call slot_spec or init; the next locked operation catches the change
        g_slot[0].clear();
        FakeFs fs;
        HostOs os;
        CoreLock lock(&os);
        Run r(fs, hooks);
        CHECK_EQ(r.boot(), BOOT_WAITING_PROGRAM);
        r.c.lock = &lock;
        int calls = g_spec_calls;
        CHECK_EQ(r.run_file("/usb0/a.gb"), OPE_OK);                                     // lock set, not held by this task
        CHECK_EQ(g_spec_calls, calls);
        CHECK(!r.c.program_loaded);
        CHECK_EQ(g_releases, 0);
        lock.lock();
        CHECK_EQ(r.op("fx.nop", 0, 0), OPE_OK);                                         // the next locked operation
        lock.unlock();
        CHECK(r.c.program_loaded);
        CHECK_EQ(g_releases, 1);
        printf("needs_program_hooks: M2 no slot call without the core lock, caught by the next locked operation\n");
    }
    {   // a restore or a config's mounts (media_restoring) do not pre-set the flag: a nested eject in a config load leaves it to the load
        g_slot[0] = "/usb0/a.gb";
        FakeFs fs;
        Run r(fs, hooks);
        r.c.started = true;
        r.c.media_restoring = true;
        program_sync(&r.c);
        CHECK(!r.c.program_loaded);
        CHECK_EQ(g_releases, 0);
        r.c.media_restoring = false;
        program_sync_flag(&r.c);
        CHECK(r.c.program_loaded);
        CHECK_EQ(g_releases, 0);
        printf("needs_program_hooks: the flag waits for the end of a restore\n");
    }
    {   // S8: several slots and none named by a media entry that takes the program type: held as before; one slot and no media entry for it: slot 0
        g_slot[0].clear();
        g_slot[1].clear();
        FakeFs fs;
        const CoreDesc lost = make(true, true, &slots2, media_other);
        Run r(fs, lost);
        std::string said = console([&] { CHECK_EQ(r.boot(), BOOT_WAITING_PROGRAM); });
        CHECK(said.find("needs_program: no [mount] slot takes .gb") != std::string::npos);
        said = console([&] { CHECK_EQ(r.run_file("/usb0/a.gb"), OPE_OK); });
        CHECK(said.find("no [mount] slot") == std::string::npos);                       // once
        {   // a hooks core with needs_program and no [mount] slots at all (hooks_bind removes an incomplete table): held, the same line
            FakeFs fs0;
            const CoreDesc none = make(true, true, 0, media_cart);
            Run z(fs0, none);
            said = console([&] { CHECK_EQ(z.boot(), BOOT_WAITING_PROGRAM); });
            CHECK(said.find("needs_program: no [mount] slot takes .gb") != std::string::npos);
            CHECK(!z.c.program_loaded);
        }
        CHECK(!r.c.program_loaded);
        CHECK_EQ(g_releases, 0);
        g_slot[0].clear();
        const CoreDesc two = make(true, true, &slots2, media_cart);                     // the media entry names slot 0 ...
        Run t(fs, two);
        CHECK_EQ(t.boot(), BOOT_WAITING_PROGRAM);
        g_slot[1] = "/usb0/x.dsk";                                                      // ... so a filled slot 1 is not the program
        CHECK_EQ(t.run_file("/usb0/a.gb"), OPE_OK);
        CHECK(t.c.program_loaded);
        CHECK_EQ(g_releases, 1);
        const CoreDesc one = make(true, true, &slots1, media_other);                    // one slot: it is the program's
        g_slot[0].clear();
        Run u(fs, one);
        CHECK_EQ(u.boot(), BOOT_WAITING_PROGRAM);
        CHECK_EQ(u.run_file("/usb0/a.gb"), OPE_OK);
        CHECK(u.c.program_loaded);
        printf("needs_program_hooks: S8 the program slot is the one the media entry names, or the only one\n");
    }
    DONE("needs_program_hooks");
}
