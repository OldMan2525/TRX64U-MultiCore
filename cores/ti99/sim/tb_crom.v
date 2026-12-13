// Bench of the cartridge ROM in DDR2 (cartridge_rom with EXT_DDR = 1, ti99_crom_cache.v): a model of the host's drive port (a 16-bit word
// address, the 128-bit word back after a random delay, writes by byte lane) over a 64 KB image; the CPU side as the TI's multiplexer uses it
// (cs held, q one clock after the address, ready). Checks: misses and hits read the image byte for byte in 8 banks (paged378: a write to
// >6000 + 2n selects bank n), a write to the control register empties the cache (new image seen), MiniMemory RAM (>7000) is written to DDR2
// and read back, ready is low on a miss and high on a hit.
`timescale 1ns / 1ps
module tb;
    reg clk = 0; always #15 clk = ~clk;          // sys_clk
    reg uclk = 0; always #6 uclk = ~uclk;        // the DDR2 side
    reg cs = 0, we = 0; reg [3:15] a = 0; reg [7:0] d = 0;
    wire [0:7] q; wire ready;
    reg [0:21] wb_adr = 0; reg [7:0] wb_dat = 0; reg wb_we = 0, wb_stb = 0; wire wb_ack; wire [0:7] wb_q;
    wire req; wire [25:0] daddr; wire dwe; wire [31:0] dwd; wire [3:0] dbe;
    reg done = 0; reg [127:0] rline = 0;
    cartridge_rom #(.BANKS(256), .EXT_DDR(1), .DDR_BASE_W(26'h0C00000)) dut (
        .clk(clk), .cs(cs), .we(we), .a(a), .d(d), .q(q), .ready(ready),
        .wb_adr_i(wb_adr), .wb_dat_i(wb_dat), .wb_dat_o(wb_q), .wb_we_i(wb_we), .wb_sel_i(1'b1), .wb_stb_i(wb_stb), .wb_ack_o(wb_ack), .wb_cyc_i(wb_stb),
        .ddr_req_tgl(req), .ddr_addr(daddr), .ddr_we(dwe), .ddr_wdata(dwd), .ddr_be(dbe), .ddr_done_tgl(done), .ddr_rdata(rline));

    // DDR2: byte address 0x1800000 + i  <->  img[i]
    reg [7:0] img [0:65535];
    reg r1 = 0, r2 = 0, seen = 0;
    integer lat, i, errors = 0, reads = 0, writes = 0;
    always @(posedge uclk) begin
        r1 <= req; r2 <= r1;
        if (r2 != seen) begin
            seen <= r2;
            lat = 10 + ($random & 31);
            repeat (lat) @(posedge uclk);
            if (dwe) begin
                for (i = 0; i < 4; i = i + 1)
                    if (dbe[i]) img[{daddr - 26'h0C00000, 1'b0} & 16'hFFFC | i] <= dwd[8 * i +: 8];
                writes = writes + 1;
            end else begin
                for (i = 0; i < 16; i = i + 1) rline[8 * i +: 8] <= img[(({daddr - 26'h0C00000, 1'b0}) & 16'hFFF0) + i];
                reads = reads + 1;
            end
            @(posedge uclk); done <= ~done;
        end
    end

    // the CPU's byte read: cs up, wait for ready (and the clock after it), compare q
    reg saw_low;
    task rd(input [15:0] addr, input [7:0] want);
        begin
            @(posedge clk); #1 a = addr[12:0]; cs = 1; we = 0; saw_low = 0;
            @(posedge clk);
            while (!ready) begin saw_low = 1; @(posedge clk); end
            @(posedge clk);
            if (q !== want) begin $display("FAIL read %04x: %02x want %02x", addr, q, want); errors = errors + 1; end
            #1 cs = 0;
        end
    endtask
    task wr(input [15:0] addr, input [7:0] v);
        begin
            @(posedge clk); #1 a = addr[12:0]; d = v; cs = 1; we = 1;
            @(posedge clk);
            while (!ready) @(posedge clk);
            repeat (3) @(posedge clk);
            #1 cs = 0; we = 0;
        end
    endtask
    task ctrl(input [7:0] v);
        begin
            @(posedge clk); #1 wb_adr = 22'd0; wb_dat = v; wb_we = 1; wb_stb = 1;
            @(posedge clk); while (!wb_ack) @(posedge clk);
            #1 wb_stb = 0; wb_we = 0;
        end
    endtask

    function [7:0] pat(input integer n); pat = (n * 7 + (n >> 8) * 13 + 5) & 255; endfunction
    integer b, o;
    initial begin
        for (i = 0; i < 65536; i = i + 1) img[i] = pat(i);
        repeat (5) @(posedge clk);
        ctrl(8'h30);                                   // paged, 8 banks (width 3)
        // bank 0, a miss then hits in the same line
        rd(16'h6000, pat(0));
        if (!saw_low) begin $display("FAIL first read did not wait"); errors = errors + 1; end
        rd(16'h6001, pat(1));
        if (saw_low) begin $display("FAIL a hit waited"); errors = errors + 1; end
        rd(16'h600F, pat(15));
        // every bank: select by a write to >6000 + 2n, read a few spread addresses
        for (b = 0; b < 8; b = b + 1) begin
            wr(16'h6000 + 2 * b, 8'h00);
            for (o = 0; o < 8192; o = o + 1021) rd(16'h6000 + o, pat(b * 8192 + o));
            rd(16'h7FFF, pat(b * 8192 + 8191));
        end
        // the same addresses again in bank 7: hits
        rd(16'h7FFF, pat(7 * 8192 + 8191));
        if (saw_low) begin $display("FAIL a cached line was fetched again"); errors = errors + 1; end
        // a new image: change DDR2, write the control register (flush), read again
        for (i = 0; i < 65536; i = i + 1) img[i] = ~pat(i);
        ctrl(8'h30);
        wr(16'h6000 + 2 * 7, 8'h00);
        rd(16'h7FFF, ~pat(7 * 8192 + 8191));
        // MiniMemory: ROM 4 KB, RAM at >7000 (image offset 0x1000); write, read back (cached), flush, read back from DDR2
        ctrl(8'h02);
        rd(16'h7010, ~pat(16'h1010));                   // the line into the cache
        wr(16'h7010, 8'h5A);                            // a hit: cache and DDR2
        wr(16'h7123, 8'hC3);                            // a miss: DDR2 only
        rd(16'h7010, 8'h5A);
        rd(16'h7123, 8'hC3);
        if (img[16'h1123] !== 8'hC3 || img[16'h1010] !== 8'h5A) begin $display("FAIL RAM not in DDR2: %02x %02x", img[16'h1010], img[16'h1123]); errors = errors + 1; end
        ctrl(8'h02);
        rd(16'h7010, 8'h5A);
        rd(16'h6005, ~pat(5));                          // the ROM half still reads
        if (errors == 0) $display("PASS ti99_crom (DDR2 cartridge: %0d line reads, %0d writes; misses wait, hits do not; 8 banks; flush; MiniMemory RAM)", reads, writes);
        $finish;
    end
    initial begin #50000000; $display("FAIL crom: time-out"); $finish; end
endmodule
