// Issue #280: a reset from the menu. The machine runs a stand-in console ROM (reset vector, two VDP writes R7 <= F4, then JMP $) poked into the
// ROM array; a plain reset, then a reset while the menu holds the machine (the hold ends 1 ms after the reset is released, as the menu closes later)
// must each run the program again: three VDP writes. Before the fix the held reset reached the VDP but not the CPU (black screen).
// sh cores/ti99/sim/run_reset.sh
`timescale 1ns/1ps
module tb_reset;
  reg sys_clk = 0, cpu_clk = 0, mclk = 0, ui_clk = 0;
  always #15.28 sys_clk = ~sys_clk;
  always #5.0 cpu_clk = ~cpu_clk;
  always #40.69 mclk = ~mclk;
  always #6.15 ui_clk = ~ui_clk;
  reg sys_rst = 1, reset_req = 0, halt_req = 0;
  ti99_core dut (
    .sys_clk(sys_clk), .sys_rst(sys_rst), .cpu_clk(cpu_clk), .mclk(mclk), .vmode(2'd1), .reset_req(reset_req), .halt_req(halt_req), .halted(), .running(),
    .keys(64'd0), .joy1(5'd0), .joy2(5'd0), .restore(1'b0),
    .dma_req_tgl(1'b0), .dma_addr(16'd0), .dma_we(1'b0), .dma_wdata(8'd0), .dma_done_tgl(), .dma_rdata(),
    .pix_color(), .pix_x(), .pix_y(),  .audio_l(), .audio_r(),
    .cw_we(1'b0), .cw_re(1'b0), .cw_addr(17'd0), .cw_wdata(8'd0), .cw_rdata(), .cw_ack(), .cw_irq(),
    .px_we(), .px_re(), .px_rdata(8'd0), .px_ev_vsync(1'b0), .px_ev_flip(1'b0), .build(32'd0), .ddr_cal(64'd0),
    .dbg_re(1'b0), .dbg_addr(12'd0), .j_rdata(), .j_rvalid(),
    .ui_clk(ui_clk), .ui_rst(1'b0),
    .e_addr(), .e_cmd(), .e_en(), .e_rdy(1'b1), .e_wdf_data(), .e_wdf_mask(), .e_wdf_wren(),
    .drv_tgl(), .drv_addr(), .drv_we(), .drv_wdata(), .drv_be(), .drv_done_tgl(1'b0), .drv_done_rdata(128'd0));
  integer writes = 0;
  always @(posedge sys_clk) if (dut.tib.vdp.cpuifc.reg_wstrobe && dut.tib.vdp.cpuifc.reg_addr == 3'd7 && dut.tib.vdp.cpuifc.reg_wdata == 8'hF4) begin
    writes = writes + 1; $display("VDP R7 <= F4 at %0t ns (write %0d)", $time, writes);
  end
  reg [15:0] prog [0:15];
  integer i;
  initial begin
    for (i = 0; i < 4096; i = i + 1) begin dut.tib.rom.romh[i] = 8'h10; dut.tib.rom.roml[i] = 8'hFF; end   // JMP $ everywhere
    prog[0] = 16'h83E0; prog[1] = 16'h0010;
    prog[8] = 16'h0201; prog[9] = 16'hF400; prog[10] = 16'hD801; prog[11] = 16'h8C02;
    prog[12] = 16'h0201; prog[13] = 16'h8700; prog[14] = 16'hD801; prog[15] = 16'h8C02;
    for (i = 0; i < 16; i = i + 1) if (i < 2 || i >= 8) begin dut.tib.rom.romh[i] = prog[i][15:8]; dut.tib.rom.roml[i] = prog[i][7:0]; end
    dut.tib.rom.romh[16] = 8'h10; dut.tib.rom.roml[16] = 8'hFF;
    repeat (20) @(posedge sys_clk); sys_rst = 0;
    #300000;
    $display("before reset: %0d", writes);
    reset_req = 1; #20000; reset_req = 0;
    #300000;
    $display("after reset_req: %0d", writes);
    halt_req = 1; #5000; reset_req = 1; #20000; reset_req = 0; #1000000; halt_req = 0;   // the menu holds the machine for a while after the reset (1 ms here)
    #300000;
$display("after held reset: %0d", writes);
    $display("%s", writes == 3 ? "PASS reset" : "FAIL reset");
    $finish;
  end
endmodule
