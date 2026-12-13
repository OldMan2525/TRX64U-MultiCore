module cartridge_rom(input             clk,
		     input	       cs,
		     input	       we,
		     input [3:15]      a,
		     input [0:7]       d,
		     output [0:7]      q,
		     output	       ready,      // TRX64: low while a DDR2 line is fetched (EXT_DDR); always high otherwise

		     // CROM access wishbone slave
		     input [0:21]      wb_adr_i,
		     input [0:7]       wb_dat_i,
		     output [0:7]      wb_dat_o,
		     input	       wb_we_i,
		     input [0:0]       wb_sel_i,
		     input	       wb_stb_i,
		     output reg	       wb_ack_o,
		     input	       wb_cyc_i,

		     // TRX64 (EXT_DDR = 1): the cartridge image in DDR2 behind ti99_crom_cache (rtl/trx), the host's drive port
		     output	       ddr_req_tgl,
		     output [25:0]     ddr_addr,
		     output	       ddr_we,
		     output [31:0]     ddr_wdata,
		     output [3:0]      ddr_be,
		     input	       ddr_done_tgl,
		     input [127:0]     ddr_rdata);

   parameter BANKS = 64;
   parameter EXT_DDR = 0;                 // TRX64: 1 = no block RAM array; the image is in DDR2 (BANKS up to 256 = 2 MB)
   parameter [25:0] DDR_BASE_W = 26'h0C00000;   // TRX64: 16-bit word address of the image (byte 0x1800000)

   reg [0:7] q_arr;
   reg	     mm = 1'b0;
   reg	     mbx = 1'b0;
   reg	     invbank = 1'b0;
   reg [0:7] bank = 8'h00;
   reg [0:7] bank_mask = 8'h00;
   reg [0:3] bank_mask_width = 4'd0;

   wire	     cpu_array_read;
   wire	     cpu_array_write;
   wire	     wb_control;
   wire	     wb_array_read;
   wire	     wb_array_write;

   wire [0:20] readaddr;
   wire [0:20] writeaddr;
   reg [0:7]   regq;

   generate
      if (BANKS < 3 || BANKS > 256)
	initial $fatal(0, "BANKS must be between 3 and 256");
   endgenerate

   assign cpu_array_read = cs && !we;
   assign cpu_array_write = cs && we && ((mm && a[3]) || (mbx && a[3:5] == 3'b011));
   assign wb_control = !wb_adr_i[0];
   assign wb_array_read = wb_cyc_i && wb_stb_i && !wb_we_i && !wb_control;
   assign wb_array_write = wb_cyc_i && wb_stb_i && wb_we_i && !wb_control && wb_sel_i[0];

   assign wb_dat_o = (wb_control ? regq : q);
   assign readaddr = (cpu_array_read ? ( !mbx ? { bank, a[3:15] } :
					 { 6'h00,
					   ( a[3]? { 1'b0, bank[6:7] } :
					     { &(a[4:5]), 2'b00 } ),
					   a[4:15] } ) :
		      wb_adr_i[1:21] );
   assign writeaddr = (cpu_array_write ? ( mbx ? { 8'h02, 3'b011, a[6:15] } :
					   { 8'h00, 1'b1, a[4:15] } ) :
		       wb_adr_i[1:21] );

   always @(*)
     case (wb_adr_i[20:21])
       2'b00: regq = { bank_mask_width, invbank, mbx, mm, 1'b0 };
       2'b01: regq = bank;
       2'b10: regq = BANKS - 1;
       default: regq = 8'h00;
     endcase // case (wb_adr_i[20:21])

   wire       flush = wb_cyc_i && wb_stb_i && wb_we_i && wb_control && wb_sel_i[0] && wb_adr_i[20:21] == 2'b00;
   wire [0:7] q_ext;
   generate
      if (EXT_DDR) begin : g_ext
	 ti99_crom_cache #(.BASE_W(DDR_BASE_W)) cache
	   (.clk(clk), .rd(cpu_array_read), .wr(cpu_array_write), .cs(cs), .raddr(readaddr), .waddr(writeaddr), .d(d),
	    .q(q_ext), .ready(ready), .flush(flush),
	    .req_tgl(ddr_req_tgl), .addr(ddr_addr), .we(ddr_we), .wdata(ddr_wdata), .be(ddr_be),
	    .done_tgl(ddr_done_tgl), .rdata(ddr_rdata));
      end else begin : g_bram
	 reg [0:7] crom[0:8192*BANKS-1];
	 always @(posedge clk) begin
	    // Read port
	    if (cpu_array_read || wb_array_read)
	      q_arr <= crom[readaddr];
	    // Write port
	    if (cpu_array_write || wb_array_write)
	      crom[writeaddr] <= (cpu_array_write ? d : wb_dat_i);
	 end
	 assign ready = 1'b1;
	 assign ddr_req_tgl = 1'b0; assign ddr_addr = 26'd0; assign ddr_we = 1'b0; assign ddr_wdata = 32'd0; assign ddr_be = 4'd0;
	 assign q_ext = 8'h00;
      end
   endgenerate
   // the app reads the array through the window only in the block RAM build; with EXT_DDR it reads DDR2 itself
   assign q = EXT_DDR ? q_ext : q_arr;

   always @(posedge clk) begin

      // Control port
      if (cs && we) begin
	 if (!mbx)
	   bank <= (a[7:14] ^ {8{invbank}}) & bank_mask;
	 else if (a[3:14] == 12'b0_1111_1111_111)
	   bank <= d & bank_mask;
      end
      if (wb_cyc_i && wb_stb_i && wb_we_i && wb_control && wb_sel_i[0])
	case (wb_adr_i[20:21])
	  2'b00: begin
	     mm <= wb_dat_i[6];
	     mbx <= wb_dat_i[5];
	     invbank <= wb_dat_i[4];
	     bank_mask_width <= wb_dat_i[0:3];
	     case (wb_dat_i[0:3])
	       4'd1: bank_mask <= 8'h01;
	       4'd2: bank_mask <= 8'h03;
	       4'd3: bank_mask <= 8'h07;
	       4'd4: bank_mask <= 8'h0f;
	       4'd5: bank_mask <= 8'h1f;
	       4'd6: bank_mask <= 8'h3f;
	       4'd7: bank_mask <= 8'h7f;
	       4'd8: bank_mask <= 8'hff;
	       default: bank_mask <= 8'h00;
	     endcase // case (wb_dat_i[0:3])
	     bank <= 8'h00;
	  end // case: 2'b00
	  2'b01:
	    bank <= wb_dat_i & bank_mask;
	endcase // case (wb_adr_i[20:21])

      // Wishbone handshake
      wb_ack_o <= wb_cyc_i && wb_stb_i && !wb_ack_o;
      if (cpu_array_read && wb_array_read)
	wb_ack_o <= 1'b0;
      if (cpu_array_write && wb_array_write)
	wb_ack_o <= 1'b0;

   end

endmodule // cartridge_rom
