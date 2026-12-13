// T296: + and - page every list of the host by default; a view may give the keys another meaning (the boot menu editor moves an entry with them). No negative control: not a
// flash or persistence operation (T174 D5.4). The key map's own resolution (hc_resolve), the one page function behind the lists of the boot menu (hc_nav_act) and the legends' words.
#include <stdio.h>
#include <string.h>
#include "host_core_nav.h"
#include "host_core.h"
#include "keyboard.h"
#include "listwin.h"

static int g_fail, g_pass;
#define CHECK(c, ...) do { if (!(c)) { g_fail++; printf("FAIL line %d: %s  ", __LINE__, #c); printf(__VA_ARGS__); printf("\n"); } else g_pass++; } while (0)

static const char *name(int ctx, int act)
{
    static char b[4][16];
    static int i;
    i = (i + 1) & 3;
    hc_key_name(ctx, act, b[i], sizeof(b[i]));
    return b[i];
}

int main()
{
    // ---- the default: every list context takes + - Page Down Page Up as a page
    static const int lists[] = { HCX_MENU, HCX_BROWSE, HCX_BROWSE_PICK, HCX_BROWSE_INSPECT, HCX_SET, HCX_WIFI, HCX_PICMODES, HCX_CORES, HCX_CFG };
    for (unsigned i = 0; i < sizeof(lists) / sizeof(lists[0]); i++) {
        const int c = lists[i];
        CHECK(hc_ctx_is_list(c), "ctx %d is a list", c);
        CHECK(hc_resolve(c, '+') == HCA_LIST_PAGE_DOWN, "ctx %d: + pages down (got %d)", c, hc_resolve(c, '+'));
        CHECK(hc_resolve(c, '-') == HCA_LIST_PAGE_UP, "ctx %d: - pages up", c);
        CHECK(hc_resolve(c, KEY_PAGEDOWN) == HCA_LIST_PAGE_DOWN, "ctx %d: Page Down pages down", c);
        CHECK(hc_resolve(c, KEY_PAGEUP) == HCA_LIST_PAGE_UP, "ctx %d: Page Up pages up", c);
        CHECK(hc_act_in_ctx(c, HCA_LIST_PAGE_DOWN) && hc_act_in_ctx(c, HCA_LIST_PAGE_UP), "ctx %d: the intent is reachable", c);
        CHECK(!strcmp(name(c, HCA_LIST_PAGE_DOWN), "+") && !strcmp(name(c, HCA_LIST_PAGE_UP), "-"), "ctx %d legend names + and -", c);
    }
    CHECK(listwin_key('+') == 1 && listwin_key('-') == -1 && listwin_key('x') == 0, "listwin_key: the SDK's default keys");
    // ---- the published names stay: the four old per-view actions are aliases of the list actions
    CHECK(hc_act_by_name("menu.page_down") == HCA_LIST_PAGE_DOWN && hc_act_by_name("browse.page_down") == HCA_LIST_PAGE_DOWN, "page_down aliases");
    CHECK(hc_act_by_name("menu.page_up") == HCA_LIST_PAGE_UP && hc_act_by_name("browse.page_up") == HCA_LIST_PAGE_UP, "page_up aliases");
    CHECK(hc_act_by_name("list.page_down") == HCA_LIST_PAGE_DOWN && hc_act_by_name("list.page_up") == HCA_LIST_PAGE_UP, "list.* names");
    // ---- not lists: the questions and the colour test keep their keys
    static const int others[] = { HCX_CORES_ASK1, HCX_CORES_ASK2, HCX_BROWSE_ASK, HCX_COLORS, HCX_NET };
    for (unsigned i = 0; i < sizeof(others) / sizeof(others[0]); i++) {
        CHECK(!hc_ctx_is_list(others[i]) && hc_resolve(others[i], '+') != HCA_LIST_PAGE_DOWN, "ctx %d is no list", others[i]);
    }
    // ---- the override: the editor's + and - move an entry, Page Down / Page Up page; its legend names PGDN/PGUP (the editor's foot does not, T296 D3: hc_edit_foot returns the base foot)
    CHECK(hc_resolve(HCX_EDIT, '+') == HCA_ENTRY_MOVE_UP, "editor: + moves up");
    CHECK(hc_resolve(HCX_EDIT, '-') == HCA_ENTRY_MOVE_DOWN, "editor: - moves down");
    CHECK(hc_resolve(HCX_EDIT, KEY_PAGEDOWN) == HCA_LIST_PAGE_DOWN && hc_resolve(HCX_EDIT, KEY_PAGEUP) == HCA_LIST_PAGE_UP, "editor: Page Down / Page Up page");
    CHECK(!strcmp(name(HCX_EDIT, HCA_LIST_PAGE_DOWN), "PGDN") && !strcmp(name(HCX_EDIT, HCA_LIST_PAGE_UP), "PGUP"), "editor legend: %s/%s", name(HCX_EDIT, HCA_LIST_PAGE_DOWN), name(HCX_EDIT, HCA_LIST_PAGE_UP));
    char buf[200];
    CHECK(strstr(hc_foot_page(buf, sizeof(buf), "x", HCX_MENU), "+/- page") != 0, "menu foot: %s", buf);
    CHECK(strstr(hc_foot_page(buf, sizeof(buf), "x", HCX_CORES), "+/- page") != 0, "cores foot: %s", buf);

    // ---- one page function: the boot menu and the editor page as listwin_page does, and the two lists have their own window
    char text[2000] = "default=0\n";
    for (int i = 0; i < 20; i++) {
        char l[80];
        snprintf(l, sizeof(l), "core=/SD/cores/c%02d.cor|Core %02d||0|0|00000000\n", i, i);
        strcat(text, l);
    }
    hc_cfg_reset(text);
    hc_nav_geometry(5, 13, 1, 7);
    hc_nav_test_init();
    hc_nav_test_view(HCV_MENU, 0, 0);
    CHECK(hc_cfg().n == 20, "20 entries (%d)", hc_cfg().n);
    int sel = 0, first = 0;
    listwin_page(&sel, &first, 20, 5, 1);
    int r = hc_nav_act(HCX_MENU, HCA_LIST_PAGE_DOWN);
    CHECK(r != HCN_NONE && hc_nav().sel == sel && hc_nav().mfirst == first, "menu: + moved to %d window %d, listwin_page says %d / %d", hc_nav().sel, hc_nav().mfirst, sel, first);
    CHECK(hc_nav().sel > 0, "menu: the selection left row 0");
    for (int i = 0; i < 10; i++) {
        hc_nav_act(HCX_MENU, HCA_LIST_PAGE_DOWN);
    }
    CHECK(hc_nav().sel == 19, "menu: + reaches the last entry (%d)", hc_nav().sel);
    for (int i = 0; i < 10; i++) {
        hc_nav_act(HCX_MENU, HCA_LIST_PAGE_UP);
    }
    CHECK(hc_nav().sel == 0, "menu: - reaches the first entry (%d)", hc_nav().sel);
    hc_nav_test_view(HCV_EDIT, 0, 0);
    sel = 0; first = 0;
    listwin_page(&sel, &first, 20, 7, 1);
    r = hc_nav_act(HCX_EDIT, HCA_LIST_PAGE_DOWN);
    CHECK(r != HCN_NONE && hc_nav().sel == sel && hc_nav().efirst == first, "editor: Page Down moved to %d window %d, listwin_page(7 rows) says %d / %d", hc_nav().sel, hc_nav().efirst, sel, first);
    listwin_page(&sel, &first, 20, 7, -1);
    hc_nav_act(HCX_EDIT, HCA_LIST_PAGE_UP);
    CHECK(hc_nav().sel == sel && hc_nav().efirst == first && first == 0, "editor: Page Up back to window %d, selection %d (listwin_page says %d)", hc_nav().efirst, hc_nav().sel, sel);
    // the refill decision of hc_ui_input: a page that moves the editor's window is a refill (hc_nav_windows_moved), a cursor step inside the window is a restyle
    hc_nav_test_view(HCV_EDIT, 0, 0);
    {
        const HcWindows w0 = hc_nav_windows();
        hc_nav_act(HCX_EDIT, HCA_CURSOR_DOWN);
        CHECK(!hc_nav_windows_moved(w0), "editor: a cursor step inside the window moves no window");
        hc_nav_act(HCX_EDIT, HCA_LIST_PAGE_DOWN);
        CHECK(hc_nav().efirst > 0 && hc_nav_windows_moved(w0) && !hc_nav_window_follow(), "editor: Page Down moves efirst to %d: moved, and the follow has nothing left to do", hc_nav().efirst);
        const HcWindows w1 = hc_nav_windows();
        hc_nav_act(HCX_EDIT, HCA_LIST_PAGE_UP);
        CHECK(hc_nav_windows_moved(w1), "editor: Page Up moves the window back");
    }
    hc_nav_test_view(HCV_MENU, 0, 0);
    {
        const HcWindows w0 = hc_nav_windows();
        hc_nav_act(HCX_MENU, HCA_LIST_PAGE_DOWN);
        CHECK(hc_nav_windows_moved(w0), "menu: Page Down moves mfirst");
    }
    // the settings page shows all its rows: a page goes to the last / first
    hc_nav_set_ssel(0);
    CHECK(hc_nav_settings_act(HCA_LIST_PAGE_DOWN, 8) && hc_nav().ssel == 7, "settings: a page goes to the last row (%d)", hc_nav().ssel);
    CHECK(hc_nav_settings_act(HCA_LIST_PAGE_UP, 8) && hc_nav().ssel == 0, "settings: a page back goes to the first row (%d)", hc_nav().ssel);
    hc_nav_set_nsel(0);
    CHECK(hc_nav_wifi_act(HCA_LIST_PAGE_DOWN, 6) && hc_nav().nsel == 5, "wifi page: a page goes to the last row (%d)", hc_nav().nsel);
    printf("test_listpage: %d passed, %d failed\n", g_pass, g_fail);
    return g_fail ? 1 : 0;
}
