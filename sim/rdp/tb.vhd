-- complete RDP with DDR3Mux and SDRamMux and memory models with random latency. Executes a list of RDP commands,
-- writes all memory writes to files (one file per fifo, so the order does not depend on the latency)
library IEEE; use IEEE.std_logic_1164.all; use IEEE.numeric_std.all; use IEEE.math_real.all; use STD.textio.all;
use work.pDDR3.all; use work.pSDRAM.all; use work.pFunctions.all;
entity tb is generic(K : string := "0"; SEED : integer := 1; OTHERS_ON : boolean := true); end;
architecture a of tb is
   signal clk1x, clk2x : std_logic := '0'; signal done : boolean := false;
   signal reset : std_logic := '1'; signal tog, tog2, idx2 : std_logic := '0';
   signal bus_addr : unsigned(19 downto 0) := (others => '0'); signal bus_data : std_logic_vector(31 downto 0) := (others => '0'); signal bus_write : std_logic := '0';
   signal req, rnw, granted, granted2, rdone : tDDDR3Single := (others => '0'); signal adr : tDDDR3ReqAddr := (others => (others => '0')); signal bc : tDDDR3Burstcount := (others => (others => '0'));
   signal wm : tDDDR3BwriteMask := (others => (others => '0')); signal wd : tDDDR3BwriteData := (others => (others => '0')); signal rdat : std_logic_vector(63 downto 0);
   signal dbusy, drdy, dwe, drd : std_logic := '0'; signal dq, din : std_logic_vector(63 downto 0) := (others => '0'); signal dbc, dbe : std_logic_vector(7 downto 0); signal dadr : std_logic_vector(28 downto 0);
   signal f1, f2 : std_logic_vector(91 downto 0); signal f9 : std_logic_vector(53 downto 0); signal f9z : std_logic_vector(49 downto 0);
   signal f1w, f2w, f9w, f9zw, f1n, f2n, f9n, f9zn, f1e, f2e, f9e, f9ze : std_logic; signal pfin : std_logic_vector(92 downto 0) := (others => '0'); signal pfw : std_logic := '0';
   signal sreq, srnw, sgr, sdn : tSDRAMSingle := (others => '0'); signal sadr : tSDRAMReqAddr := (others => (others => '0')); signal sbc : tSDRAMBurstcount := (others => (others => '0'));
   signal swm : tSDRAMBwriteMask := (others => (others => '0')); signal swd : tSDRAMBwriteData := (others => (others => '0')); signal srdat : std_logic_vector(31 downto 0);
   signal sena, sr, sdone, sproc : std_logic := '0'; signal sa : std_logic_vector(26 downto 0); signal sbe : std_logic_vector(3 downto 0); signal sdw, sdr : std_logic_vector(31 downto 0) := (others => '0');
   signal err : std_logic_vector(5 downto 0); signal merr : std_logic_vector(6 downto 0); signal irq, cmdidle : std_logic; signal cmdend : integer := 0; signal cycles : integer := 0; type t_int is array(0 to DDR3MUXCOUNT - 1) of integer; signal checked, bad, nreq : t_int := (others => 0); signal nddr : integer := 0;
   function hash(i : natural) return std_logic_vector is variable x : unsigned(63 downto 0); begin
      x := to_unsigned(i, 32) & not to_unsigned(i, 32); for j in 1 to 3 loop x := x xor (x sll 13); x := x xor (x srl 7); x := x xor (x sll 17); end loop; return std_logic_vector(x); end;
