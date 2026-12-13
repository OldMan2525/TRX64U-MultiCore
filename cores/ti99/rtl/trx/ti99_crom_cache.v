// SPDX-License-Identifier: GPL-3.0-or-later
// TI-99/4A core: the cartridge ROM in DDR2 behind a line cache (after Alex's cartridge path of TRX64-Ultimate, cart_slot / cart_fill: the
// image in DDR2, the machine sees a small cache). Used by Mega99's cartridge_rom with EXT_DDR = 1 in place of its block RAM array, so
// cartridges of up to 256 banks (2 MB) fit.
//
// - 256 lines of 16 bytes (4 KB, one 256 x 128 block RAM), direct mapped: index = byte address [11:4], tag = [20:12] (distributed RAM, read
//   at once, so `ready` follows the address in the same clock).
// - A read miss asks the host's drive port (mig_arb client 2: a 16-bit word address, the whole 128-bit word comes back) for the line,
//   holds `ready` low until it is in, and one clock more so that q (registered, as the array's) is the new byte; a hit is ready at once,
//   as the block RAM array was.
// - A write (MiniMemory / MBX RAM) goes into the cached line when it is there and always into DDR2 (one byte lane); `ready` is low
//   until the drive port took it.
// - flush (the app writes the control register after it put a new image into DDR2) empties the cache.
// The drive port's request is a toggle with addr / we / wdata / be held until its done toggle comes back (from the host's clock: three
// flops here); its rdata stays until the next read of this client.
`timescale 1ns / 1ps
module ti99_crom_cache #(
    parameter [25:0] BASE_W = 26'h0C00000          // the image's 16-bit word address in DDR2 (byte 0x1800000)
) (
    input  wire         clk,
    input  wire         rd,                         // cartridge_rom's cpu_array_read
    input  wire         wr,                         // cartridge_rom's cpu_array_write
    input  wire         cs,
    input  wire [20:0]  raddr,                      // byte address in the image (cartridge_rom's readaddr)
    input  wire [20:0]  waddr,                      // cartridge_rom's writeaddr
    input  wire [7:0]   d,
    output wire [7:0]   q,
    output wire         ready,
    input  wire         flush,
    output reg          req_tgl = 1'b0,
    output reg  [25:0]  addr = 26'd0,
    output reg          we = 1'b0,
    output reg  [31:0]  wdata = 32'd0,
    output reg  [3:0]   be = 4'd0,
    input  wire         done_tgl,
    input  wire [127:0] rdata
);
    reg [127:0] line [0:255];
    reg [8:0]   tag  [0:255];
    reg [255:0] valid = 256'd0;

    wire [7:0] ridx = raddr[11:4];
    wire       hit  = valid[ridx] && tag[ridx] == raddr[20:12];
    wire [7:0] widx = waddr[11:4];
    wire       whit = valid[widx] && tag[widx] == waddr[20:12];

    // read port: the line of the address, then the byte (one clock, as the array's q)
    reg [127:0] line_q = 128'd0;
    reg [3:0]   off_q = 4'd0;
    assign q = line_q[8 * off_q +: 8];

    // the port's answer, from the host's clock
    (* ASYNC_REG = "TRUE" *) reg d1 = 1'b0, d2 = 1'b0;
    reg d3 = 1'b0;
    wire done = d2 ^ d3;

    localparam IDLE = 2'd0, RD = 2'd1, WR = 2'd2;
    reg [1:0]  st = IDLE;
    reg [7:0]  fidx = 8'd0;
    reg [8:0]  ftag = 9'd0;
    reg        filled = 1'b0;                      // the clock after a fill: q is read from the new line only now
    reg        wr_taken = 1'b0;                     // this write cycle's byte is on its way (cs stays up for several clocks)

    // byte-wide writes into the line RAM: a whole line on a fill, one byte on a write hit
    reg [15:0]  lwe = 16'd0;
    reg [7:0]   lidx = 8'd0;
    reg [127:0] ldat = 128'd0;

    always @(*) begin
        lwe = 16'd0; lidx = fidx; ldat = rdata;
        if (st == RD && done) begin
            lwe = 16'hFFFF; lidx = fidx; ldat = rdata;
        end else if (st == IDLE && wr && !wr_taken && whit) begin
            lwe = 16'd1 << waddr[3:0]; lidx = widx; ldat = {16{d}};
        end
    end
    integer k;
    always @(posedge clk) begin
        for (k = 0; k < 16; k = k + 1)
            if (lwe[k]) line[lidx][8 * k +: 8] <= ldat[8 * k +: 8];
        line_q <= line[ridx];
        off_q  <= raddr[3:0];
    end

    assign ready = !cs || (wr ? wr_taken : (!rd || (hit && !filled && st == IDLE)));

    always @(posedge clk) begin
        d1 <= done_tgl; d2 <= d1; d3 <= d2;
        filled <= st == RD && done;
        if (!cs) wr_taken <= 1'b0;
        case (st)
        IDLE:
            if (wr && !wr_taken) begin
                addr <= BASE_W + {5'd0, waddr[20:1]};
                we <= 1'b1;
                wdata <= {4{d}};
                be <= 4'd1 << waddr[1:0];
                req_tgl <= ~req_tgl;
                wr_taken <= 1'b1;
                st <= WR;
            end else if (rd && !hit) begin
                fidx <= ridx;
                ftag <= raddr[20:12];
                addr <= BASE_W + {5'd0, raddr[20:4], 3'b000};
                we <= 1'b0;
                req_tgl <= ~req_tgl;
                st <= RD;
            end
        RD:
            if (done) begin
                tag[fidx] <= ftag;
                valid[fidx] <= 1'b1;
                st <= IDLE;
            end
        WR:
            if (done) st <= IDLE;
        default: st <= IDLE;
        endcase
        if (flush) valid <= 256'd0;
    end
endmodule
