# T295 — The Amiga cores mount a third hard disk (HD2), from an image or a folder (#289)

**Status:** BUILT, merged into integration 2026-12-12 (#325); review findings fixed four times (2026-12-11, D10, D11); board steps S8-S11 open; asked by Alex for 0.3.2.
**Repo:** TRX64U-MultiCore — `cores/amiga/`, `cores/amiga1200/` (gateware glue and app).
**Number:** T295 (registry: the table in `TODO.md`).
**Origin:** #289 (Alex, from #283): a third `.hdf` on the bus, mounted from a folder, so files move between the Amiga and the host's
file system (by FTP). Alex (2026-12-11, translated): "Basically it is *only* a third hard disk. If the core can do it already -> easy,
otherwise a gateware extension. A normal SCSI can do more than 2."
**Depends on:** the folder mount of HD0/HD1 (`Mount folder as HDx`, `cores/amiga/app/lib/amiga.cc:135-136`).
**Milestone:** M3.

---

## §1 The problem

Read from the code on 2026-12-11 (no comment taken as evidence).

**What the glue wires.** Gayle (`cores/amiga/rtl/src/minimig-aga/gayle.v`) has two `ide` instances (`ide0`, `ide1`), each with
`present[1:0]` = master and slave (`ide.v`): four places. `port_num = addr[12]` picks the channel on the bus (byte address bit 12:
channel 0 at `$DA0000`, channel 1 at `$DA1000`); the management side (`ide_address[4]`, `ide_req[5:3]`, `ide_readdata`) is the
channel's too. NanoMig's own IDE engine (`cores/amiga/rtl/src/nanomig.v`, section IDE) drives that management side, and it
serves **channel 0 only**: `ide_address = {1'b0, ...}`, requests are looked at as `ide_request[2:0]`, `ide_present` is two bits,
`ide_config_data` configures channel 0 (master nibble `ide_drv_state[0]`, slave nibble `[1]`), `DRIVES = 2`. `ide_request[5:3]`
(channel 1) is never read, `ide1` never gets a management write, so its `present` stays 0.

**So HD0 and HD1 are channel 0, master and slave** (`ide_drv = ide_readdata[4]`, presence check `ide_present[ide_drv]`, drive
state index = `ide_drv`), not two channels. (T97's note "channel 1 is HD1" is wrong; the code is the evidence.) The two places
left are the slave and master of channel 1; HD2 takes **channel 1, master**.

**The path from a mount to a sector.** The application writes `hdf_size` and `hdf_mount` (`amiga_regs.v` `R_AM_HDF_MOUNT` +0 and
+8, size +4 and +12); `amiga_sdc.v` announces drive slot 4 + d (`sdc_img_mounted[4+d]`, `sdc_img_size`); NanoMig reads sector 0 of the
image through the mailbox, parses the RDB (`RDSK`, cylinders, heads, sectors) and sets the drive state to PRESENT; a change of
`ide_present` makes the engine write `ide_config_data` into the management register 6 of the channel (`ide.v` `present`); the
Amiga's `scsi.device` then sees the drive, commands arrive as `request == 3'b100` and the engine reads the task file, runs
READ/WRITE through `sdc_rd[4+d]`/`sdc_wr[4+d]` (the slot index = the drive's state index), `amiga_sdc` turns that into a mailbox
request (`mb_req_drv` = 1 bit = slot - 4), the application serves 512 bytes through the staging sector at `0xC80000`.
`ide_cfg` 0x21 (`reset_writes` in `amiga.cc`) only has `ide_config[0]` = `ide_ena` (Gayle on) and `[5]` = no fast IDE; it
does not select drives.

**What a third drive needs, by file:**

| file | HD0/HD1 today | HD2 |
|---|---|---|
| `amiga_regs.v` (A500; A1200 own copy) | `hdf_present[1:0]`, `hdf_mount_tgl[1:0]`, `hdf_size0/1`; MOUNT `0x180`/`0x188`, SIZE `0x184`/`0x18C`; `MBOX_STATUS` b2 = drive | `[2:0]`, `hdf_size2`; MOUNT `0x190`, SIZE `0x194..0x197`; the drive is 2 bits: b3 = b1 of the drive |
| `amiga_core.v` (both) | sync of the mount registers into `sys_clk` (`hdfp_b`, `hdft_b`, `h0_b`, `h1_b`) | `[2:0]`, `h2_b`; `mb_drv` 2 bits |
| `amiga_sdc.v` (shared by both: the A1200 copy is byte-identical) | six slots, `mnt_pend` 6 bits, `sdc_rd[5:0]`, `mb_req_drv` 1 bit | seven slots (HDF slot 6), `mnt_pend` 7 bits, `sdc_rd[6:0]`, `mb_req_drv` 2 bits |
| `nanomig.v` (A500 `rtl/src`; A1200 own copy with a recorded diff) | engine of channel 0 | the engine learns channel 1: `ide_ch`, requests `[5:3]`, per channel presence/config, drive index `ide_idx` (HD0 = 0, HD1 = 1, HD2 = 2), `DRIVES = 3`, `ide_sdc_rd/wr` 3 bits (`sdc_rd[6]`) |
| `gateware.toml` (both) | `am_hdf` / `hdf`: `count = 2`, size `0x10` | `count = 3`, size `0x18` |
| `coreapp/src/sectors.{h,cc}`, `descrec.cc`, `tools/descrec.py` | `SEC_UNITS_MAX 2`, unit = `(status >> 2) & 1` | `SEC_UNITS_MAX 3`; the unit is bits 3:2 of the status when the core has more than 2 units (every other core has `nunits <= 2` and keeps b2 only, its b3 may be a tag) |
| `amiga.cc` / `amiga1200.cc`, `desc.toml` (both) | rows, tasks and actions of HD0, HD1 | the same for HD2; `nunits = 3`; `.hdf` file type gets a third action |

**Two things the reading found that bear on the design.**
1. The engine uses `heads[0]` and `sectors[0]` (HD0's geometry) to step to the next sector of a multi-sector read (`IDE_EXEC_SEND_PAYLOAD`)
   whatever the drive; the other paths use `[ide_drv]`. With a third drive of its own geometry this is wrong for every drive but HD0; the change
   indexes all of them by the engine's drive index.
2. `ide1` is already instantiated (and `trx_tdp16` x 2 = 4 RAMB36 with it). Its management side was never written, so synthesis can remove
   it; with HD2 it stays: +4 RAMB36 and about 300 LUT per core (yosys figure of T97 5.11: `ide` = 343 LUT, 4 RAMB36E1), which the pipeline's
   utilisation report has to confirm.

**What the code cannot say.** Whether the Kickstart's `scsi.device` probes channel 1 (`$DA1000`): that is the ROM's code, not in this
repository. The stock Gayle driver of Kickstart 3.1 knows one channel with master and slave. A board step (S6/S7) shows it.

## §2 Scenarios, what proves each one

| # | Scenario | Proof |
|---|---|---|
| S1 | TOML A matches the RTL: `am_hdf` / `hdf` three units, size 0x18 (A500 and A1200) | `python3 tools/toml_a_list.py check amiga`, `check amiga1200`; `tools/toml_a_gen.py check` (the generated constants); lint `ci/lint.sh core:amiga`, `core:amiga1200` |
| S2 | The sector service announces HD2 (slot 6, with its size in bytes and in sectors) and serves its mailbox requests (read and write, drive field 2) | `cores/amiga/sim/run_sdc.sh` (`tb_sdc.sv` extended with HD2, both size units, A500 and A1200 copy) |
| S3 | The A1200's copies are the shared files plus their recorded diffs | `sh cores/amiga1200/tools/check_wrapper_fork.sh` |
| S4 | Both RTLs parse and elaborate | yosys/verilator over the changed files (`verilator --lint-only` of `amiga_sdc`, `amiga_regs`; yosys `read_verilog -sv` `hierarchy` of `nanomig.v`) |
| S5 | The engine serves channel 1: a bench of `nanomig.v`'s IDE side (a task file written to `ide1`, `request` 100, `sdc_rd[6]`, identify data with HD2's geometry, config word of channel 1) | a bench if one can be built from `tb_ideal.sv`/`gayle`; else named board step |
| S6 | The app lists HD2 beside HD0 and HD1: row, `Eject HD2`, `Mount folder as HD2`, `Mount HD2` for an `.hdf` | unit tests `amiga_desc`, `amiga_media_mounts`, `amiga_sectors`, `amiga_media_writeback`, `amiga_uiapp` of both cores (the ones that name HD0/HD1), `sectors` unit of `coreapp` (3 units, unit from bits 3:2) |
| S7 | The F1 drive rows with HD2 | `tools/menusim/run.sh` if it covers the core; else the ue2emu pictures of the existing tests |
| S8 | Board A500: an `.hdf` mounted as HD2, Workbench shows a third volume; HD0 and HD1 still work | **board step, coordinator** |
| S9 | Board A1200: the same | **board step, coordinator** |
| S10 | Board: a folder mounted as HD2; a file copied by FTP into the folder is visible on the Amiga (after the folder's fold-back) | **board step, coordinator** |
| S11 | Board: a copy from HD0 to HD2 (two channels in use at once through the one engine) finishes and compares equal | **board step, coordinator** |

## §3 Decision

- **D1 (Alex, 2026-12-11): built for 0.3.2.** Asked: "Does #289 go into 0.3.2?" (after the reading above). Alex (translated): "Yes please."
- **D6 (Alex, 2026-12-11): built, with the driver note in the manual.** Asked: the Kickstart's `scsi.device` sees only Gayle's port
  (master and slave); HD2 on the second port needs IDEfix97 on the Workbench, as on MiSTer - build it with that note, or drop HD2
  (folder exchange works with `Mount folder as HD1`)? Alex (translated): "A: build, but then put the info into the manual." Manual
  11.6.5 and 11.6.5a.
- **D2 (proposal, built): the place is channel 1, master.** The only free places are channel 1's; HD2 is `ide_drv_state[2]`, slot 6, engine
  drive index 2.
- **D3 (proposal, built): registers keep the stride 8.** HD2: MOUNT `0x190`, SIZE `0x194`. `MBOX_STATUS` gets the drive in b3:b2 (b2 stays the
  low bit: HD0/HD1 read as before).
- **D4 (proposal, built; corrected by D7): one engine, channel by `ide_ch`.** The engine stays a single state machine (no second copy of its registers):
  a command or continuation request of channel 0 or 1 sets `ide_ch`, which drives `ide_address[4]` for the whole transaction; presence/config
  is written per channel, one channel after the other, with `ide_busy` held. Limit: the engine's task file is single, so the two channels do not
  run a transaction each at the same time; D7 makes the other channel wait (S11).
- **D5 (proposal, built): the unit field of the mailbox status is bits 3:2 when `nunits > 2`, b2 only otherwise.** `done_tag_mask` cores keep
  their b3 as it is.

- **D7 (technical, coordinator 2026-12-11, after the review of the first build): the task file is locked to the channel whose transaction is open.**
  The engine goes idle after answering a command with DRQ (a write waits for the Amiga's data, a multi-block read for the Amiga to empty the buffer);
  a command of the other channel taken then would overwrite `ide_cmd`, the CHS registers and `ide_drv`, and the `101` of the first channel
  would write at the wrong place. `ide_open` is set at the end of SET_REGS when `ide_status[3] && !ide_status[1]` (DRQ, not the last block) and cleared by
  the next SET_REGS without that, or by a reset (110) of the open channel; while it is set, requests and presence passes are taken only for `ide_ch`.
  A request that is posted (100, 101) is taken before a presence pass, and a pass starts only for a channel with no request posted (the write of
  register 5 clears the channel's request). Consequence: if the Amiga abandons a write or a multi-block read after DRQ without a reset or a new
  command on that channel, the other channel waits (the same as a real single-ported controller; not seen with `scsi.device`).
  Consequence for the probes (D10 L2, read from the code, no bench of its own): a request posted on the other channel is not taken while `ide_open` is set and
  stays posted; the probe gate (D10 K1) needs `!ide_rq0 && !ide_rq1`, so that posted request holds every probe too. A mount is not parsed until that
  transaction ends or a reset comes.
  What a presence pass does to the registers of its channel: D11 M-A (the first build wrote registers 0..5 on every pass; that is gone).
- **D8 (technical, coordinator 2026-12-11): at most one probe read of sector 0 per clock.** HD0, HD1 and HD2 announced in one burst (persisted mounts,
  Reload core, Load config) must not leave MNT in the same clock: `amiga_sdc` serves the lowest slot first, so the second drive would parse the
  first one's sector 0. The probe is issued for one drive at a time, only while the engine is idle with no request posted (`!ide_busy`, no 100/101 on either
  channel) and no parse is under way (`ide_probe`/`ide_probe_drv` say which drive a probe in flight belongs to; the engine's own reads and writes wait
  for it). A command or continuation that is posted while a probe is in flight or the sector service is busy is not taken until both are over (`ide_go0/1`,
  D10 K1).
- **D9 (technical, coordinator 2026-12-11): an ejected drive leaves Gayle.** The config nibble of an absent drive is 8 (write bits, present 0), not 0
  (which Gayle ignores): after an eject Gayle's `present` of that place is cleared, for HD0, HD1 and HD2.

- **D10 (technical, coordinator 2026-12-11, second review round): three findings of the engine, fixed.**
  - **K1, a mount during a hard-disk write corrupted the sector being written.** The D8 gate looked at `ide_exec == READ_SECTOR/WRITE_SECTOR` only. In a
    multi-sector write, `RECV_PAYLOAD` goes to `WRITE_SECTOR` in the clock `sdc_busy` drops, with `ide_exec` still `RECV_PAYLOAD`, so the probe fired; and a
    probe issued while the engine waited for the Amiga's data after DRQ was still running when the Amiga's 101 took the engine into `WRITE_SECTOR`. The
    probe's 512-byte stream moved `sdc_byte_addr`, `sdc_addr_toggle` fired `ide_write` in `WRITE_SECTOR`, Gayle's `mgmt_cnt` advanced and zeros went into the
    buffer. Now the probe needs `!ide_busy && !ide_rq0 && !ide_rq1` (an idle engine with no request posted) and a command or continuation needs `!ide_probe &&
    !sdc_busy` (`ide_go0/1`). Not added to the go gate: `ide_parsing` or "a drive in MNT" (a PARSE that never ends would hold every command).
  - **M1, a stale `ide_open` after a 68000 RESET.** Gayle's reset includes the CPU reset, the engine's own reset is only `hold | reset_kbd`. A reset landing while
    the engine is busy in a transfer that ends with DRQ and not the last block: `SET_REGS` writes register 5 and clears Gayle's request 110 before the idle check
    can see it, and `ide_open` was set afterwards; after the reboot every command of the other channel waited. Now `ide_rst_seen` is set while busy when the
    channel of the command shows 110 (cleared when the next command is taken), and `ide_open` is not set at the end of `SET_REGS` when it, or a 110, is there.
  - **M2, `PARSE` stuck when `hold` or the keyboard reset lands inside a probe.** `amiga_sdc` aborts the stream on its flush, the drive states were reset on `por`
    only: the next stream was parsed as the stuck drive's RDB, and `ide_parsing` held every other probe. Now on `reset` a drive in `PARSE` goes back to `MNT`,
    and `ide_probe`, `ide_sdc_rd`, `ide_sdc_wr` are cleared. D11 L1 adds the drive in `MNT` whose probe is the one in flight to that clause.

- **D11 (technical, coordinator 2026-12-11, third review round): three findings of the engine, fixed.**
  - **M-A, a presence (config) pass on a channel broke the transfer the Amiga was in on that channel (silent data loss).** A pass set `ide_status = 0x40`
    and wrote registers 0..5; in Gayle (`ide.v`) the write of register 5 clears DRQ, sets `io_cnt = 0` and clears the request. (i) An open write: the write
    was lost (HD1 mounted between DRQ and the data of a `c5` write on HD0: no mailbox write reached the HD0 sectors). (ii) The last block of any read (after
    DRQ with the last flag `ide_open` is 0, so nothing held the pass off): mounting HD1 while the Amiga read a sector of HD0 from Gayle's buffer gave
    256 of 256 words wrong (all zeros) and no error bit. Now a pass writes only the config word (register 6) and leaves `ide_status` alone while the channel
    keeps a drive; registers 0..5 are written only when the channel goes from no drive to a drive or back (`ide_cfg_regs`, set from `ide_present` against
    `ide_reported`; channel 1 has one drive, so its pass always writes them). Effect: a drive that comes or goes beside the other one on channel 0 does not touch
    the task file.
  - **L1, `reset_kbd` lasts one `ce28` tick.** If it lands in the tick where the sector service accepts a probe, the PARSE assignment of that tick was not
    overridden by the reset clause (it put back drives already in PARSE only): the flushed stream never came, the drive stayed in PARSE and `ide_parsing` blocked
    every later probe. The reset clause now puts a drive in `PARSE`, or in `MNT` with its probe in flight (`ide_probe && ide_probe_drv == drv`), to `MNT`; any other `MNT` is left alone (an eject of a drive in `MNT`, or a second mount, within the same long `hold` would otherwise be overridden: `total_sectors` kept the first image's size, IDENTIFY words 57/58).
  - **L3, a floppy sector request and an IDE request in the same clocks (upstream NanoMig, silent corruption).** Both are held until `sdc_busy`; `amiga_sdc`
    serves reads before writes and the lowest slot first (floppy 0-3, IDE 4-6) and has no output that tells which slot it took; the other requester also saw
    `sdc_busy` and took its request as accepted. A floppy sector in that window made a probe parse floppy data (the drive went to NONE) or an IDE read stream floppy data;
    the sector number and the write data (`ide_active`) had the same hole. **B1 (fourth round, pre-push review):** since this fix the engine waits in `WRITE_SECTOR` while a floppy sector streams, and `ide_write` fired on every `sdc_addr_toggle` in `WRITE_SECTOR` / `RECV_PAYLOAD` whatever slot the service worked for: every odd `sdc_byte_addr` of the floppy sector wrote `ide_writedata` (0) to Gayle address 15 (256 zero words into the channel buffer, `mgmt_cnt` +256, the HD sector got the next sector's data or zeros; deterministic in a multi-sector write whenever the floppy waits for the service). Both toggle terms now carry `&& ide_srv`. Fix, local to `nanomig.v` (no new port on `amiga_sdc`): `ide_srv_now` repeats `amiga_sdc`'s pick from
    the request lines, `ide_srv` keeps it from the clock the service latched its slot (it follows the lines while `sdc_busy` is 0), the IDE side takes a request as accepted only on
    `sdc_busy && ide_srv` (`ide_acc`), the floppy gets `sdc_busy_fdc` (hidden only while the service works for an IDE slot and a floppy request is waiting; every
    other state of the floppy sees the real `sdc_busy`, so it still holds off while the service is busy), the sector (`sdc_sector`) and the write data (`sdc_byte_out_data`, was
    `ide_active`) follow `ide_srv_now` / `ide_srv`. Cost estimate: about 8 LUT per core, FF net +1 with M-A's `ide_cfg_regs` (see §5: `ide_srv` +1, `ide_cfg_regs` +1, `ide_active` -1), no RAM;
    the pipeline's utilisation report has to confirm. `paula_floppy.v`, `minimig.v`, `amiga_sdc.v` are unchanged.

## §4 Deliberately out

Nothing is out by decision so far. Not built here, left as a consequence for Alex to decide: a fourth place (channel 1 slave) would take the same
steps again (registers `0x198`, slot 7 = `sdc_rd[7]`, a third bit of the drive).

## §5 Building

**2026-12-11, built on `t295-amiga-hd2` (nothing pushed).**

- Gateware: `amiga_sdc.v` (slot 6, `mb_req_drv` 2 bits), `amiga_regs.v` (HD2 at `0x190` / `0x194`, `MBOX_STATUS` b3:2), `amiga_core.v`, `nanomig.v`
  (engine: `ide_ch`, `ide_idx`, per-channel presence and config, `DRIVES = 3`, the `[0]` geometry bug), both cores; the A1200's copies and their
  `.diff` files follow (`check_wrapper_fork.sh` ok, `toml_a_list.py` and `toml_a_gen.py` PASS for both cores).
- Benches: `run_sdc.sh all` PASS (HD2 mount in bytes and sectors, slot 6, mailbox drive 2 read and write, HD1 after HD2; four variants);
  `run_l2.sh` with `IDE=1 IDE2=1 MODE=ide2` PASS on the A500 build (fx68k) and the A1200 build (TG68K): the 68000 program reads one sector through
  `$DA1000` (channel 1) and the engine's `IDE2 RD 1/0/3 -> 34` line shows HD2's own geometry (48/2/16), HD0 stays `RD 0/0/6 -> 5` with 64/4/32;
  both runs are in `run_l2check.sh`. `run_fbsel.sh` PASS (the register block). The slave (HD1) is covered by `ide3` below.
- App: HD2 row, `Eject HD2`, `Mount folder as HD2`, `Mount HD2` (`.hdf`), `nunits = 3`, `DR_MEDIA 7` (the description record held 6 media rows; the
  Amiga now has 7: a generic limit, `coreapp/src/descrec.h`, `tools/descrec.py`), `SEC_UNITS_MAX 3`, unit from status b3:2 when `nunits > 2`
  (`coreapp/src/sectors.cc`). Units run once: group `amiga` complete (49 units incl. controls), group `amiga1200` complete (19 units), `tools/test_descrec.py` 130 OK, `check_d24.py` rc 0, `ci/lint.sh core:amiga` and `core:amiga1200` no FAIL, menusim F1 pictures
  of both cores (HD2 row fits, the page is full to the F3 button).
- Goldens regenerated with `UPDATE_GOLDEN=1` and read: only the HD2 row, the `.hdf` action, the shifted config rows.

**2026-12-11, review round (B1, B2, M1, M2 and the low findings).** `nanomig.v` (both cores, `.diff` of the A1200 regenerated, `check_wrapper_fork.sh` ok):
D8 probe (`ide_probe`, `ide_probe_drv`, `found`, `ide_parsing`), D7 lock (`ide_open`, `ide_go0/1`, requests before passes), D9 config nibble 8.
Estimate of the additions: about 30 LUT and 5 FF per core (the probe pick, the lock, the request select); no RAM.
Benches: new `MODE=ide3` (`IDE=1 IDE2=2`, in `run_l2check.sh` for both cores, A500 and A1200 build): HD0, HD1 (40/3/24) and HD2 (48/2/16) announced
in one burst (each prints its own `IDE<n> CHS`; HD1 read at LBA 97, HD2 at LBA 34), IDENTIFY on channel 1, a `c4` read of 20 sectors on HD2 (16 + 4, crosses
the head and the cylinder, LBA 14..33 compared sector by sector), a write on channel 1 (HD2 LBA 17), a write on channel 0 (HD0 LBA 4) with a read posted on
channel 1 between its DRQ and its data (both served, at the right place), and the eject of HD2 (Gayle `ide1.present` 01 -> 00, `ide0.present` stays).
Known limit: the slave of channel 1 and a presence pass racing a posted command of the same channel have no bench of their own (M1 is read from the code).
`tests/rtl_check`: the tool reports 49 (A500) and 55 (A1200) properties; the TOML A's property list did not change with HD2 (count and size only), the old
numbers 48/54 were a stale count.

**2026-12-11, second review round (D10: K1, M1, M2, and the low findings).** `nanomig.v` (both cores, the A1200's `.diff` regenerated, `check_wrapper_fork.sh` ok):
probe gate and `ide_go0/1` (K1), `ide_rst_seen` (M1), the `reset` clause of the drive states (M2); comments: the TODO of the presence signal, the SET_CONFIG
comments, the register 15 comment, the review IDs replaced by D7/D8/D10; `coreapp/src/sectors.h` says what the code does with b3. Estimate: about 10 LUT and
2 FF per core (three terms in the probe and go conditions, `ide_rst_seen`, the reset clause on three state registers); no RAM.
Bench (`MODE=ide3`, `FRAMES=60`, both cores' builds, in `run_l2check.sh`), each proven to fail without its fix and to pass with it (A500 build, fx68k):
- K1 (a): HD1 is ejected (flag `$D164`), then mounted while sector 1 of a `c5` write of two sectors on HD0 (LBA 9, 10) is in the mailbox. Without the K1 part of the
  fix (M1 and M2 in): `MB write: drive 0 lba 9 pattern 1`, `MB write: drive 0 lba 10 pattern 0`, `FAIL: ... both sectors reach HD0 (LBA 9, 10) with the written data`.
  With the fix both lines say `pattern 1`.
- K1 (b): HD1 ejected again (flag `$D165`), a second `c5` on HD0 (LBA 12, 13); HD1 is mounted on flag `$D166` (after DRQ, before the data) and its probe is answered
  3 ms late, so it runs while the Amiga's data arrives. Without the K1 part: `lba 12 pattern 1`, `lba 13 pattern 0`, FAIL; with it both `pattern 1`. After both,
  HD1 is `PRESENT` with 40/3/24 again.
- M2: the bench pulses the machine reset (`hold`, 20 us) when HD1's sector 0 is half through its stream. Without the fix (`cb1dff519`): HD1 stays in PARSE, `IDE1 CHS` never prints,
  every later check fails (23 errors). With the fix: `IDE0 CHS 64/4/32`, `IDE1 CHS 40/3/24`, `IDE2 CHS 48/2/16`, no error.
- M1: the 68000 RESET instruction (the ROM sets OVL low again afterwards: the reset sets it) right after a `c4` of 20 sectors on channel 1 (HD2); then a read on
  channel 0 (HD0, LBA 5). Without the M1 part: `FAIL: M1: after the 68000 RESET during a channel 1 read, a command on channel 0 is served`, the words check and the four picture checks (the ROM waits for channel 0's DRQ). With the fix:
  `ok  : M1: ...and it reads HD0's LBA 5`; Gayle showed request 110 on both channels (`110110`) while the engine was busy and `ide_rst_seen` caught it.
- Known limits, not changed: (1) a config (presence) pass on the same channel while its transaction is open [fixed in the third round, D11 M-A]; (2) `amiga_sdc`: if the machine reset flushes a mailbox request whose answer (MBOX_DONE) has not come
  yet, the late answer is taken as the answer of the next request (`md_seen` is set while idle and the next request finds it set): the next sector is read from the
  staging area before the application has filled it. Found by the M2 bench (an HD2 probe got HD1's geometry when the reset hit before the bench answered); the
  bench pulses the reset in mid-stream, after the answer. Not fixed here (it is the shared sector service and the application's side of the mailbox; a decision for Alex).

**2026-12-11, third review round (D11: M-A, L1, L3, and L2 in D7).** `nanomig.v` of both cores (the A1200's `.diff` regenerated, `check_wrapper_fork.sh` ok):
`ide_cfg_regs` and the config word only on a pass that keeps a drive (M-A), the reset clause puts `MNT` and `PARSE` to `MNT` (L1), `ide_srv_now` / `ide_srv` /
`ide_acc` / `sdc_busy_fdc` and the sector and write-data mux on the served slot (L3, nothing outside `nanomig.v`). Estimate: about 8 LUT per core and FF net +1 (`ide_srv` +1,
`ide_cfg_regs` +1, `ide_active` -1), no RAM; to be confirmed by the utilisation report of the two Vivado runs.
Bench `MODE=ide3` (`FRAMES=60`, both cores' builds, `run_l2check.sh`), all four cases measured on `d790a2380` (the tree before this round, the same bench) and on this tree, A500 (fx68k) and A1200 (TG68K):
- M-A (i): HD1 ejected, mounted after the DRQ of a `c5` write of two sectors on HD0 (LBA 16, 17); the probe answered at normal speed, the presence pass of HD1 runs while the Amiga's data
  comes. Before: no mailbox write reaches LBA 16/17 (`FAIL: ... both sectors reach HD0 (LBA 16, 17)`, `FAIL: eight sector writes reached the mailbox`); now both lines `MB write: drive 0 lba 16/17 pattern 1`.
  (K1 (b) keeps its slow probe: it is the K1 proof.)
- M-A (ii): HD1 ejected, mounted after the DRQ of a one-sector read on HD0 (LBA 5), 256 words read after the probe, parse and pass. Before: `M-A (ii): 256 of 256 words wrong`, all zeros;
  now `0 of 256 words wrong`.
- L1: after the M2 reset, `reset_kbd` is set for one `ce28` tick in the clock that accepts the next probe (`L1: keyboard reset in the clock that accepts the probe of drive 1`; the design clears the register itself).
  Before: HD1 stays in `PARSE`, `ide_parsing` blocks every later probe, 26 checks fail; now `IDE1 CHS 40/3/24`, `IDE2 CHS 48/2/16`, no error.
  (The first try forced the net and released it late, two `ce28` ticks long, which hid the hole: the old RTL recovered. The register is written instead.)
- L3: HD1 ejected and mounted again; in the clock the probe of HD1 is issued, `paula_floppy`'s `sdc_rd` register is forced to a read of drive 0 (released after the service is busy). The service takes the
  floppy slot. Before: HD1 is `PARSE` at that moment (`L3: service busy, HD1 state 2`), `FAIL: ... the probe does not take the service's busy for its acceptance (HD1 still MNT)`, and HD1 never becomes
  `PRESENT` (it parsed floppy zeros); now state 1 (`MNT`), the floppy sector is served first and HD1 is parsed after it (`IDE1 CHS 40/3/24`).
- Totals: `ide_runs.sh a5i3 a12i3` on `d790a2380`'s `nanomig.v` with this bench: `errors=26` (A500), `errors=26` (A1200); on this tree: `errors=0`, `errors=0`.
- L2 (D7): no bench; the probe gate and `ide_open` are read from the code.

**2026-12-11, fourth review round (pre-push: B1, L1 narrowed, M-A window, comments).** `nanomig.v` of both cores (A1200 `.diff` regenerated, `check_wrapper_fork.sh` ok): B1 `&& ide_srv` on the two `sdc_addr_toggle`
terms of `ide_write`; L1 clause only for a drive in `MNT` with `ide_probe && ide_probe_drv == drv`; stale comments (`ide_write` toggle, the pass-end note, a leftover line) corrected. FF count unchanged by this round (net +1 per core, see D11).
Bench `MODE=ide3`, A500, one run, only what changed (Alex's test rule 2026-12-11): new B1 write (c5, two sectors, HD0 LBA 21, 22; a floppy read request is forced in the clock the first sector's payload is complete
and released once the service is busy for the floppy slot), and the M-A cases now record that channel 0's config pass ran inside their flag windows.
- B1: c5 write of two sectors on HD0 (LBA 21, 22), a floppy read forced in the clock the first sector's payload is complete (`B1: floppy read request raised ...`, `B1: service busy for the floppy slot, request released ...`).
  Without `&& ide_srv` (one A500 run, same bench): `MB write: drive 0 lba 21 pattern 1`, `MB write: drive 0 lba 22 pattern 0` (the second sector got the zeros the floppy sector's toggles wrote), `FAIL: B1: both sectors reach HD0 (LBA 21, 22) ...`, `PASS tb_l2 errors=1`.
  With the fix (one A500 run): both writes `pattern 1`, `PASS tb_l2 errors=0`.
- M-A window: the bench counts the clocks of `SET_CONFIG` on channel 0 between `$D16B`/`$D16C` and `$D169`/`$D16A`; fixed tree: `M-A presence pass of channel 0 in the window: (i) 2 clocks, (ii) 3 clocks`, both checks pass (a pass outside the window fails them).
- L1 (narrowed clause) and the comment fixes: no new case; the L1 bench case of D11 is unchanged and ran in the same `ide3` run (`L1: keyboard reset in the clock that accepts the probe of drive 1`, no error). Not run locally: the A1200 `ide3`, the floppy legs, `run_sdc.sh`, lint (Alex's test rule 2026-12-11; the pipeline's `[sims]` run does them).
- M1 (the floppy half of L3, `sdc_busy_fdc`): read as correct, not benched here: the hide applies only in `paula_floppy` states 1 and 8, where `sdc_busy` is only the accept (`paula_floppy.v:321`, `:430`). Proven by the pipeline's floppy legs of `run_l2check.sh` (`[sims]` in the head commit); the A1200 run and the floppy legs are not run locally.

**2026-12-12, pipeline run 48900458955 (`8eca46491`, "[sims]"), green.** Sims: 26 of 26 `PASS (record taken)`, among them `amiga_l2`, `amiga_sdc`, `amiga1200_l2`,
`amiga1200_sdc`, `amiga_dskchg`, `amiga1200_dskchg`. Vivado (builder, `build_mono_<core>/timing.rpt`, `utilization.rpt`):
- `amiga`: WNS 0.073 ns, WHS 0.027 ns; Slice LUTs 25902 of 32600 (79.45 %), Slice Registers 28991 (44.46 %); `GAYLE1` 745 LUT (`ide0` 218, `ide1` 529).
- `amiga1200`: WNS 0.126 ns, WHS 0.052 ns; Slice LUTs 27032 of 32600 (82.92 %), Slice Registers 28170 (43.21 %); `GAYLE1` 756 LUT (`ide0` 218, `ide1` 539).
- The estimate of D11 (about 8 LUT, FF net +1) is not confirmed by a difference: the builder no longer holds an earlier build's reports of these cores. Both route and meet timing.
