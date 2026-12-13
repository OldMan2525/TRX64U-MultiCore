// The modules host_core.cc calls that live on the board or in the hardware's policy (hostvideo, flashlock, ftpstate), as the host tests see them: recorded calls
// instead of a picture, a flash chip and a settings store. Prototypes as in hostvideo.h, flashlock.h and ftpstate.h (no board headers here).
#include <stdio.h>
#include <string.h>

int stub_pic_calls, stub_pic_last = -2, stub_keep_calls, stub_protect = -1, stub_ftp = -1, stub_load_default_calls;
bool stub_pic_ok = true, stub_pending = false, stub_video_moves = false;
int stub_video_sys = -9, stub_video_hdmi = -9;

bool hv_user_set(int hdmi, char *why, int why_n)
{
    stub_pic_calls++;
    stub_pic_last = hdmi;
    if (!stub_pic_ok) {
        snprintf(why, why_n, "the screen does not name it");
        return false;
    }
    return true;
}

bool hv_keep(void)
{
    stub_keep_calls++;
    return stub_pending;
}

bool hv_load_default(int boot_sys, int boot_hdmi)
{
    stub_load_default_calls++;
    stub_video_sys = boot_sys;
    stub_video_hdmi = boot_hdmi;
    return stub_video_moves;
}

void flashprot_set(bool on) { stub_protect = on; }
void ftp_state_set(bool on) { stub_ftp = on; }

// hostvideo.h
#include "hostvideo.h"
#include <string>
#include <vector>
int stub_hv_init_calls, stub_hv_start_calls, stub_hv_tick_calls;
HvState stub_hv_state_data;
const HvState *hv_state(void) { return &stub_hv_state_data; }
void hv_init(const HostVideoIo *) { stub_hv_init_calls++; }
int stub_av_applied = -1;
int stub_avcol_applied = -1;
void hv_av_apply(int on, int col) { stub_av_applied = on; stub_avcol_applied = col; }
int stub_av_core_calls;
extern std::vector<std::string> stub_calls;
void hv_av_core(void) { stub_av_core_calls++; stub_calls.push_back("av_core"); }
void hv_start(bool, int *sys, int *hdmi) { stub_hv_start_calls++; *sys = 0; *hdmi = 1; }
HvEvent hv_tick(void) { stub_hv_tick_calls++; return HV_NONE; }

// ---- the start sequence's modules (coreboot.h, legacy.h, flashlock.h): call-recording fakes. core_jump / legacy_jump do not return on the board; here they throw StubJump. ----
#include "coreboot.h"
#include "legacy.h"
#include <string>
#include <vector>

std::vector<std::string> stub_calls;                 // what the sequence called, in order, with the arguments that matter
bool stub_stage_ok = true, stub_swap_ok = true, stub_lock_ok = true, stub_trusted_seen, stub_skip_seen;
int stub_stage_cb_abort = 0;                         // 1: the progress callback is called at the end of the stage and its answer is honoured (as the real stage does)

struct StubJump { };

bool core_stage(const char *, CorInfo *ci, const char **why, core_progress_t cb, void *ctx, const BootEntry *trusted, bool skip_checks)
{
    stub_calls.push_back(std::string("core_stage") + (skip_checks ? " skip" : "") + (trusted ? " trusted" : ""));
    memset(ci, 0, sizeof(*ci));
    if (cb && cb(STEP_VERIFY, 50, 0, ctx) && stub_stage_cb_abort) {
        *why = CORE_ABORTED;
        return false;
    }
    if (!stub_stage_ok) {
        *why = "cannot read the bundle";
        return false;
    }
    return true;
}

bool core_swap(const CorInfo *, const char **why, core_progress_t cb, void *)
{
    stub_calls.push_back(std::string("core_swap") + (cb ? " cb" : " nocb"));
    if (!stub_swap_ok) {
        *why = "the ICAP did not answer";
        return false;
    }
    return true;
}

