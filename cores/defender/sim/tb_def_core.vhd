-- Bench of def_core: the app's path end to end, without the game ROMs.
--  1. CTRL reset hold, WBADD = slot, a 6809 program written through the host's ROM aperture (dma_rom = 1, BASIC block
--     0x4000 + offset, as dma_win delivers it), read back byte by byte.
--  2. Release: the program (at cpu $F000 = image 0x2000) writes $FF to palette entry 0 ($C000) in a loop.
--  3. The frame writer must deliver complete frames into the DDR2 model whose pixels are white (RGB565 0xFFFF)
--     and must count frames at about 60 Hz.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_def_core is
  generic (SYSMODE : integer := 0);
end entity;

architecture sim of tb_def_core is
  type real_arr is array (0 to 3) of real;
  constant FREQ : real_arr := (31527778.0, 32725694.0, 32765152.0, 31584821.0);
  constant TSYS : time := (1.0e12 / FREQ(SYSMODE)) * 1 ps;
  signal sys_clk, cpu_clk, ui_clk, mclk : std_logic := '0';
  signal sys_rst : std_logic := '1';
  signal cw_we, cw_re : std_logic := '0';
  signal cw_addr : std_logic_vector(16 downto 0) := (others => '0');
  signal cw_wdata, cw_rdata : std_logic_vector(7 downto 0) := (others => '0');
  signal cw_ack, cw_irq : std_logic;
  signal dma_req_tgl : std_logic := '0';
  signal dma_addr : std_logic_vector(15 downto 0) := (others => '0');
  signal dma_we : std_logic := '0';
  signal dma_wdata : std_logic_vector(7 downto 0) := (others => '0');
  signal dma_done_tgl : std_logic;
  signal dma_rdata : std_logic_vector(7 downto 0);
  signal e_addr : std_logic_vector(26 downto 0);
  signal e_cmd : std_logic_vector(2 downto 0);
  signal e_en, e_wdf_wren : std_logic;
  signal e_wdf_data : std_logic_vector(127 downto 0);
  signal e_wdf_mask : std_logic_vector(15 downto 0);
  signal halted, running : std_logic;
  signal pix_color : std_logic_vector(3 downto 0);
  signal pix_x : std_logic_vector(9 downto 0);
  signal pix_y : std_logic_vector(8 downto 0);
  signal audio_l, audio_r : std_logic_vector(23 downto 0);
  signal j_rdata : std_logic_vector(31 downto 0);
  signal j_rvalid, px_we, px_re : std_logic;
  signal keys : std_logic_vector(63 downto 0) := (others => '0');
  signal joy : std_logic_vector(4 downto 0) := (others => '0');
  signal done : boolean := false;
  signal wr_white, wr_other : integer := 0;
  signal wr_rows_max : integer := 0;
  -- T259 D38: av_rgb.v's reading of pix_y for the standard (std 0, Auto): py_max, the highest line number of a frame of pix_y, s60 = py_max < 288
  -- (the same statements as host/av_rgb.v py_d / py_run / py_max, initial value 311); and the rows of the four buffers the pixel writer wrote
  signal py_max : integer := 311;
  type rowhit_t is array (0 to 1023) of boolean;
  signal rowhit : rowhit_t := (others => false);

  type img_t is array (0 to 16#2FFF#) of std_logic_vector(7 downto 0);
  function make_img return img_t is
    variable m : img_t := (others => x"00");
  begin
    -- $F000: LDA #$FF ; STA $C000 ; BRA $F000
    m(16#2000#) := x"86"; m(16#2001#) := x"FF";
    m(16#2002#) := x"B7"; m(16#2003#) := x"C0"; m(16#2004#) := x"00";
    m(16#2005#) := x"20"; m(16#2006#) := x"F9";
    m(16#2FFE#) := x"F0"; m(16#2FFF#) := x"00";            -- reset vector
    for i in 0 to 16#1FFF# loop m(i) := std_logic_vector(to_unsigned((i * 7 + 3) mod 256, 8)); end loop;  -- pattern to read back
    return m;
  end function;
  constant IMG : img_t := make_img;
begin
  sys_clk <= not sys_clk after TSYS / 2 when not done;
  cpu_clk <= not cpu_clk after 5 ns when not done;
  ui_clk  <= not ui_clk after 6 ns when not done;
  mclk    <= not mclk after 40 ns when not done;

  dut : entity work.def_core
    port map (sys_clk => sys_clk, sys_rst => sys_rst, cpu_clk => cpu_clk, mclk => mclk,
              sysmode => std_logic_vector(to_unsigned(SYSMODE, 2)), reset_req => '0', halt_req => '0',
              halted => halted, running => running, keys => keys, joy1 => joy, joy2 => joy,
              dma_req_tgl => dma_req_tgl, dma_addr => dma_addr, dma_we => dma_we, dma_wdata => dma_wdata, dma_rom => '1',
              dma_done_tgl => dma_done_tgl, dma_rdata => dma_rdata,
              pix_color => pix_color, pix_x => pix_x, pix_y => pix_y, audio_l => audio_l, audio_r => audio_r,
              cw_we => cw_we, cw_re => cw_re, cw_addr => cw_addr, cw_wdata => cw_wdata, cw_rdata => cw_rdata,
              cw_ack => cw_ack, cw_irq => cw_irq, px_we => px_we, px_re => px_re, px_rdata => x"00",
              px_ev_vsync => '0', px_ev_flip => '0', build => x"12345678", ddr_cal => (others => '0'),
              j_rdata => j_rdata, j_rvalid => j_rvalid,
              ui_clk => ui_clk, ui_rst => '0', e_addr => e_addr, e_cmd => e_cmd, e_en => e_en, e_rdy => '1',
              e_wdf_data => e_wdf_data, e_wdf_mask => e_wdf_mask, e_wdf_wren => e_wdf_wren);

  process (sys_clk)
    variable py_d : integer := 0;
    variable py_run : integer := 0;
    variable y : integer;
  begin
    if rising_edge(sys_clk) then
      y := to_integer(unsigned(pix_y));
      if y = 0 and py_d /= 0 then py_max <= py_run; py_run := 0;
      elsif y > py_run then py_run := y; end if;
      py_d := y;
    end if;
  end process;

  process (ui_clk)
    variable idx : integer;
  begin
    if rising_edge(ui_clk) then
      if e_en = '1' and e_wdf_wren = '1' then
        idx := to_integer(unsigned(e_addr)) - 16#E80000#;
        rowhit((idx / 16#80000#) * 256 + (idx mod 16#80000#) / 304) <= true;
      end if;
    end if;
  end process;

  -- DDR2 model: count white and other pixels written into buffer rows
  process (ui_clk)
    variable w, o : integer;
    variable p : std_logic_vector(15 downto 0);
  begin
    if rising_edge(ui_clk) then
      if e_en = '1' and e_wdf_wren = '1' then
        w := 0; o := 0;
        for k in 0 to 7 loop
          p := e_wdf_data(16 * k + 15 downto 16 * k);
          if p = x"FFFF" then w := w + 1; else o := o + 1; end if;
        end loop;
        wr_white <= wr_white + w;
        wr_other <= wr_other + o;
      end if;
    end if;
  end process;

  stim : process
    procedure reg_wr (a : integer; d : integer) is
    begin
      wait until rising_edge(cpu_clk);
      cw_addr <= std_logic_vector(to_unsigned(a, 17)); cw_wdata <= std_logic_vector(to_unsigned(d, 8)); cw_we <= '1';
      wait until rising_edge(cpu_clk);
      cw_we <= '0';
      wait until rising_edge(cpu_clk);
    end procedure;
    procedure reg_rd (a : integer; d : out std_logic_vector(7 downto 0)) is
    begin
      wait until rising_edge(cpu_clk);
      cw_addr <= std_logic_vector(to_unsigned(a, 17)); cw_re <= '1';
      wait until rising_edge(cpu_clk);
      cw_re <= '0';
      wait until rising_edge(cpu_clk);
      d := cw_rdata;
    end procedure;
    procedure dma (ofs : integer; we : std_logic; d : std_logic_vector(7 downto 0)) is
      variable t : std_logic;
    begin
      t := dma_done_tgl;
      dma_addr <= std_logic_vector(to_unsigned(16#4000# + ofs, 16)); dma_we <= we; dma_wdata <= d;
      wait for 20 ns;
      dma_req_tgl <= not dma_req_tgl;
      wait until dma_done_tgl /= t;
      wait for 10 ns;
    end procedure;
    variable q : std_logic_vector(7 downto 0);
    variable errs : integer := 0;
    variable f0, f1 : integer;
    variable q2 : std_logic_vector(7 downto 0);
    variable rows_w, ext_w : integer;
  begin
    wait for 200 ns;
    sys_rst <= '0';
    reg_rd(0, q); assert q = x"44" report "ID byte 0" severity error;
    reg_rd(1, q); assert q = x"45" report "ID byte 1" severity error;
    reg_wr(16#0A0#, 1);                                          -- reset hold
    -- image 0x0000-0x1FFF (slot 0) and 0x2000-0x2FFF (slot 1)
    reg_wr(16#0A2#, 16#00#);
    wait for 200 ns;
    for i in 0 to 16#1FFF# loop dma(i, '1', IMG(i)); end loop;
    reg_wr(16#0A2#, 16#20#);
    wait for 200 ns;
    for i in 0 to 16#0FFF# loop dma(i, '1', IMG(16#2000# + i)); end loop;
    -- read back both slots
    reg_wr(16#0A2#, 16#00#);
    wait for 200 ns;
    for i in 0 to 16#1FFF# loop
      dma(i, '0', x"00");
      if dma_rdata /= IMG(i) then errs := errs + 1; end if;
    end loop;
    reg_wr(16#0A2#, 16#20#);
    wait for 200 ns;
    for i in 0 to 16#0FFF# loop
      dma(i, '0', x"00");
      if dma_rdata /= IMG(16#2000# + i) then errs := errs + 1; end if;
    end loop;
    report "read-back mismatches: " & integer'image(errs);
    assert errs = 0 report "FAIL read-back" severity failure;
    -- decoder.2 / decoder.3 / CMOS / sound regions: write and read back one byte each (slot 0x70, 0x72, 0x74, 0x80)
    reg_wr(16#0A2#, 16#70#); wait for 200 ns; dma(5, '1', x"A5"); dma(5, '0', x"00"); assert dma_rdata = x"A5" report "FAIL dec2" severity failure;
    reg_wr(16#0A2#, 16#72#); wait for 200 ns; dma(6, '1', x"5A"); dma(6, '0', x"00"); assert dma_rdata = x"5A" report "FAIL dec3" severity failure;
    reg_wr(16#0A2#, 16#74#); wait for 200 ns; dma(7, '1', x"0C"); dma(7, '0', x"00"); assert dma_rdata = x"0C" report "FAIL cmos" severity failure;
    reg_wr(16#0A2#, 16#80#); wait for 200 ns; dma(8, '1', x"3C"); dma(8, '0', x"00"); assert dma_rdata = x"3C" report "FAIL snd" severity failure;
    report "PASS window: program, decoders, CMOS, sound ROM";
    reg_wr(16#0A0#, 0);                                          -- release
    wait for 1 ms;
    reg_rd(16#0A4#, q); assert q(0) = '0' report "FAIL still in reset" severity failure;
    reg_rd(16#0A8#, q); f0 := to_integer(unsigned(q));
    wait for 50 ms;
    reg_rd(16#0A8#, q); f1 := to_integer(unsigned(q));
    report "frames in 50 ms: " & integer'image(f1 - f0) & "  white px: " & integer'image(wr_white) & "  other px: " & integer'image(wr_other);
    reg_rd(16#0C1#, q); report "FRAME_SEQ " & integer'image(to_integer(unsigned(q)));
    assert f1 - f0 >= 2 and f1 - f0 <= 4 report "FAIL frame rate" severity failure;
    assert wr_white >= 304 * 240 report "FAIL not enough white pixels" severity failure;
    -- T259 D38 S21: the host takes 60 Hz for std 0 (Auto) from a raster of pix_y under 288 lines; the machine is a 60 Hz one at every System Mode
    report "T259 av_rgb: py_max " & integer'image(py_max) & " -> std 0 takes " & boolean'image(py_max < 288);
    if py_max < 288 then report "ok   av_rgb takes 60 Hz from pix_y (py_max " & integer'image(py_max) & " < 288; S21)";
    else report "FAIL av_rgb takes 60 Hz from pix_y: py_max " & integer'image(py_max) & " is not < 288 (S21)" severity failure; end if;
    -- S22: the buffer is 240 rows = the 60 Hz window (av_rgb.v ACT 240, no crop, f_top 0); every row of the announced buffer is written, none above
    reg_rd(16#0C0#, q);
    reg_rd(16#0C1#, q2);
    assert q(7) = '1' report "FAIL no complete frame announced" severity failure;
    rows_w := 0; ext_w := 0;
    for r in 0 to 255 loop
      if rowhit(to_integer(unsigned(q(1 downto 0))) * 256 + r) then rows_w := rows_w + 1; if r >= 240 then ext_w := ext_w + 1; end if; end if;
    end loop;
    report "T259 buffer: rows written in the announced buffer " & integer'image(rows_w) & ", past row 239: " & integer'image(ext_w);
    if rows_w = 240 and ext_w = 0 then report "ok   every row 0 .. 239 of the announced buffer is written, none above: 240 rows = the 60 Hz window (S22)";
    else report "FAIL rows written " & integer'image(rows_w) severity failure; end if;
    report "ok   a complete frame is announced: latest " & integer'image(to_integer(unsigned(q))) & " seq " & integer'image(to_integer(unsigned(q2)));
    report "PASS sysmode " & integer'image(SYSMODE);
    done <= true;
    wait;
  end process;
end architecture;
