// TRX ColecoVision core: the ColecoVision (and Sega SG-1000) of MiSTer-devel/ColecoVision_MiSTer (cores/coleco/rtl/src: cv_console, the
// T80 Z80, the vdp18 TMS9928A, the SN76489 and the Super Game Module's AY-3-8910, Arnim Laeuger, Daniel Wallner, MikeJ, Sorgelig and
// others; licences: rtl/NOTICE) behind the host's layer-2 socket. This module is what cores/coleco/layer2_coleco.v wraps.
//
// Clock: everything runs on sys_clk with the console's 10.738635 MHz enable (coleco_nco, exact in every System Mode); the pause is one gate:
// no enable, nothing moves (the VDP too: the frame buffer keeps the last frame).
// Memory: BIOS, RAM, VRAM and the cartridge are block RAM (coleco_mem), loaded and read by the app through coleco_win (BANK register).
// Picture: the VDP's RGB, with its border, as RGB565 into a DDR2 frame buffer (coleco_pixw, 272 x 236); the host's VIC-II raster input
// gets the usual idle raster. Sound: cv_console's 14-bit mix, averaged to 48 kHz (coleco_audio). Written for this project (TREX).
`timescale 1ns / 1ps
module coleco_core #(
    parameter integer CART_AW = 16
) (
    input  wire        sys_clk,
    input  wire        sys_rst,
    input  wire        cpu_clk,
    input  wire        mclk,
    input  wire        ui_clk,
    input  wire        ui_rst,
    input  wire [1:0]  vmode,                       // the System Mode (sets sys_clk)
    input  wire        reset_req,
    input  wire        halt_req,
    output wire        halted,
    output wire        running,

    input  wire [63:0] keys,
    input  wire [4:0]  joy1,
    input  wire [4:0]  joy2,
    input  wire        restore,

    input  wire        dma_req_tgl,
    input  wire [15:0] dma_addr,
    input  wire        dma_we,
    input  wire [7:0]  dma_wdata,
    input  wire        dma_rom,
    output wire        dma_done_tgl,
    output wire [7:0]  dma_rdata,

    output wire [3:0]  pix_color,
    output wire [9:0]  pix_x,
    output wire [8:0]  pix_y,
    output wire signed [23:0] audio_l,
    output wire signed [23:0] audio_r,

    input  wire        cw_we,
    input  wire        cw_re,
    input  wire [16:0] cw_addr,
    input  wire [7:0]  cw_wdata,
    output wire [7:0]  cw_rdata,
    output wire        cw_ack,
    output wire        cw_irq,
    output wire        px_we,
    output wire        px_re,
    input  wire [7:0]  px_rdata,
    input  wire        px_ev_vsync,
    input  wire        px_ev_flip,
    input  wire [31:0] build,
    input  wire [63:0] ddr_cal,
    input  wire [11:0] dbg_addr,
    output wire [31:0] j_rdata,
    output wire        j_rvalid,

    output wire [26:0] e_addr,
    output wire [2:0]  e_cmd,
    output wire        e_en,
    input  wire        e_rdy,
    output wire [127:0] e_wdf_data,
    output wire [15:0] e_wdf_mask,
    output wire        e_wdf_wren
);
    // ---------------------------------------------------------------- the app's settings (cpu_clk) into sys_clk
    wire [7:0]  ctrl;
    wire [1:0]  r_rmode;
    wire        r_swap, r_sg;
    wire [5:0]  r_pages;
    wire [3:0]  r_bank;
    wire [15:0] r_pad1, r_pad2;
    wire [31:0] fb_base, fb_stride;
    (* ASYNC_REG = "TRUE" *) reg [7:0] ctrl_s1 = 8'd0, ctrl_s2 = 8'd0;
    (* ASYNC_REG = "TRUE" *) reg [15:0] set_s1 = 16'd0, set_s2 = 16'd0;
    (* ASYNC_REG = "TRUE" *) reg [1:0] vm_s1 = 2'd1, vm_s2 = 2'd1;
    always @(posedge sys_clk) begin
        ctrl_s1 <= ctrl;
        ctrl_s2 <= ctrl_s1;
        set_s1 <= {r_bank, r_pages, r_sg, r_swap, r_rmode};
        set_s2 <= set_s1;
        vm_s1 <= vmode;
        vm_s2 <= vm_s1;
    end
    wire [1:0] rmode_s = set_s2[1:0];
    wire       swap_s  = set_s2[2];
    wire       sg_s    = set_s2[3];
    wire [5:0] pages_s = set_s2[9:4];
    wire [3:0] bank_s  = set_s2[13:10];
    // the USB pad words: two flops, then taken when two samples agree (a word never changes inside one register write's few clocks)
    (* ASYNC_REG = "TRUE" *) reg [31:0] pad_s1 = 32'd0, pad_s2 = 32'd0;
    reg [31:0] pad_q = 32'd0;
    always @(posedge sys_clk) begin
        pad_s1 <= {r_pad2, r_pad1};
        pad_s2 <= pad_s1;
        if (pad_s1 == pad_s2) pad_q <= pad_s2;
    end

    // ---------------------------------------------------------------- reset and pause
    wire       rst_m = sys_rst | reset_req | ctrl_s2[0];
    reg        rst_q = 1'b1;
    reg [1:0]  rmode_l = 2'd0;
    reg        sg_l = 1'b0;
    wire       hold_req = halt_req | ctrl_s2[1];
    wire       hold_eff = hold_req & ~rst_q;
    reg        held = 1'b0;
    wire       ce;
    coleco_nco nco (.clk(sys_clk), .vmode(vm_s2), .hold(hold_eff), .en(ce));
    always @(posedge sys_clk) begin
        rst_q <= rst_m;
        held <= hold_eff;
        if (rst_m) begin
            rmode_l <= rmode_s;
            sg_l <= sg_s;
        end
    end
    assign halted = held;
    assign running = ~rst_q;

    // ---------------------------------------------------------------- the console
    wire [1:0]  p1, p2, p3, p4, p5_n, p6, p8_n;
    wire [7:0]  j0_n, j1_n;
    wire [12:0] bios_a;
    wire [14:0] cpu_ram_a;
    wire        ram_ce_n, ram_we_n;
    wire [7:0]  ram_do, ram_q, bios_q, vram_q, vram_do, cart_q;
    wire [13:0] vram_a;
    wire        vram_we;
    wire [19:0] cart_a;
    wire [7:0]  vr, vg, vb;
    wire        hblank, vblank;
    wire [13:0] snd;

    coleco_ctrl ctl (
        .keys(keys), .joy1(joy1), .joy2(joy2), .swap(swap_s), .pad1(pad_q[15:0]), .pad2(pad_q[31:16]), .p5_n(p5_n), .p8_n(p8_n),
        .p1(p1), .p2(p2), .p3(p3), .p4(p4), .p6(p6), .joy0_n(j0_n), .joy1_n(j1_n)
    );

    coleco_machine cv (
        .clk_i(sys_clk), .clk_en_10m7_i(ce), .reset_n_i(~rst_q), .sg1000_i(sg_l),
        .ctrl_p1_i(p1), .ctrl_p2_i(p2), .ctrl_p3_i(p3), .ctrl_p4_i(p4), .ctrl_p5_o(p5_n), .ctrl_p6_i(p6), .ctrl_p8_o(p8_n),
        .joy0_i(j0_n), .joy1_i(j1_n),
        .bios_a_o(bios_a), .bios_d_i(bios_q),
        .ram_a_o(cpu_ram_a), .ram_ce_n_o(ram_ce_n), .ram_we_n_o(ram_we_n), .ram_d_i(ram_q), .ram_d_o(ram_do),
        .vram_a_o(vram_a), .vram_we_o(vram_we), .vram_d_o(vram_do), .vram_d_i(vram_q),
        .cart_a_o(cart_a), .cart_pages_i(pages_s), .cart_d_i(cart_q),
        .rgb_r_o(vr), .rgb_g_o(vg), .rgb_b_o(vb), .hblank_o(hblank), .vblank_o(vblank),
        .audio_o(snd)
    );

    // the RAM size as the MiSTer top (ram_a_cpu): 1 KB mirrored, 8 KB, or all 32 KB (SGM; 8 KB on the SG-1000)
    wire [14:0] ram_a = (rmode_l == 2'd1) ? {2'b00, cpu_ram_a[12:0]} :
                        (rmode_l == 2'd0) ? {5'b00000, cpu_ram_a[9:0]} :
                        sg_l              ? {2'b00, cpu_ram_a[12:0]} : cpu_ram_a;

    wire [1:0]  b_sel;
    wire [15:0] b_addr;
    wire        b_en, b_we;
    wire [7:0]  b_d, b_q;
    coleco_mem #(.CART_AW(CART_AW)) mem (
        .clk(sys_clk),
        .bios_a(bios_a), .bios_q(bios_q),
        .ram_a(ram_a), .ram_we(ce & ~(ram_we_n | ram_ce_n)), .ram_d(ram_do), .ram_q(ram_q),
        .vram_a(vram_a), .vram_we(vram_we), .vram_d(vram_do), .vram_q(vram_q),
        .cart_a(cart_a[CART_AW-1:0]), .cart_q(cart_q),
        .b_sel(b_sel), .b_addr(b_addr), .b_en(b_en), .b_we(b_we), .b_d(b_d), .b_q(b_q)
    );

    coleco_win win (
        .clk(sys_clk),
        .dma_req_tgl(dma_req_tgl), .dma_addr(dma_addr), .dma_we(dma_we), .dma_wdata(dma_wdata), .dma_rom(dma_rom),
        .dma_done_tgl(dma_done_tgl), .dma_rdata(dma_rdata), .bank(bank_s),
        .b_sel(b_sel), .b_addr(b_addr), .b_en(b_en), .b_we(b_we), .b_d(b_d), .b_q(b_q)
    );

    // ---------------------------------------------------------------- picture
    // one strobe per VDP dot (5.37 MHz = every second enable); either phase sees every dot exactly once, because the VDP's RGB and
    // blanking change together on its own 5.37 MHz enable
    reg ph = 1'b0;
    always @(posedge sys_clk) if (ce) ph <= ~ph;
    wire dotst = ce & ph;
    wire [15:0] rgb565 = {vr[7:3], vg[7:2], vb[7:3]};

    wire        pw_quiet, frame_tgl;
    wire [7:0]  fb_latest, fb_seq;
    wire [15:0] fb_over;
    coleco_pixw pixw (
        .sys_clk(sys_clk), .sys_rst(sys_rst), .dotst(dotst), .rgb565(rgb565), .hblank(hblank), .vblank(vblank),
        .quiet(pw_quiet), .frame_tgl(frame_tgl), .latest(fb_latest), .seq(fb_seq), .overruns(fb_over),
        .fb_base(fb_base), .fb_stride(fb_stride),
        .ui_clk(ui_clk), .ui_rst(ui_rst),
        .e_addr(e_addr), .e_cmd(e_cmd), .e_en(e_en), .e_rdy(e_rdy), .e_wdf_data(e_wdf_data),
        .e_wdf_mask(e_wdf_mask), .e_wdf_wren(e_wdf_wren)
    );

    // the raster the host's scaler locks to: 504 dots of 4 clocks, 262 lines (the NTSC VDP's 60 Hz: host/av_rgb.v takes 60 Hz for std 0 below 288 lines, T259 D38), colour 0; never stops
    reg [1:0] dph = 2'd0;
    reg [8:0] dx = 9'd0, dy = 9'd0;
    always @(posedge sys_clk) begin
        dph <= dph + 2'd1;
        if (dph == 2'd3) begin
            if (dx == 9'd503) begin
                dx <= 9'd0;
                dy <= (dy >= 9'd261) ? 9'd0 : dy + 9'd1;
            end else dx <= dx + 9'd1;
        end
    end
    assign pix_color = 4'd0;
    assign pix_x = {1'b0, dx};
    assign pix_y = dy;

    // ---------------------------------------------------------------- sound
    coleco_audio audio (.clk(sys_clk), .a_in({2'b00, snd}), .mute(held), .mclk(mclk), .audio_l(audio_l), .audio_r(audio_r));

    // ---------------------------------------------------------------- registers
    reg [15:0] frames = 16'd0;
    reg        vb_s = 1'b1;
    always @(posedge sys_clk) if (ce) begin
        vb_s <= vblank;
        if (vb_s & ~vblank) frames <= frames + 16'd1;
    end
    (* ASYNC_REG = "TRUE" *) reg [2:0] ft_s = 3'b000;
    always @(posedge cpu_clk) ft_s <= {ft_s[1:0], frame_tgl};
    wire ev_frame = ft_s[2] ^ ft_s[1];
    wire [7:0] status = {6'd0, held, rst_q};
    coleco_regs regs (
        .clk(cpu_clk), .we(cw_we), .re(cw_re), .addr(cw_addr), .wdata(cw_wdata), .rdata(cw_rdata), .ack(cw_ack), .irq(cw_irq),
        .build(build), .ddr_cal(ddr_cal), .px_we(px_we), .px_re(px_re), .px_rdata(px_rdata),
        .ev_vsync(px_ev_vsync), .ev_flip(px_ev_flip), .ev_frame(ev_frame),
        .ctrl(ctrl), .ram_mode(r_rmode), .joy_swap(r_swap), .sg1000(r_sg), .cart_pages(r_pages), .bank(r_bank), .pad1(r_pad1), .pad2(r_pad2),
        .fb_base(fb_base), .fb_stride(fb_stride),
        .status(status), .frames(frames),
        .fb_latest(fb_latest), .fb_seq(fb_seq), .fb_over(fb_over)
    );

    // ---------------------------------------------------------------- JTAG proof of life: 0 "COLV", 1 status, 2 frames, 3 enables counted,
    // 4 BIOS address now, 5 VRAM writes counted
    reg [15:0] ce_cnt = 16'd0, vw_cnt = 16'd0;
    always @(posedge sys_clk) begin
        if (ce) ce_cnt <= ce_cnt + 16'd1;
        if (ce & vram_we) vw_cnt <= vw_cnt + 16'd1;
    end
    reg [31:0] jd;
    always @* begin
        case (dbg_addr[3:0])
            4'h0: jd = 32'h564C4F43;
            4'h1: jd = {24'd0, 4'd0, halt_req, reset_req, held, rst_q};
            4'h2: jd = {16'd0, frames};
            4'h3: jd = {16'd0, ce_cnt};
            4'h4: jd = {19'd0, bios_a};
            4'h5: jd = {16'd0, vw_cnt};
            default: jd = 32'd0;
        endcase
    end
    assign j_rdata = jd;
    assign j_rvalid = 1'b1;
endmodule
