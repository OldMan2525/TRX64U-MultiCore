# 13. Full firmwares (.cfw)

## 13.1 General

13.1.1 A `.cfw` or `.ue2` is a complete firmware: bitstream and application. It is not a core. When the host starts it, the host is
replaced until the next power cycle.

13.1.2 The firmware files of the vendors are not part of this release. The host recognises the files on the list in 9.4.3.

## 13.2 Use a .cfw or .ue2

13.2.1 Copy the file to a medium. Any folder works.

13.2.2 Add it to the boot menu: **F3**, select the file, press **A** (5.4). The entry shows the badge `ready`. A file that the host refuses
shows `unusable`, and the File Browser says why (5.4.5). The entry can be the default (6.2).

13.2.3 To start it once without an entry: select the file in the File Browser and press **S** (5.5).

13.2.4 Select the entry in the boot menu. Press **RETURN**. The host asks `Start full firmware?` and says `<name> replaces the host. The way
back is to switch the power off and on.` **RETURN** starts. Any other key cancels (4.5.2).

13.2.5 A start at power-on (`Auto` or `Last`) asks nothing (4.7).

13.2.6 The host checks the file. It keeps the bitstream as one file, `/Flash/legacy/fullcore.bit`, with a stamp `fullcore.stm` that names the firmware it holds. A core whose stamp names it is used as it is.
Any other file is read once and copied into `fullcore.bit` and `fullcore.app`; the stamp is written last. A file that was never checked (started once from the File Browser, not added to the menu) is checked against its SHA-256 while it is read; an added entry is not hashed again. When the stamp names the firmware, the host reads nothing from the SD card and nothing back from the flash: it checks that both files in the flash have the recorded lengths and are one run of flash clusters (4.5.3), then starts by the power cycle (4.5.6).

13.2.7 To return to the host, switch the power off and on.

> **WARNING** With `Protect Flash from updates` on (8.5), the host locks the first 4 MiB of the flash before its own handover. A start by the power cycle (4.5.6) does not get the lock, because the boot ROM does not set it. A partial core does not get it either. The updater of
> the firmware cannot then overwrite the host. With the setting off, the updater of the firmware can replace the host. If the lock cannot be set, nothing starts: `the flash could not be protected (...); nothing was started`. The way back is in
> chapter 14.

## 13.3 Refusals

13.3.1 The host refuses a firmware image without a bitstream for the XC7A50T, a damaged image, a full flash drive area or a fragmented flash file. The note line or the
start screen names the reason (4.5.5). Nothing is loaded.

## 13.4 The logo

13.4.1 A `.cfw` or `.ue2` gets a small logo in the menu. The host takes the built-in logo that fits the design name in the file. Optional:
a file `<name>.icon` beside the firmware file replaces it (`<name>` is the name of the firmware file without its extension; 32 x 32 pixels,
RGB565, exactly 2048 bytes). A file of any other size is ignored. The host reads it when it adds the entry or checks it: press **R** in the
boot menu to see a new one (4.4.2).

## 13.5 Package a .cfw or .ue2 as a .cor

13.5.1 **P** in the File Browser makes a `.cor` from the firmware file. The function, its checks and its refusals are in 9.5.

13.5.2 The `.cor` is written to `<medium>/cores/<name>.cor`. The badge in the boot menu is `foreign` (4.3). It starts like any large core,
without the question of 13.2.4.

13.5.3 A `.cor` made this way is for your own board. Do not hand it on.

## 13.6 A new official firmware comes out

13.6.1 Commodore publishes its firmware as a `.ue2`, Gideon as a `.ue2` or a `.cfw`. A `.cfw` is the same image as the `.ue2` with a short
pre-header that names it. The host takes both. MultiCore stays installed: you do not need to flash the new firmware to run it.

13.6.2 There are three ways. Each one keeps the entries you have, so several firmware versions stay in the boot menu side by side.

| Way | Steps | Result |
|---|---|---|
| A. Add the file | Copy the file to the SD card or a stick. **F3**, select the file, **A** (13.2). | A boot menu entry with the badge `ready`. **RETURN** starts it (13.2.4); the next power cycle brings the host back |
| B. Package the file | **F3**, select the file, **P** (9.5). | A large `.cor` in `<medium>/cores/` with the badge `foreign`. It starts like a core, without the question of 13.2.4 |
| C. Flash it, then install MultiCore again | Start the entry of the old firmware, run the updater of the new file there, then install MultiCore again (chapter 2) | The installer keeps the new firmware as a `.cor` with the badge `backup`, named after vendor and version, for example `commodore-120.cor` (2.4.4) |

13.6.3 To start the new firmware at power-up, make its entry the auto entry: **F5**, select it, **A** (6.2). With the boot behaviour `Auto` (4.7) the
host menu does not show.

13.6.4 Way C needs `Protect Flash from updates` off (8.5): with it on, the updater of the firmware cannot write the host area.

13.6.5 Ways A and B do not write the ESP32 (the WiFi chip). If the new firmware brings a new ESP32 firmware, write it with
**F8** > `Inspect .cfw/.ue2 for ESP32` (8.6): pick the file, check the version on the result page, **U** writes it.

13.6.6 Restore (**R**, 9.4) takes only the files on the host's list of official firmware (9.4.3). A new release is on that list only after a
host update; until then **R** refuses it with `This file is not on the list of official firmware.` Ways A and B work without the list.
