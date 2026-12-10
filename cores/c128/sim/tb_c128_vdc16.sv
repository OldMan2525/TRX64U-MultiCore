// T257 D12 "the VDC runs at 16.000 MHz": the length of a VDC line and frame in sys clocks, per System Mode. c128_x (VDC_WHOLE, VDC64) driven as the CPU does; written for this project.
// R0 = 126 (127 characters of 8 dots), R4 $26 / R5 0 / R9 7 (312 lines): a line is 127 x 8 dots = 63.5 us at 16.000 MHz. The bench counts the dot strobes (`vdc_ce`), the hsync edges
// and the sys clocks between two vsync edges (a whole frame, three frames in a row) and compares the clocks with dots x f_sys / 16 MHz, an exact rational per System Mode
// (N / D = 16 MHz / f_sys: 576/1135, 4608/9425, 2112/4325, 3584/7075, host/mode_ctl.v): the clocks of a frame may differ from it by less than one sys clock, so a frame is
// as long as the chip's to a part in 600,000. +vmode=0..3 (PAL, NTSC, PAL-60, NTSC-50), +dbl=1 for double width (R25 bit 4): the dots are those of the double-width geometry
// (counted, not assumed), every dot is two 16 MHz periods, and the clocks are dots x 2 x f_sys / 16 MHz.
// -DOLD_RTL builds against the tree before D12 (no `vmode` port; the VDC enable is every second clock): the measurement before the change.
// Result: `PASS tb_c128_vdc16 vmode N dbl D` / `FAILED`.
`timescale 1ns / 1ps
module tb_c128_vdc16;
    reg clk = 1'b0;
    always #15.859 clk = ~clk;
    reg rst = 1'b1;
    wire [7:0] dout;
    wire [3:0] rgbi;
    wire ce, hb, vb;
    wire [1:0] vdc_il;
    reg [1:0] vmode = 2'd0;
`ifdef OLD_RTL
    c128_x dut (.clk(clk), .rst(rst), .warm(1'b0), .bus_en(bus_en), .vdc_cs(cs), .vdc_we(we), .vdc_rs(rs), .vdc_din(din), .vdc_dout(dout),
`else
    c128_x dut (.vmode(vmode), .clk(clk), .rst(rst), .warm(1'b0), .bus_en(bus_en), .vdc_cs(cs), .vdc_we(we), .vdc_rs(rs), .vdc_din(din), .vdc_dout(dout),
`endif
        .vicie_cs(1'b0), .vicie_we(1'b0), .vicie_a0(1'b0), .vicie_din(8'd0), .vicie_dout(), .k_sel(), .fast(),
        .vdc_rgbi(rgbi), .vdc_ce(ce), .vdc_hb(hb), .vdc_vb(vb), .vdc_il(vdc_il),
        .vd_clk(1'b0), .vd_addr(16'd0), .vd_we(1'b0), .vd_wdata(8'd0), .vd_rdata(), .vk_clk(clk), .vk_req(18'd0), .vk_ans());
`include "vdc_bus.svh"

    // the frame counters, on the dot strobe: the syncs change on it
    wire sv = dut.sy_v, sh = dut.sy_h;
    reg sv_p = 1'b0, sh_p = 1'b0;
    longint dots = 0, lines = 0, t0 = 0;
    longint f_dots [0:7], f_lines [0:7], f_clks [0:7];
    integer nf = 0;
    reg armed = 1'b0;
    integer gap_min = 99, gap_max = 0, gap_n = 0, gap_c = 0;
    always @(posedge clk) begin
        gap_c <= gap_c + 1;
        if (ce) begin
            if (armed && gap_n > 0) begin if (gap_c < gap_min) gap_min = gap_c; if (gap_c > gap_max) gap_max = gap_c; end
            gap_n <= gap_n + 1; gap_c <= 1;
            dots <= dots + 1;
            if (sh && !sh_p) lines <= lines + 1;
            if (sv && !sv_p) begin
                if (armed && nf < 8) begin
                    f_dots[nf] = dots; f_lines[nf] = lines; f_clks[nf] = cyc - t0;
                    nf = nf + 1;
                end
                dots <= 1; lines <= (sh && !sh_p) ? 1 : 0; t0 = cyc;
            end
            sv_p <= sv; sh_p <= sh;
        end
    end

    longint fn, fd;
    integer dbl, i, fails;
    longint dif, exp_lines;
    initial begin
        fails = 0;
        if (!$value$plusargs("vmode=%d", i)) i = 0;
        vmode = i[1:0];
        if (!$value$plusargs("dbl=%d", dbl)) dbl = 0;
        case (vmode) 2'd1: begin fn = 4608; fd = 9425; end 2'd2: begin fn = 2112; fd = 4325; end 2'd3: begin fn = 3584; fd = 7075; end default: begin fn = 576; fd = 1135; end endcase
        repeat (16) @(posedge clk);
        rst <= 1'b0;
        repeat (70000) @(posedge clk);
        wr_reg(0, 126); wr_reg(1, 80); wr_reg(2, 102); wr_reg(3, 8'h49); wr_reg(4, 8'h26); wr_reg(5, 0); wr_reg(6, 25); wr_reg(7, 8'h20);
        wr_reg(8, 0); wr_reg(9, 7); wr_reg(22, 8'h78); wr_reg(23, 7); wr_reg(25, dbl ? 8'h57 : 8'h47); wr_reg(26, 8'hF4);
        repeat (700000) @(posedge clk);                 // the registers take effect at the next frame; one frame is 640k clocks at 1 dot per two clocks
        sv_p = sv;
        armed = 1'b1;
        while (nf < 4) @(posedge clk);
        armed = 1'b0;
        exp_lines = 312;
        for (i = 1; i < 4; i = i + 1) begin
            // clocks of the frame against dots x D / N x (1 or 2): the difference in units of 1 / N clock must stay below N
            dif = f_clks[i] * fn - f_dots[i] * fd * (dbl ? 2 : 1);
            if (dif < 0) dif = -dif;
            $display("     frame %0d: %0d lines, %0d dots, %0d sys clocks (exact %0d.%03d), difference %0d / %0d clock", i, f_lines[i], f_dots[i], f_clks[i],
                (f_dots[i] * fd * (dbl ? 2 : 1)) / fn, ((f_dots[i] * fd * (dbl ? 2 : 1)) % fn) * 1000 / fn, dif, fn);
            if (!(dif < fn)) begin $display("FAIL frame %0d is not as long as 16 MHz makes it", i); fails = fails + 1; end
            if (f_lines[i] != exp_lines) begin $display("FAIL frame %0d has %0d lines, expected %0d", i, f_lines[i], exp_lines); fails = fails + 1; end
            if (!dbl && f_dots[i] != 312 * 127 * 8) begin $display("FAIL frame %0d has %0d dots, expected %0d", i, f_dots[i], 312 * 127 * 8); fails = fails + 1; end
        end
        $display("     a line (frame 3): %0d sys clocks = %0d.%03d us at this System Mode; spacing of the dot strobes %0d..%0d sys clocks (last 3 frames included)",
            f_clks[3] / f_lines[3], (f_clks[3] * 1000000 / f_lines[3]) / (vmode == 0 ? 31528 : vmode == 1 ? 32726 : vmode == 2 ? 32765 : 31585) / 1000,
            ((f_clks[3] * 1000000 / f_lines[3]) / (vmode == 0 ? 31528 : vmode == 1 ? 32726 : vmode == 2 ? 32765 : 31585)) % 1000, gap_min, gap_max);
        if (fails == 0) $display("PASS tb_c128_vdc16 vmode %0d dbl %0d", vmode, dbl);
        else $display("FAILED tb_c128_vdc16 vmode %0d dbl %0d (%0d)", vmode, dbl, fails);
        $finish;
    end
    initial begin #4000000000; $display("FAILED tb_c128_vdc16: timeout"); $finish; end
endmodule