std::string stub_start_config;                       // T198: what core_set_start_config last got
void core_set_start_config(const char *name) { stub_start_config = name ? name : ""; }

bool stub_start_safe;                                // T224 D2: what core_set_start_safe last got
void core_set_start_safe(bool on) { stub_start_safe = on; }

void core_jump(const CorInfo *)
{
    stub_calls.push_back("core_jump");
    throw StubJump();
}

bool stub_in_flash = false;                          // T297: what legacy_stage reports
std::string stub_patch_seen;                         // T271: the patch path legacy_stage got ("" = none)
int stub_cor_origin = 0;                             // T290: the manifest origin legacy_stage reports for a .cor (COR_ORIGIN_*)
bool legacy_stage(const char *path, LegacyPlan *p, const char **why, core_progress_t cb, void *ctx, bool verify, const char *patch)
{
    stub_patch_seen = patch ? patch : "";
    stub_calls.push_back(std::string("legacy_stage") + (verify ? " verify" : "") + (patch ? " patch" : ""));
    memset(p, 0, sizeof(*p));
    p->info.from_cor = !cfw_is_name(path);               // as cfw_probe sets it: a .cfw is no .cor; a .cor carries the manifest's origin
    p->info.cor_origin = p->info.from_cor ? stub_cor_origin : 0;
    p->in_flash = stub_in_flash;                          // T297: 1b (the core is in the flash: the application is not staged) or 1a
    p->app_in_ram = !stub_in_flash;
    p->ms_check = 4000;
    p->ms_read = 9000;
    p->ms_bit = 2500;
    p->ms_app = 1800;
    p->ms_total = stub_in_flash ? 4100 : 14000;
    p->free_run = 500;
    p->cluster = 4096;
    if (cb && cb(STEP_VERIFY, 50, 0, ctx) && stub_stage_cb_abort) {
        *why = CORE_ABORTED;
        return false;
    }
    if (!stub_stage_ok) {
        *why = "cannot read the firmware";
        return false;
    }
    return true;
}

int stub_bling_calls = 0;                              // T290 D4: a core start switches the keyboard LED chain on
void bling_led_enable(void) { stub_bling_calls++; }

// T290: the fast start. The arm and the one-shot are recorded; the one-shot does not return on the board when the power cycle goes out (here: stub_fast_cycle throws StubJump).
// The clear is counted, not recorded, so the sequences of the starts that never had a record stay as they were.
bool stub_fast_arm_ok = true, stub_fast_cycle = false;
int stub_fast_clear_calls = 0;
bool legacy_fast_arm(const LegacyPlan &, int kind, const char **why, core_progress_t, void *)
{
    stub_calls.push_back(kind == 1 ? "fast_arm persistent" : "fast_arm oneshot");
    *why = stub_fast_arm_ok ? "" : "stub: not armed";
    return stub_fast_arm_ok;
}
void legacy_fast_clear(void) { stub_fast_clear_calls++; }
bool stub_restage_ok = true;
bool legacy_restage_app(const char *, LegacyPlan *p, const char **why, core_progress_t, void *, const char *patch)
{
    stub_calls.push_back(std::string("restage") + (patch ? " patch" : ""));
    if (!stub_restage_ok) {
        *why = "stub: cannot read the application";
        return false;
    }
    p->app_in_ram = true;
    return true;
}
bool legacy_fast_failed(void) { return false; }
bool legacy_fast_oneshot(const LegacyPlan &, const char **why, core_progress_t, void *)
{
    stub_calls.push_back("fast_oneshot");
    if (stub_fast_cycle) {
        throw StubJump();
    }
    *why = "stub: no power cycle";
    return false;
}

void legacy_jump(const LegacyPlan *)
{
    stub_calls.push_back("legacy_jump");
    throw StubJump();
}

bool flashprot_before_handover(const char **msg)
{
    stub_calls.push_back("lock_flash");
    *msg = stub_lock_ok ? "" : "the status register did not take it";
    return stub_lock_ok;
}
