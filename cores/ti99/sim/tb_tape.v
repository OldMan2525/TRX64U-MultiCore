// Bench of ti99_tape.v: a raw byte stream (.tap) played in 1-bit FM mode is fed back into the recorder (MAG OUT = the deck's level) and must
// come out of the FIFO byte for byte after the leader (FF 12 34 A5 5A); then 16-bit and 8-bit PCM samples reach the audio output; the motor
// (CS1) stops the deck.
`timescale 1ns / 1ps
module tb;
    reg clk = 0; always #5 clk = ~clk;
    reg reset = 1, ce3 = 0, cs1 = 1;
    reg [3:0] div = 0;
    always @(posedge clk) begin div <= div == 4'd4 ? 4'd0 : div + 4'd1; ce3 <= div == 4'd0; end
    wire [15:0] audio;
    reg [12:0] adr = 0; reg [7:0] di = 0; reg we = 0, stb = 0;
    wire [7:0] dout; wire ack;
    ti99_tape dut (.clk(clk), .reset(reset), .ce3(ce3), .cs1(cs1), .cs2(1'b0), .mag_out(~audio[15]), .audio(audio),
                   .adr(adr), .dat_i(di), .we(we), .stb(stb), .dat_o(dout), .ack(ack));
    integer errors = 0;

    task wb(input [12:0] a, input w, input [7:0] d, output [7:0] q);
        begin
            @(posedge clk); #1 adr = a; di = d; we = w; stb = 1;
            @(posedge clk); while (!ack) @(posedge clk);
            q = dout; #1 stb = 0; we = 0;
            @(posedge clk);
        end
    endtask
    reg [7:0] q;
    task wr(input [12:0] a, input [7:0] d); wb(a, 1, d, q); endtask

    reg [7:0] stream [0:31];
    reg [7:0] want [0:4];
    integer i, n, got;
    initial begin
        want[0] = 8'hFF; want[1] = 8'h12; want[2] = 8'h34; want[3] = 8'hA5; want[4] = 8'h5A;
        repeat (4) @(posedge clk); reset = 0;
        n = 0;
        for (i = 0; i < 12; i = i + 1) begin stream[n] = 8'h00; n = n + 1; end
        for (i = 0; i < 5; i = i + 1) begin stream[n] = want[i]; n = n + 1; end
        for (i = 0; i < n; i = i + 1) wr(i, stream[i]);
        wr(13'h1001, 8'd127); wr(13'h1002, 8'd4);         // rate 1151
        wr(13'h1005, n); wr(13'h1006, 0);
        wr(13'h1000, 8'h09);                              // play, 1 bit
        got = 0;
        // 17 bytes * 16 half cells * 1152 ticks * 5 clocks, and some
        for (i = 0; i < 2000 && got < 5; i = i + 1) begin
            repeat (2000) @(posedge clk);
            wb(13'h1007, 0, 0, q);
            while (q[7] && got < 5) begin
                wb(13'h1008, 0, 0, q);
                if (q !== want[got]) begin $display("FAIL tape byte %0d: %02x want %02x", got, q, want[got]); errors = errors + 1; end
                got = got + 1;
                wb(13'h1007, 0, 0, q);
            end
        end
        if (got != 5) begin $display("FAIL tape: %0d of 5 bytes decoded", got); errors = errors + 1; end
        wb(13'h1004, 0, 0, q); wb(13'h1003, 0, 0, q);
        if (q != n) begin $display("FAIL tape head %0d want %0d", q, n); errors = errors + 1; end

        // 16 bit mono: 0x1234, 0xFEDC
        wr(13'h1000, 8'h80);
        wr(0, 8'h34); wr(1, 8'h12); wr(2, 8'hDC); wr(3, 8'hFE);
        wr(13'h1001, 8'd200); wr(13'h1002, 0);
        wr(13'h1005, 4); wr(13'h1006, 0);
        wr(13'h1000, 8'h03);
        wait (audio == 16'h1234);
        wait (audio == 16'hFEDC);
        // 8 bit mono: 0x80 is 0, 0xC0 positive; motor off holds the deck
        wr(13'h1000, 8'h80);
        wr(0, 8'hC0); wr(1, 8'h40);
        wr(13'h1005, 2); wr(13'h1006, 0);
        cs1 = 0;
        wr(13'h1000, 8'h01);
        repeat (20000) @(posedge clk);
        wb(13'h1003, 0, 0, q);
        if (audio != 0) begin $display("FAIL tape: motor off but audio %04x", audio); errors = errors + 1; end
        cs1 = 1;
        wait (audio == 16'h40C0);
        wait (audio == 16'hC040);
        if (errors == 0) $display("PASS ti99_tape (FM loopback FF 12 34 A5 5A, 16 and 8 bit samples, motor)");
        $finish;
    end
    initial begin #400000000; $display("FAIL tape: time-out"); $finish; end
endmodule
