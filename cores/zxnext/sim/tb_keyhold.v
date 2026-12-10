// T259 D36 S19: zxn_keyhold against a model of the machine's hotkey sampling (zxnext.vhd:6331, gen/zxnext.v n7421/n7422): hotkeys_0 <= line and
// hotkeys_1 <= hotkeys_0 on r28 only, the toggle fires on hotkeys_0 & ~hotkeys_1 (the rate bit flips at it, as nr_05_5060 does under hotkey_5060).
// r28 is one enable in four clocks, gated off while `hold` (the clock generator's hold). The register bit `req` is the app's 60 ms press.
// cases: A = a press with the machine running; B = the press begins and ends while it is held, the hold is released afterwards; C = two presses
// in a row under hold (one pulse each, the second after the first ran out); D = a press while held that ends after the release; E = F8 (another key)
// does not move the F3 bit.
`timescale 1ns/1ps
module tb_keyhold;
    reg clk = 0;
    always #5 clk = ~clk;
    reg hold = 0;
    reg [1:0] ph = 0;
    always @(posedge clk) ph <= ph + 1;
    wire r28 = (ph == 0) & ~hold;
    reg [9:0] req = 0;
    wire [9:0] line;
    zxn_keyhold #(.N(10)) dut (.clk(clk), .r28(r28), .req(req), .line(line));
    reg [9:0] h0 = 0, h1 = 0;
    reg rate = 0;                                 // the machine's 50/60 bit
    reg f8 = 0;
    integer fires3 = 0, fires8 = 0;
    always @(posedge clk) if (r28) begin
        h1 <= h0;
        h0 <= line;
        if (h0[2] & ~h1[2]) begin rate <= ~rate; fires3 = fires3 + 1; end
        if (h0[7] & ~h1[7]) begin f8 <= ~f8; fires8 = fires8 + 1; end
    end
    integer errors = 0;
    task check(input integer cond, input [511:0] what);
        if (!cond) begin errors = errors + 1; $display("FAIL %0s (t=%0t)", what, $time); end
    endtask
    task press(input integer key, input integer ns);   // the app's op: the bit up for ns, then down
        begin req[key] = 1; #(ns); req[key] = 0; end
    endtask
    initial begin
        #200;
        // A: running, 60 ms scaled down to 20000 ns (500 r28 enables)
        press(2, 20000); #2000;
        check(fires3 == 1 && rate == 1, "A: one toggle with the machine running");
        // B: held for the whole press, released afterwards
        hold = 1; #100;
        press(2, 20000); #2000;
        check(fires3 == 1 && rate == 1, "B: nothing seen while held");
        hold = 0; #2000;
        check(fires3 == 2 && rate == 0, "B: exactly one toggle after the release");
        #2000;
        check(fires3 == 2, "B: and no second one");
        // C: two presses under hold, then release: two pulses, two toggles
        hold = 1; #100;
        press(2, 5000); #5000; press(2, 5000); #1000;
        hold = 0; #4000;
        check(fires3 == 4 && rate == 0, "C: two presses under hold give two toggles (second waits for the first to run out)");
        // D: press begins held, ends after the release
        hold = 1; #100;
        req[2] = 1; #3000; hold = 0; #3000; req[2] = 0; #3000;
        check(fires3 == 5 && rate == 1, "D: a press that spans the release toggles once");
        // E: F8 does not touch the F3 bit and fires once
        hold = 1; #100;
        press(7, 20000); hold = 0; #3000;
        check(fires8 == 1 && f8 == 1 && fires3 == 5, "E: F8 toggles its own bit once, F3 unchanged");
        if (errors == 0) $display("PASS keyhold: F3 toggles %0d, F8 toggles %0d, rate=%0d", fires3, fires8, rate);
        else $display("FAIL keyhold: %0d errors", errors);
        $finish;
    end
endmodule
