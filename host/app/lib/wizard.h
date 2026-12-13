// The setup wizard's pure parts (T294): the flow file (D3), one item read from a core's .cfg (the picture step's value in force), the core folders (folder
// step), the cores of every medium. No LVGL, no FreeRTOS: the files come through FoFs (fileops.h), the cores through CmFs (coremaint.h). host_core_wiz.cc runs
// the pages; tests/hostapp/test_wizard.cc runs this.
#ifndef HOST_WIZARD_H
#define HOST_WIZARD_H

#include <stdint.h>
#include "fileops.h"
#include "coremaint.h"

// ---- the flow (D3, D4) -------------------------------------------------------------------------------------------------------------------
#define WZ_FLOW_PATH "/Flash/trx/wizardFlow.toml"   // replaces the built-in flow when it is there (the host's own folder, beside host.cfg)
#define WZ_FLOW_MAX 8192                            // the file is read whole (8192 bytes at most); a longer one does not parse
#define WZ_STEPS 12
#define WZ_LINES 12                                 // the text lines of one page
#define WZ_LINE 120                                 // the characters of one line
#define WZ_POOL 4096

enum WzType { WZT_INFO = 0, WZT_PICTURE, WZT_FOLDERS, WZT_ROMS };

struct WzStep {
    uint8_t type;                                   // WzType
    const char *title;                              // the page title after "Setup n/N - "
    const char *text;                               // the lines, joined by '\n' ("" none)
    const char *rows;                               // an info step: its rows, joined by '\n', each "left | right" (the page's two columns; "" none)
    const char *setting, *value;                    // the picture step: the core setting it offers and the value it writes
    const char *yes, *no;                           // the picture step and the folder step: their two choices (yes acts, no leaves everything as it is)
};

struct WzFlow {
    int n;
    WzStep step[WZ_STEPS];
    char pool[WZ_POOL];
    int used;
};

// Reads a flow: [[step]] tables with type, title, text (an array of strings, a line each), rows (the same, one row each), the picture step's setting, value,
// yes, no and the folder step's yes, no. Keys it does not know are skipped; a UTF-8 byte order mark is skipped. text and rows hold at most WZ_LINES lines of
// WZ_LINE characters (a "\n" escape starts a line too); every other key one string of one line; a step one type. False and why ("line 7: type \"x\" is not a
// step") when the file does not parse or a step is incomplete; *out is then empty.
bool wz_flow_parse(const char *text, int len, WzFlow *out, char *why, int whylen);
// The built-in flow (host/app/wizardFlow.toml, compiled in as wizflow_default.inc).
void wz_flow_default(WzFlow *out);
// The flow file through `load` (WZ_FLOW_PATH: its length, -1 when there is none, -2 when it is there but cannot be read; at most cap bytes): WZF_FILE its steps
// are in *out; WZF_NONE no file; WZF_BROKEN it cannot be read (second review nit 8), does not parse or is longer than WZ_FLOW_MAX (why says so); WZF_NOMEM no
// buffer to read it. Not WZF_FILE: *out is empty, the caller runs the built-in flow.
// The read buffer exists only for the call.
enum { WZF_NONE = 0, WZF_FILE, WZF_BROKEN, WZF_NOMEM };
int wz_flow_read(int (*load)(char *buf, int cap), WzFlow *out, char *why, int whylen);

// ---- a core's .cfg (the picture step reads the value in force; the wizard never writes a core's .cfg, D7) -------------------------------------------
// The value of `key` in [store] of the text (keys and stores compared as the core's reader does: case-blind, outer spaces ignored). False when it is not there.
bool wz_cfg_get(const char *in, int n, const char *store, const char *key, char *out, int cap);

#define WZ_CFG_MAX 16384                            // the core application reads a .cfg of at most this many bytes (settings.cc)

// The value the core's .cfg holds for key in [store]; false when the file or the item is not there.
bool wz_cfg_read(FoFs &fs, const char *cor_path, const char *store, const char *key, char *out, int cap);

// ---- the core folders (folder step) ------------------------------------------------------------------------------------------------------
// True when the core folder of the .cor or one of roms/, saves/, configs/ is not there (corefolder.cc's layout).
bool wz_folder_missing(FoFs &fs, const char *cor_path);
// Makes what is missing of them (what exists stays). False and the first path that could not be made in `failed`.
bool wz_folder_make(FoFs &fs, const char *cor_path, char *failed, int fcap);

// ---- the cores (every medium's cores/, as cm_scan reads them) --------------------------------------------------------------------------------
#define WZ_CORES CM_CORES
struct WzCore {
    char medium[12];                                // "SD"
    char file[56];                                  // "c128.cor"
};
// The .cor files of every medium's cores/ folder but the flash's, in listing order; at most max. *found (when given): how many there are. The listing buffer is
// on the heap for the call (0 cores when it cannot be had).
int wz_cores(CmFs &fs, WzCore *out, int max, int *found);
// "/<medium>/cores/<file>"
void wz_core_path(const WzCore &c, char *out, int cap);

#endif
