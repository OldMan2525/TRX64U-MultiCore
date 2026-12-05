// SPDX-License-Identifier: GPL-3.0-or-later
// TI-99/4A core: the cassette deck (CS1/CS2) behind the app's DMA window. Written for this project after the behaviour of Mega99's
// gateware/spmmio_tape.v (zeldin/Mega99, LGPL-3.0): the same sample formats, the same FM encoder for raw byte streams (.tap) and the same
// decoder of the cassette output (MAG OUT) into bytes, as a byte-wide wishbone slave in sys_clk with a 2 KB sample ring (one RAMB18).
//
// Playback: the app writes the file's bytes into the ring at the tail and moves TAIL; the deck reads them at HEAD at the sample rate
// (3 MHz ticks), only while CTRL.play is set and the cassette motor (CS1) is on, as a real recorder would. Formats: unsigned 8 bit, signed
// 16 bit little endian, mono or stereo (the first channel is used), or 1 bit (each byte MSB first, FM: a level change at every bit cell
// and one more in the middle of a 1). The sample goes to the machine's audio_in (the TMS9901 reads its sign, the mixer plays it).
// Recording: MAG OUT is decoded as Mega99 does (bit cells of ~2048 ticks, synchronised after 63 zero bits and the first one); each byte
// goes into a 16-entry FIFO with the motor bits at the time; the app pops them (REC_DATA) and writes the file.
//
// Map (wishbone byte address, offset in the slave; the core puts the slave at 0x7F0000):
//   0x0000-0x07FF  ring (write)
//   0x1000 CTRL    b0 play, b1 16 bit, b2 stereo, b3 1 bit (FM); writing b7 = 1 also empties the ring (HEAD = TAIL = 0)
//   0x1001 RATE_LO 0x1002 RATE_HI (b2:0)   ticks of the 3 MHz enable per sample, minus 1
//   0x1003 HEAD_LO 0x1004 HEAD_HI (b3:0)   read: byte pointer of the deck (12 bit, the ring index is b10:0)
//   0x1005 TAIL_LO 0x1006 TAIL_HI (b3:0)   write LO, then HI commits; read back
//   0x1007 STATUS  b0 CS1 motor, b1 CS2 motor, b2/b3 CS1/CS2 of the FIFO's oldest byte, b4 playing (motor on, data there), b6 bytes lost, b7 FIFO not empty
//   0x1008 REC_DATA the FIFO's oldest byte; reading it takes it out (and clears "lost")
`timescale 1ns / 1ps
module ti99_tape (
    input  wire        clk,
    input  wire        reset,
    input  wire        ce3,              // the 3 MHz enable of the machine (clk_3mhz_en)
    input  wire        cs1,              // cassette motor 1 (TMS9901 P6)
    input  wire        cs2,              // cassette motor 2 (P7)
    input  wire        mag_out,          // cassette output (P9)
    output reg  [15:0] audio = 16'd0,    // into the machine's audio_in
    // wishbone slave, 8 bit
    input  wire [12:0] adr,
    input  wire [7:0]  dat_i,
    input  wire        we,
    input  wire        stb,
    output reg  [7:0]  dat_o = 8'd0,
    output reg         ack = 1'b0
);
    // ---------------------------------------------------------------- registers
    reg        play = 1'b0, f16 = 1'b0, fst = 1'b0, f1 = 1'b0;
    reg [10:0] rate = 11'h7FF;
    reg [11:0] head = 12'd0, tail = 12'd0;
    reg [7:0]  tail_lo = 8'd0;

    reg [7:0] ring [0:2047];
    reg [7:0] ring_q = 8'd0;

    // recorder FIFO: 16 x {byte, cs2, cs1}
    reg [9:0]  fifo [0:15];
    reg [4:0]  f_wr = 5'd0, f_rd = 5'd0;
    reg        lost = 1'b0;
    wire       f_empty = f_wr == f_rd;
    wire       f_full  = (f_wr[3:0] == f_rd[3:0]) && (f_wr[4] != f_rd[4]);
    wire [9:0] f_head  = fifo[f_rd[3:0]];

    wire acc = stb && !ack;
    wire pop = acc && !we && adr == 13'h1008 && !f_empty;
    reg  push = 1'b0; reg [7:0] push_b = 8'd0;

    // ---------------------------------------------------------------- the deck: bytes from the ring, frames, samples
    reg        nb_valid = 1'b0, fetching = 1'b0;
    reg [7:0]  nb = 8'd0;
    reg [31:0] frame = 32'd0;
    reg [2:0]  fcnt = 3'd0;
    reg        have_frame = 1'b0;
    reg [7:0]  bits = 8'd0;
    reg [3:0]  bitn = 4'd0;
    reg        have_bits = 1'b0, phase = 1'b0, level = 1'b0;
    reg [10:0] rcnt = 11'd0;
    wire playing = play && cs1 && (head != tail || have_frame || have_bits);
    wire [2:0] fbytes = f1 ? 3'd1 : (f16 ? (fst ? 3'd4 : 3'd2) : (fst ? 3'd2 : 3'd1));

    always @(posedge clk) begin
        // the wishbone side
        ack <= acc;
        if (acc) begin
            if (we) begin
                if (!adr[12]) ring[adr[10:0]] <= dat_i;
                else case (adr[3:0])
                    4'h0: begin play <= dat_i[0]; f16 <= dat_i[1]; fst <= dat_i[2]; f1 <= dat_i[3]; end
                    4'h1: rate[7:0] <= dat_i;
                    4'h2: rate[10:8] <= dat_i[2:0];
                    4'h5: tail_lo <= dat_i;
                    4'h6: tail <= {dat_i[3:0], tail_lo};
                    default: ;
                endcase
            end
            case (adr[3:0])
                4'h0: dat_o <= {4'd0, f1, fst, f16, play};
                4'h1: dat_o <= rate[7:0];
                4'h2: dat_o <= {5'd0, rate[10:8]};
                4'h3: dat_o <= head[7:0];
                4'h4: dat_o <= {4'd0, head[11:8]};
                4'h5: dat_o <= tail[7:0];
                4'h6: dat_o <= {4'd0, tail[11:8]};
                4'h7: dat_o <= {~f_empty, lost, 1'b0, playing, f_head[1], f_head[0], cs2, cs1};
                4'h8: dat_o <= f_empty ? 8'h00 : f_head[9:2];
                default: dat_o <= 8'h00;
            endcase
            if (!adr[12]) dat_o <= 8'h00;
        end

        // fetch: one byte ahead of the frame assembler
        ring_q <= ring[head[10:0]];
        if (fetching) begin
            nb <= ring_q; nb_valid <= 1'b1; fetching <= 1'b0; head <= head + 12'd1;
        end else if (!nb_valid && play && head != tail) begin
            fetching <= 1'b1;            // ring_q holds ring[head] on the next clock
        end
        // frame assembly (little endian)
        if (nb_valid && !have_frame) begin
            frame[8*fcnt +: 8] <= nb;
            nb_valid <= 1'b0;
            if (fcnt + 3'd1 == fbytes) begin have_frame <= 1'b1; fcnt <= 3'd0; end
            else fcnt <= fcnt + 3'd1;
        end

        // the sample clock: runs while play and the motor are on
        if (!play) begin
            audio <= 16'd0; rcnt <= 11'd0; have_frame <= 1'b0; have_bits <= 1'b0; phase <= 1'b0; fcnt <= 3'd0;
        end else if (ce3) begin
            if (!cs1) audio <= 16'd0;
            else if (rcnt != 11'd0) rcnt <= rcnt - 11'd1;
            else begin
                rcnt <= rate;
                if (f1) begin
                    if (!have_bits && have_frame) begin
                        bits <= frame[7:0]; bitn <= 4'd0; have_bits <= 1'b1; have_frame <= 1'b0; phase <= 1'b0;
                    end
                    if (have_bits || have_frame) begin
                        // phase 0: the clock transition; phase 1: a data transition for a 1
                        if (!phase) level <= ~level;
                        else begin
                            if (have_bits ? bits[7] : frame[7]) level <= ~level;
                            bits <= (have_bits ? bits : frame[7:0]) << 1;
                            bitn <= bitn + 4'd1;
                            if (bitn == 4'd7) have_bits <= 1'b0;
                        end
                        phase <= ~phase;
                    end
                end else if (have_frame) begin
                    audio <= f16 ? frame[15:0] : {~frame[7], frame[6:0], frame[7:0]};
                    have_frame <= 1'b0;
                end
            end
            if (f1 && cs1) audio <= level ? 16'h2000 : 16'hE000;
        end

        // the recorder FIFO
        if (pop) begin f_rd <= f_rd + 5'd1; lost <= 1'b0; end
        if (push) begin
            if (f_full && !pop) lost <= 1'b1;
            else begin fifo[f_wr[3:0]] <= {push_b, cs2, cs1}; f_wr <= f_wr + 5'd1; end
        end

        if (acc && we && adr == 13'h1000 && dat_i[7]) begin
            head <= 12'd0; tail <= 12'd0; nb_valid <= 1'b0; fetching <= 1'b0; have_frame <= 1'b0; have_bits <= 1'b0; fcnt <= 3'd0;
        end
        if (reset) begin
            play <= 1'b0; head <= 12'd0; tail <= 12'd0; nb_valid <= 1'b0; fetching <= 1'b0; have_frame <= 1'b0; have_bits <= 1'b0;
            f_wr <= 5'd0; f_rd <= 5'd0; lost <= 1'b0; fcnt <= 3'd0;
        end
    end

    // ---------------------------------------------------------------- MAG OUT into bytes (Mega99's decoder, bit numbers LSB first)
    reg        m_last = 1'b0, m_bit = 1'b0, synced = 1'b0, new_bit = 1'b0;
    reg [11:0] pc = 12'd0;
    reg [5:0]  sync = 6'd0;
    reg [2:0]  m_cnt = 3'd0;
    reg [7:0]  m_byte = 8'd0;
    always @(posedge clk) begin
        push <= 1'b0;
        if (reset) begin
            pc <= 12'd0; sync <= 6'd0; synced <= 1'b0; new_bit <= 1'b0;
        end else if (ce3) begin
            if (new_bit) begin
                m_byte <= {m_byte[6:0], m_bit};
                if (m_cnt == 3'd7) begin push <= 1'b1; push_b <= {m_byte[6:0], m_bit}; end
                m_cnt <= m_cnt + 3'd1;
            end
            new_bit <= 1'b0;
            if (pc[11:8] == 4'b0001) m_bit <= 1'b0;
            if (mag_out != m_last) begin
                if (pc[11:9] == 3'b100) begin
                    if (synced) new_bit <= 1'b1;
                    else if (m_bit && (&sync)) begin
                        new_bit <= 1'b1;
                        if (m_cnt == 3'd7) synced <= 1'b1;
                    end else if (m_bit) sync <= 6'd0;
                    else begin
                        m_cnt <= 3'd0;
                        if (!(&sync)) sync <= sync + 6'd1;
                    end
                    pc <= 12'd0;
                end else if (pc[11:8] == 4'b0100) m_bit <= 1'b1;
                else begin
                    synced <= 1'b0; sync <= 6'd0; pc <= 12'd0;
                end
            end else if (pc[11:10] != 2'b11) pc <= pc + 12'd1;
            else if (synced) begin
                synced <= 1'b0; sync <= 6'd0; new_bit <= 1'b1;
            end
            m_last <= mag_out;
        end
    end
endmodule
