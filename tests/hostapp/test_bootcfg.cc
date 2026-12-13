// Host test of the boot app's menu file (coreapp/src/bootcfg.cc).
#include "bootcfg.h"
#include <stdio.h>
#include <string.h>

static int fails;
#define CHECK(c) do { if (!(c)) { printf("FAIL %s:%d %s\n", __FILE__, __LINE__, #c); fails++; } } while (0)

int main()
{
    BootCfg c;
    bootcfg_init(&c);
    CHECK(c.boot == BOOT_AUTO && c.def == -1 && c.n == 0 && !c.last_path[0] && !c.last_cfg[0]);   // T290 D8: a new install is Auto
    CHECK(bootcfg_add(&c, "TRX64 (C64)", "/SD/cores/trx64.cor", "aa", 1234));
    CHECK(c.def == 0);                                              // the first entry becomes the default
    CHECK(bootcfg_add(&c, "VIC-20", "/Usb1/vc20.cor", "bb"));
    CHECK(!bootcfg_add(&c, "bad|name", "/x.cor", "cc"));
    CHECK(bootcfg_add(&c, "VIC-20 PAL", "/Usb1/vc20.cor", "dd") && c.n == 2 && !strcmp(c.e[1].name, "VIC-20") && !strcmp(c.e[1].hash, "dd"));   // T198 D17: the name stays
    bootcfg_move(&c, 0, +1);
    CHECK(!strcmp(c.e[1].name, "TRX64 (C64)") && c.def == 1);       // the default follows its entry
    char buf[2048];
    int n = bootcfg_format(&c, buf, sizeof(buf));
    CHECK(n > 0);
    BootCfg d;
    bootcfg_parse(&d, buf);
    CHECK(d.n == 2 && d.def == 1 && d.boot == BOOT_AUTO && !strcmp(d.e[0].path, "/Usb1/vc20.cor") && !strcmp(d.e[1].hash, "aa") && d.e[1].size == 1234 && d.e[0].size == 0);
    bootcfg_remove(&d, 1);
    CHECK(d.n == 1 && d.def == 0);
    // T101 S10: mtime and header digest survive a round trip; an older line (3 or 4 fields) reads as "never checked"
    CHECK(bootcfg_add(&c, "Checked", "/Usb1/chk.cor", "ee", 777, 0x58C12345u, 0xDEADBEEFu));
    n = bootcfg_format(&c, buf, sizeof(buf));
    bootcfg_parse(&d, buf);
    CHECK(d.n == 3 && d.e[2].size == 777 && d.e[2].mtime == 0x58C12345u && d.e[2].hdr == 0xDEADBEEFu && d.e[1].mtime == 0 && d.e[1].hdr == 0);
    bootcfg_parse(&d, "core=/a.cor|A|aa|10\ncore=/b.cor|B|bb\ncore=/c.cor|C|cc|20|99|0000abcd\n");
    CHECK(d.n == 3 && d.e[0].size == 10 && d.e[0].mtime == 0 && d.e[1].size == 0 && d.e[1].mtime == 0 && d.e[2].mtime == 99 && d.e[2].hdr == 0xabcd);
    CHECK(bootcfg_add(&d, "A again", "/a.cor", "a2", 11, 5, 6) && d.n == 3 && d.e[0].mtime == 5 && d.e[0].hdr == 6 && strcmp(d.e[0].name, "A again"));
    bootcfg_parse(&d, "# x\r\ncountdown=99\r\ndefault=7\r\ncore=/a|b|c\r\ngarbage\r\ncore=nodelims\r\n");
    CHECK(d.boot == BOOT_AUTO && d.def == -1 && d.n == 1 && !strcmp(d.e[0].name, "b"));
    bootcfg_parse(&d, "");
    CHECK(d.n == 0 && d.boot == BOOT_AUTO);          // no direct= line either: the old default, Auto
    // T105: the picture survives a round trip, and nonsense in the file is not a mode
    {
        BootCfg v;
        bootcfg_init(&v);
        v.vid_sys = 1; v.vid_hdmi = 4;
        char txt[4096];
        CHECK(bootcfg_format(&v, txt, sizeof(txt)) > 0);
        CHECK(strstr(txt, "video=1,4\n") != 0 && v.vid_av == 1);   // T265 D9: the A/V port is on (RGB) unless the file says 0 or 2; RGB is not written
        BootCfg w;
        bootcfg_init(&w);
        bootcfg_parse(&w, txt);
        CHECK(w.vid_sys == 1 && w.vid_hdmi == 4 && w.vid_av == 1);
        v.vid_av = 0;
        CHECK(bootcfg_format(&v, txt, sizeof(txt)) > 0 && strstr(txt, "video=1,4,0") != 0);
        bootcfg_init(&w);
        bootcfg_parse(&w, txt);
        CHECK(w.vid_sys == 1 && w.vid_hdmi == 4 && w.vid_av == 0);
        v.vid_av = 2;                                              // T259 P5: S-Video round trip; the text reader finds it too, and an absent line reads RGB
        CHECK(bootcfg_format(&v, txt, sizeof(txt)) > 0 && strstr(txt, "video=1,4,2") != 0);
        bootcfg_init(&w);
        bootcfg_parse(&w, txt);
        CHECK(w.vid_sys == 1 && w.vid_hdmi == 4 && w.vid_av == 2 && bootcfg_text_av(txt) == 2);
        CHECK(bootcfg_text_av("countdown=5\nvideo=-1,-1,0\ncore=a|b|c\n") == 0 && bootcfg_text_av("countdown=5\n") == 1 && bootcfg_text_av("video=1,4\n") == 1);
        // T259 D32: the colour system is a fourth field, written only when it is not Auto (then the A/V field is written too); an older file and an unknown value read Auto
        v.vid_av = 1; v.vid_avcol = 1;
        CHECK(bootcfg_format(&v, txt, sizeof(txt)) > 0 && strstr(txt, "video=1,4,1,1\n") != 0);
        bootcfg_init(&w);
        bootcfg_parse(&w, txt);
        CHECK(w.vid_sys == 1 && w.vid_hdmi == 4 && w.vid_av == 1 && w.vid_avcol == 1 && bootcfg_text_av(txt) == 1);
        v.vid_av = 0; v.vid_avcol = 2;
        CHECK(bootcfg_format(&v, txt, sizeof(txt)) > 0 && strstr(txt, "video=1,4,0,2\n") != 0);
        bootcfg_init(&w);
        bootcfg_parse(&w, txt);
        CHECK(w.vid_av == 0 && w.vid_avcol == 2);
        v.vid_av = 2; v.vid_avcol = 0;
        CHECK(bootcfg_format(&v, txt, sizeof(txt)) > 0 && strstr(txt, "video=1,4,2\n") != 0);
        bootcfg_init(&w);
        bootcfg_parse(&w, "video=1,4,2,9\n");
        CHECK(w.vid_av == 2 && w.vid_avcol == 0);
        bootcfg_parse(&w, "video=1,4,2\n");
        CHECK(w.vid_av == 2 && w.vid_avcol == 0);
        bootcfg_init(&w);
        bootcfg_parse(&w, "video=1,4\n");                         // a file of an older host: no third field, RGB on
        CHECK(w.vid_hdmi == 4 && w.vid_av == 1);
        bootcfg_parse(&w, "video=-1,-1,7\n");                      // not 0: on
        CHECK(w.vid_sys == -1 && w.vid_av == 1);
        bootcfg_init(&w);
        bootcfg_parse(&w, "video=9,99\n");
        CHECK(w.vid_sys == -1 && w.vid_hdmi == -1);
        bootcfg_init(&w);
        bootcfg_parse(&w, "video=0\n");                            // a system without a resolution
        CHECK(w.vid_sys == 0 && w.vid_hdmi == -1);
    }

    // T104.1 5.5: the core application's boot-attempt counter is a key of this file; the host keeps it across its own saves and does not write it
    // when it is 0
    {
        BootCfg v;
        bootcfg_init(&v);
        CHECK(v.lib_attempt == 0);
        char txt[4096];
        CHECK(bootcfg_format(&v, txt, sizeof(txt)) > 0);
        CHECK(strstr(txt, "lib_attempt") == 0);
        v.lib_attempt = 1;
        CHECK(bootcfg_format(&v, txt, sizeof(txt)) > 0);
        CHECK(strstr(txt, "lib_attempt=1\n") != 0);
        BootCfg w;
        bootcfg_parse(&w, txt);
        CHECK(w.lib_attempt == 1);
        bootcfg_parse(&w, "lib_attempt=-4\n");
        CHECK(w.lib_attempt == 0);
        bootcfg_parse(&w, "lib_attempt=500\n");
        CHECK(w.lib_attempt == 99);
    }

    // T290 D8 S16: boot.cfg tells the behaviour by direct= alone; countdown= and autostart_s= are ignored, and boot= / last= lines in it are not read (they live in boot.state)
    {
        BootCfg o;
        bootcfg_parse(&o, "# TRX64 boot menu\ncountdown=7\nautostart_s=9\ndirect=1\ndefault=1\nvideo=1,2\n"
                          "core=/SD/cores/a.cor|Alpha|aa|10|99|0000abcd\ncore=/SD/cores/b.cor|Beta|bb|20|98|00001234\n");
        CHECK(o.boot == BOOT_AUTO && o.def == 1 && o.vid_sys == 1 && o.vid_hdmi == 2 && o.n == 2 && !o.last_path[0]);
        bootcfg_parse(&o, "countdown=5\ndirect=0\ndefault=0\n");
        CHECK(o.boot == BOOT_MENU);
        bootcfg_parse(&o, "countdown=0\ndirect=1\n");
        CHECK(o.boot == BOOT_AUTO);
        bootcfg_parse(&o, "direct=0\nboot=last\nlast=/SD/b.cor|x\n");                  // boot.cfg is not where boot= and last= live
        CHECK(o.boot == BOOT_MENU && !o.last_path[0]);
    }
    // T290 D8 S17: boot.cfg holds direct=1 for Auto and Last, direct=0 for Menu, countdown=0, no autostart_s, and neither boot= nor last=; boot.state holds those
    {
        BootCfg o, r;
        bootcfg_init(&o);
        char t1[4096], t2[4096];
        for (int b = 0; b < BOOT_BEHAVIOURS; b++) {
            CHECK(bootcfg_set_boot(&o, b) && bootcfg_format(&o, t1, sizeof(t1)) > 0);
            CHECK(strstr(t1, "countdown=0\n") && !strstr(t1, "autostart_s") && !strstr(t1, "boot=") && !strstr(t1, "last=") && strstr(t1, b == BOOT_MENU ? "direct=0\n" : "direct=1\n"));
            CHECK(bootstate_format(&o, t2, sizeof(t2), true) > 0 && !strcmp(t2, b == BOOT_AUTO ? "boot=auto\n" : b == BOOT_LAST ? "boot=last\n" : "boot=menu\n"));
            bootcfg_parse(&r, t1);
            CHECK(r.boot == (b == BOOT_MENU ? BOOT_MENU : BOOT_AUTO));              // without boot.state: Last reads as Auto (direct= knows no more)
            bootstate_apply(&r, t2);
            CHECK(r.boot == b);                                                         // with it: the behaviour as written
        }
        CHECK(!bootcfg_set_boot(&o, 3) && !bootcfg_set_boot(&o, -1) && o.boot == BOOT_MENU);
        CHECK(!strcmp(bootcfg_boot_name(BOOT_AUTO), "Auto") && !strcmp(bootcfg_boot_name(BOOT_LAST), "Last") && !strcmp(bootcfg_boot_name(BOOT_MENU), "Menu"));
        // boot.cfg -> boot.state -> back: Last and its record survive, and a rewrite of boot.cfg alone (a core application's) leaves them
        bootcfg_parse(&o, "direct=1\ndefault=1\nvideo=1,2\ncore=/SD/a.cor|Alpha|aa|10|99|0000abcd\ncore=/SD/b.cor|Beta|bb|20|98|00001234\n");
        bootstate_apply(&o, "boot=last\nlast=/SD/b.cor|nice\n");
        CHECK(o.boot == BOOT_LAST && !strcmp(o.last_path, "/SD/b.cor") && !strcmp(o.last_cfg, "nice") && bootcfg_last_index(&o) == 1);
        char st[BOOTSTATE_MAX];
        CHECK(bootstate_format(&o, st, sizeof(st), true) > 0 && !strcmp(st, "boot=last\nlast=/SD/b.cor|nice\n"));
        CHECK(bootstate_format(&o, t2, sizeof(t2), false) > 0 && !strstr(t2, "last="));
        CHECK(bootcfg_format(&o, t1, sizeof(t1)) > 0);
        bootcfg_parse(&r, t1);                                                          // the core application's round trip
        CHECK(bootcfg_format(&r, t2, sizeof(t2)) > 0 && !strcmp(t1, t2));
        bootstate_apply(&r, st);
        CHECK(r.boot == BOOT_LAST && bootcfg_last_index(&r) == 1 && !strcmp(r.last_cfg, "nice"));
        // boot.state against direct=: a state that contradicts it (a host from before changed the row) loses; the record is kept
        bootcfg_parse(&r, "direct=0\ncore=/SD/b.cor|Beta|bb\n");
        bootstate_apply(&r, "boot=last\nlast=/SD/b.cor|\n");
        CHECK(r.boot == BOOT_MENU && bootcfg_last_index(&r) == 0);
        bootcfg_parse(&r, "direct=1\n");
        bootstate_apply(&r, "boot=menu\n");
        CHECK(r.boot == BOOT_AUTO);
        bootstate_apply(&r, "boot=bogus\nlast=nobar\nlast=/a|a/b\n");        // nonsense changes nothing but a refused config name
        CHECK(r.boot == BOOT_AUTO && !r.last_cfg[0]);
        bootstate_apply(&r, "");
        CHECK(r.boot == BOOT_AUTO);
    }
    // T290 D8 S10, S12: the record of the core started last: only an entry's path, written only when it differs, a name that is not an entry is gone
    {
        BootCfg o;
        bootcfg_init(&o);
        CHECK(bootcfg_last_index(&o) == -1);                                             // nothing recorded: no core
        CHECK(bootcfg_add(&o, "A", "/SD/a.cor", "aa") && bootcfg_add(&o, "B", "/SD/b.cor", "bb"));
        char t1[1024];
        CHECK(bootstate_format(&o, t1, sizeof(t1), true) > 0 && !strstr(t1, "last="));  // no record: no line
        CHECK(bootcfg_set_last(&o, "/SD/b.cor", "x") && bootcfg_last_index(&o) == 1 && !strcmp(o.last_cfg, "x"));
        CHECK(!bootcfg_set_last(&o, "/SD/b.cor", "x"));                                  // the same record: nothing to write
        CHECK(bootcfg_set_last(&o, "/SD/b.cor", ""));                                    // the same core with no config is another record
        CHECK(bootstate_format(&o, t1, sizeof(t1), true) > 0 && strstr(t1, "last=/SD/b.cor|\n"));
        BootCfg r;
        bootcfg_parse(&r, "core=/SD/a.cor|A|aa\ncore=/SD/b.cor|B|bb\n");
        bootstate_apply(&r, t1);
        CHECK(bootcfg_last_index(&r) == 1 && !r.last_cfg[0]);                            // "no config" survives the file
        CHECK(!bootcfg_set_last(&o, "/SD/zzz.cor", "") && !bootcfg_set_last(&o, "", "") && !bootcfg_set_last(&o, "/a|b", "") && bootcfg_last_index(&o) == 1);   // not an entry, empty, '|'
        CHECK(bootcfg_set_last(&o, "/SD/a.cor", "@p.txp") && !strcmp(o.last_cfg, "@p.txp"));   // a patch is recorded as its name
        bootcfg_remove(&o, 0);                                                           // the recorded core leaves the menu: Last has no core
        CHECK(bootcfg_last_index(&o) == -1);
        bootcfg_parse(&r, "");
        bootstate_apply(&r, "last=/SD/c.cor|x\n");                                       // a record with no entries: no core
        CHECK(bootcfg_last_index(&r) == -1);
    }
    // T139: rename keeps order, default and every other field of the entry; refusals change nothing
    {
        BootCfg c;
        bootcfg_init(&c);
        CHECK(bootcfg_add(&c, "One", "/a.cor", "h1", 11, 22, 33) && bootcfg_add(&c, "Two", "/b.cor", "h2", 44, 55, 66) && bootcfg_add(&c, "Three", "/c.cor", "h3"));
        c.def = 1;
        CHECK(bootcfg_rename(&c, 1, "Two renamed"));
        CHECK(!strcmp(c.e[1].name, "Two renamed") && !strcmp(c.e[0].name, "One") && !strcmp(c.e[2].name, "Three") && c.def == 1 && c.n == 3);
        CHECK(!strcmp(c.e[1].path, "/b.cor") && !strcmp(c.e[1].hash, "h2") && c.e[1].size == 44 && c.e[1].mtime == 55 && c.e[1].hdr == 66);
        CHECK(!bootcfg_rename(&c, 1, "") && !bootcfg_rename(&c, 1, "   ") && !strcmp(c.e[1].name, "Two renamed"));
        CHECK(!bootcfg_rename(&c, 1, "a|b") && !bootcfg_rename(&c, 1, "a\nb") && !strcmp(c.e[1].name, "Two renamed"));
        CHECK(!bootcfg_rename(&c, 3, "x") && !bootcfg_rename(&c, -1, "x"));
        char n47[48], n48[49];
        memset(n47, 'x', 47); n47[47] = 0;
        memset(n48, 'y', 48); n48[48] = 0;
        CHECK(bootcfg_rename(&c, 0, n47) && !strcmp(c.e[0].name, n47));              // 47 characters fit
        CHECK(!bootcfg_rename(&c, 0, n48) && !strcmp(c.e[0].name, n47));             // 48 do not, and the entry keeps its name
        char txt[4096];
        CHECK(bootcfg_format(&c, txt, sizeof(txt)) > 0);
        BootCfg d;
        bootcfg_parse(&d, txt);                                                      // "read back": the file holds the new name
        CHECK(d.n == 3 && !strcmp(d.e[1].name, "Two renamed") && d.def == 1 && !strcmp(d.e[0].name, n47) && d.e[1].mtime == 55);
    }

    printf(fails ? "FAILED %d\n" : "test_bootcfg: all ok\n", fails);
    return fails != 0;
}
