`timescale 1ns/1ps
// T259 D38: the whole ti99_core (Mega99's mainboard as changed here, the glue, the real ti99_pixw) without a console ROM: the VDP runs its own raster
// (342 x 262, NTSC, 60 Hz) whatever the CPU does, so the frame writer delivers frames of the VDP's backdrop. Checked: what the host's av_rgb.v takes from pix_y
// for the standard (py_max < 288 = 60 Hz), a complete frame announced, every row of the announced buffer written, the buffer (240 rows) against the host's
// 60 Hz window (av_rgb.v ACT 240: no crop, f_top 0). MODE is the System Mode (0 PAL 1 NTSC 2 PAL-60 3 NTSC-50); the machine is NTSC at every mode.
module tb_core;
  parameter integer MODE = 1;
  parameter integer FRAMES = 3;
  real F;
  real HP;
  reg sys_clk = 0, cpu_clk = 0, mclk = 0, ui_clk = 0;
  initial begin
    case (MODE) 0: F = 31527778.0; 1: F = 32725694.0; 2: F = 32765152.0; default: F = 31584821.0; endcase
    HP = 1e9 / (2.0 * F);
    forever #(HP) sys_clk = ~sys_clk;
  end
  always #5.0 cpu_clk = ~cpu_clk;
  always #40.69 mclk = ~mclk;
  always #6.15 ui_clk = ~ui_clk;
  reg sys_rst = 1;
  wire [8:0] pix_y;
  wire [26:0] e_addr; wire [2:0] e_cmd; wire e_en, e_wdf_wren; wire [127:0] e_wdf_data;
  reg e_rdy = 0;
  ti99_core dut (
    .sys_clk(sys_clk), .sys_rst(sys_rst), .cpu_clk(cpu_clk), .mclk(mclk), .vmode(MODE[1:0]), .reset_req(1'b0), .halt_req(1'b0), .halted(), .running(),
    .keys(64'd0), .joy1(5'd0), .joy2(5'd0), .restore(1'b0),
    .dma_req_tgl(1'b0), .dma_addr(16'd0), .dma_we(1'b0), .dma_wdata(8'd0), .dma_done_tgl(), .dma_rdata(),
    .pix_color(), .pix_x(), .pix_y(pix_y), .audio_l(), .audio_r(),
    .cw_we(1'b0), .cw_re(1'b0), .cw_addr(17'd0), .cw_wdata(8'd0), .cw_rdata(), .cw_ack(), .cw_irq(),
    .px_we(), .px_re(), .px_rdata(8'd0), .px_ev_vsync(1'b0), .px_ev_flip(1'b0), .build(32'd0), .ddr_cal(64'd0),
    .dbg_re(1'b0), .dbg_addr(12'd0), .j_rdata(), .j_rvalid(),
    .ui_clk(ui_clk), .ui_rst(1'b0),
    .e_addr(e_addr), .e_cmd(e_cmd), .e_en(e_en), .e_rdy(e_rdy), .e_wdf_data(e_wdf_data), .e_wdf_mask(), .e_wdf_wren(e_wdf_wren),
    .drv_tgl(), .drv_addr(), .drv_we(), .drv_wdata(), .drv_be(), .drv_done_tgl(1'b0), .drv_done_rdata(128'd0));

  // av_rgb.v py_d / py_run / py_max (initial value 311)
  reg [8:0] py_d = 0, py_max = 9'd311, py_run = 0;
  always @(posedge sys_clk) begin
    py_d <= pix_y;
    if (pix_y == 9'd0 && py_d != 9'd0) begin py_max <= py_run; py_run <= 9'd0; end
    else if (pix_y > py_run) py_run <= pix_y;
  end
  // the host's e_ port: ready at random; the rows of the four buffers written (base 0x01D00000, stride 0x00100000 bytes = 16-bit units 0xE80000 / 0x80000)
  reg rowhit [0:1023];
  integer rh;
  initial for (rh = 0; rh < 1024; rh = rh + 1) rowhit[rh] = 0;
  integer seed = 5;
  integer idx;
  always @(posedge ui_clk) begin
    e_rdy <= ($random(seed) & 3) != 0;
    if (e_en && e_rdy && e_cmd == 3'b000) begin
      idx = e_addr - 27'h0E80000;
      rowhit[(idx / 27'h80000) * 256 + ((idx % 27'h80000) / 280)] = 1;
    end
  end
  integer errs = 0, rows_w, ext_w, r, i;
  reg [7:0] latest;
  initial begin
    repeat (20) @(posedge sys_clk);
    sys_rst = 0;
    for (i = 0; i < FRAMES; i = i + 1) begin
      @(dut.frame_tgl);
      $display("frame %0d complete at %0t ns, overruns %0d", i, $time, dut.fb_over);
    end
    latest = dut.fb_latest;
    $display("T259 av_rgb: py_max %0d -> std 0 takes %0s", py_max, py_max < 9'd288 ? "true" : "false");
    if (py_max < 9'd288) $display("ok   av_rgb takes 60 Hz from pix_y (py_max %0d < 288; S21)", py_max);
    else begin errs = errs + 1; $display("FAIL av_rgb takes 60 Hz from pix_y: py_max %0d is not < 288 (S21)", py_max); end
    rows_w = 0; ext_w = 0;
    for (r = 0; r < 256; r = r + 1) if (rowhit[latest[1:0] * 256 + r]) begin rows_w = rows_w + 1; if (r >= 240) ext_w = ext_w + 1; end
    $display("T259 buffer: rows written in the announced buffer %0d, past row 239: %0d", rows_w, ext_w);
    if (rows_w == 240 && ext_w == 0) $display("ok   every row 0 .. 239 of the announced buffer is written, none above: 240 rows = the 60 Hz window (S22)");
    else begin errs = errs + 1; $display("FAIL rows written %0d, past row 239 %0d", rows_w, ext_w); end
    if (dut.fb_seq >= 8'd2 && latest[7]) $display("ok   a complete frame is announced: latest %0d seq %0d", latest, dut.fb_seq);
    else begin errs = errs + 1; $display("FAIL no complete frame announced: latest %0d seq %0d", latest, dut.fb_seq); end
    $display("%s: %0d errors", errs ? "FAIL" : "PASS ti99_core", errs);
    $finish;
  end
  initial begin #300000000; $display("FAIL timeout, frames %0d", dut.frames); $finish; end
endmodule
