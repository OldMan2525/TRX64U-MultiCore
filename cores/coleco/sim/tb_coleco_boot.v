// Bench: the whole layer-2 core (layer2_coleco: coleco_core + the console as GHDL's Verilog of rtl/src) with a test "BIOS" (gen_testrom.py)
// loaded the way the app does it: CTRL reset hold, BANK 0, bytes through the host's BASIC aperture (dma_rom = 1, dma_addr 0x4000 + offset),
// read back, release. Then it runs until FRAMES frames are complete and writes the newest frame buffer (DDR2 model) as frame.ppm,
// and checks: the border is the backdrop (blue), the active area has the white/black stripes, the sound is not silent.
`timescale 1ns / 1ps
module tb;
    parameter integer FRAMES = 3;
    parameter integer MODE = 1;
    reg sys_clk = 0, cpu_clk = 0, mclk = 0, ui_clk = 0;
    real half_sys = (MODE == 0) ? 15.859 : (MODE == 1) ? 15.278 : (MODE == 2) ? 15.260 : 15.830;
    always #(half_sys) sys_clk = ~sys_clk;
    always #5.0 cpu_clk = ~cpu_clk;
    always #40.69 mclk = ~mclk;
    always #6.15 ui_clk = ~ui_clk;

    reg  [63:0] keys = 64'd0;
    reg  [4:0]  joy1 = 5'd0, joy2 = 5'd0;
    reg         dma_req_tgl = 1'b0, dma_we = 1'b0, dma_rom = 1'b0;
    reg  [15:0] dma_addr = 16'd0;
    reg  [7:0]  dma_wdata = 8'd0;
    wire        dma_done_tgl;
    wire [7:0]  dma_rdata;
    reg         cw_we = 1'b0, cw_re = 1'b0;
    reg  [16:0] cw_addr = 17'd0;
    reg  [7:0]  cw_wdata = 8'd0;
    wire [7:0]  cw_rdata;
    wire        cw_ack;
    wire [26:0] e_addr;
    wire [2:0]  e_cmd;
    wire        e_en, e_wdf_wren;
    wire [127:0] e_wdf_data;
    reg         e_rdy = 1'b0;
    wire signed [23:0] audio_l, audio_r;
    reg         sys_rst = 1'b1;
    wire [8:0]  pix_y;

    // T259 D38: what the host's av_rgb.v takes from pix_y for the standard (std 0, Auto): py_max, the highest line number of a frame of pix_y,
    // and s60 = py_max < 288 (the same statements as host/av_rgb.v py_d / py_run / py_max, initial value 311)
    reg [8:0] py_d = 9'd0, py_max = 9'd311, py_run = 9'd0;
    always @(posedge sys_clk) begin
        py_d <= pix_y;
        if (pix_y == 9'd0 && py_d != 9'd0) begin py_max <= py_run; py_run <= 9'd0; end
        else if (pix_y > py_run) py_run <= pix_y;
    end

    coleco_core dut (
        .sys_clk(sys_clk), .sys_rst(sys_rst), .cpu_clk(cpu_clk), .mclk(mclk), .ui_clk(ui_clk), .ui_rst(1'b0), .vmode(MODE[1:0]),
        .reset_req(1'b0), .halt_req(1'b0), .halted(), .running(),
        .keys(keys), .joy1(joy1), .joy2(joy2), .restore(1'b0),
        .dma_req_tgl(dma_req_tgl), .dma_addr(dma_addr), .dma_we(dma_we), .dma_wdata(dma_wdata), .dma_rom(dma_rom),
        .dma_done_tgl(dma_done_tgl), .dma_rdata(dma_rdata),
        .pix_color(), .pix_x(), .pix_y(pix_y), .audio_l(audio_l), .audio_r(audio_r),
        .cw_we(cw_we), .cw_re(cw_re), .cw_addr(cw_addr), .cw_wdata(cw_wdata), .cw_rdata(cw_rdata), .cw_ack(cw_ack), .cw_irq(),
        .px_we(), .px_re(), .px_rdata(8'd0), .px_ev_vsync(1'b0), .px_ev_flip(1'b0), .build(32'h12345678), .ddr_cal(64'd0),
        .dbg_addr(12'd0), .j_rdata(), .j_rvalid(),
        .e_addr(e_addr), .e_cmd(e_cmd), .e_en(e_en), .e_rdy(e_rdy), .e_wdf_data(e_wdf_data), .e_wdf_mask(), .e_wdf_wren(e_wdf_wren)
    );

    // DDR2 model: 16-bit units, random ready
    reg [15:0] ddr [0:4*1048576-1];
    reg        rowhit [0:1023];                // T259: the rows of the four buffers the pixel writer wrote (buffer * 256 + row)
    integer    rh;
    initial for (rh = 0; rh < 1024; rh = rh + 1) rowhit[rh] = 0;
    integer seed = 7;
    always @(posedge ui_clk) begin
        e_rdy <= ($random(seed) & 3) != 0;
        if (e_en && e_rdy && e_cmd == 3'b000) begin : wr
            integer k;
            rowhit[((e_addr - 27'h0E80000) / 27'h80000) * 256 + (((e_addr - 27'h0E80000) % 27'h80000) / 272)] = 1;
            for (k = 0; k < 8; k = k + 1) ddr[(e_addr - 27'h0E80000) + k] = e_wdf_data[k*16 +: 16];
        end
    end

    task cw_write(input [16:0] a, input [7:0] d);
        begin
            @(posedge cpu_clk); #1 cw_addr = a; cw_wdata = d; cw_we = 1'b1;
            @(posedge cpu_clk); #1 cw_we = 1'b0;
            while (!cw_ack) @(posedge cpu_clk);
            @(posedge cpu_clk);
        end
    endtask
    task cw_read(input [16:0] a, output [7:0] d);
        begin
            @(posedge cpu_clk); #1 cw_addr = a; cw_re = 1'b1;
            @(posedge cpu_clk); #1 cw_re = 1'b0;
            while (!cw_ack) @(posedge cpu_clk);
            d = cw_rdata;
            @(posedge cpu_clk);
        end
    endtask
    task dma(input [15:0] a, input w, input [7:0] d, output [7:0] q);
        reg t;
        begin
            t = dma_done_tgl;
            @(posedge cpu_clk); #1 dma_addr = a; dma_we = w; dma_wdata = d; dma_rom = 1'b1;
            @(posedge cpu_clk); #1 dma_req_tgl = ~dma_req_tgl;
            while (dma_done_tgl == t) @(posedge cpu_clk);
            q = dma_rdata;
        end
    endtask

    reg [7:0] rom [0:95];
    reg [7:0] q;
    integer i, errs = 0, f, x, y;
    reg [15:0] px;
    reg [7:0] latest;
    integer peak = 0;
    always @(posedge mclk) if ((audio_l < 0 ? -audio_l : audio_l) > peak) peak = (audio_l < 0 ? -audio_l : audio_l);

    initial begin
        $readmemh("testrom.hex", rom);
        repeat (20) @(posedge sys_clk);
        sys_rst = 1'b0;
        cw_read(17'h000, q); if (q != "C") begin $display("FAIL ID %h", q); errs = errs + 1; end
        cw_write(17'h0A0, 8'h01);                   // reset hold
        cw_write(17'h0B0, 8'h00);                   // bank 0 = BIOS
        for (i = 0; i < 96; i = i + 1) dma(16'h4000 + i, 1'b1, rom[i], q);
        for (i = 0; i < 96; i = i + 1) begin
            dma(16'h4000 + i, 1'b0, 8'h00, q);
            if (q != rom[i]) begin errs = errs + 1; if (errs < 5) $display("FAIL read back %0d: %h != %h", i, q, rom[i]); end
        end
        // the cartridge bank through the KERNAL half: bank 4, offset 0x2000 -> cartridge byte 0x2000
        cw_write(17'h0B0, 8'h04);
        dma(16'h2000, 1'b1, 8'h5A, q);
        dma(16'h2000, 1'b0, 8'h00, q);
        if (q != 8'h5A) begin errs = errs + 1; $display("FAIL cart window %h", q); end
        cw_write(17'h0B0, 8'h00);
        $display("loaded, %0d errors; releasing reset at %0t", errs, $time);
        cw_write(17'h0A0, 8'h00);
        for (i = 0; i < FRAMES; i = i + 1) begin
            @(dut.frame_tgl);
            $display("frame %0d complete at %0t ns, overruns %0d", i, $time, dut.fb_over);
        end
        latest = dut.fb_latest;
        f = $fopen("frame.ppm", "w");
        $fwrite(f, "P3\n272 236\n255\n");
        for (y = 0; y < 236; y = y + 1)
            for (x = 0; x < 272; x = x + 1) begin
                px = ddr[latest[1:0] * 27'h80000 + y * 272 + x];
                $fwrite(f, "%0d %0d %0d\n", {px[15:11], 3'b0}, {px[10:5], 2'b0}, {px[4:0], 3'b0});
            end
        $fclose(f);
        // checks: the corner is the border (dark blue: TMS colour 4), the active area (x 8..263, y 22..213) has white and black
        px = ddr[latest[1:0] * 27'h80000 + 2 * 272 + 2];
        if (!(px[4:0] > 5'd10 && px[15:11] < 5'd16)) begin errs = errs + 1; $display("FAIL border colour %h", px); end
        px = ddr[latest[1:0] * 27'h80000 + 100 * 272 + 8];
        if (px != 16'hFFFF && px[15:11] < 5'd28) begin errs = errs + 1; $display("FAIL active pixel 0 %h (expected white)", px); end
        px = ddr[latest[1:0] * 27'h80000 + 100 * 272 + 12];
        if (px[15:11] > 5'd2) begin errs = errs + 1; $display("FAIL active pixel 4 %h (expected black)", px); end
        // T259 D38 S21: the host takes 60 Hz for std 0 (Auto) from a raster of pix_y under 288 lines (av_rgb.v py_max); the machine is a 60 Hz one
        if (py_max < 9'd288) $display("ok   av_rgb takes 60 Hz from pix_y (py_max %0d < 288; S21)", py_max);
        else begin errs = errs + 1; $display("FAIL av_rgb takes 60 Hz from pix_y: py_max %0d is not < 288 (S21)", py_max); end
        $display("T259 av_rgb: py_max %0d -> std 0 takes %0s", py_max, py_max < 9'd288 ? "true" : "false");
        // S22: the buffer is 236 rows; the host's 60 Hz window (av_rgb.v ACT 240, crop only above 240 rows) shows all 236 rows, f_top = (240 - 236) / 2 = 2
        // black lines above; the VDP's picture (first / last row that differs from the border) is centred in the buffer
        begin : s22
            integer r, c, rows_w, ext_w, first, last, hit;
            reg [15:0] bpx;
            rows_w = 0; ext_w = 0;
            for (r = 0; r < 256; r = r + 1) if (rowhit[latest[1:0] * 256 + r]) begin rows_w = rows_w + 1; if (r >= 236) ext_w = ext_w + 1; end
            if (rows_w == 236 && ext_w == 0) $display("ok   every row 0 .. 235 of the announced buffer is written, none above: %0d rows (S22)", rows_w);
            else begin errs = errs + 1; $display("FAIL rows written in the announced buffer: %0d, %0d of them past row 235", rows_w, ext_w); end
            first = -1; last = -1;
            for (r = 0; r < 236; r = r + 1) begin
                hit = 0;
                bpx = ddr[latest[1:0] * 27'h80000 + r * 272 + 2];
                for (c = 8; c < 264; c = c + 1) if (ddr[latest[1:0] * 27'h80000 + r * 272 + c] != bpx) hit = 1;
                if (hit) begin if (first < 0) first = r; last = r; end
            end
            $display("T259 picture: rows %0d .. %0d of 236 (buffer 236 rows; 60 Hz window ACT 240: f_rows 236, f_top 2)", first, last);
            if (first >= 0 && 236 <= 240 && first == 235 - last) $display("ok   the picture is centred in the buffer: %0d rows above, %0d below, and the buffer fits the 60 Hz window (S22)", first, 235 - last);
            else begin errs = errs + 1; $display("FAIL the picture rows %0d .. %0d are not centred in 236 rows", first, last); end
        end
        if (dut.fb_seq >= 8'd2 && dut.fb_latest[7]) $display("ok   a complete frame is announced: latest %0d seq %0d", dut.fb_latest, dut.fb_seq);
        else begin errs = errs + 1; $display("FAIL no complete frame announced: latest %0d seq %0d", dut.fb_latest, dut.fb_seq); end
        $display("audio peak %0d", peak);
        if (peak < 100000) begin errs = errs + 1; $display("FAIL no sound"); end
        $display("%s: %0d errors", errs ? "FAIL" : "PASS", errs);
        $finish;
    end
    initial begin #200000000; $display("FAIL timeout"); $finish; end
    always #1000000 $display("t = %0d ms, frames %0d, ce %0d, vram writes %0d", $time / 1000000, dut.frames, dut.ce_cnt, dut.vw_cnt);
endmodule