begin
   -- 93.75 / 187.5 MHz, rising edges aligned
   process begin
      if done then wait; end if;
      clk1x <= '1'; clk2x <= '1'; wait for 2.667 ns; clk2x <= '0'; wait for 2.667 ns; clk1x <= '0'; clk2x <= '1'; wait for 2.667 ns; clk2x <= '0'; wait for 2.667 ns;
   end process;
   process(clk1x) begin if rising_edge(clk1x) then tog <= not tog; cycles <= cycles + 1; end if; end process;
   process(clk2x) begin if rising_edge(clk2x) then tog2 <= tog; idx2 <= '0'; if tog2 = tog then idx2 <= '1'; end if; end if; end process;

   iRDP : entity work.RDP port map(clk1x => clk1x, clk2x => clk2x, ce => '1', reset => reset,
      command_error => err(0), errorCombine => err(1), error_combineAlpha => err(2), error_texMode => err(3), error_drawMode => err(4), error_RDPMEMMUX => err(5),
      CICTYPE => "0000", DISABLEFILTER => '0', DISABLEDITHER => '0', DISABLELOD => '0', write9 => '1', read9 => '1', wait9 => '1', writeZ => '1', readZ => '1', irq_out => irq,
      bus_addr => bus_addr, bus_dataWrite => bus_data, bus_read => '0', bus_write => bus_write, bus_dataRead => open, bus_done => open,
      rdram_request => req(DDR3MUX_RDP), rdram_rnw => rnw(DDR3MUX_RDP), rdram_address => adr(DDR3MUX_RDP), rdram_burstcount => bc(DDR3MUX_RDP), rdram_writeMask => wm(DDR3MUX_RDP), rdram_dataWrite => wd(DDR3MUX_RDP),
      rdram_granted => granted(DDR3MUX_RDP), rdram_done => rdone(DDR3MUX_RDP), ddr3_DOUT => dq, ddr3_DOUT_READY => drdy,
      fifoout_Din => f1, fifoout_Wr => f1w, fifoout_nearfull => f1n, fifoout_empty => f1e, fifooutZ_Din => f2, fifooutZ_Wr => f2w, fifooutZ_nearfull => f2n, fifooutZ_empty => f2e,
      sdram_request => sreq(SDRAMMUX_RDP), sdram_rnw => srnw(SDRAMMUX_RDP), sdram_address => sadr(SDRAMMUX_RDP), sdram_burstcount => sbc(SDRAMMUX_RDP), sdram_writeMask => swm(SDRAMMUX_RDP), sdram_dataWrite => swd(SDRAMMUX_RDP),
      sdram_granted => sgr(SDRAMMUX_RDP), sdram_done => sdn(SDRAMMUX_RDP), sdram_dataRead => sdr, sdram_valid => (sdone and sr),
      rdp9fifo_Din => f9, rdp9fifo_Wr => f9w, rdp9fifo_nearfull => f9n, rdp9fifo_empty => f9e, rdp9fifoZ_Din => f9z, rdp9fifoZ_Wr => f9zw, rdp9fifoZ_nearfull => f9zn, rdp9fifoZ_empty => f9ze,
      RSP_RDP_reg_addr => "00000", RSP_RDP_reg_dataOut => x"00000000", RSP_RDP_reg_read => '0', RSP_RDP_reg_write => '0', RSP_RDP_reg_dataIn => open,
      RSP2RDP_rdaddr => open, RSP2RDP_len => open, RSP2RDP_req => open, RSP2RDP_data => 64x"0", RSP2RDP_we => '0', RSP2RDP_done => '0', commandIsIdle => cmdidle,
      SS_reset => '0', SS_DataWrite => 64x"0", SS_Adr => "0", SS_wren => '0', SS_rden => '0', SS_DataRead => open, SS_idle => open);

   iDDR3Mux : entity work.DDR3Mux generic map(use2Xclock => '1') port map(clk1x => clk1x, clk2x => clk2x, clk2xIndex => idx2, RAMSIZE8 => '1', slow_in => "0000",
      error => merr(0), error_fifo => merr(1), error_outReq => merr(2), error_outRSP => merr(3), error_outRDP => merr(4), error_outRDPZ => merr(5), error_outPI => merr(6),
      ddr3_BUSY => dbusy, ddr3_DOUT => dq, ddr3_DOUT_READY => drdy, ddr3_BURSTCNT => dbc, ddr3_ADDR => dadr, ddr3_DIN => din, ddr3_BE => dbe, ddr3_WE => dwe, ddr3_RD => drd,
      rdram_request => req, rdram_rnw => rnw, rdram_address => adr, rdram_burstcount => bc, rdram_writeMask => wm, rdram_dataWrite => wd, rdram_granted => granted, rdram_granted2X => granted2, rdram_done => rdone, rdram_dataRead => rdat,
      rspfifo_req => '0', rspfifo_reset => reset, rspfifo_Din => 85x"0", rspfifo_Wr => '0', rspfifo_nearfull => open, rspfifo_empty => open,
      rdpfifo_Din => f1, rdpfifo_Wr => f1w, rdpfifo_nearfull => f1n, rdpfifo_empty => f1e, rdpfifoZ_Din => f2, rdpfifoZ_Wr => f2w, rdpfifoZ_nearfull => f2n, rdpfifoZ_empty => f2e,
      PIfifo_Din => pfin, PIfifo_Wr => pfw, PIfifo_nearfull => open, PIfifo_empty => open, VIFBfifo_Din => 88x"0", VIFBfifo_Wr => '0');

   iSDRamMux : entity work.SDRamMux generic map(FASTSIM => '1') port map(clk1x => clk1x, ss_reset => '0', error => open, isIdle => open,
      sdram_ena => sena, sdram_rnw => sr, sdram_Adr => sa, sdram_be => sbe, sdram_dataWrite => sdw, sdram_done => sdone, sdram_dataRead => sdr, sdram_reqprocessed => sproc,
      sdramMux_request => sreq, sdramMux_rnw => srnw, sdramMux_address => sadr, sdramMux_burstcount => sbc, sdramMux_writeMask => swm, sdramMux_dataWrite => swd, sdramMux_granted => sgr, sdramMux_done => sdn, sdramMux_dataRead => srdat,
      rdp9fifo_Din => f9, rdp9fifo_Wr => f9w, rdp9fifo_nearfull => f9n, rdp9fifo_empty => f9e, rdp9fifoZ_Din => f9z, rdp9fifoZ_Wr => f9zw, rdp9fifoZ_nearfull => f9zn, rdp9fifoZ_empty => f9ze,
      romcopy_active => '0', romcopy_dataNew => '0', romcopy_dataRead => 64x"0");

   -- DDR3: 2 MB, first MB for RDP, second MB for the other users
   process
      type t_ram is array(0 to 262143) of std_logic_vector(63 downto 0); variable ram : t_ram; variable n, ad, cnt, len, lat : integer := 0;
      file f : text open read_mode is "op" & K & ".txt"; variable l : line; variable d : std_logic_vector(63 downto 0);
      variable s1 : positive := SEED * 11 + 3; variable s2 : positive := SEED * 17 + 9; variable r : real;
      impure function rnd(n : integer) return integer is begin uniform(s1, s2, r); return integer(trunc(r * real(n))); end;
   begin
      for i in ram'range loop ram(i) := hash(i); end loop;
      n := 16#80000# / 8; while not endfile(f) loop readline(f, l); hread(l, d); ram(n) := byteswap64(d); n := n + 1; end loop; cmdend <= n * 8;
      assert n < 131072 report "command list too long" severity failure;
      loop
         wait until rising_edge(clk2x); drdy <= '0';
         if dbusy = '0' then
            ad := to_integer(unsigned(dadr(17 downto 0)));
            if (dwe = '1' or drd = '1') and ad >= 131072 then nddr <= nddr + 1; end if;
            if dwe = '1' then
               for b in 0 to 7 loop if dbe(b) = '1' then ram(ad)(b * 8 + 7 downto b * 8) := din(b * 8 + 7 downto b * 8); end if; end loop;
            elsif drd = '1' then cnt := to_integer(unsigned(dbc)); lat := 2 + rnd(12); end if;
         end if;
         dbusy <= '0'; if rnd(6) = 0 or cnt > 0 then dbusy <= '1'; end if;
         if lat > 0 then lat := lat - 1; elsif cnt > 0 and rnd(5) > 0 then
            drdy <= '1'; dq <= ram(ad); ad := (ad + 1) mod 262144; cnt := cnt - 1; end if;
      end loop;
   end process;

   -- SDRAM for the 9th bits
   process
      type t_ram is array(0 to 262143) of std_logic_vector(31 downto 0); variable ram : t_ram; variable w, a2 : integer; variable be : std_logic_vector(3 downto 0); variable rw : std_logic; variable d : std_logic_vector(31 downto 0);
      variable s1 : positive := SEED * 5 + 1; variable s2 : positive := SEED * 3 + 2; variable r : real;
      impure function rnd(n : integer) return integer is begin uniform(s1, s2, r); return integer(trunc(r * real(n))); end;
   begin
      for i in ram'range loop ram(i) := hash(i)(50 downto 19); end loop;
      loop
         while sena = '0' loop wait until rising_edge(clk1x); sproc <= '0'; sdone <= '0'; end loop;
         a2 := to_integer(unsigned(sa(19 downto 2))); be := sbe; rw := sr; d := sdw; w := rnd(4);
         for i in 0 to w loop wait until rising_edge(clk1x); sdone <= '0'; end loop;
         sproc <= '1'; if rw = '0' then for b in 0 to 3 loop if be(b) = '1' then ram(a2)(b * 8 + 7 downto b * 8) := d(b * 8 + 7 downto b * 8); end if; end loop; end if;
         wait until rising_edge(clk1x); sproc <= '0'; sdone <= '1'; sdr <= ram(a2);
         wait until rising_edge(clk1x); sdone <= '0';
      end loop;
   end process;

   -- other users of the RDRAM: random reads and writes with check of the read data
   gusers : for u in 0 to DDR3MUXCOUNT - 1 generate
      guse : if OTHERS_ON and (u = DDR3MUX_SI or u = DDR3MUX_MEMMUX or u = DDR3MUX_AI or u = DDR3MUX_VI) generate
         process
            type t_ram is array(0 to 255) of std_logic_vector(63 downto 0); variable m : t_ram; variable ad, len, c : integer;
            variable s1 : positive := SEED * 7 + u; variable s2 : positive := SEED * 13 + u * 5 + 2; variable r : real;
            impure function rnd(n : integer) return integer is begin uniform(s1, s2, r); return integer(trunc(r * real(n))); end;
         begin
            for i in 0 to 255 loop m(i) := hash(131072 + u * 256 + i); end loop;
            wait until reset = '0';
            loop
               if rnd(3) > 0 then for i in 0 to rnd(60) loop wait until rising_edge(clk1x); end loop; end if;
               ad := rnd(224); len := 1; if rnd(2) = 0 then len := 1 + rnd(32); end if;
               nreq(u) <= nreq(u) + 1; req(u) <= '1'; adr(u) <= to_unsigned(16#100000# + u * 2048 + ad * 8, 28);
               if rnd(2) = 0 then
                  rnw(u) <= '0'; bc(u) <= to_unsigned(1, 10); wm(u) <= std_logic_vector(to_unsigned(rnd(256), 8)); wd(u) <= hash(rnd(100000000));
                  wait until rising_edge(clk1x); req(u) <= '0';
                  for b in 0 to 7 loop if wm(u)(b) = '1' then m(ad)(b * 8 + 7 downto b * 8) := wd(u)(b * 8 + 7 downto b * 8); end if; end loop;
                  loop wait until rising_edge(clk1x); exit when rdone(u) = '1'; end loop;
               else
                  rnw(u) <= '1'; bc(u) <= to_unsigned(len, 10); wm(u) <= x"00"; wd(u) <= 64x"0"; c := 0;
                  wait until rising_edge(clk1x); req(u) <= '0';
                  loop wait until rising_edge(clk2x); exit when granted2(u) = '1'; end loop;
                  while c < len loop wait until rising_edge(clk2x); if drdy = '1' then if dq /= m(ad + c) then bad(u) <= bad(u) + 1; end if; checked(u) <= checked(u) + 1; c := c + 1; end if; end loop;
                  loop wait until rising_edge(clk1x); exit when rdone(u) = '1'; end loop;
                  if len = 1 and rdat /= m(ad) then bad(u) <= bad(u) + 1; end if;
               end if;
            end loop;
         end process;
      end generate;
   end generate;

   -- log of all writes
   process(clk1x)
      file o1 : text open write_mode is "w_color" & K & ".txt"; file o2 : text open write_mode is "w_z" & K & ".txt"; file o3 : text open write_mode is "w_color9" & K & ".txt"; file o4 : text open write_mode is "w_z9" & K & ".txt"; variable l : line;
   begin
      if rising_edge(clk1x) and reset = '0' then
         if f1w = '1' then hwrite(l, f1); writeline(o1, l); end if; if f2w = '1' then hwrite(l, f2); writeline(o2, l); end if;
         if f9w = '1' then hwrite(l, "00" & f9); writeline(o3, l); end if; if f9zw = '1' then hwrite(l, "00" & f9z); writeline(o4, l); end if;
         assert merr = "0000000" report "DDR3Mux error " & to_string(merr) severity error;
         assert err(5) = '0' and err(0) = '0' report "RDP error " & to_string(err) severity error;
      end if;
   end process;

   process
      procedure wr(a : integer; d : integer) is begin
         bus_addr <= to_unsigned(a, 20); bus_data <= std_logic_vector(to_unsigned(d, 32)); bus_write <= '1'; wait until rising_edge(clk1x); bus_write <= '0'; for i in 1 to 6 loop wait until rising_edge(clk1x); end loop; end;
      variable l : line; variable c0, c1 : integer; variable n, b, q : integer := 0;
   begin
      for i in 1 to 20 loop wait until rising_edge(clk1x); end loop; reset <= '0'; for i in 1 to 20 loop wait until rising_edge(clk1x); end loop;
      c0 := cycles; wr(0, 16#80000#); wr(4, cmdend);
      wait until rising_edge(clk1x) and irq = '1' for 60 ms; c1 := cycles;
      write(l, string'("RESULT seed ")); write(l, SEED); if irq = '0' then write(l, string'(" TIMEOUT")); end if; write(l, string'(" clocks ")); write(l, c1 - c0);
      for i in 1 to 50 loop wait until rising_edge(clk1x); end loop;
      for i in checked'range loop n := n + checked(i); b := b + bad(i); q := q + nreq(i); end loop;
      -- every request has to reach the memory exactly once, up to 4 can be open at the end
      if nddr > q or nddr < q - 4 then b := b + 1; end if; write(l, string'(" requests ")); write(l, q); write(l, string'(" in memory ")); write(l, nddr); write(l, string'(" other reads ")); write(l, n); write(l, string'(" wrong ")); write(l, b); writeline(output, l);
      done <= true; std.env.stop; wait;
   end process;
end;
