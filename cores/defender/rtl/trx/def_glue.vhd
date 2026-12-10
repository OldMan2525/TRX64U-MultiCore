-- TRX Defender core: the glue around Dar's Defender machine (cores/defender/rtl/src), written for this
-- project. Everything here is in sys_clk (the host's C64 clock) unless noted.
--   def_nco     the machine's 6 MHz clock as two alternating enables (rising / falling edge of clock_6)
--   def_video   the idle raster the host's scaler locks to (the picture is def_pixw)
--   def_inputs  the C64 keyboard matrix and the joysticks into the Defender's three input ports
--   def_audio   the sound board's 8 bit DAC value into 24 bit samples in mclk
--   def_win     the app's DMA window into the machine's download port (ROM images, CMOS RAM)
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

----------------------------------------------------------------------------------------------
-- Clock enables. The upstream machine runs on a 6 MHz clock and uses both its edges. Here the
-- clock is sys_clk; a phase accumulator makes 12 MHz events (exact on average in every System
-- Mode, sysmode: 0 PAL 31,527,778, 1 NTSC 32,725,694, 2 PAL-60 32,765,152, 3 NTSC-50 31,584,821 Hz)
-- and hands them out alternately as ce_r (clock_6 rises) and ce_f (clock_6 falls). Two events are
-- always at least two sys_clk apart (12 MHz < sys_clk / 2.6).
----------------------------------------------------------------------------------------------
entity def_nco is
  port (
    clk   : in  std_logic;
    sysmode : in  std_logic_vector(1 downto 0);
    ce_r  : out std_logic;
    ce_f  : out std_logic
  );
end entity;

architecture rtl of def_nco is
  signal acc : unsigned(32 downto 0) := (others => '0');
  signal inc : unsigned(31 downto 0);
  signal ph  : std_logic := '0';
  signal r, f : std_logic := '0';
begin
  with sysmode select inc <=
    to_unsigned(1634736439, 32) when "00",
    to_unsigned(1574897313, 32) when "01",
    to_unsigned(1573000716, 32) when "10",
    to_unsigned(1631784063, 32) when others;

  process (clk)
    variable n : unsigned(32 downto 0);
  begin
    if rising_edge(clk) then
      n := ('0' & acc(31 downto 0)) + ('0' & inc);
      acc <= n;
      r <= '0'; f <= '0';
      if n(32) = '1' then
        if ph = '0' then r <= '1'; else f <= '1'; end if;
        ph <= not ph;
      end if;
    end if;
  end process;
  ce_r <= r;
  ce_f <= f;
end architecture;

----------------------------------------------------------------------------------------------
-- Video: the raster the host's vic_scaler locks to (as vc20_video / c264): 504 dots of 4 clocks,
-- 262 lines (60 Hz, T259 D38), colour 0, free running. The picture goes through def_pixw into the DDR2.
----------------------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity def_video is
  port (
    clk       : in  std_logic;
    pix_color : out std_logic_vector(3 downto 0);
    pix_x     : out std_logic_vector(9 downto 0);
    pix_y     : out std_logic_vector(8 downto 0)
  );
end entity;

architecture rtl of def_video is
  signal dph : unsigned(1 downto 0) := (others => '0');
  signal dx  : unsigned(8 downto 0) := (others => '0');
  signal dy  : unsigned(8 downto 0) := (others => '0');
begin
  process (clk)
  begin
    if rising_edge(clk) then
      dph <= dph + 1;
      if dph = 3 then
        if dx = 503 then
          dx <= (others => '0');
          if dy >= 261 then dy <= (others => '0'); else dy <= dy + 1; end if;   -- 262 lines: the machine is 60 Hz, and av_rgb.v takes 60 Hz below 288 (T259 D38)
        else
          dx <= dx + 1;
        end if;
      end if;
    end if;
  end process;
  pix_color <= x"0";
  pix_x <= '0' & std_logic_vector(dx);
  pix_y <= std_logic_vector(dy);
end architecture;

----------------------------------------------------------------------------------------------
-- Inputs. keys[col*8 + row] is the C64 matrix, 1 = down; joy[0 up, 1 down, 2 left, 3 right, 4 fire]; pad1/pad2 the USB pads
-- (written by the app's pad service, def_regs 0F8/0FA): b0 fire, b1 thrust, b2 smart bomb, b3 hyperspace, b4 reverse,
-- b5 up, b6 down, b7 left, b8 right, b9 start 1, b10 start 2, b11 coin.
-- Defender (defender.vhd):
--   input0 (PIA ROM board port A): b0 auto up, b1 advance, b3 high score reset, b4 left coin
--   input1 (PIA I/O port A): b0 fire, b1 thrust, b2 smart bomb, b3 hyperspace, b4 2 players, b5 1 player,
--                            b6 reverse, b7 down
--   input2 (PIA I/O port B): b0 up
-- C64 keys (by keycap): SPACE fire, . thrust, , reverse, A up, Z down, B smart bomb, H hyperspace,
--   1 start 1, 2 start 2, 5 or F7 coin, F1 advance, F3 auto up, F5 high score reset.
-- Directions (joystick in port 1 or 2, or a pad's left/right): thrust in that direction. While the ship faces the other way
-- ($A0BB, defender_state) the machine gets reverse as pulses, 3 frames down and 3 up, until it faces the pushed way: the game takes
-- a reverse on a press, and a press it missed (mid-turn, hyperspace) is pressed again instead of being held (the 'stuck' reverse of
-- the first version). The reverse key and the pad's reverse button pass straight through.
----------------------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity def_inputs is
  port (
    clk       : in  std_logic;
    frame     : in  std_logic;                          -- one clock per video frame
    keys      : in  std_logic_vector(63 downto 0);
    joy1      : in  std_logic_vector(4 downto 0);
    joy2      : in  std_logic_vector(4 downto 0);
    pad1      : in  std_logic_vector(15 downto 0);      -- synchronised by the caller
    pad2      : in  std_logic_vector(15 downto 0);
    def_state : in  std_logic;                          -- 1: the ship faces left ($A0BB = $FD)
    input0    : out std_logic_vector(7 downto 0);
    input1    : out std_logic_vector(7 downto 0);
    input2    : out std_logic_vector(7 downto 0)
  );
end entity;

architecture rtl of def_inputs is
  signal j : std_logic_vector(4 downto 0);
  signal p : std_logic_vector(15 downto 0);
  signal k_fire, k_thrust, k_rev, k_up, k_down, k_bomb, k_hyper, k_s1, k_s2, k_coin, k_adv, k_auto, k_hsr : std_logic;
  signal d_left, d_right, d_up, d_down : std_logic;
  signal d_thrust, d_against : std_logic;
  signal pulse, active : std_logic := '0';
  signal pcnt  : integer range 0 to 2 := 0;
begin
  j <= joy1 or joy2;
  p <= pad1 or pad2;
  k_fire   <= keys(60);                  -- SPACE
  k_thrust <= keys(44);                  -- .
  k_rev    <= keys(47);                  -- ,
  k_up     <= keys(10);                  -- A
  k_down   <= keys(12);                  -- Z
  k_bomb   <= keys(28);                  -- B
  k_hyper  <= keys(29);                  -- H
  k_s1     <= keys(56);                  -- 1
  k_s2     <= keys(59);                  -- 2
  k_coin   <= keys(16) or keys(3);       -- 5, F7
  k_adv    <= keys(4);                   -- F1
  k_auto   <= keys(5);                   -- F3
  k_hsr    <= keys(6);                   -- F5

  d_left  <= j(2) or p(7);
  d_right <= j(3) or p(8);
  d_up    <= j(0) or p(5);
  d_down  <= j(1) or p(6);
  -- one direction only (both at once: neither)
  d_thrust  <= (d_right and not d_left and not def_state) or (d_left and not d_right and def_state);
  d_against <= (d_left and not d_right and not def_state) or (d_right and not d_left and def_state);

  -- reverse pulses while pushing against the ship's heading: on at once, then 3 frames on / 3 frames off
  process (clk)
  begin
    if rising_edge(clk) then
      if d_against = '0' then
        active <= '0';
        pulse  <= '0';
        pcnt   <= 0;
      elsif active = '0' then
        active <= '1';
        pulse  <= '1';
        pcnt   <= 0;
      elsif frame = '1' then
        if pcnt = 2 then
          pcnt  <= 0;
          pulse <= not pulse;
        else
          pcnt <= pcnt + 1;
        end if;
      end if;
    end if;
  end process;

  input0 <= "000" & (k_coin or p(11)) & k_hsr & '0' & k_adv & k_auto;
  input1 <= (d_down or k_down) & (pulse or k_rev or p(4)) & (k_s1 or p(9)) & (k_s2 or p(10)) & (k_hyper or p(3)) & (k_bomb or p(2))
            & (d_thrust or k_thrust or p(1)) & (j(4) or k_fire or p(0));
  input2 <= "0000000" & (d_up or k_up);
end architecture;

----------------------------------------------------------------------------------------------
-- Audio: the sound board's DAC (8 bit unsigned, PIA port A) averaged over 656 sys_clk (48 kHz),
-- centred and scaled into signed 24 bit, toggled into mclk (as vc20_audio).
----------------------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity def_audio is
  port (
    clk     : in  std_logic;
    a_in    : in  std_logic_vector(7 downto 0);
    mute    : in  std_logic;
    mclk    : in  std_logic;
    audio_l : out signed(23 downto 0);
    audio_r : out signed(23 downto 0)
  );
end entity;

architecture rtl of def_audio is
  constant MID : integer := 128 * 656;                 -- 83968
  signal acc  : unsigned(17 downto 0) := (others => '0');
  signal cnt  : integer range 0 to 655 := 0;
  signal avg  : unsigned(17 downto 0) := to_unsigned(MID, 18);
  signal tgl  : std_logic := '0';
  signal t_s  : std_logic_vector(2 downto 0) := (others => '0');
  signal smp  : signed(23 downto 0) := (others => '0');
  attribute ASYNC_REG : string;
  attribute ASYNC_REG of t_s : signal is "TRUE";
begin
  process (clk)
  begin
    if rising_edge(clk) then
      if cnt = 655 then
        cnt <= 0;
        if mute = '1' then
          avg <= to_unsigned(MID, 18);
        else
          avg <= acc + resize(unsigned(a_in), 18);
        end if;
        acc <= (others => '0');
        tgl <= not tgl;
      else
        cnt <= cnt + 1;
        acc <= acc + resize(unsigned(a_in), 18);
      end if;
    end if;
  end process;

  process (mclk)
    variable c : signed(23 downto 0);
  begin
    if rising_edge(mclk) then
      t_s <= t_s(1 downto 0) & tgl;
      if t_s(2) /= t_s(1) then
        -- centre 128 * 656, full swing +-83968; * 64 = +-5.4 M of +-8.4 M
        c := shift_left(resize(signed(resize(avg, 19)) - to_signed(MID, 19), 24), 6);
        smp <= c;
      end if;
    end if;
  end process;
  audio_l <= smp;
  audio_r <= smp;
end architecture;

----------------------------------------------------------------------------------------------
-- The app's DMA window (a toggle per byte) into the machine's download port. The host's ROM
-- aperture hands block-relative addresses (dma_rom = 1: CHAR 0x0000, KERNAL 0x2000, BASIC 0x4000,
-- colour RAM 0x6000); the app loads every image through the 8 KB BASIC block at offset 0 and
-- places it with WBADD (added to address bits 15:8). lin: BASIC 0x4000 -> 0x0000, KERNAL as is,
-- CHAR -> 0x4000 (unused by the app). dn_addr = lin + WBADD * 256 (16 bit, the upstream download map):
--   0x0000-0x6FFF program ROMs, 0x7000 decoder.2, 0x7200 decoder.3, 0x7400 CMOS RAM (4 bit),
--   0x8000-0x8FFF sound ROM.
-- Writes are one dn_wr clock; reads wait two clocks for the RAM and return dn_din.
----------------------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity def_win is
  port (
    clk          : in  std_logic;
    wbadd        : in  std_logic_vector(7 downto 0);   -- synchronised by the caller
    dma_req_tgl  : in  std_logic;
    dma_addr     : in  std_logic_vector(15 downto 0);
    dma_we       : in  std_logic;
    dma_wdata    : in  std_logic_vector(7 downto 0);
    dma_rom      : in  std_logic;
    dma_done_tgl : out std_logic;
    dma_rdata    : out std_logic_vector(7 downto 0);
    dn_addr      : out std_logic_vector(15 downto 0);
    dn_data      : out std_logic_vector(7 downto 0);
    dn_wr        : out std_logic;
    dn_din       : in  std_logic_vector(7 downto 0)
  );
end entity;

architecture rtl of def_win is
  signal dreq_s : std_logic_vector(2 downto 0) := (others => '0');
  signal done   : std_logic := '0';
  signal rd     : std_logic_vector(7 downto 0) := (others => '0');
  signal a_q    : std_logic_vector(15 downto 0) := (others => '0');
  signal d_q    : std_logic_vector(7 downto 0) := (others => '0');
  signal wr_q   : std_logic := '0';
  signal st     : integer range 0 to 3 := 0;
  attribute ASYNC_REG : string;
  attribute ASYNC_REG of dreq_s : signal is "TRUE";
begin
  dn_addr <= a_q;
  dn_data <= d_q;
  dn_wr   <= wr_q;
  dma_done_tgl <= done;
  dma_rdata    <= rd;

  process (clk)
    variable lin : unsigned(15 downto 0);
  begin
    if rising_edge(clk) then
      dreq_s <= dreq_s(1 downto 0) & dma_req_tgl;
      wr_q <= '0';
      case st is
        when 0 =>
          if dreq_s(2) /= dreq_s(1) then
            lin := unsigned(dma_addr);
            if dma_rom = '1' then
              if dma_addr(15 downto 13) = "010" then
                lin := unsigned("000" & dma_addr(12 downto 0));
              elsif dma_addr(15 downto 12) = "0000" then
                lin := unsigned(x"4" & dma_addr(11 downto 0));
              end if;
            end if;
            a_q <= std_logic_vector(lin + unsigned(wbadd & x"00"));
            d_q <= dma_wdata;
            if dma_we = '1' then
              wr_q <= '1';
              rd <= x"00";
              st <= 3;
            else
              st <= 1;
            end if;
          end if;
        when 1 => st <= 2;
        when 2 =>
          rd <= dn_din;
          st <= 3;
        when 3 =>
          done <= not done;
          st <= 0;
      end case;
    end if;
  end process;
end architecture;
