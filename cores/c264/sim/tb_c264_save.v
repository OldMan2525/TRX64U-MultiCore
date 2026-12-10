// T214, LOCAL ONLY (the ROMs are third-party and never in the repository): SAVE and LOAD of the whole C264 core with real 264 ROMs.
// Boots like tb_c264_boot.v, writes TAPE_PIN (0x0B2) = 0x13 (the app's "External datasette"), holds SENSE low (PLAY+RECORD pressed).
//  - default: pokes 10 PRINT "A", types SAVE"T", logs every edge of tp_write and tp_motor_on to <OUT>.edges (ps) until the motor has been off 500 ms.
//  - +REPLAY=file (ns per level, from save_edges.py): types LOAD and plays the file on the READ pin, standing still while MOTOR is off, until a second READY. is on screen.
// Plusargs: +KERNAL=hex +BASIC=hex +MS=boot ms +OUT=prefix +MAXMS=machine ms limit after typing [+REPLAY=file]. Run: sh run_boot.sh with TB=tb_c264_save, PLUSARGS="+MAXMS=.. +REPLAY=..".
`timescale 1ns / 1ps
module tb_c264_save;
    reg sys_clk = 0, cpu_clk = 0, mclk = 0, ui_clk = 0;
    always #15.859 sys_clk = ~sys_clk;
    always #5 cpu_clk = ~cpu_clk;
    always #40.69 mclk = ~mclk;
    always #6.667 ui_clk = ~ui_clk;
    reg sys_rst = 1, reset_req = 1;
    reg halt_req = 0;
    reg rd_pin = 1, sense_pin = 1;
    wire tp_motor_on, tp_write;
    wire [7:0] tp_pin;
    reg [63:0] keys = 0;
    wire halted, running;
    reg dma_req_tgl = 0, dma_we = 0, dma_rom = 0;
    reg [15:0] dma_addr = 0;
    reg [7:0] dma_wdata = 0;
    wire dma_done_tgl;
    wire [7:0] dma_rdata;
    wire win_use, win_rom, win_we;
    wire [15:0] win_addr;
    wire [7:0] win_wd, ram_rdata;
    wire [3:0] pix_color;
    wire [9:0] pix_x;
    wire [8:0] pix_y;
    wire signed [23:0] audio_l, audio_r;
    reg cw_we = 0, cw_re = 0;
    reg [16:0] cw_addr = 0;
    reg [7:0] cw_wdata = 0;
    wire [7:0] cw_rdata;
    wire iec_atn_o, iec_clk_o, iec_data_o;
    wire [26:0] e_addr;
    wire [2:0] e_cmd;
    wire e_en, e_wdf_wren;
    wire [127:0] e_wdf_data;
    wire [15:0] e_wdf_mask;
    reg e_rdy = 1;
    c264_core dut (
        .sys_clk(sys_clk), .sys_rst(sys_rst), .cpu_clk(cpu_clk), .mclk(mclk), .ui_clk(ui_clk), .ui_rst(1'b0),
        .reset_req(reset_req), .halt_req(halt_req), .halted(halted), .running(running),
        .keys(keys), .joy1(5'd0), .joy2(5'd0), .restore(1'b0),
        .tp_read_pin(rd_pin), .tp_sense_pin(sense_pin), .tp_motor_on(tp_motor_on), .tp_write(tp_write), .tp_pin(tp_pin), .iec_atn_i(1'b1), .iec_clk_i(1'b1), .iec_data_i(1'b1), .iec_atn_o(iec_atn_o), .iec_clk_o(iec_clk_o), .iec_data_o(iec_data_o),
        .dma_req_tgl(dma_req_tgl), .dma_addr(dma_addr), .dma_we(dma_we), .dma_wdata(dma_wdata), .dma_rom(dma_rom),
        .dma_done_tgl(dma_done_tgl), .dma_rdata(dma_rdata), .dbg_busy(1'b0),
        .win_port_use(win_use), .win_port_addr(win_addr), .win_port_rom(win_rom), .win_port_we(win_we), .win_port_wdata(win_wd),
        .port_req(win_use), .port_addr(win_addr), .port_rom(win_rom), .port_we(win_we), .port_wdata(win_wd), .ram_rdata(ram_rdata),
        .pix_color(pix_color), .pix_x(pix_x), .pix_y(pix_y), .audio_l(audio_l), .audio_r(audio_r),
        .cw_we(cw_we), .cw_re(cw_re), .cw_addr(cw_addr), .cw_wdata(cw_wdata), .cw_rdata(cw_rdata), .cw_ack(), .cw_irq(),
        .px_we(), .px_re(), .px_rdata(8'd0), .px_ev_vsync(1'b0), .px_ev_flip(1'b0),
        .build(32'd0), .ddr_cal(64'd0), .dbg_re(1'b0), .dbg_addr(12'd0), .j_rdata(), .j_rvalid(),
        .e_addr(e_addr), .e_cmd(e_cmd), .e_en(e_en), .e_rdy(e_rdy), .e_wdf_data(e_wdf_data), .e_wdf_mask(e_wdf_mask), .e_wdf_wren(e_wdf_wren));

    // the host's e_ port and the frame buffers (default base 0x1D00000 bytes, stride 0x100000)
    reg [127:0] ddr [0:262143];
    always @(posedge ui_clk) begin
        e_rdy <= 1'b1;
        if (e_en && e_rdy) ddr[((e_addr >> 3) - 27'h1D0000) & 18'h3FFFF] <= e_wdf_data;
    end

    reg [7:0] rom_k [0:16383], rom_b [0:16383], rom_fl [0:16383], rom_fh [0:16383];
    reg [8*200-1:0] f_k, f_b, f_fl, f_fh, outp;
    integer ms, keyms, model, ram, have_func, i;
    reg [7:0] r;
    reg [7:0] scr [0:999];

    task cwr(input [16:0] a, input [7:0] d);
        begin @(posedge cpu_clk); cw_addr <= a; cw_wdata <= d; cw_we <= 1; @(posedge cpu_clk); cw_we <= 0; end
    endtask
    task dma(input rom, input we, input [15:0] a, input [7:0] d, output [7:0] q);
        reg t;
        begin
            t = dma_done_tgl;
            @(posedge sys_clk);
            dma_rom <= rom; dma_we <= we; dma_addr <= a; dma_wdata <= d;
            dma_req_tgl <= ~dma_req_tgl;
            wait (dma_done_tgl != t);
            @(posedge sys_clk);
            q = dma_rdata;
        end
    endtask
    task load_rom(input integer sel, input integer which);
        integer j;
        begin
            cwr(17'h0B0, sel);
            repeat (8) @(posedge sys_clk);
            for (j = 0; j < 16384; j = j + 1) begin
                case (which) 0: r = rom_k[j]; 1: r = rom_b[j]; 2: r = rom_fl[j]; default: r = rom_fh[j]; endcase
                dma(1, 1, (j < 8192 ? 16'h4000 : 16'h2000 - 16'h2000 + 16'h2000) + (j < 8192 ? j : j - 8192), r, r);
            end
        end
    endtask
    function [7:0] asc(input [7:0] c);
        reg [6:0] v;
        begin
            v = c[6:0];
            if (v == 0) asc = "@";
            else if (v <= 26) asc = 8'd64 + v;
            else if (v >= 32 && v <= 63) asc = v;
            else asc = ".";
        end
    endfunction
    task grab_screen;
        integer j;
        begin
            for (j = 0; j < 1000; j = j + 1) begin dma(0, 0, 16'h0C00 + j, 8'd0, r); scr[j] = r; end
        end
    endtask
    task show_screen;
        integer row, col;
        reg [8*40-1:0] line;
        begin
            for (row = 0; row < 25; row = row + 1) begin
                for (col = 0; col < 40; col = col + 1) line[(39 - col) * 8 +: 8] = asc(scr[row * 40 + col]);
                $display("|%0s|", line);
            end
        end
    endtask
    function has(input [8*32-1:0] s, input integer n);   // n characters of s (left aligned in the low bytes) anywhere on screen
        integer p, k;
        reg ok;
        begin
            has = 0;
            for (p = 0; p + n <= 1000; p = p + 1) begin
                ok = 1;
                for (k = 0; k < n; k = k + 1) if (asc(scr[p + k]) != s[(n - 1 - k) * 8 +: 8]) ok = 0;
                if (ok) has = 1;
            end
        end
    endfunction
    task dump_ppm(input integer buf_i);
        integer fd, y, x, wi;
        reg [127:0] w;
        reg [15:0] px;
        begin
            fd = $fopen({outp, ".ppm"}, "wb");
            $fwrite(fd, "P6\n384 288\n255\n");
            for (y = 0; y < 288; y = y + 1)
                for (x = 0; x < 384; x = x + 1) begin
                    w = ddr[buf_i * 65536 + y * 48 + x / 8];
                    px = w >> ((x % 8) * 16);
                    $fwrite(fd, "%c%c%c", {px[15:11], px[15:13]}, {px[10:5], px[10:9]}, {px[4:0], px[4:2]});
                end
            $fclose(fd);
        end
    endtask


    task wr(input [15:0] a, input [7:0] d); reg [7:0] q; begin dma(0, 1, a, d, q); end endtask
    // the cassette lines as the pins would show them: WRITE only while TAPE_PIN b1 drives it
    integer fe, nedge = 0, mot_edges = 0;
    reg mot_q = 0, wr_q = 1, mot_seen = 0;
    time t_mot_off = 0;
    initial begin
        if (!$value$plusargs("OUT=%s", outp)) outp = "c264save";
        fe = $fopen({outp, ".edges"}, "w");
    end
    always @(posedge sys_clk) begin
        if (tp_motor_on !== mot_q) begin
            mot_q <= tp_motor_on; mot_edges <= mot_edges + 1;
            $fwrite(fe, "M %0t %0d\n", $time, tp_motor_on);
            if (tp_motor_on) mot_seen <= 1; else t_mot_off <= $time;
        end
        if (tp_write !== wr_q) begin
            wr_q <= tp_write; nedge <= nedge + 1;
            $fwrite(fe, "W %0t %0d %0d\n", $time, tp_write, tp_motor_on);
        end
    end
    // +REPLAY=file: the duration in ns of each level per line, READ starts at 1 and toggles after each (the recorded WRITE wave played back; the tape stands while MOTOR is off)
    reg [8*200-1:0] f_rp;
    integer frp, per, rr;
    task replay;
        begin
            frp = $fopen(f_rp, "r");
            while (!$feof(frp)) begin
                rr = $fscanf(frp, "%d\n", per);
                if (rr == 1) begin wait (tp_motor_on); #(per / 1.0); rd_pin = ~rd_pin; end
            end
            $fclose(frp);
        end
    endtask
    integer fails = 0, step, done_f;
    reg f_rp_set = 0;
    function late_ready(input integer dummy);      // READY. below row 4
        integer p, k;
        reg ok;
        begin
            late_ready = 0;
            for (p = 200; p + 6 <= 1000; p = p + 1) begin
                ok = 1;
                for (k = 0; k < 6; k = k + 1) if (asc(scr[p + k]) != (("READY." >> ((5 - k) * 8)) & 8'hFF)) ok = 0;
                if (ok) late_ready = 1;
            end
        end
    endfunction
    initial begin
        if (!$value$plusargs("KERNAL=%s", f_k) || !$value$plusargs("BASIC=%s", f_b)) begin $display("need +KERNAL= +BASIC= (hex files)"); $finish; end
        if (!$value$plusargs("MS=%d", ms)) ms = 1600;
        if (!$value$plusargs("MAXMS=%d", keyms)) keyms = 120000;
        if (!$value$plusargs("MODEL=%d", model)) model = 0;
        if (!$value$plusargs("RAM=%d", ram)) ram = 0;
        $readmemh(f_k, rom_k); $readmemh(f_b, rom_b);
        #200; sys_rst = 0;
        load_rom(0, 0); load_rom(1, 1);
        cwr(17'h0A1, model); cwr(17'h0A2, ram);
        cwr(17'h0B2, 8'h13);                    // the app's "External datasette": MOTOR + WRITE driven, READ/SENSE are inputs
        repeat (20) @(posedge sys_clk);
        reset_req = 0;
        sense_pin = 0;                          // PLAY+RECORD pressed (low) for the whole run
        #(ms * 1000000.0);
        f_rp_set = $value$plusargs("REPLAY=%s", f_rp);
        if (!f_rp_set) begin
            // 10 PRINT "A", written as the app writes a PRG: program at $1001, end pointers $2D-$32
            wr(16'h1001, 8'h0B); wr(16'h1002, 8'h10); wr(16'h1003, 8'h0A); wr(16'h1004, 8'h00); wr(16'h1005, 8'h99); wr(16'h1006, 8'h20);
            wr(16'h1007, 8'h22); wr(16'h1008, 8'h41); wr(16'h1009, 8'h22); wr(16'h100A, 8'h00); wr(16'h100B, 8'h00); wr(16'h100C, 8'h00);
            for (i = 0; i < 6; i = i + 2) begin wr(16'h2D + i, 8'h0D); wr(16'h2E + i, 8'h10); end
            // SAVE"T"<CR> into the keyboard buffer
            wr(16'h0527, 8'h53); wr(16'h0528, 8'h41); wr(16'h0529, 8'h56); wr(16'h052A, 8'h45); wr(16'h052B, 8'h22);
            wr(16'h052C, 8'h54); wr(16'h052D, 8'h22); wr(16'h052E, 8'h0D); wr(16'h00EF, 8'd8);
            $display("SAVE typed at %0t", $time);
        end else begin
            // LOAD<CR>
            wr(16'h0527, 8'h4C); wr(16'h0528, 8'h4F); wr(16'h0529, 8'h41); wr(16'h052A, 8'h44); wr(16'h052B, 8'h0D); wr(16'h00EF, 8'd5);
            $display("LOAD typed at %0t", $time);
            wait (tp_motor_on);
            $display("motor on at %0t, replay starts", $time);
            #(200 * 1000000.0);
            fork replay; join_none     // runs on its own: it stands still for good once the KERNAL leaves the motor off
            #(1000 * 1000000.0);
        end
        // until the motor was on and has been off for 500 ms, or MAXMS
        // SAVE: until the motor was off for 500 ms. LOAD: until a second READY. is on screen (screen rows 5-24; the motor goes off and on again around FOUND)
        step = 0;
        done_f = 0;
        while (step < keyms && !done_f) begin
            #(1000 * 1000000.0); step = step + 1000;
            if (f_rp_set) begin grab_screen; done_f = late_ready(0); end
            else done_f = mot_seen && !tp_motor_on && ($time - t_mot_off) > 500000000;
        end
        #(500 * 1000000.0);
        $display("machine ms after typing %0d, motor edges %0d, WRITE edges %0d", step, mot_edges, nedge);
        $fclose(fe);
        grab_screen; show_screen;
        begin : dumpzp
            integer a, b;
            for (a = 16'h90; a < 16'hD0; a = a + 16) begin
                $write("ZP %04x:", a);
                for (b = 0; b < 16; b = b + 1) begin dma(0, 0, a + b, 8'd0, r); $write(" %02x", r); end
                $write("\n");
            end
            $write("MEM 07B0:");
            for (b = 0; b < 16; b = b + 1) begin dma(0, 0, 16'h07B0 + b, 8'd0, r); $write(" %02x", r); end
            $write("\n");
        end
        if (has("READY.", 6)) $display("ok   READY."); else $display("no READY.");
        $finish;
    end
endmodule
