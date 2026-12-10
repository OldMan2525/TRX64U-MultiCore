// T257 fault 10 (#122 retest, Rogue-C128): interlaced TEXT (R8 = 3) through c128_x (VDC_WHOLE, VDC64) -> c128_rgbi -> c128_pixw -> a model of the host's e_ port.
// +cfg=0: Busted Boulders' text geometry (R4 $33, R5 7, R6 $30, R7 $32, R9 9, R23 9: 10-line characters, 48 rows = 480 rows of the woven picture)
// +cfg=1: Rogue-C128's "VGA" table (its registers in the game's order: R0 $7E R1 $50 R2 $66 R3 $89 R4 $20 R5 0 R7 $1D R8 3 R9 $0F R22 $78 R23 $0F R36 0 R6 $19:
//         16-line characters, 25 rows = 400 rows).
// A synthetic font only: character $40 + c, line k = $80 | k << 3 | c (bit 7 marks the cell start, bits 6..3 the line of the cell, bits 2..0 the character). Text row r
// holds character $40 + r % 8. Oracle (what a monitor shows, and VICE): row R of the woven picture = line R % L of text row R / L, L = R9 + 1. Every row is read back from the
// buffer the writer reports and compared with the oracle's byte; a row that shows the OTHER line of its pair (k ^ 1) is the fault (the odd and the even lines swapped).
// Which field draws the even character lines depends on the half-line parity of the frame (the two geometries differ), so the writer's field flag has to follow the sync.
// Result: `PASS tb_c128_iltext cfg N` / `FAIL`.
`timescale 1ns / 1ps
module tb_c128_iltext;
    reg clk = 1'b0, ui_clk = 1'b0;
    always #15.859 clk = ~clk;
    always #6.667 ui_clk = ~ui_clk;
    reg rst = 1'b1;
    wire [7:0] dout;
    wire [3:0] rgbi;
    wire ce, hb, vb;
    wire [1:0] vdc_il;
    c128_x dut (.vmode(2'd0), .clk(clk), .rst(rst), .warm(1'b0), .bus_en(bus_en), .vdc_cs(cs), .vdc_we(we), .vdc_rs(rs), .vdc_din(din), .vdc_dout(dout),
        .vicie_cs(1'b0), .vicie_we(1'b0), .vicie_a0(1'b0), .vicie_din(8'd0), .vicie_dout(), .k_sel(), .fast(),
        .vdc_rgbi(rgbi), .vdc_ce(ce), .vdc_hb(hb), .vdc_vb(vb), .vdc_il(vdc_il),
        .vd_clk(1'b0), .vd_addr(16'd0), .vd_we(1'b0), .vd_wdata(8'd0), .vd_rdata(), .vk_clk(clk), .vk_req(18'd0), .vk_ans());
`include "vdc_bus.svh"
    reg wr_en = 1'b0;
    wire [15:0] px;
    c128_rgbi rgbi_i (.rgbi(rgbi), .rgb565(px));
    reg [31:0] fb_base = 32'h0000_0000, fb_stride = 32'h0010_0000;
    wire quiet, frame_tgl;
    wire [7:0] latest, seq;
    wire [15:0] overruns;
    wire [26:0] e_addr;
    wire [2:0] e_cmd;
    wire e_en, e_wdf_wren;
    wire [127:0] e_wdf_data;
    wire [15:0] e_wdf_mask;
    reg e_rdy = 1'b1;
    c128_pixw #(.X0(0), .Y0(0), .COLS(640), .LINES(240), .LINES_IL(240), .LINES_BASE(200)) pw (
        .sys_clk(clk), .sys_rst(rst), .dotst(ce & wr_en), .rgb565(px), .hblank(hb), .vblank(vb), .il(vdc_il[1]), .field(vdc_il[0]),
        .quiet(quiet), .frame_tgl(frame_tgl), .latest(latest), .seq(seq), .overruns(overruns),
        .fb_base(fb_base), .fb_stride(fb_stride), .ui_clk(ui_clk), .ui_rst(1'b0),
        .e_addr(e_addr), .e_cmd(e_cmd), .e_en(e_en), .e_rdy(e_rdy), .e_wdf_data(e_wdf_data),
        .e_wdf_mask(e_wdf_mask), .e_wdf_wren(e_wdf_wren));
    localparam integer NW = 262144, BW = 65536;
    reg [127:0] ddr [0:NW-1];
    integer k;
    initial for (k = 0; k < NW; k = k + 1) ddr[k] = 128'h0;
    always @(posedge ui_clk) begin
        e_rdy <= ($random & 7) != 0;
        if (e_en && e_rdy && e_addr[26:3] < NW) ddr[e_addr[26:3]] = e_wdf_data;
    end

    integer ua_n;
    task automatic set_ua(input [15:0] a); begin wr_reg(8'd18, a[15:8]); wr_reg(8'd19, a[7:0]); end endtask
    task automatic put(input [7:0] v); begin wr_sel(8'd31); wr_dat(v); wait_ready; end endtask
    task automatic fill(input [15:0] a, input [7:0] v, input integer n);
        integer rest, kk;
        begin
            set_ua(a); put(v); rest = n - 1;
            while (rest > 0) begin kk = rest > 256 ? 256 : rest; wr_reg(8'd30, kk[7:0]); rest = rest - kk; end
        end
    endtask
    function [7:0] font(input integer c, input integer kl); begin font = 8'h80 | (kl[3:0] << 3) | c[2:0]; end endfunction

    // the writer's field flag against the sync: the field whose vsync is on an hsync edge is 0 (what the picture's even rows come from in the geometries below)
    integer cfg, L, ROWS, nfld = 0;
    reg vb_d = 1'b1;
    always @(posedge clk) begin
        vb_d <= vb;
        if (!vb && vb_d && wr_en) begin
            nfld = nfld + 1;
            if (nfld <= 6) $display("     field %0d: writer's flag %0d, il %0d, vsync of this field half a line after an hsync: %0d", nfld, vdc_il[0], vdc_il[1], dut.vdc.vmid);
        end
    end

    integer nrep = 0;
    reg armed = 1'b0;
    always @(frame_tgl) if (armed) nrep = nrep + 1;

    function lit(input integer b, input integer rr, input integer x);
        reg [127:0] w; reg [15:0] p;
        begin w = ddr[b * BW + rr * 80 + x / 8]; p = w >> ((x % 8) * 16); lit = (p == 16'hFFFF); end
    endfunction
    integer x0, best, cnt, o, j, rr, tr, kl, exact, swp, other, firstbad, bb, nrows;
    reg [7:0] got, want, want1;
    task check_buf(input integer b);
        begin
            // the cell start: the offset whose dots 8j + o are lit in every cell of row 0 (bit 7 of every font line)
            best = -1; x0 = 0;
            for (o = 0; o < 8; o = o + 1) begin
                cnt = 0; for (j = 0; j < 79; j = j + 1) if (lit(b, 0, o + 8 * j)) cnt = cnt + 1;
                if (cnt > best) begin best = cnt; x0 = o; end
            end
            exact = 0; swp = 0; other = 0; firstbad = -1;
            for (rr = 0; rr < nrows; rr = rr + 1) begin
                tr = rr / L; kl = rr % L;
                got = 0; for (j = 0; j < 8; j = j + 1) got = got | (lit(b, rr, x0 + 8 * 40 + j) ? (8'h80 >> j) : 8'h00);
                want = font(tr % 8, kl); want1 = font(tr % 8, kl ^ 1);
                if (got == want) exact = exact + 1;
                else begin
                    if (got == want1) swp = swp + 1; else other = other + 1;
                    if (firstbad < 0) firstbad = rr;
                    if (other + swp <= 6) $display("     row %0d: text row %0d line %0d expected %02h, got %02h", rr, tr, kl, want, got);
                end
            end
            $display("     buffer %0d (cell start dot %0d, %0d of 79 marks): %0d of %0d rows exact, %0d rows show the other line of their pair, %0d rows other; first bad row %0d",
                b, x0, best, exact, nrows, swp, other, firstbad);
        end
    endtask

    integer n, ri, fails = 0;
    initial begin
        if (!$value$plusargs("cfg=%d", cfg)) cfg = 1;
        repeat (16) @(posedge clk);
        rst <= 1'b0;
        repeat (70000) @(posedge clk);
        // the KERNAL's 80-column set (as tb_c128_pixw), then the font, the screen and the attributes
        wr_reg(0, 126); wr_reg(1, 80); wr_reg(2, 102); wr_reg(3, 8'h49); wr_reg(4, 32); wr_reg(5, 0); wr_reg(6, 25); wr_reg(7, 29);
        wr_reg(8, 0); wr_reg(9, 7); wr_reg(10, 8'h20); wr_reg(11, 7); wr_reg(12, 0); wr_reg(13, 0); wr_reg(14, 0); wr_reg(15, 0);
        wr_reg(20, 8'h10); wr_reg(21, 0); wr_reg(22, 8'h78); wr_reg(23, 8); wr_reg(24, 8'h00); wr_reg(25, 8'h40); wr_reg(26, 8'hF0);
        wr_reg(27, 0); wr_reg(28, 8'h30); wr_reg(29, 7); wr_reg(34, 125); wr_reg(35, 100); wr_reg(36, 5);
        fill(16'h2000, 8'h00, 4096);
        for (ri = 0; ri < 8; ri = ri + 1) begin
            set_ua(16'h2000 + (8'h40 + ri) * 16);
            for (k = 0; k < 16; k = k + 1) put(font(ri, k));
        end
        if (cfg == 0) begin L = 10; ROWS = 48; end else begin L = 16; ROWS = 25; end
        for (ri = 0; ri < ROWS; ri = ri + 1) fill(ri * 80, 8'h40 + (ri % 8), 80);
        fill(16'h1000, 8'h0F, ROWS * 80);
        if (cfg == 0) begin       // Busted Boulders' interlaced text geometry
            wr_reg(0, 8'h7E); wr_reg(1, 8'h50); wr_reg(2, 8'h66); wr_reg(3, 8'h49); wr_reg(4, 8'h33); wr_reg(5, 7); wr_reg(6, 8'h30); wr_reg(7, 8'h32);
            wr_reg(8, 3); wr_reg(9, 9); wr_reg(23, 9);
        end else begin            // Rogue-C128 VGA, in the game's order
            wr_reg(0, 8'h7E); wr_reg(1, 8'h50); wr_reg(2, 8'h66); wr_reg(3, 8'h89); wr_reg(4, 8'h20); wr_reg(5, 8'h00); wr_reg(7, 8'h1D);
            wr_reg(8, 8'h03); wr_reg(9, 8'h0F); wr_reg(22, 8'h78); wr_reg(23, 8'h0F); wr_reg(36, 8'h00); wr_reg(6, 8'h19);
        end
        nrows = ROWS * L; if (nrows > 480) nrows = 480;
        repeat (4) begin
            n = 0; while (!(vb === 1'b1) && n < 4000000) begin @(posedge clk); n = n + 1; end
            n = 0; while (!(vb === 1'b0) && n < 4000000) begin @(posedge clk); n = n + 1; end
        end
        n = 0; while (!(vb === 1'b1) && n < 4000000) begin @(posedge clk); n = n + 1; end
        armed = 1'b1; wr_en = 1'b1;
        n = 0; while (nrep < 4 && n < 30000000) begin @(posedge clk); n = n + 1; end
        repeat (30000) @(posedge clk);
        $display("     cfg %0d: %0d reports, latest %02h, overruns %0d, %0d fields seen", cfg, nrep, latest, overruns, nfld);
        bb = latest[1:0];
        check_buf(bb);
        if (nrep < 4) begin $display("FAIL: fewer than four woven pictures were reported"); fails = fails + 1; end
        if (exact != nrows) begin $display("FAIL: %0d of %0d rows of the woven picture are not the line the monitor shows", nrows - exact, nrows); fails = fails + 1; end
        if (latest[2] !== (nrows == 480)) begin $display("FAIL: b2 = %0d, expected %0d (480 rows written: %0d)", latest[2], nrows == 480, nrows == 480); fails = fails + 1; end
        if (overruns != 16'd0) begin $display("FAIL: late line (overruns %0d)", overruns); fails = fails + 1; end
        if (fails == 0) $display("PASS tb_c128_iltext cfg %0d (%0d rows exact)", cfg, exact); else $display("FAILED tb_c128_iltext cfg %0d: %0d", cfg, fails);
        $finish;
    end
endmodule
