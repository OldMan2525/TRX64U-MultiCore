// T257 fault 5 reopened (board 2026-12-06): the fine scroll R25[3:0] changed once per line must move the captured row dot by dot. c128_x (VDC_WHOLE, VDC64) -> c128_rgbi -> c128_pixw -> a model
// of the host's e_ port, a synthetic font only: character $40 has ONE white dot, bit 7 of every font line, the screen is filled with it, so a row of the picture is a white dot every 8
// dots on the dark green background (R26). The standard PAL screen (R0 $7F R1 80 R2 $66 R4 $26 R7 $20, R27 0), text mode with attributes. A bus process writes R25 = $40 | h after
// every hsync of the VDC (the way the demo writes it once per line); the captured rows (rows 2y of the 400, source line y in rows 2y, 2y+1) are read back from the DDR2 model.
// The window's left edge w_xr is the earliest line start of the frames before: it follows a lower minimum at once and rises only after W_HOLD_N frames in a row with a higher one. The bench
// builds with -DW_HOLD_N=12 (the RTL default is 50, one second at PAL: too many frames for a sim), more than the 8 frames a 7..0 scroller needs to come round. A line with the scroll h is
// placed at x = h - (the anchor's h), the anchor being the lowest h the frames showed (0 in every case below but +hss=12): VICE and the chip place every line against the sync, a fixed
// reference. The expected h of a line is what the bench's writer process WROTE (shadow last_w, read when the line's picture starts), not a signal of the VDC.
//   +hss=K   R25[3:0] = K for the whole frame, K = 0..7: every row's first white dot is at x = 0 (the character grid on the window's left edge for every R25 value, T113 D1; the
//            screen is where it was captured before: the checksum is the one of the older tree, 4f65adc5, asserted), and the rows are identical.
//   +hss=8   the sweep: h = 0, 1, ... 7, 0 ... one value per line: in the last frame the first white dot goes up by one dot per line (mod 8), all 8 phases, and every line's first
//            white dot is at x = its own R25[3:0].
//   +hss=9   the sweep again, but every frame starts at another phase (the writer adds 3 per frame): in each of the reported frames 5..8 every line's first white dot is at x = its own
//            R25[3:0] (the same x for the same h in every frame: the picture does not jump sideways from frame to frame).
//   +hss=10  split screen: the first 80 picture lines R25 = $47 (static), the rest h = 7 - frame (7..0 and round, one value per frame): in each reported frame the static lines are at x = 7
//            and the scroller's lines at x = h (the anchor is the h = 0 frame, held for the frames with h > 0).
//   +hss=11  uniform scroller: every line h = 7 - frame: in each reported frame every line is at x = h, no frame-to-frame jump beyond the scroller's own step (the 0 -> 7 wrap is the chip's).
//   +hss=13  geometry change: R0 $7D (the picture starts 16 dots earlier), R25[3:0] = 7 all along, and from the 3rd frame on R0 $7F: the geometry part of the anchor follows in the next frame, so in
//            the reported frames (arming after 4 frames, report 2 is 7 or more frames after the change, fewer than W_HOLD_N) every line is at x = 0 (h - 7), not 16 as an anchor held by the change would leave it.
//   +hss=14  mode change: R25 $40 (attributes on, h = 0), from the 3rd frame on R25 $07 (attributes off, h = 7; R26's foreground is white, so the picture is the same one-dot font): R25[7:4] differs, the held
//            ps resets, the anchor follows in the next frame: in the reported frames (7 or more frames after the change, fewer than W_HOLD_N) every line is at x = 0 (h - 7), not 7 as a held ps would leave it.
//   +hss=12  R25[3:0] = 0, then 5 from the 4th frame on: the anchor (0) is held W_HOLD_N frames, then rises to 5: in the reported frames, well after that, every line is at x = 0 (convergence).
// Result: `PASS tb_c128_techtech` / `FAILED`.
`timescale 1ns / 1ps
module tb_c128_techtech;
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

    // ---- the shadow of what the writer process below wrote: last_w = the R25[3:0] of the last write, hsh[frame % 4][line] = last_w when that line's picture started
    wire ah = dut.act_h, av = dut.act_v;
    reg av_prev = 1'b0, ah_prev = 1'b0;
    integer vf = 0, sln = 0;
    integer last_w = 7;
    integer hsh [0:4*240-1];
    always @(posedge clk) if (ce && wr_en) begin
        if (av && !av_prev) begin vf = vf + 1; sln = -1; end
        if (av && ah && !ah_prev) begin sln = sln + 1; if (sln < 240) hsh[(vf % 4) * 240 + sln] = last_w; end
        av_prev <= av; ah_prev <= ah;
    end

    integer hss = 7, anc = 0;
    integer nrep = 0, fails = 0;
    reg armed = 1'b0;
    integer want_rep = 8;
    integer got_fr = 0;
    reg [7:0] got_latest = 8'd0;
    always @(frame_tgl) if (armed) begin
        nrep = nrep + 1;
        if (nrep == want_rep) begin got_fr = vf; got_latest = latest; end
        if ((hss == 9 && nrep >= 5 && nrep <= 8) || (hss >= 10 && nrep >= 2 && nrep <= 9)) begin
            repeat (3000) @(posedge clk);             // the DDR2 model has taken the last line by then; the next report is a frame away
            truth(latest[1:0], vf, 1);
            $display("     frame report %0d (buffer %0d, VDC frame %0d): line 0 has R25[3:0] = %0d, %0d of 200 lines are not at x = their R25[3:0] - %0d (%0d lines at h 7)", nrep, latest[1:0], vf, hsh[(vf % 4) * 240], tbad, anc, tstat);
            if (tbad != 0) fails = fails + 1;
        end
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

    // a checksum over rows 0..479 of buffer b
    reg [31:0] csum;
    integer r, c;
    reg [15:0] pv;
    task automatic box(input integer b);
        begin
            csum = 32'h811C9DC5;
            for (r = 0; r < 480; r = r + 1)
                for (c = 0; c < 640; c = c + 1) begin
                    pv = pixel_of(b, r, c);
                    csum = (csum ^ {16'd0, pv}) * 32'h01000193;
                end
        end
    endtask

    // every source line's first white dot against the R25[3:0] the writer wrote for the line (shadow hsh of frame fr): the dot is at x = R25[3:0] - anc
    integer tbad, tstat, ty, tx, tc;
    task automatic truth(input integer b, input integer fr, input integer dummy);
        begin
            tbad = 0; tstat = 0;
            for (ty = 0; ty < 200; ty = ty + 1) begin
                tx = -1;
                for (tc = 0; tc < 16 && tx < 0; tc = tc + 1) if (pixel_of(b, 2 * ty, tc) == 16'hFFFF) tx = tc;
                if (hsh[(fr % 4) * 240 + ty] == 7) tstat = tstat + 1;
                if (tx != hsh[(fr % 4) * 240 + ty] - anc) begin
                    if (tbad == 0) $display("     line %0d: first white dot at %0d, expected %0d - %0d", ty, tx, hsh[(fr % 4) * 240 + ty], anc);
                    tbad = tbad + 1;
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

    integer n, hc, wn, x0, nbad, nphase, ln_ok, y;
    reg [7:0] seen;
    reg [2:0] hr_prev, hr;
    integer first_x [0:199];
    reg writing = 1'b0;
    integer fcnt = 0, wf = 0, vl = 0, wv;
    reg r0done = 1'b0;
    always @(posedge dut.sy_v) begin fcnt = fcnt + 1; vl = 0; if (writing) wf = wf + 1; end
    always @(posedge dut.sy_h) vl = vl + 1;
    // once per line: after every rise of the VDC's hsync, R25[3:0]; vl = hsyncs since the vsync, the picture starts at about 64
    initial begin
        hc = 0;
        wait (writing);
        forever begin
            @(posedge dut.sy_h);
            case (hss)
                8:  wv = hc & 7;
                9:  wv = (hc + 3 * fcnt) & 7;
                10: wv = vl < 144 ? 7 : ((7 - fcnt) & 7);
                11: wv = (7 - fcnt) & 7;
                12: wv = wf < 3 ? 0 : 5;
                13: wv = 7;
                14: wv = wf < 3 ? 0 : 7;
                default: wv = hss;
            endcase
            if (hss == 13 && wf == 2 && !r0done) begin wr_reg(8'd0, 8'd127); r0done = 1'b1; end
            wr_reg(8'd25, ((hss == 14 && wf >= 3) ? 8'h00 : 8'h40) | wv);
            last_w = wv;
            hc = hc + 1;
        end
    end
    initial begin
        if (!$value$plusargs("hss=%d", hss)) hss = 7;
        if (hss == 12) anc = 5;
        if (hss == 13 || hss == 14) anc = 7;
        repeat (16) @(posedge clk);
        rst <= 1'b0;
        repeat (70000) @(posedge clk);
        wr_reg(0, hss == 13 ? 125 : 127); wr_reg(1, 80); wr_reg(2, 102); wr_reg(3, 8'h49); wr_reg(4, 8'h26); wr_reg(5, 0); wr_reg(6, 25); wr_reg(7, 8'h20);
        wr_reg(8, 0); wr_reg(9, 7); wr_reg(10, 8'h20); wr_reg(11, 7); wr_reg(12, 0); wr_reg(13, 0); wr_reg(14, 0); wr_reg(15, 0);
        wr_reg(20, 8'h10); wr_reg(21, 0); wr_reg(22, 8'h78); wr_reg(23, 7); wr_reg(24, 8'h00); wr_reg(25, 8'h47); wr_reg(26, 8'hF4);
        wr_reg(27, 0); wr_reg(28, 8'h30); wr_reg(29, 7); wr_reg(34, 125); wr_reg(35, 100); wr_reg(36, 5);
        fill(16'h2000, 8'h00, 4096);
        set_ua(16'h2000 + 8'h40 * 16);
        for (k = 0; k < 16; k = k + 1) put(8'h80);           // character $40: one dot, bit 7
        fill(16'h0000, 8'h40, 4096);
        fill(16'h1000, 8'h0F, 4096);                         // attributes: white
        writing = 1'b1;                                      // from here R25 is written once per line
        repeat (hss >= 10 && hss != 13 && hss != 14 ? 30 : 4) begin
            n = 0; while (!(vb === 1'b1) && n < 4000000) begin @(posedge clk); n = n + 1; end
            n = 0; while (!(vb === 1'b0) && n < 4000000) begin @(posedge clk); n = n + 1; end
        end
        n = 0; while (!(vb === 1'b1) && n < 4000000) begin @(posedge clk); n = n + 1; end
        armed = 1'b1; wr_en = 1'b1;
        n = 0; while (nrep < want_rep + 2 && n < 40000000) begin @(posedge clk); n = n + 1; end
        repeat (30000) @(posedge clk);
        box(got_latest[1:0]);
        $display("     hss %0d: %0d reports, report %0d is buffer %0d b2 %0d, overruns %0d, checksum %08h", hss, nrep, want_rep, got_latest[1:0], got_latest[2], overruns, csum);
        check(nrep >= want_rep + 2, "reports came");
        check(overruns == 16'd0, "no late line (overruns == 0)");
        // the first white dot of every source line (row 2y)
        nbad = 0; seen = 8'd0; ln_ok = 0;
        for (y = 0; y < 200; y = y + 1) begin
            x0 = -1;
            for (c = 0; c < 16 && x0 < 0; c = c + 1) if (pixel_of(got_latest[1:0], 2 * y, c) == 16'hFFFF) x0 = c;
            first_x[y] = x0;
        end
        if (hss >= 9) begin
            check(nrep >= 8, "four frames were checked above");
        end else if (hss < 8) begin
            for (y = 0; y < 200; y = y + 1) if (first_x[y] != 0) begin
                if (nbad == 0) $display("     line %0d: first white dot at %0d, expected 0", y, first_x[y]);
                nbad = nbad + 1;
            end
            check(nbad == 0, "every line's first white dot is at x = 0 (the character grid on the window's left edge)");
            check(csum == 32'h4f65adc5, "the checksum is the one of the older tree");
        end else begin
            for (y = 1; y < 199; y = y + 1) begin
                if (first_x[y] < 0 || first_x[y-1] < 0) nbad = nbad + 1;
                else begin
                    hr = first_x[y]; hr_prev = first_x[y-1];
                    seen[hr] = 1'b1;
                    if (hr != hr_prev + 3'd1) begin
                        if (nbad < 4) $display("     line %0d: h %0d after h %0d (first white dots %0d, %0d)", y, hr, hr_prev, first_x[y], first_x[y-1]);
                        nbad = nbad + 1;
                    end
                end
            end
            truth(got_latest[1:0], got_fr, 0);
            if (tbad != 0) begin nbad = nbad + 1; $display("     %0d of 200 lines are not at x = their R25[3:0]", tbad); end
            nphase = seen[0] + seen[1] + seen[2] + seen[3] + seen[4] + seen[5] + seen[6] + seen[7];
            $display("     sweep: %0d bad steps of 198, %0d of 8 phases seen, lines 0..9 first dots: %0d %0d %0d %0d %0d %0d %0d %0d %0d %0d", nbad, nphase,
                first_x[0], first_x[1], first_x[2], first_x[3], first_x[4], first_x[5], first_x[6], first_x[7], first_x[8], first_x[9]);
            check(nbad == 0 && nphase == 8, "the first white dot goes up by one dot per line (mod 8), all 8 phases");
        end
        if (fails == 0) $display("PASS tb_c128_techtech hss %0d", hss); else $display("FAILED tb_c128_techtech hss %0d: %0d", hss, fails);
        $finish;
    end
endmodule
