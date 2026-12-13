// The whole ti99_core with a stand-in console ROM that jumps into a cartridge kept in DDR2 (a model of the host's drive port answering
// with 0.3-0.6 us delay): the real TMS9900, multiplexer and ready path run bank 0, a CLR @>6002 switches to bank 1, which runs on.
// Each bank writes its own VDP R7 value once. sh cores/ti99/sim/run_cartcore.sh
`timescale 1ns/1ps
module tb_cartcore;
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
    .drv_tgl(dreq), .drv_addr(daddr), .drv_we(dwe), .drv_wdata(), .drv_be(), .drv_done_tgl(ddone), .drv_done_rdata(dline));
  // the host's drive port: the cartridge image at word 0x0C00000 (byte 0x1800000), 2 banks of 8 KB; a line comes back after 0.3-0.6 us
  wire dreq, dwe; wire [25:0] daddr; reg ddone = 0; reg [127:0] dline = 0;
  reg [7:0] cimg [0:16383];
  reg r1 = 0, r2 = 0, seen = 0; integer k, lines = 0;
  always @(posedge cpu_clk) begin
    r1 <= dreq; r2 <= r1;
    if (r2 != seen) begin
      seen <= r2;
      repeat (30 + ($random & 31)) @(posedge cpu_clk);
      if (!dwe) begin
        for (k = 0; k < 16; k = k + 1) dline[8 * k +: 8] <= cimg[(({daddr - 26'h0C00000, 1'b0}) & 16'h3FF0) + k];
        lines = lines + 1;
      end
      @(posedge cpu_clk); ddone <= ~ddone;
    end
  end
  integer f4 = 0, f5 = 0;
  always @(posedge sys_clk) if (dut.tib.vdp.cpuifc.reg_wstrobe && dut.tib.vdp.cpuifc.reg_addr == 3'd7) begin
    if (dut.tib.vdp.cpuifc.reg_wdata == 8'hF4) f4 = f4 + 1;
    if (dut.tib.vdp.cpuifc.reg_wdata == 8'hF5) f5 = f5 + 1;
    $display("VDP R7 <= %02x at %0t ns", dut.tib.vdp.cpuifc.reg_wdata, $time);
  end
  task cw(input integer at, input [15:0] w); begin cimg[at] = w[15:8]; cimg[at + 1] = w[7:0]; end endtask
  reg [15:0] prog [0:15];
  integer i;
  initial begin
    // the console ROM: reset vector WP >83E0, PC >0010; at >0010 B @>6010 (into the cartridge)
    for (i = 0; i < 4096; i = i + 1) begin dut.tib.rom.romh[i] = 8'h10; dut.tib.rom.roml[i] = 8'hFF; end
    dut.tib.rom.romh[0] = 8'h83; dut.tib.rom.roml[0] = 8'hE0; dut.tib.rom.romh[1] = 8'h00; dut.tib.rom.roml[1] = 8'h10;
    dut.tib.rom.romh[8] = 8'h04; dut.tib.rom.roml[8] = 8'h60; dut.tib.rom.romh[9] = 8'h60; dut.tib.rom.roml[9] = 8'h10;
    // the cartridge: bank 0 >6010: R7 <= F4, CLR @>6002 (bank 1); bank 1 goes on at >6024: R7 <= F5, JMP $
    for (i = 0; i < 16384; i = i + 2) cw(i, 16'h10FF);
    cw(16'h10, 16'h0201); cw(16'h12, 16'hF400); cw(16'h14, 16'hD801); cw(16'h16, 16'h8C02);
    cw(16'h18, 16'h0201); cw(16'h1A, 16'h8700); cw(16'h1C, 16'hD801); cw(16'h1E, 16'h8C02);
    cw(16'h20, 16'h04E0); cw(16'h22, 16'h6002);
    cw(16'h2024, 16'h0201); cw(16'h2026, 16'hF500); cw(16'h2028, 16'hD801); cw(16'h202A, 16'h8C02);
    cw(16'h202C, 16'h0201); cw(16'h202E, 16'h8700); cw(16'h2030, 16'hD801); cw(16'h2032, 16'h8C02);
    cw(16'h2034, 16'h10FF);
    repeat (20) @(posedge sys_clk);
    force dut.tib.crom.bank_mask = 8'h01;                // two banks (the app's control write, width 1)
    sys_rst = 0;
    #600000;
    $display("cartridge lines fetched: %0d; R7 <= F4: %0d, R7 <= F5: %0d", lines, f4, f5);
    $display("%s", (f4 == 1 && f5 == 1 && lines > 0) ? "PASS cartridge in DDR2 (the CPU ran bank 0, switched, ran bank 1)" : "FAIL cartridge in DDR2");
    $finish;
  end
endmodule
