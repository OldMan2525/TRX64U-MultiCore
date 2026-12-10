// T170 F1/F2: the C128's drive A (the real gateware, the real 1571 or 1541 ROM, a real disk image as the application's own drive library places it) with a bus HOST model
// instead of the whole C128 (tb_c128.v -DSIM_DRV71 is the machine; this is the quick bench, minutes instead of hours). The host does what the C128 KERNAL does on the serial
// bus (standard serial protocol: LISTEN, SECOND, name, UNLISTEN, TALK, SECOND, bytes until EOI, UNTALK; the KERNAL's $FF byte over the fast serial before every ATN, which tells a
// 1571 that a C128 is there) and measures the bytes per second of the transfer. It is a model of the host: tb_c128.v with the real KERNAL is the proof of what the machine does.
// Plusargs: +SCEN=dir   open "<+NAME>" on channel 0 ("$" = the directory) and read it to EOI;  +NAME=<text> (default $);  +START_US=<us> (default 6000000: the drive has booted)
//           +NOFF   do not send the $FF byte;  +NAMEEOI  the last byte of the name goes with EOI;  +GAP_US=<us> between UNLISTEN and TALK (default 500);  +MS=<n> run at most n ms of simulated time (default 120000);  the drive's own: +DDRLAT, +DRV71_AT, +DRVTRACE (tb_drive71.vh)
// Result lines: "host|..." (events), "RESULT|bytes|time us|bytes per s|first bytes".
`timescale 1ns / 1ps
module tb_drvhost;
    reg drv_on;
    reg h_atn = 1'b1, h_clk = 1'b1, h_data = 1'b1, h_srq = 1'b1;       // the host's pulls, 1 = released
    wire drv_clk_o, drv_data_o, drv_srq_o;
    wire iec_atn_i  = h_atn;
    wire iec_clk_i  = h_clk & drv_clk_o;
    wire iec_data_i = h_data & drv_data_o;
    wire iec_srq_i  = h_srq & drv_srq_o;
`include "tb_drive71.vh"

    integer start_us = 6000000, max_ms = 120000;
    reg [8*40-1:0] name = "$";
    integer name_len = 1;
    reg noff = 1'b0, nameeoi = 1'b0;
    integer gap_us = 500;
    reg [8*16-1:0] scen = "dir";
    initial begin
        if (!$value$plusargs("START_US=%d", start_us)) ;
        if (!$value$plusargs("MS=%d", max_ms)) ;
        if ($value$plusargs("NAME=%s", name)) begin
            name_len = 0;
            while (name_len < 40 && name[8 * name_len +: 8] != 8'd0) name_len = name_len + 1;
        end
        noff = $test$plusargs("NOFF");
        nameeoi = $test$plusargs("NAMEEOI");
        if (!$value$plusargs("GAP_US=%d", gap_us)) ;
    end

    task us(input integer n);
        begin #(n * 1000.0); end
    endtask
    // wait until CLK (which = 0) or DATA (which = 1) has the level, at most tmo_us
    task wait_line(input integer which, input lvl, input integer tmo_us, output reg ok);
        integer i;
        begin
            ok = 1'b0;
            for (i = 0; i < tmo_us * 10 && !ok; i = i + 1) begin
                if ((which == 0 ? iec_clk_i : iec_data_i) == lvl) ok = 1'b1; else #100;
            end
        end
    endtask
    // the KERNAL's $FF over the fast serial before it asserts ATN: CIA 1 sends with the CNT clock on SRQ, the data line stays released for 1 bits
    task ff_byte;
        integer i;
        begin
            for (i = 0; i < 8; i = i + 1) begin h_srq = 1'b0; us(5); h_srq = 1'b1; us(5); end
        end
    endtask
    // the host as the talker: one byte, LSB first; the caller has CLK low (and ATN as the byte needs it)
    task send_byte(input [7:0] b, input eoi);
        integer i;
        reg ok;
        begin
            h_clk = 1'b1;                                                // ready to send
            wait_line(1, 1'b1, 2500000, ok);                             // the listener releases DATA: ready for data (a busy drive: an OPEN takes 100 ms and more)
            if (!ok) $display("host|%0t|no ready-for-data for %02h", $time, b);
            if (eoi) begin us(300); wait_line(1, 1'b0, 1000, ok); wait_line(1, 1'b1, 1000, ok); end
            us(40);
            h_clk = 1'b0; us(60);
            for (i = 0; i < 8; i = i + 1) begin
                h_data = b[i]; us(30);
                h_clk = 1'b1; us(60);
                h_clk = 1'b0; h_data = 1'b1; us(30);
            end
            wait_line(1, 1'b0, 2000, ok);                                // the frame acknowledge
            if (!ok) $display("host|%0t|no frame acknowledge for %02h", $time, b);
            us(60);
        end
    endtask
    // the host as the listener: one byte; eoi = the talker held CLK high for 200 us. A drive in the C128's fast mode (a 1571 after the $FF) shifts the byte out over SRQ
    // (CIA 1's CNT as an input: SP is DATA, the bit is taken at the rising edge of SRQ, MSB first, as the CIA does) instead of clocking the bits on CLK: the KERNAL's ACPTR takes both
    // (its loop looks at the CIA's serial interrupt while it waits for the next CLK edge).
    reg last_fast = 1'b0;
    task recv_byte(output [7:0] b, output eoi);
        integer i, w;
        reg ok, fast, got;
        begin
            eoi = 1'b0; fast = 1'b0; got = 1'b0;
            wait_line(0, 1'b1, 2000000, ok);                             // the talker is ready to send
            if (!ok) $display("host|%0t|the talker never came", $time);
            h_data = 1'b1;                                               // ready for data
            wait_line(0, 1'b0, 200, ok);
            if (!ok) begin                                               // EOI: acknowledge it
                eoi = 1'b1; h_data = 1'b0; us(80); h_data = 1'b1;
                wait_line(0, 1'b0, 2000, ok);
            end
            // the first sign of the byte: SRQ low (fast) or CLK high (the first bit clocked)
            w = 0; got = 1'b0;
            while (!got && w < 20000) begin
                if (!iec_srq_i) begin fast = 1'b1; got = 1'b1; end
                else if (iec_clk_i) begin got = 1'b1; end
                else begin #100; w = w + 1; end
            end
            if (fast) begin
                for (i = 0; i < 8; i = i + 1) begin
                    if (i > 0) wait_srq(1'b0, 500, ok);
                    wait_srq(1'b1, 500, ok);
                    b = {b[6:0], iec_data_i};
                end
            end else begin
                for (i = 0; i < 8; i = i + 1) begin
                    if (i > 0) wait_line(0, 1'b1, 2000, ok);
                    b[i] = iec_data_i;
                    wait_line(0, 1'b0, 2000, ok);
                end
            end
            last_fast = fast;
            h_data = 1'b0; us(30);                                       // frame acknowledge
        end
    endtask
    task wait_srq(input lvl, input integer tmo_us, output reg ok);
        integer i;
        begin
            ok = 1'b0;
            for (i = 0; i < tmo_us * 10 && !ok; i = i + 1) begin
                if (iec_srq_i == lvl) ok = 1'b1; else #100;
            end
        end
    endtask
    task atn_start;
        reg ok;
        begin
            if (!noff) ff_byte;
            us(200);
            h_atn = 1'b0; h_clk = 1'b0; us(100);
            wait_line(1, 1'b0, 3000, ok);                                // a device is there: DATA low
            if (!ok) $display("host|%0t|no device answers ATN", $time);
        end
    endtask

    // +LTRACE=<us>: every change of the four lines from that time on ("line|time|..."), at most 4000
    integer lt_from = -1, lt_n = 0;
    reg [3:0] lt_prev = 4'b1111;
    initial if ($value$plusargs("LTRACE=%d", lt_from)) ;
    always @(posedge dclk) if (lt_from >= 0 && $time >= lt_from * 1000.0 && lt_n < 4000) begin
        if ({iec_atn_i, iec_clk_i, iec_data_i, iec_srq_i} != lt_prev) begin
            lt_prev <= {iec_atn_i, iec_clk_i, iec_data_i, iec_srq_i};
            lt_n = lt_n + 1;
            $display("line|%0t|atn %b clk %b data %b srq %b", $time, iec_atn_i, iec_clk_i, iec_data_i, iec_srq_i);
        end
    end
    integer n, k, t_first, t_last;
    reg [7:0] rb;
    reg reof, ok0;
    reg [8*24-1:0] first;
    integer nrx;
    initial begin
        #(start_us * 1000.0);
        $display("host|%0t|start", $time); $fflush;
        // OPEN 0, 8, 0, name
        atn_start; send_byte(8'h28, 1'b0); send_byte(8'hF0, 1'b0);
        h_atn = 1'b1; us(20);
        for (k = name_len - 1; k >= 0; k = k - 1) send_byte(name[8 * k +: 8], k == 0 && nameeoi);
        h_atn = 1'b0; us(20); send_byte(8'h3F, 1'b0);                    // UNLISTEN
        h_atn = 1'b1; h_clk = 1'b1; h_data = 1'b1; us(gap_us);
        // TALK 8, SECOND 0
        atn_start; send_byte(8'h48, 1'b0); send_byte(8'h60, 1'b0);
        h_data = 1'b0; h_clk = 1'b1; us(20); h_atn = 1'b1;               // the turnaround: the drive talks
        wait_line(0, 1'b0, 200000, ok0);                                  // the drive takes the clock (talker, not ready yet)
        if (!ok0) $display("host|%0t|the drive never took the clock after TALK", $time);
        t_first = $time / 1000;
        nrx = 0; reof = 1'b0; first = 0;
        while (!reof && nrx < 400000) begin
            recv_byte(rb, reof);
            if (nrx < 24) first = {first[8 * 23 - 1:0], rb};
            nrx = nrx + 1;
        end
        t_last = $time / 1000;
        $display("host|%0t|EOI after %0d bytes", $time, nrx);
        // UNTALK, then CLOSE 0
        h_data = 1'b1; h_atn = 1'b0; h_clk = 1'b0; us(100); send_byte(8'h5F, 1'b0); h_atn = 1'b1; h_clk = 1'b1; h_data = 1'b1;
        $display("RESULT|%0d bytes|%0d us|%0d bytes/s|%h", nrx, t_last - t_first, nrx * 1000000 / (t_last - t_first + 1), first);
        $finish;
    end
    initial begin
        #(max_ms * 1000000.0);
        $display("host|%0t|TIMEOUT", $time);
        $display("RESULT|timeout");
        $finish;
    end
endmodule
