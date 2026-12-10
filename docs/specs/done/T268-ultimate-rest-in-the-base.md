# T268 — C64RE drives trx64u through the base's REST as it drives trx64g: the Ultimate's routes, uploads, the keys, the token for libraries

**Status:** DONE (2026-12-07, spec sweep: shipped in 0.3.0-rc3 and in use). Before: IN PROGRESS (2026-11-29): B1-B9 merged (#181, SDK 0.6.1); a fix of B2's `/v1/info` on `fw/rest-ident-json` (below); open: its PR, merge, SDK 0.6.2, the board test (U24 §5).
**Repo:** TRX64U-MultiCore — the base: `coreapp/src` (REST, the body path, the input route), `uicore` (the token check), the SDK's `api.md`. The client side and the
trx64u library are TRX64-Ultimate's (its spec U24, branch `u24-c64re`: T1-T4) and C64RE's (C1-C3).
**Number:** T268 (registry: the table in `TODO.md`).
**Origin:** Alex, 2026-11-28, after C64RE could not drive Wasteland on trx64u, translated: "Catch up on it, please. You may extend the SDK." The contract is
TRX64-Ultimate's spec U24 (`docs/specs/U24-c64re-on-trx64u.md`): §3 the routes row by row, §4 the parts, D1-D5 Alex's decisions.
**Depends on:** T104.1 (the REST adapter and its alias table, Q2), T192.1 (the token gate `uic_gate`, D19a), T228 R21 (trx64u does what TRX64-Ultimate's firmware
does), T239.3 (the SDK, `api.md`, `base_api`).
**Milestone:** M2.

Open (one line, as in the TODO table): Done 12-07: shipped in 0.3.0-rc3 and in use (spec sweep)

---

## §1 The problem

C64RE's `c64u` backend drives a C64 Ultimate through its REST (port 80) and the TRX64 runtime socket. Against trx64g every call works; against trx64u the base
answers 401 to every call (the token gate), `/v1/info` lacks the Ultimate's fields and `trx64`, `machine:input`, `drives`, `streams`, `machine:poweroff`,
`runners:run_crt` and `apps` are 404, a body above 1024 bytes is 413 and a chunked one 501, and the resets ask on the screen first (D19a). U24 §1 lists each with
the line it was read from.

- P1 the body path: uploads (PRG, CRT, disk images up to about 1 MB), chunked bodies, `multipart/form-data`.
- P2 identity and refusals in the Ultimate's shape (`/v1/info`, `/v1/version`, 403 for the password).
- P3 `machine:input` (keyboard, joystick, mouse).
- P4 the runners, P5 the drives, P6 the streams, P7 machine and apps.
- P8 the token for libraries (the monitor socket of trx64u checks `t=` with it).

## §2 Scenarios

U24 §3 (route by route) and §5 are the scenarios; each part names its bench in §5 here.

## §3 Decisions

- **D1 (U24 D2, Alex 2026-11-28):** the Ultimate-shaped routes go into the base as rows of the alias table, each naming an operation; what is core-specific
  is an operation of the core's library under a generic name (`crt.run`, `prg.load_reset`, `machine.power_off`), so the base's table names no core (T192 D24: no
  ledger exception; the coordinating session's answer of 2026-11-28, trx64u registers `crt.run`, U24 T3). An alias whose operation is not registered answers 501, as before.
- **D2 (U24 D4), recorded against T192.1 D19a.** Alex, 2026-11-28, to U24 §6 question 1 ("Does the token count as the person's consent?"): "A" - the option as
  asked: "(a) A token holder's Ultimate routes (`machine:reset`, `:reboot`) and a monitor connection with a valid token run unasked; `/v1/ops/...` and the menu
  keep asking." In the base: a request that carries the UI service's token runs the
  operation of an alias row (the Ultimate's routes: `machine:reset`, `:reboot`, and the rest of the table) without the question on the screen. `POST
  /v1/ops/<name>`, the JSON-RPC sockets and the menu keep asking (D19a unchanged there). Without a token (a build without the UI service's token) an alias of a
  destructive operation is refused as before. Scope (the coordinating session's answer of 2026-11-28, from Alex's D4): every row of the alias table, the
  Ultimate's routes added by this spec and `configs:reset_to_default` included, not only `machine:reset` and `:reboot`.
- **D3 (U24 D5):** mouse events, `multipart/form-data`, chunked bodies, `GET /v1/version`, the IEC and printer entries of `/v1/drives` from what the core has, and
  the image types d64/g64/d71/g71/d81 as far as the drive library takes them, as trx64g has them.

## §4 Out

Nothing of U24's base parts. The SDK release is made by the pipeline after the merge (Alex); the board test is U24 §5's.

## §5 Built

Filled in per part (B1-B9) as the commits land.

- **B1, the body path (2026-11-28):** `httpreq.h/.cc`: after the head the reader asks the application's plan (`HttpReq::plan`, the transport's
  `NetApp::body_plan`) where the body goes: the inline body (1024 bytes, now chunked too), a sink (`HttpSink`: a temp file of an upload), or nowhere (a request the
  gates refuse is answered without reading its body). Chunked bodies and `multipart/form-data` (the first part is the file, its `filename` the name, as trx64g's
  attachment writer) are decoded in the reader. `rest.cc`: `rest_body_plan`, the file sink over `RestTemp` (4 KB pieces; 413 above the free space before the body,
  507 and the file removed on a failed write), `RestAlias::body`/`ext`. `restsrv.cc`: `RestTemp` on the file manager's managed temp files (category `upload`).
  The host application has no plan: unchanged (`tests/hostapp` `test_webnet` 132 checks). Bench: `tests/coreapp` unit `httpbody` (228 checks), `rest` (1022).
- **B2, identity and refusals (2026-11-28):** `netsvc.cc` builds the members the UDP ident reply and `/v1/info` share once (`ident_common`); `/v1/info` adds
  `product` (bare), `firmware_version`, `git_commit_hash`, `fpga_version`, `core_version`, `hostname`, `ethernet_mac`/`wifi_mac` (first of each kind with an address),
  `trx64` (with `rpc` when a runtime port is announced) and `errors` through `RestHooks::ident`. `GET /v1/version` answers `{"version":"0.1","errors":[]}`. A wrong
  or missing `X-Password` is 403 `{"errors":["Forbidden."]}` (trx64g); the token's 401 carries `errors` beside `msg`. A request the gates refuse is answered
  without reading its body. The comments that said `/v1/info` does not report `rpc` (`svctab.h`, `api.md` 4.8.15.2) follow. Bench: `rest` (1062 checks).
- **B4, runners (2026-11-28):** `runners:run_prg` -> `prg.run`, `:load_prg` -> `prg.load_reset` (the row that named `prg.load` is gone: it needs `start` and runs),
  `:run_crt` -> `crt.run` (`path`; first built naming `c64.run_crt` with a D24 ledger line, renamed by D1 and the line removed); PUT with `file` (-> `path`), POST with
  the body as an upload (`upload.prg` / `upload.crt` on Temp, raw or multipart) whose path is `path`. A multipart body without a part is 400 "Upload of file failed."
  as trx64g. The stale comment above the table (readmem/writemem "none does yet") follows the code. Bench: `rest` (1116 checks).
- **B5, drives (2026-11-28):** `GET /v1/drives` builds trx64g's list from the drive library's table (export `cbm1541` 1, `RestHooks::drive_table`, set by
  `netsvc.cc`): drive `a` when the core has its window (`image_size(0)`), `enabled`/`bus_id`/`type` from `drive_info` (not made yet: off, the library's default unit 8),
  `image_file` the name, `image_path` its folder; `rom` is the setting of Gideon's c1541 store for the drive's type (`ROM for 1541 mode`, which trx64u has and its
  "Set as 1541 ROM" writes), `""` when the core has none - the drive library itself keeps no ROM name (`CbmDrive::set_rom_file` loads the bytes only). No `b`,
  `softiec` or printer entry: the base has one drive slot, no software IEC and no printer. The rows: `a:mount` (PUT `image` -> `path`, POST the body as
  `upload.<type>`), `:remove` -> `drive.eject`, `:on`/`:off` -> `drive.set_power value=1|0`, `:reset` -> `drive.reset`, all with `slot=drive_a` fixed; another
  letter 400 "Invalid Drive '<x>'". `RestAlias` learned `fixed` (`?name` a default), `maps` (`mode` readwrite/readonly/unlinked -> rw/ro/unlinked, `type`
  d64/g64/d71/g71/d81; another value 400 "Invalid Type 'xyz'"), `ext` "=type" (the upload's name; for PUT the file's extension must be it, 400 else: the drive
  library reads an image by its extension), a refusing row (`status`, `refuse`), and `{name}` ends at the pattern's next character. The library refuses .d71/.g71
  with its reason ("is no disk image (.d64, .g64 or .d81)", 409), a .d81 without the 1581 gateware likewise. A request a row refuses (a letter, a bad type, an operation
  not registered) is answered without reading its body. Bench: `rest` (1244 checks).
- **B6, streams (2026-11-28):** `PUT /v1/streams/{video,audio,debug}:start` -> `stream.start_to` (`id` 0/1/2 and `stop_after=0` fixed, `ip` -> `dest`, the
  default port 11000 + id is the operation's), `:stop` -> `stream.stop`; the video start calls `stream.stop id=2` first (`RestAlias::before`), as trx64g's route
  stops the debug stream; another name is 404 "Unrecognized stream name '<x>'". Without `ip` the operation names its missing argument `dest` (400; trx64g's route
  does not check `ip`: it calls no `Validate`). The name is matched without case (`RestAlias::flags` `REST_NAME_NOCASE`, the pattern's last segment before ':'),
  as trx64g's `StreamNameToInt` (strcasecmp); the rest of the path is matched as written. Bench: `rest` (1305 checks; 1395 with the review's fixes).
- **B8, the token for libraries (2026-11-28):** `SvcNet::token_ok(const char *t)` appended (`svctab.h`): true when `t` is the UI service's token, false otherwise,
  before the first login and without the service. `uic_token_ok` (`uicore`, the gate's own comparison), `rest_token_ok` (`rest_uic`), `appsvc.cc`'s table, the loader's
  table forwards it (`libsvc.cc`, size-checked). Base API 4.1: `U2A_BASE_MINOR` 1, `coreapp/version.toml` `base_api`, `api_lock.toml` (4.0 marked released: SDK
  0.6.0 carried it, the lock at its source ca07a9ef has the same hash; 4.1 appended unreleased), `api.md` 4.8.16 and the version notes 1.2.7/1.2.9, the readme's
  example of a refusal. Bench: `tests/uicore` (`uic_token_ok`), `tests/loader` `libload` (the forward, 1890 checks), `tests/coreapp` `libcompat` (4.1 loads, 4.2 is
  refused naming 4.1).
- **B3, machine:input (2026-11-28):** `coreapp/src/restinput.cc/.h`, derived from the fork's `route_input.cc` (PROVENANCE row): `input_api.h` checks the whole batch
  (400 `events[i]: ...`, nothing applied), then the events go in order to `Keyboard_USB`'s REST matrix (tap queued 2 ticks down, press/release persistent),
  `JoystickOutput`'s REST lines and the virtual mouse (`UsbHidDriver::restMouse`, paced from `rest_mouse_queue.h`, 429 when the queue has no room); with the menu
  open (`CoreCtx::menu_open`) keyboard events go to the menu's key queue (`route_input_menu.h`). `input_api.h`, `route_input_menu.h`, `rest_mouse_queue.h` are taken
  unchanged from `vendor/gideon/software/api` (`-idirafter` in the core app's Makefile). `rest.cc`: the route GET/POST (`rest_input`, set by `restsrv.cc`; 501
  without), the POST body into a heap buffer of 4096 bytes (`REST_INPUT_BODY_MAX`, trx64g's `INPUT_JSON_BODY_MAX_SIZE`); a longer one is 400
  `{"errors":["JSON body is too large."]}`, trx64g's answer (`rest_serve_bad`). Found and built: the base never pointed `Keyboard_USB` at the host's key matrix (`setMatrix` had no caller, so its REST matrix reached nothing):
  the first request does (MATRIX_KEYB, the address `hw.cc`'s `matrix_keys` writes) with the USB keyboard's own forwarding left off (`enableMatrix` stays false), so
  only REST keys reach the core. Tests: `tests/coreapp` units `input_api_validation` (29) and `input_api_state` (47), the vendored tests built as the fork's Makefile
  builds them with the fork's RTOS stubs (`io/usb/tests/FreeRTOS.h`, `task.h`, now in `tools/gideon_app.list`), `restinput` (55 checks: batch refused whole,
  press/release/tap, menu, release_all and the reset's release, mouse pacing and 429), `rest` (1327: the route, the body buffer, the cap's 400).
- **B7, machine and apps (2026-11-28):** D2 built: `serve_alias` skips the destructive refusal when the request carries the UI service's token (`rest_token_ok` of
  `t=`, Bearer or `X-Trx-Token`); without the token the refusal stays (409). `machine:poweroff` -> `machine.power_off` (an operation of the core's library);
  `machine:reset` and `:reboot` let the REST input go after the operation succeeded (`RestAlias::flags` `REST_RELEASE_INPUT`, `rest_input_release` =
  `restinput_release_all`). `PUT /v1/apps:run_file` and `/v1/apps/<id>:run`: 423 "the runtime service runs already (part of the core)" while a runtime port is
  announced (`RestHooks::rpc_port` = `appsvc_rpc_port`, set by `netsvc.cc`), else 404; another method 405. Bench: `rest` (1381 checks: without a token 409, with it
  reset/reboot/`configs:reset_to_default` run unasked, `POST /v1/ops/<destructive>` still asks, the release only after a successful reset, poweroff, 423/404).
- **RISC-V (2026-11-28, B1-B6, B8, B3):** `tools/build_coreapp.sh` (u64-build-env) compiles and links the shared app with them (`coreapp.bin` 1505780 bytes; 1506644 with B7, B9 and the review's fixes).
- **RISC-V (2026-11-28, B1 B2 B4):** `tools/build_coreapp.sh` (u64-build-env) compiles and links the shared app with them (`coreapp.bin` 1478060 bytes); the
  board-only code (`restsrv.cc`'s temp files, `netsvc.cc`'s identity builder) has no bench, it is checked by this build and the board test only.

- **B9, documentation (2026-11-28):** `api.md` 5.7 (the rows of the REST table and the operations they call, what the base answers itself, the token as the
  consent) and 4.8.16 (`token_ok`, B8); the SDK readme's "What is new in 0.6.1 (base API 4.1)"; `app/sdkpkg/SDK_VERSION` 0.6.1; this file and the TODO row.
  The release is the pipeline's after the merge (Alex).

**Where this differs from trx64g (reviewed 2026-11-28):**

- `PUT /v1/drives/a:mount` with a `type` that is not the file's extension is 400: the drive library reads an image by its extension (trx64g reads it as `type`).
  This is D3's "as far as the drive library takes them"; an upload (POST) is named after `type`, so there `type` decides as on trx64g.
- Without `ip` a stream start is 400 naming `dest`; trx64g's route does not check `ip`.
- Matched to trx64g in the review: the `machine:input` cap (was 16 KB, 413) and the stream names without case (were matched as written).
- The base had never pointed `Keyboard_USB` at the host's key matrix; the first `machine:input` request does (B3), with the USB keyboard's own forwarding off.
  From then on `Keyboard_USB` writes MATRIX_KEYB bytes 0-7 whenever its state changes, and so does `CoreIo::matrix_keys`. Only `cbm_run`'s typed start
  (`cbm_run_queue_script`, the operation that types a script after a reset, T206) writes through `matrix_keys`; the REST runners do not (`cbm_prg_type_start`
  puts RUN or SYS into the keyboard buffer, as trx64g's runner does). A typed script and REST keys at the same time can overwrite each other: the last writer
  wins, as two hands on one keyboard. Kept so (review 2026-11-28).

**MultiCore's review of c415a5a83 (2026-11-29): no HIGH; fixed before the push:**

- MEDIUM, the read's time: the transport's 5 s counted per `recv`, so a byte every 4 s held an upload (4 KB buffer, temp file, client slot) for ever.
  `http_read_overdue` (`httpreq.cc`): after `HTTP_READ_GRACE_MS` (30 s) a request still being read must have come at `HTTP_READ_MIN_BPS` (8 KB/s) on average;
  `nettransport.cc` drops it unanswered past that, `http_release` removes the file. A 1 MB cartridge may take 158 s.
- MEDIUM, D2 quotes Alex's answer and the option as asked (§3).
- LOW: a chunked upload is refused 413 once the file would pass Temp's free space at the plan (`RestFileSink::room`); a mapped argument that no longer fits
  the adapter's buffer is refused 400 instead of dropped (`apply_maps`: `mode=readonly` with a 621-byte form value had mounted read-write); `GET /v1/drives`
  is built in the answer buffer and refused 507 when it does not fit, never cut (was a 900-byte stack buffer); `filename=` counts only as a parameter of
  Content-Disposition (not `xfilename=`); a doubled include in `netsvc.cc`. `rest.cc`'s `"%.*s"` sits in a `//` comment, which the printf lint strips.
- Tests: `test_httpbody` 243 checks (the rate, `filename=`), `test_rest` 1417 (the chunked room, the map, a long name and path, the 507), `test_nettransport`
  62 (the shim's clock moves 200 ms per one-byte recv: dropped unanswered; 1 ms: served); a negative control per fix fails (each fix off in a MUTDIR copy,
  and `rest.cc` of c415a5a83).

**CI of PR #181 (2026-11-29):**

- Lint (sdk): `tools/check_core_names.py` (T239 D17) read the `"%zx"` of `test_httpbody.cc` as the zx core. The gate is adapted, not the format (Alex):
  it takes the printf conversions out of a line before it searches it for a core's id; `--report` on this tree loses that one hit and keeps the other four.
- Apptests: `test_restinput.cc` included `<vector>` after `keyboard_usb.h`, whose `integer.h` (Gideon) defines `max(a,b)`; gcc 11's `stl_bvector.h` broke on it
  (clang on the Mac passed). libstdc++ undefines `max` in `c++config.h`, which `check.h`'s `<string>` had already brought in, so the macro was live again
  for `<vector>`. The std headers come first. In CI's image (`trx64u-build@706a976b`) the old order fails as in CI and the new one builds and passes,
  as does `test_httpbody` with its `"%zx"`; `ci/lint.sh sdk` passes the gate.

**After the merge: `/v1/info` was no JSON on a board with the TRX I/O block (2026-11-29, `fw/rest-ident-json`).** TRX64-Ultimate's first
pipeline on SDK 0.6.1 stopped in its emulator test: `GET /v1/info` did not parse ("Expecting ',' delimiter: line 13 column 28"). `rest_ident`
(`netsvc.cc`) took the members out of `JSON_Object::render`'s text by dropping every leading `{` and every trailing `}` with the blanks; the
last member, `trx64` (`trx_io_ident`), is an object, so its own closing brace went too. `rest_object_members` (`rest.cc`, `rest.h`) takes one
brace off each end and the blanks around them, nothing else; `rest_ident` calls it. `test_rest`'s ident hook now hands over what
`rest_object_members` makes of the text as `render` writes it (`trx64` last), `/v1/info`'s braces must close, and the function's cases
(exact cap, empty object, nested last member, no object, null) are checked: 1429 checks; with the old loops in a MUTDIR copy of `rest.cc`
they fail as they must. The bench's hook had written the members by hand, so it never ran the board's stripping.
SDK 0.6.2 carries the fix (`app/sdkpkg/SDK_VERSION`, the readme's What is new in 0.6.2); the base API stays 4.1.

**Next:** the fix's PR (MultiCore), the merge (Alex), SDK 0.6.2 by the pipeline, then TRX64-Ultimate's pin of it (U24 T1 moves on from
0.6.1, its T2-T4 are built) and the board test of U24 §5.

- **DONE (2026-12-07, spec sweep).** Alex: "Räum mal die Specs auf .. furchtbar, das ist doch im leben nicht alles offen" (translated: "tidy up the specs .. terrible, surely not all of that is open"). The feature is in 0.3.0-rc3 and in use (Alex 11-15 and 11-18: shipped = done). Open when closed: B1-B9 merged (#181, SDK 0.6.1); fix /v1/info (fw/rest-ident-json): PR, merge, SDK 0.6.2; board test.
