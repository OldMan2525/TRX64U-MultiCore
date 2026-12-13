// The TI-99/4A core's register block as the application uses it: the block ti99_regs of cores/ti99/rtl/trx/ti99_regs.v (same common registers as the VIC-20 core's).
#ifndef COREAPP_TI99_REGS_H
#define COREAPP_TI99_REGS_H

// The registers are named by the driver table of the app (drvtab.h, made from the TOML A: cores/ti99/app/gateware.toml and the blocks of the base that sdk.toml names); the offset the
// core's register interface (RegBind, CoreIo rd/wr) takes is the address in the table minus the address of the block "ident", which sits at the start of the core's window.
#include "drvtab.h"
#define TI99_OFS(addr)  ((addr) - DRV_ident_ADDR)

#define TI99_ID0        TI99_OFS(DRV_ident_id_ADDR)             // "TI99"
#define TI99_CTRL       TI99_OFS(DRV_machine_ctrl_ADDR)         // b0 reset hold, b1 halt; the application writes none
#define TI99_CFG        TI99_OFS(DRV_machine_cfg_ADDR)          // b0 turbo CPU, b1 swap joysticks, b2 32K RAM card (reset value 0x04), b3 disk controller (on at reset: 0x0C), b4 1K scratchpad
#define TI99_WBADD      TI99_OFS(DRV_machine_wbadd_ADDR)        // added to bits 15:8 of the wishbone address (GROM n = n * 0x20)
#define TI99_WBHI       TI99_OFS(DRV_machine_wbhi_ADDR)         // upper byte of the 24-bit wishbone address behind the 64 KB ROM aperture
#define TI99_STATUS     TI99_OFS(DRV_machine_status_ADDR)       // b0 the machine is in reset, b1 held (Freeze)
#define TI99_ST_HELD    DRV_machine_status_held_MASK
#define TI99_FB_LATEST  TI99_OFS(DRV_video_fb_latest_ADDR)      // b7 valid, b1:0 the buffer of the newest complete frame
#define TI99_FRAME_SEQ  TI99_OFS(DRV_video_frame_seq_ADDR)
#define TI99_FRAMES     TI99_OFS(DRV_machine_frames_ADDR)       // 16 bit, the pictures counted
#define TI99_FB_OVERRUNS TI99_OFS(DRV_video_fb_overruns_ADDR)   // 16 bit, lines that could not be handed to the DDR2 side in time
#define TI99_CPU_PC     TI99_OFS(DRV_probe_cpu_pc_ADDR)         // the diagnostic probes (16 bit each): CPU program counter, status register, workspace pointer, GROM and VDP address
#define TI99_CPU_ST     TI99_OFS(DRV_probe_cpu_st_ADDR)
#define TI99_CPU_WP     TI99_OFS(DRV_probe_cpu_wp_ADDR)
#define TI99_GROM_ADDR  TI99_OFS(DRV_probe_grom_addr_ADDR)
#define TI99_VDP_ADDR   TI99_OFS(DRV_probe_vdp_addr_ADDR)
#define TI99_FB_BASE    TI99_OFS(DRV_video_fb_base_ADDR)        // 32 bit, DDR2 byte address of buffer 0
#define TI99_FB_STRIDE  TI99_OFS(DRV_video_fb_stride_ADDR)      // 32 bit

// the picture: four buffers of 280 x 240 RGB565 (ti99_pixw) at the reset values of FB_BASE / FB_STRIDE, the states "reset" of those two properties
#define TI99_FB_ADDR         DRV_video_fb_base_reset
#define TI99_FB_STRIDE_BYTES DRV_video_fb_stride_reset

// the ROM aperture is the window onto Mega99's wishbone map: TI99_WBHI selects the upper address byte, TI99_WBADD adds to bits 15:8, the offset is the lower bits
#define TI99_HI_CONSOLE 0x01u          // console ROM: high bytes at +0x0000, low bytes at +0x1000 (4096 each)
#define TI99_HI_GROM    0x10u          // GROM n: TI99_WBADD = n * 0x20, data at offset 0 (6144 bytes each)
#define TI99_ROM_HB     0x0000u
#define TI99_ROM_LB     0x1000u
#define TI99_ROM_BYTES  4096u
#define TI99_GROM_BYTES 6144u

// the media behind the same window (ti99.cc): Mega99's disk controller (peb_fdc) at 0x800000, the cartridge ROM (cartridge_rom) at 0x200000 with its control
// at 0x030000, GROMs 3..5 for cartridges, the cassette deck (rtl/trx/ti99_tape.v) at 0x7F0000
#define TI99_HI_FDC        0x80u       // DSR ROM 0x0000-0x1FFF (8 KB), sector buffer 0x2000 (256), registers 0x3000-0x3006
#define TI99_FDC_BUF       0x2000u     // through the KERNAL block of the aperture (offset = linear)
#define TI99_FDC_REGS      0x3000u     // +0 mounted/wp, +1 read/write request, +2 ack, +3 shape, +4 track and side, +5 sector, +6 command
#define TI99_HI_CROM_CTRL  0x03u       // cartridge ROM control: +0 b7:4 bank mask width, b3 inverted bank order
#define TI99_CROM_BANKS    256         // CROM_BANKS of ti99_core.v: up to 2 MB of cartridge ROM, in DDR2 (CROM_EXT_DDR)
#define TI99_CART_DDR      0x800000u   // the image's offset in the app's DDR2 window (byte 0x1800000 = word 0x0C00000, ti99_core.v / ti99_crom_cache.v)
#define TI99_NUM_GROMS     8           // NUM_GROMS of ti99_core.v: GROMs 3-7 for cartridges (Extended BASIC uses all five)
#define TI99_HI_TAPE       0x7Fu
#define TI99_TAPE_DATA     0x0000u     // the ring, 2048 bytes
#define TI99_TAPE_RING     2048u
#define TI99_TAPE_CTRL     0x1000u
#define TI99_TAPE_RATE     0x1001u
#define TI99_TAPE_HEAD     0x1003u
#define TI99_TAPE_TAIL     0x1005u
#define TI99_TAPE_STATUS   0x1007u
#define TI99_TAPE_REC      0x1008u

#endif
