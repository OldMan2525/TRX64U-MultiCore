// T257 fault 9 (#122 retest, board 2026-11-29 and the reporter's pictures): the capture window of the frame writer is placed by the VDC's syncs, so R1/R2 (width, hsync
// position) and R4-R7, R9 (height, vsync position) move a picture inside the buffer as they move it on a monitor. c128_x (VDC_WHOLE, VDC64) -> c128_rgbi -> c128_pixw -> a model of the
// host's e_ port, a synthetic font only: character $40 is a solid cell (white, every line $FF), the screen is filled with it, the background (R26) is dark green; the picture is then
// the white box, and its bounding box in the buffer (rows 0..479 of 640 dots, every source line in two rows) is what is checked.
//   +cfg=0  the KERNAL's 80-column screen, NTSC (R0 $7E R2 $66 R4 $20 R7 $1D): the buffer is the VDC's own picture at 0, 0: every one of the 400 rows equals the line of the VDC's active
//           stream (the bench's shadow, taken from the VDC's act_h / act_v, not from the writer's window), b2 = 0; the bounding box is 640 x 400 at 0, 0. A checksum of the buffer is printed
//           (the same line of an older tree is the proof that the buffer is byte for byte what it was).
//   +cfg=1  the standard screen of the register lists (R0 $7F R2 $66 R4 $26 R7 $20), PAL: the same checks.
//   +cfg=2  a 40-character screen (R1 $28) with R2 $52 (the standard $66 less 20 characters = 160 dots): the picture is centred in the 640-dot window, 160 dots from each side.
//   +cfg=3  rfovdc2's plasma registers (R1 $38, R2 $5A, R4 $4D, R5 4, R6 $30, R7 $3D, R9 3, R23 3) against cfg 1: the box is 448 x 192 and sits 96 dots to the right and 12 lines (24 rows)
//           lower than cfg 1's, whose box is at 0, 0. (R5 and R4 are the frame's 316 lines; the +12 is the distance from the vsync to the first line of the picture, 64 lines for cfg 1.)
//   +cfg=4  information only: the 40-character screen with the KERNAL's R0 $7E (one character less per line): its box is printed (the window opens at the dot of the R0 $7F screen).
// Result: `PASS tb_c128_vdcpos cfg N` / `FAILED`.
`timescale 1ns / 1ps
module tb_c128_vdcpos;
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

    // ---- the bench's palette (its own copy of the two entries it needs) and the shadow of the VDC's OWN picture (its active stream, not the writer's window)
    function [15:0] pal(input [3:0] c);
        case (c)
            4'h0: pal = 16'h0000; 4'h4: pal = 16'h0540; 4'hF: pal = 16'hFFFF;
            default: pal = 16'h1234;
        endcase
    endfunction
    wire ah = dut.act_h, av = dut.act_v;
    reg av_prev = 1'b0, ah_prev = 1'b0;
    integer vf = 0, sln = 0, sxx = 0;
    localparam integer FS = 640 * 240;
    reg [3:0] sh [0:4*FS-1];
    integer scnt [0:3];
    always @(posedge clk) if (ce && wr_en) begin
        if (av && !av_prev) begin vf = vf + 1; sln = -1; scnt[vf % 4] = 0; end
        if (av) begin
            if (ah && !ah_prev) begin sln = sln + 1; sxx = 0; scnt[vf % 4] = sln + 1; end
            if (ah && sln >= 0 && sln < 240 && sxx < 640) sh[(vf % 4) * FS + sln * 640 + sxx] = rgbi;
            if (ah) sxx = sxx + 1;
        end
        av_prev <= av; ah_prev <= ah;
    end

    integer nrep = 0, fails = 0;
    reg armed = 1'b0;
    integer want_rep = 8;
    integer got_fr = 0;
    reg [7:0] got_latest = 8'd0;
    always @(frame_tgl) if (armed) begin
        nrep = nrep + 1;
        if (nrep == want_rep) begin got_fr = vf; got_latest = latest; end
    end

    task automatic set_ua(input [15:0] a); begin wr_reg(8'd18, a[15:8]); wr_reg(8'd19, a[7:0]); end endtask
    task automatic put(input [7:0] v); begin wr_sel(8'd31); wr_dat(v); wait_ready; end endtask
    task automatic fill(input [15:0] a, input [7:0] v, input integer n);
        integer rest, kk;
        begin
            set_ua(a); put(v); rest = n - 1;
            while (rest > 0) begin kk = rest > 256 ? 256 : rest; wr_reg(8'd30, kk[7:0]); rest = rest - kk; end
        end
    endtask

    function [15:0] pixel_of(input integer b, input integer rr, input integer x);
        reg [127:0] w;
        begin w = ddr[b * BW + rr * 80 + x / 8]; pixel_of = w >> ((x % 8) * 16); end
    endfunction

    // the bounding box of the white pixels of buffer b, and a checksum over rows 0..479
    integer bx0, bx1, by0, by1, bwhite;
    reg [31:0] csum;
    integer r, c;
    reg [15:0] pv;
    task automatic box(input integer b);
        begin
            bx0 = 9999; bx1 = -1; by0 = 9999; by1 = -1; bwhite = 0; csum = 32'h811C9DC5;
            for (r = 0; r < 480; r = r + 1)
                for (c = 0; c < 640; c = c + 1) begin
                    pv = pixel_of(b, r, c);
                    csum = (csum ^ {16'd0, pv}) * 32'h01000193;
                    if (pv == 16'hFFFF) begin
                        bwhite = bwhite + 1;
                        if (c < bx0) bx0 = c; if (c > bx1) bx1 = c;
                        if (r < by0) by0 = r; if (r > by1) by1 = r;
                    end
                end
        end
    endtask

    // the buffer against the VDC's own picture of frame fr: source line y in rows 2y, 2y+1 for the lines both have, the dots after the picture and the rows after it only checked as non-white
    integer bad, first_r, first_c, ln;
    reg [15:0] exp, got;
    task automatic cmp_own(input integer b, input integer fr);
        begin
            bad = 0; first_r = -1; first_c = -1;
            ln = scnt[fr % 4]; if (ln > 200) ln = 200;
            for (r = 0; r < 2 * ln; r = r + 1)
                for (c = 0; c < 640; c = c + 1) begin
                    exp = pal(sh[(fr % 4) * FS + (r / 2) * 640 + c]);
                    got = pixel_of(b, r, c);
                    if (got !== exp) begin
                        if (bad == 0) begin first_r = r; first_c = c; $display("     row %0d col %0d: %h, expected %h (frame %0d buffer %0d)", r, c, got, exp, fr, b); end
                        bad = bad + 1;
                    end
                end
        end
    endtask

    task automatic check(input ok, input [8*120-1:0] what);
        begin
            if (ok) $display("ok   %0s", what);
            else begin $display("FAIL %0s", what); fails = fails + 1; end
        end
    endtask

    integer cfg, n, ri, ci;
    integer rr0, rr1, rr2, rr3, rr4, rr5, rr6, rr7, rr9, rr23, nrows_scr;
    initial begin
        if (!$value$plusargs("cfg=%d", cfg)) cfg = 0;
        repeat (16) @(posedge clk);
        rst <= 1'b0;
        repeat (70000) @(posedge clk);
        // registers of the screen under test (R0..R7, R9, R23); R8 = 0 (no interlace), text, attributes, 8-dot cells, R26 = $F4
        rr0 = 8'h7E; rr1 = 80; rr2 = 8'h66; rr3 = 8'h49; rr4 = 32; rr5 = 0; rr6 = 25; rr7 = 29; rr9 = 7; rr23 = 7;
        case (cfg)
            0: ;
            1: begin rr0 = 8'h7F; rr4 = 8'h26; rr7 = 8'h20; end
            2: begin rr0 = 8'h7F; rr4 = 8'h26; rr7 = 8'h20; rr1 = 8'h28; rr2 = 8'h52; end
            3: begin rr0 = 8'h7F; rr1 = 8'h38; rr2 = 8'h5A; rr4 = 8'h4D; rr5 = 4; rr6 = 8'h30; rr7 = 8'h3D; rr9 = 3; rr23 = 3; end
            4: begin rr0 = 8'h7E; rr4 = 8'h26; rr7 = 8'h20; rr1 = 8'h28; rr2 = 8'h52; end
            default: ;
        endcase
        wr_reg(0, 126); wr_reg(1, 80); wr_reg(2, 102); wr_reg(3, 8'h49); wr_reg(4, 32); wr_reg(5, 0); wr_reg(6, 25); wr_reg(7, 29);
        wr_reg(8, 0); wr_reg(9, 7); wr_reg(10, 8'h20); wr_reg(11, 7); wr_reg(12, 0); wr_reg(13, 0); wr_reg(14, 0); wr_reg(15, 0);
        wr_reg(20, 8'h10); wr_reg(21, 0); wr_reg(22, 8'h78); wr_reg(23, 8); wr_reg(24, 8'h00); wr_reg(25, 8'h47); wr_reg(26, 8'hF4);
        wr_reg(27, 0); wr_reg(28, 8'h30); wr_reg(29, 7); wr_reg(34, 125); wr_reg(35, 100); wr_reg(36, 5);
        fill(16'h2000, 8'h00, 4096);
        set_ua(16'h2000 + 8'h40 * 16);
        for (k = 0; k < 16; k = k + 1) put(8'hFF);          // character $40: a solid cell
        fill(16'h0000, 8'h40, 4096);                         // the screen: all $40
        fill(16'h1000, 8'h0F, 4096);                         // attributes: white
        // the screen under test, in the order of the register table
        wr_reg(0, rr0); wr_reg(1, rr1); wr_reg(2, rr2); wr_reg(3, rr3); wr_reg(4, rr4); wr_reg(5, rr5); wr_reg(6, rr6); wr_reg(7, rr7); wr_reg(9, rr9); wr_reg(23, rr23);
        repeat (4) begin
            n = 0; while (!(vb === 1'b1) && n < 4000000) begin @(posedge clk); n = n + 1; end
            n = 0; while (!(vb === 1'b0) && n < 4000000) begin @(posedge clk); n = n + 1; end
        end
        n = 0; while (!(vb === 1'b1) && n < 4000000) begin @(posedge clk); n = n + 1; end
        armed = 1'b1; wr_en = 1'b1;
        n = 0; while (nrep < want_rep + 2 && n < 40000000) begin @(posedge clk); n = n + 1; end
        repeat (30000) @(posedge clk);
        $display("     cfg %0d: R0 $%02h R1 $%02h R2 $%02h R4 $%02h R5 %0d R6 $%02h R7 $%02h R9 %0d: %0d reports, report %0d is buffer %0d b2 %0d, overruns %0d",
            cfg, rr0, rr1, rr2, rr4, rr5, rr6, rr7, rr9, nrep, want_rep, got_latest[1:0], got_latest[2], overruns);
        box(got_latest[1:0]);
        $display("     box: dots %0d..%0d (width %0d), rows %0d..%0d (height %0d rows), %0d white dots, checksum %08h", bx0, bx1, bx1 - bx0 + 1, by0, by1, by1 - by0 + 1, bwhite, csum);
        check(nrep >= want_rep + 2, "reports came");
        check(overruns == 16'd0, "no late line (overruns == 0)");
        case (cfg)
        0, 1: begin
            cmp_own(got_latest[1:0], got_fr);
            check(bad == 0 && ln == 200, "every one of the 400 rows is the line of the VDC's own picture (picture at 0, 0, source line y in rows 2y, 2y+1)");
            check(got_latest[2] === 1'b0, "b2 = 0 (400 rows)");
            check(bx0 == 0 && bx1 == 639 && by0 == 0 && by1 == 399, "the box is 640 x 400 at 0, 0");
        end
        2: begin
            check(bx0 == 160 && bx1 == 479, "the 320-dot picture is centred: 160 dots from the left, 160 from the right");
            check(by0 == 0 && by1 == 399 && got_latest[2] === 1'b0, "its 200 lines are rows 0..399, b2 = 0 (the standard height and place)");
        end
        3: begin
            check(bx0 == 96 && bx1 == 96 + 448 - 1, "the plasma's 448-dot picture is 96 dots right of the standard screen's left edge (0)");
            check(by0 == 24 && by1 == 24 + 2 * 192 - 1, "its 192 lines start 12 lines (24 rows) below the standard screen's top (row 0)");
            check(got_latest[2] === 1'b1, "b2 = 1 (the picture ends in line 204: 480 rows are this picture)");
        end
        default: ;
        endcase
        if (fails == 0) $display("PASS tb_c128_vdcpos cfg %0d", cfg); else $display("FAILED tb_c128_vdcpos cfg %0d: %0d", cfg, fails);
        $finish;
    end
endmodule
