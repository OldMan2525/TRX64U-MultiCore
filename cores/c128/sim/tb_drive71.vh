// T170 F1/F2: the C128's real drive A on a bench (included by tb_c128.v with -DSIM_DRV71 and by tb_drvhost.v): the drive gateware (c128_drive_sim, build_drive_v.sh), its DDR2 behind a model of the
// toggle handshake, the 100 MHz clock and ticks of the host, and the replay of what the application wrote into the drive's registers (mk_drvdisk.sh). Expects, in the including module, the bus
// lines iec_atn_i, iec_clk_i, iec_data_i, iec_srq_i (1 = released) and drv_on; it drives drv_clk_o, drv_data_o, drv_srq_o (1 = released). Plusargs: +DDRLAT=<clocks> (default 24 = 240 ns),
// +DRV71_AT=<us> (the replay, default 100), +DRVCYC (only the "drvc|" line per ms), +DRVTRACE (the drive CPU's writes into the VIAs and the CIA, "drvw|", and its cycles per ms, "drvc|": 1000 = 1 MHz, 2000 = 2 MHz).
    reg dclk = 1'b0;
    always #5 dclk = ~dclk;
    reg d_rst = 1'b1;
    initial begin drv_on = 1'b1; #2000 d_rst = 1'b0; end
    reg [7:0] dmem [0:16777215];
    reg [23:0] dm_a;
    reg [7:0]  dm_b;
    integer dm_fd, dm_n;
    initial begin
        dm_fd = $fopen("mem/drv_mem.hex", "r");
        while (dm_fd != 0 && !$feof(dm_fd)) begin
            dm_n = $fscanf(dm_fd, "%h %h\n", dm_a, dm_b);
            if (dm_n == 2) dmem[dm_a] = dm_b;
        end
        $fclose(dm_fd);
    end
    reg [31:0] d_acc = 32'd0;
    reg d_t16 = 1'b0, d_t4 = 1'b0, d_t1k = 1'b0;
    integer d_c4 = 0, d_c1k = 0;
    always @(posedge dclk) begin
        d_t16 <= 1'b0; d_t4 <= 1'b0; d_t1k <= 1'b0;
        d_acc = d_acc + 4;                                   // 100 MHz * 4 / 25 = 16 MHz
        if (d_acc >= 25) begin d_acc = d_acc - 25; d_t16 <= 1'b1; end
        d_c4 = d_c4 + 1;      if (d_c4 == 25)      begin d_c4 = 0;  d_t4 <= 1'b1; end
        d_c1k = d_c1k + 1;    if (d_c1k == 100000) begin d_c1k = 0; d_t1k <= 1'b1; end
    end
    reg        d_io_rd = 1'b0, d_io_wr = 1'b0;
    reg [23:0] d_io_addr = 24'd0;
    reg [7:0]  d_io_wdata = 8'd0;
    wire [7:0] d_io_rdata;
    wire       d_io_ack, d_io_nc, d_io_irq;
    wire       dp_req_tgl, dp_we;
    wire [25:0] dp_addr;
    wire [31:0] dp_wdata;
    wire [3:0]  dp_be;
    reg         dp_done_tgl = 1'b0;
    reg [127:0] dp_rdata = 128'd0;
    wire [2:0]  d_leds_n;
    wire [31:0] d_dbg;
    wire        d_dbg_v;
    wire d_clk_o, d_data_o, d_srq_o;
    assign drv_clk_o = d_clk_o; assign drv_data_o = d_data_o; assign drv_srq_o = d_srq_o;
    c128_drive_sim drva (
        .clock(dclk), .reset(d_rst), .tick_16MHz(d_t16), .tick_4MHz(d_t4), .tick_1kHz(d_t1k),
        .io_read(d_io_rd), .io_write(d_io_wr), .io_addr(d_io_addr), .io_wdata(d_io_wdata), .io_rdata(d_io_rdata), .io_ack(d_io_ack), .io_nc(d_io_nc), .io_irq(d_io_irq),
        .dp_req_tgl(dp_req_tgl), .dp_addr(dp_addr), .dp_we(dp_we), .dp_wdata(dp_wdata), .dp_be(dp_be), .dp_done_tgl(dp_done_tgl), .dp_rdata(dp_rdata),
        .snoop_tag(8'd0), .snoop_request(1'b0), .snoop_rwn(1'b1), .snoop_addr(26'd0), .snoop_be(4'd0), .snoop_wdata(32'd0), .snoop_rdata(32'd0), .snoop_rack(1'b0),
        .snoop_rack_tag(8'd0), .snoop_dack_tag(8'd0),
        .drive_stop(1'b0), .halt(1'b0), .c64_reset_n(1'b1), .iec_reset_n(1'b1),
        .iec_atn_i(iec_atn_i), .iec_clk_i(iec_clk_i), .iec_data_i(iec_data_i), .iec_srq_i(iec_srq_i),
        .iec_clk_o(d_clk_o), .iec_data_o(d_data_o), .iec_srq_o(d_srq_o), .leds_n(d_leds_n),
        .dbg_data_o(d_dbg), .dbg_valid_o(d_dbg_v)
    );
    // the DDR2 port: a request is a toggle of dp_req_tgl; after DDRLAT clocks the data is there and dp_done_tgl follows. A read returns the 16 byte line of the byte address, a write
    // puts the one byte the byte enable names (dp_addr is the 16-bit word index of the byte, the byte enable the lane in its 32-bit word: c64u_drive_mem).
    integer ddr_lat = 24, dm_cnt = 0, dm_busy = 0, dm_i;
    reg     dm_seen = 1'b0;
    reg [25:0] dm_ba;
    initial if ($value$plusargs("DDRLAT=%d", ddr_lat)) ;
    always @(posedge dclk) begin
        if (!dm_busy) begin
            if (dp_req_tgl != dm_seen) begin dm_seen <= dp_req_tgl; dm_busy = 1; dm_cnt = ddr_lat; end
        end else begin
            dm_cnt = dm_cnt - 1;
            if (dm_cnt <= 0) begin
                dm_ba = {dp_addr[24:0], 1'b0} & 26'h3FFFFFC;
                if (dp_we) begin
                    for (dm_i = 0; dm_i < 4; dm_i = dm_i + 1) if (dp_be[dm_i]) dmem[dm_ba[23:0] + dm_i] = dp_wdata[8 * dm_i +: 8];
                end else begin
                    for (dm_i = 0; dm_i < 16; dm_i = dm_i + 1) dp_rdata[8 * dm_i +: 8] <= dmem[{dm_ba[23:4], 4'd0} + dm_i];
                end
                dp_done_tgl <= dp_req_tgl;
                dm_busy = 0;
            end
        end
    end
    // the application's writes into the drive's register window
    task drv_regw(input [15:0] off, input [7:0] v);
        begin
            @(posedge dclk); d_io_addr <= {8'd0, off}; d_io_wdata <= v; d_io_wr <= 1'b1;
            @(posedge dclk); d_io_wr <= 1'b0;
            repeat (30) @(posedge dclk);
        end
    endtask
    integer rp_fd, rp_n, rp_us, rp_cnt = 0, rp_ins, rp_fd2, rp_n2;
    reg [15:0] rp_off;
    reg [7:0]  rp_val;
    initial begin
        if (!$value$plusargs("DRV71_AT=%d", rp_us)) rp_us = 100;
        #(rp_us * 1000.0);
        rp_fd = $fopen("mem/drv_regs.txt", "r");
        while (rp_fd != 0 && !$feof(rp_fd)) begin
            rp_n = $fscanf(rp_fd, "%h %h\n", rp_off, rp_val);
            if (rp_n == 2 && rp_off == 16'hFFFF) begin                         // the mount of a hot insert (mk_drvdisk, DRV_HOT): at +DRV71_INS_AT
                if (!$value$plusargs("DRV71_INS_AT=%d", rp_ins)) rp_ins = 6000000;
                $display("drv| booted drive, the disk goes in at %0d us", rp_ins);
                #((rp_ins * 1000.0) - $realtime);
            end else if (rp_n == 2 && rp_off == 16'hFFFE) begin               // a wait of the application (DRV_SWAP: the swap delay, the insert's 150 ms), rp_val in ms
                #(rp_val * 1000000.0);
            end else if (rp_n == 2 && rp_off == 16'hFFFD) begin               // DRV_SWAP: the new disk's tracks are in the DDR2 (mem/drv_mem2.hex, the bytes that differ)
                rp_fd2 = $fopen("mem/drv_mem2.hex", "r");
                while (rp_fd2 != 0 && !$feof(rp_fd2)) begin
                    rp_n2 = $fscanf(rp_fd2, "%h %h\n", dm_a, dm_b);
                    if (rp_n2 == 2) dmem[dm_a] = dm_b;
                end
                $fclose(rp_fd2);
                $display("drv| swap: the new tracks are in the DDR2 at %0t", $time);
            end else if (rp_n == 2) begin drv_regw(rp_off, rp_val); rp_cnt = rp_cnt + 1; end
        end
        $fclose(rp_fd);
        $display("drv| %0d register writes replayed, done at %0t", rp_cnt, $time);
    end
    // what the drive CPU does: cycles per ms, and (+DRVTRACE) its writes into the VIAs ($1800, $1C00) and the CIA ($4000)
    integer dcy = 0, dms = 0;
    reg     dtrace = 1'b0, dcyc = 1'b0;
    initial begin dtrace = $test$plusargs("DRVTRACE"); dcyc = $test$plusargs("DRVCYC"); end
    integer dpg [0:255];                                       // drive CPU cycles per 256-byte page of its address space since the last "mon|" line (tb_c128.v), for the stall hunt
    integer dpg_i;
    initial for (dpg_i = 0; dpg_i < 256; dpg_i = dpg_i + 1) dpg[dpg_i] = 0;
    always @(posedge dclk) if (d_dbg_v) dpg[d_dbg[15:8]] = dpg[d_dbg[15:8]] + 1;
    always @(posedge dclk) if (d_dbg_v) begin
        dcy = dcy + 1;
        if (dtrace && !d_dbg[24] && (d_dbg[15:0] >= 16'h1800 && d_dbg[15:0] < 16'h1810 || d_dbg[15:0] >= 16'h1C00 && d_dbg[15:0] < 16'h1C10 || d_dbg[15:0] >= 16'h4000 && d_dbg[15:0] < 16'h4010))
            $display("drvw|%0t|%04h <- %02h", $time, d_dbg[15:0], d_dbg[23:16]);
    end
    always #1000000.0 begin dms = dms + 1; if (dtrace || dcyc) $display("drvc|%0d ms|%0d cycles", dms, dcy); dcy = 0; end
    // +TRC_FROM=<ms> +TRC_TO=<ms>: a trace of the window - "dtr|" the drive CPU's accesses to the VIAs ($1800, $1C00) and the CIA ($4000), reads only when the value at that address changed ("R"), writes
    // always ("W"), and "bus|" every change of the four bus lines (atn clk data srq as the bench sees them, 1 = released). The machine bench adds the C128's own accesses to CIA 1 ($DC00-$DC0F).
    integer trc_from = -1, trc_to = -1;
    initial begin if ($value$plusargs("TRC_FROM=%d", trc_from)) ; if ($value$plusargs("TRC_TO=%d", trc_to)) ; end
    reg trc_on = 1'b0;
    always @(posedge dclk) trc_on <= (trc_from >= 0) && ($realtime >= trc_from * 1000000.0) && ($realtime < trc_to * 1000000.0);
    reg [7:0] trc_last [0:63];
    integer trc_i;
    initial for (trc_i = 0; trc_i < 64; trc_i = trc_i + 1) trc_last[trc_i] = 8'hxx;
    wire [5:0] trc_k = (d_dbg[15:4] == 12'h180) ? {2'd0, d_dbg[3:0]} : (d_dbg[15:4] == 12'h1C0) ? {2'd1, d_dbg[3:0]} : {2'd2, d_dbg[3:0]};
    wire trc_hit = (d_dbg[15:4] == 12'h180) || (d_dbg[15:4] == 12'h400) || (d_dbg[15:4] == 12'h1C0 && d_dbg[3:0] >= 4'h2);
    always @(posedge dclk) if (d_dbg_v && trc_on && trc_hit) begin
        if (!d_dbg[24]) $display("dtr|%0t|W|%04h|%02h", $time, d_dbg[15:0], d_dbg[23:16]);
        else if (trc_last[trc_k] !== d_dbg[23:16]) begin trc_last[trc_k] = d_dbg[23:16]; $display("dtr|%0t|R|%04h|%02h", $time, d_dbg[15:0], d_dbg[23:16]); end
    end
    reg [3:0] trc_bus = 4'hF;
    always @(posedge dclk) if (trc_on && trc_bus !== {iec_atn_i, iec_clk_i, iec_data_i, iec_srq_i}) begin
        trc_bus <= {iec_atn_i, iec_clk_i, iec_data_i, iec_srq_i};
        $display("bus|%0t|atn%0d clk%0d data%0d srq%0d", $time, iec_atn_i, iec_clk_i, iec_data_i, iec_srq_i);
    end
    // the eight busiest addresses of the drive CPU since the last call ("dtop|"), then cleared (called by tb_c128.v with each "mon|" line)
    integer dah [0:65535];
    integer dah_i, dah_k, dah_best, dah_a;
    reg [8*80-1:0] dah_s;
    initial for (dah_i = 0; dah_i < 65536; dah_i = dah_i + 1) dah[dah_i] = 0;
    always @(posedge dclk) if (d_dbg_v) dah[d_dbg[15:0]] = dah[d_dbg[15:0]] + 1;
    task dah_top(input integer ms);
        begin
            $write("dtop|%0d ms|", ms);
            for (dah_k = 0; dah_k < 10; dah_k = dah_k + 1) begin
                dah_best = 0; dah_a = 0;
                for (dah_i = 0; dah_i < 65536; dah_i = dah_i + 1) if (dah[dah_i] > dah_best) begin dah_best = dah[dah_i]; dah_a = dah_i; end
                if (dah_best > 0) begin $write("%04h:%0d ", dah_a, dah_best); dah[dah_a] = 0; end
            end
            $write("\n");
            for (dah_i = 0; dah_i < 65536; dah_i = dah_i + 1) dah[dah_i] = 0;
        end
    endtask
    // +DUMPDRV=<ms>: at that time the drive's RAM ($0000-$07FF, as the DDR2 model holds it; the 1571 has 2 KB) as "drvram|<addr>|16 bytes" lines, and from then on "irqv|" counts of the CPU's
    // fetches of the IRQ vector ($FFFE) per ms. +IRQV: the count per ms always.
    integer dump_ms = -1, dump_i, irqv_n = 0, irqv_ms = 0;
    reg irqv_on = 1'b0;
    initial begin if ($value$plusargs("DUMPDRV=%d", dump_ms)) ; irqv_on = $test$plusargs("IRQV"); end
    initial if (dump_ms >= 0) begin
        #(dump_ms * 1000000.0);
        for (dump_i = 0; dump_i < 2048; dump_i = dump_i + 16)
            $display("drvram|%04h|%02h %02h %02h %02h %02h %02h %02h %02h %02h %02h %02h %02h %02h %02h %02h %02h", dump_i,
                dmem[24'hEE0000 + dump_i +  0], dmem[24'hEE0000 + dump_i +  1], dmem[24'hEE0000 + dump_i +  2], dmem[24'hEE0000 + dump_i +  3],
                dmem[24'hEE0000 + dump_i +  4], dmem[24'hEE0000 + dump_i +  5], dmem[24'hEE0000 + dump_i +  6], dmem[24'hEE0000 + dump_i +  7],
                dmem[24'hEE0000 + dump_i +  8], dmem[24'hEE0000 + dump_i +  9], dmem[24'hEE0000 + dump_i + 10], dmem[24'hEE0000 + dump_i + 11],
                dmem[24'hEE0000 + dump_i + 12], dmem[24'hEE0000 + dump_i + 13], dmem[24'hEE0000 + dump_i + 14], dmem[24'hEE0000 + dump_i + 15]);
    end
    always @(posedge dclk) if (d_dbg_v && d_dbg[24] && d_dbg[15:0] == 16'hFFFE) irqv_n = irqv_n + 1;
    always #1000000.0 begin irqv_ms = irqv_ms + 1; if (irqv_on && irqv_ms >= trc_from && irqv_ms < trc_to) $display("irqv|%0d ms|%0d IRQ vector fetches|irqn %0d", irqv_ms, irqv_n, d_dbg[25]); irqv_n = 0; end
    // +CYC_FROM=<us> +CYC_TO=<us>: every cycle of the drive CPU in the window ("cyc|time|addr|R/W|data|irqn|sync|so_n"), for reading what the ROM does
    integer cyc_from = -1, cyc_to = -1;
    initial begin if ($value$plusargs("CYC_FROM=%d", cyc_from)) ; if ($value$plusargs("CYC_TO=%d", cyc_to)) ; end
    reg cyc_on = 1'b0;
    always @(posedge dclk) cyc_on <= (cyc_from >= 0) && ($realtime >= cyc_from * 1000.0) && ($realtime < cyc_to * 1000.0);
    always @(posedge dclk) if (d_dbg_v && cyc_on) $display("cyc|%0t|%04h|%s|%02h|irq%0d|sync%0d|so%0d", $time, d_dbg[15:0], d_dbg[24] ? "R" : "W", d_dbg[23:16], d_dbg[25], d_dbg[27], d_dbg[26]);
