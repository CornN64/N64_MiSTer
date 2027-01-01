-- runs the reference CPU and the changed CPU in lockstep on random opcodes. Both get the same inputs,
-- all outputs and the complete COP0 state have to be identical in every clock cycle
library IEEE; use IEEE.std_logic_1164.all; use IEEE.numeric_std.all; use IEEE.math_real.all; use STD.textio.all;
library old;
entity tb is generic(K : string := "0"; FAST : boolean := false; SEED : integer := 1; RUNS : integer := 100; LEN : integer := 3000); end;
architecture a of tb is
   signal clk1x, clk93, clk2x : std_logic := '0'; signal done : boolean := false; signal started : boolean := false;
   signal calm : std_logic := '0'; signal ss_wr : std_logic := '0'; signal ss_adr : unsigned(11 downto 0) := x"000"; signal ss_dat : std_logic_vector(63 downto 0) := (others => '0');
   signal reset, ss_reset, ce, irq, irqcart, irq_en : std_logic := '0';
   signal icon, dcon, dtlb, wb : std_logic := '1';
   signal rmiss : unsigned(3 downto 0) := x"0"; signal dslow : std_logic_vector(3 downto 0) := x"0";
   signal rd, ddr : std_logic_vector(63 downto 0) := (others => '0');
   signal busy, mdone, grant, dready : std_logic := '0'; signal fillbeats : integer := 0; signal fillreq, fillack : std_logic := '0';
   type t_adr is array(0 to 1) of unsigned(31 downto 0); signal adr : t_adr;
   type t_c is array(0 to 1) of std_logic_vector(0 to 9 + 3 + 8 + 64 - 1); signal o : t_c;
   signal ec : unsigned(4 downto 0) := (others => '0'); signal exc_1 : std_logic := '0';
   type t_hist is array(0 to 31) of integer;
   signal hist : t_hist := (others => 0); type t_cov is array(0 to 13) of integer; signal cov : t_cov := (others => 0); signal badpc, bad, cycles, instr : integer := 0; signal s1n, s2n : integer := 0;
   signal exp0 : old.pexport.cpu_export_type; signal exp1 : work.pexport.cpu_export_type; signal cd : std_logic_vector(0 to 1);
   type t_mem is array(0 to 65535) of std_logic_vector(31 downto 0);
   impure function load return t_mem is file f : text open read_mode is "op" & K & ".txt"; variable l : line; variable m : t_mem;
   begin for i in m'range loop readline(f, l); hread(l, m(i)); end loop; return m; end;
begin
   -- FAST false: 62.5 / 93.75 / 125 MHz, true: 93.75 / 125 / 187.5 MHz. All rising edges start aligned. 24 steps per clk1x cycle
   process
      variable n : natural := 0; variable p93 : positive := 16;
      function lvl(n, p : natural) return std_logic is begin if n mod p < p / 2 then return '1'; end if; return '0'; end;
   begin
      if done then wait; end if;
      if FAST then p93 := 18; end if;
      clk1x <= lvl(n, 24); clk2x <= lvl(n, 12); clk93 <= lvl(n, p93);
      n := (n + 1) mod 144;
      if FAST then wait for 444 ps; else wait for 667 ps; end if;
   end process;

   iold : entity old.cpu port map(clk1x => clk1x, clk93 => clk93, clk2x => clk2x, ce_1x => ce, ce_93 => ce, reset_1x => reset, reset_93 => reset, preNMI => '0',
      INSTRCACHEON => icon, DATACACHEON => dcon, DATACACHESLOW => dslow, DATACACHEFORCEWEB => wb, DATACACHETLBON => dtlb, RANDOMMISS => rmiss, DISABLE_BOOTCOUNT => '1', DISABLE_DTLBMINI => '0',
      irqRequest => irq, irqCartRequest => irqcart, cpuPaused => '0', error_instr => o(0)(0), error_stall => o(0)(1), error_FPU => o(0)(2), error_exception => o(0)(3), error_fifo => o(0)(4), error_TLB => o(0)(5),
      mem_request => o(0)(6), mem_rnw => o(0)(7), mem_address => adr(0), mem_req64 => o(0)(8), std_logic_vector(mem_size) => o(0)(9 to 11), mem_writeMask => o(0)(12 to 19), mem_dataWrite => o(0)(20 to 83),
      mem_dataRead => rd, mem_done => mdone, rdram_granted2x => grant, rdram_done => '0', ddr3_DOUT => ddr, ddr3_DOUT_READY => dready, ram_done => '0', ram_rnw => '0', ram_dataRead => x"00000000",
      cpu_done => cd(0), cpu_export => exp0,
      SS_reset => ss_reset, loading_savestate => '0', SS_DataWrite => ss_dat, SS_Adr => ss_adr, SS_wren_CPU => ss_wr, SS_rden_CPU => '0', SS_DataRead_CPU => open, SS_idle => open);
   inew : entity work.cpu port map(clk1x => clk1x, clk93 => clk93, clk2x => clk2x, ce_1x => ce, ce_93 => ce, reset_1x => reset, reset_93 => reset, preNMI => '0',
      INSTRCACHEON => icon, DATACACHEON => dcon, DATACACHESLOW => dslow, DATACACHEFORCEWEB => wb, DATACACHETLBON => dtlb, RANDOMMISS => rmiss, DISABLE_BOOTCOUNT => '1', DISABLE_DTLBMINI => '0',
      irqRequest => irq, irqCartRequest => irqcart, cpuPaused => '0', error_instr => o(1)(0), error_stall => o(1)(1), error_FPU => o(1)(2), error_exception => o(1)(3), error_fifo => o(1)(4), error_TLB => o(1)(5),
      mem_request => o(1)(6), mem_rnw => o(1)(7), mem_address => adr(1), mem_req64 => o(1)(8), std_logic_vector(mem_size) => o(1)(9 to 11), mem_writeMask => o(1)(12 to 19), mem_dataWrite => o(1)(20 to 83),
      mem_dataRead => rd, mem_done => mdone, rdram_granted2x => grant, rdram_done => '0', ddr3_DOUT => ddr, ddr3_DOUT_READY => dready, ram_done => '0', ram_rnw => '0', ram_dataRead => x"00000000",
      cpu_done => cd(1), cpu_export => exp1,
      SS_reset => ss_reset, loading_savestate => '0', SS_DataWrite => ss_dat, SS_Adr => ss_adr, SS_wren_CPU => ss_wr, SS_rden_CPU => '0', SS_DataRead_CPU => open, SS_idle => open);

   -- memory: every read returns new random opcodes
   process
      variable m : t_mem := load; variable s1 : positive := SEED * 11 + 3; variable s2 : positive := SEED * 17 + 9; variable r : real;
      impure function rnd(n : integer) return integer is begin uniform(s1, s2, r); return integer(trunc(r * real(n))); end;
      impure function w return std_logic_vector is variable x : std_logic_vector(31 downto 0); begin
         x := m(rnd(65536));
         if calm = '1' and rnd(50) > 0 then -- mostly branches and simple ALU instructions, few exceptions
            case rnd(5) is
               when 0 => x := x"1000" & std_logic_vector(to_signed(rnd(64) - 32, 16));                 -- beq r0, r0: always taken, near
               when 1 => x := x"1000" & std_logic_vector(to_signed((rnd(8) - 4) * 1024 + rnd(32) - 24, 16)); -- always taken, near the same offset in another page
               when 2 => x := "00010" & std_logic_vector(to_unsigned(rnd(2), 1)) & std_logic_vector(to_unsigned(rnd(1024), 10)) & std_logic_vector(to_signed(rnd(4096) - 2048, 16)); -- beq/bne
               when others => x := "001101" & std_logic_vector(to_unsigned(rnd(1024), 10)) & x(15 downto 0); -- ori
            end case;
         end if;
         return x(7 downto 0) & x(15 downto 8) & x(23 downto 16) & x(31 downto 24); end;
      variable beats : integer;
   begin
      wait until rising_edge(clk1x);
      if reset = '0' and o(0)(6) = '1' then
         beats := 0;
         if o(0)(9 to 11) = "010" then beats := 2; elsif o(0)(9 to 11) = "100" then beats := 4; end if;
         if o(0)(7) = '1' and beats > 0 then
            for i in 0 to 2 + rnd(4) loop wait until rising_edge(clk1x); end loop;
            wait until rising_edge(clk2x); grant <= '1'; wait until rising_edge(clk2x); grant <= '0';
            for i in 0 to rnd(4) loop wait until rising_edge(clk2x); end loop;
            for i in 1 to beats loop ddr <= w & w; dready <= '1'; wait until rising_edge(clk2x); dready <= '0'; if rnd(4) = 0 then wait until rising_edge(clk2x); end if; end loop;
            wait until rising_edge(clk1x);
         else
            for i in 0 to rnd(5) loop wait until rising_edge(clk1x); end loop;
         end if;
         rd <= w & w; mdone <= '1'; wait until rising_edge(clk1x); mdone <= '0';
      end if;
   end process;

   process(clk1x) begin if rising_edge(clk1x) then if reset = '1' or mdone = '1' then busy <= '0'; elsif o(0)(6) = '1' then busy <= '1'; end if; end if; end process;

   -- interrupts
   process
      variable s1 : positive := SEED * 5 + 1; variable s2 : positive := SEED * 3 + 2; variable r : real;
   begin
      wait until rising_edge(clk1x); uniform(s1, s2, r);
      if irq_en = '1' and r < 0.01 then irq <= not irq; elsif irq_en = '1' and r > 0.995 then irqcart <= not irqcart; end if;
   end process;

   -- compare
   process
      alias c0 is <<signal .tb.iold.cop0_export : old.pexport.tExportRegs>>; alias c1 is <<signal .tb.inew.cop0_export : work.pexport.tExportRegs>>;
      alias ex0 is <<signal .tb.iold.exception : std_logic>>; alias ex1 is <<signal .tb.inew.exception : std_logic>>;
      alias np is <<signal .tb.iold.exceptionNewPC : std_logic>>; alias e3 is <<signal .tb.iold.exceptionNew3 : std_logic>>;
      alias rv0 is <<signal .tb.iold.COP0ReadValue : unsigned(63 downto 0)>>; alias rv1 is <<signal .tb.inew.COP0ReadValue : unsigned(63 downto 0)>>;
      alias pc0 is <<signal .tb.iold.PC : unsigned(63 downto 0)>>; alias pc1 is <<signal .tb.inew.PC : unsigned(63 downto 0)>>;
      alias st0 is <<signal .tb.iold.stall : unsigned(4 downto 0)>>; alias st1 is <<signal .tb.inew.stall : unsigned(4 downto 0)>>;
      alias fsel is <<signal .tb.iold.FetchAddrSelect : std_logic>>; alias fmap is <<signal .tb.iold.TLB_instrMapped : std_logic>>; alias ftlb is <<signal .tb.iold.TLB_instrStall : std_logic>>;
      alias fca is <<signal .tb.iold.fetchCache : std_logic>>; alias fhit is <<signal .tb.iold.instrcache_hit : std_logic>>; variable cv : integer;
      alias cwe is <<signal .tb.iold.executeCOP0WriteEnable : std_logic>>; alias cen is <<signal .tb.iold.executeNew : std_logic>>; alias crg is <<signal .tb.iold.executeCOP0Register : unsigned(4 downto 0)>>; variable cwr : boolean;
      alias uca is <<signal .tb.iold.useCached_data : std_logic>>; alias chl is <<signal .tb.iold.cacheHitLast : std_logic>>;
      alias xf is <<signal .tb.inew.exceptionFPU : std_logic>>; alias xr is <<signal .tb.inew.icop0.TLB_ExcDataRead : std_logic>>; alias xw is <<signal .tb.inew.icop0.TLB_ExcDataWrite : std_logic>>; alias xd is <<signal .tb.inew.icop0.TLB_ExcDataDirty : std_logic>>;
      alias crg1 is <<signal .tb.inew.executeCOP0Register : unsigned(4 downto 0)>>; variable since : integer := 0;
      variable c0p : old.pexport.tExportRegs; variable late : boolean; -- values of the previous clock cycle
      variable b : boolean; variable what : integer; variable h : t_hist := (others => 0);
   begin
      wait until falling_edge(clk93);
      if started then
         b := false; what := -1; cycles <= cycles + 1;
         if reset = '1' then since := 0; else since := since + 1; end if;
         -- registers without effect on the CPU may be written before the end of the stall
         cwr := cwe = '1' and cen = '1';
         for i in 0 to 31 loop if c0(i) /= c1(i) and not ((i = 4 or i = 20) and reset = '1') and not ((cwr and i = crg and (i = 2 or i = 3 or i = 4 or i = 14 or i = 18 or i = 19 or i = 20 or i = 26 or i = 30)) or (c1(i) = c0p(i) and (i = 2 or i = 3 or i = 4 or i = 14 or i = 18 or i = 19 or i = 20 or i = 26 or i = 30))) then b := true; what := i; end if; end loop;
         if o(0)(0 to 7) /= o(1)(0 to 7) then b := true; what := 100; end if;
         -- address and size are only used from the request until it is done, data and mask only for writes
         if (o(0)(6) = '1' or busy = '1') and (o(0)(0 to 11) /= o(1)(0 to 11) or (o(0)(7) = '0' and o(0) /= o(1)) or adr(0) /= adr(1)) then b := true; what := 106; end if;
         if ex0 /= ex1 or st0 /= st1 then b := true; what := 101; end if;
         late := c0(to_integer(crg)) /= c1(to_integer(crg)); -- register is written one clock cycle later, already checked above
         if reset = '0' and rv0 /= rv1 and not cwr and not late then b := true; what := 102; end if;
         if pc0 /= pc1 then b := true; what := 103; end if;
         -- assumptions of the current CPU: instruction cache data is only used after a hit, no FPU exception together with a TLB data exception
         if ce = '1' and reset = '0' and uca = '1' and st0(0) = '0' and st0(4 downto 1) > 0 and chl = '0' then b := true; what := 107; end if;
         if reset = '0' and xf = '1' and (xr = '1' or xw = '1' or xd = '1') then b := true; what := 108; end if;
         c0p := c0;
         if cd(0) /= cd(1) then b := true; what := 104; end if;
         if cd(0) = '1' then
            instr <= instr + 1;
            if exp0.pc /= exp1.pc or exp0.opcode /= exp1.opcode or exp0.hi /= exp1.hi or exp0.lo /= exp1.lo then b := true; what := 105; end if;
            for i in 0 to 31 loop if exp0.regs(i) /= exp1.regs(i) or exp0.FPUregs(i) /= exp1.FPUregs(i) or (exp0.cop0regs(i) /= exp1.cop0regs(i) and not (i = 2 or i = 3 or i = 4 or i = 14 or i = 18 or i = 19 or i = 20 or i = 26 or i = 30)) then b := true; what := 200 + i; end if; end loop;
         end if;
         if b then bad <= bad + 1; if bad < 5 then report "MISMATCH item " & integer'image(what) & " clocks after reset " & integer'image(since) & " executeNew " & std_logic'image(cen) & " cop0 register " & integer'image(to_integer(crg)) & " / " & integer'image(to_integer(crg1)) severity error; end if; end if;
         if ex0 = '1' and exc_1 = '0' then h(to_integer(c0(13)(6 downto 2))) := h(to_integer(c0(13)(6 downto 2))) + 1; end if;
         if ce = '1' and reset = '0' and st0 = 0 then -- kind of fetch: 0..2 TLB mapped, cache hit/fill/uncached, 3 TLB miss, 4..6 unmapped. +7 for a taken branch
            cv := 2; if fca = '1' then cv := 1; if fhit = '1' then cv := 0; end if; end if;
            if ftlb = '1' then cv := 3; elsif fmap = '0' then cv := cv + 4; end if;
            if fsel = '1' then cv := cv + 7; end if; cov(cv) <= cov(cv) + 1;
         end if;
         if e3 = '1' and np = '1' then badpc <= badpc + 1; end if;
         exc_1 <= ex0; hist <= h;
      end if;
   end process;

   process
      variable s1 : positive := SEED * 23 + 1; variable s2 : positive := SEED * 29 + 2; variable r : real; variable l : line; variable pc : unsigned(31 downto 0);
      impure function rnd(n : integer) return integer is begin uniform(s1, s2, r); return integer(trunc(r * real(n))); end;
      procedure tick(n : integer) is begin for i in 1 to n loop wait until rising_edge(clk1x); end loop; end;
      impure function bit1(p : integer) return std_logic is begin if rnd(p) = 0 then return '0'; end if; return '1'; end;
   begin
      for n in 1 to RUNS loop
         ce <= '0'; irq_en <= '0'; reset <= '1'; tick(20); ss_reset <= '1'; tick(4); ss_reset <= '0'; ss_adr <= x"000";
         icon <= bit1(4); dcon <= bit1(4); dtlb <= bit1(3); wb <= not bit1(4); rmiss <= x"0"; dslow <= x"0"; if rnd(4) = 0 then rmiss <= to_unsigned(rnd(16), 4); end if; if rnd(4) = 0 then dslow <= std_logic_vector(to_unsigned(rnd(16), 4)); end if;
         calm <= bit1(3); tick(60);
         -- random start state through the savestate interface: SR and registers
         ss_adr <= to_unsigned(64 + 12, 12); ss_dat <= x"00000000" & x"30000000"; if rnd(8) = 0 then ss_dat(29) <= '0'; end if;
         if rnd(2) = 0 then ss_dat(7) <= '1'; end if; if rnd(4) = 0 then ss_dat(4 downto 3) <= std_logic_vector(to_unsigned(rnd(3), 2)); end if;
         if rnd(2) = 0 then ss_dat(15 downto 8) <= x"FF"; ss_dat(0) <= '1'; end if;
         ss_dat(26) <= bit1(2); ss_dat(22) <= not bit1(6); ss_wr <= '1'; tick(1);
         for i in 1 to 9 loop
            ss_adr <= to_unsigned(32 + i, 12);
            for k in 0 to 7 loop ss_dat(k * 8 + 7 downto k * 8) <= std_logic_vector(to_unsigned(rnd(256), 8)); end loop;
            case rnd(6) is
               when 0 => ss_dat(63 downto 16) <= x"FFFFFFFF80" & std_logic_vector(to_unsigned(rnd(64), 8)); ss_dat(2 downto 0) <= "000";
               when 1 => ss_dat(63 downto 16) <= x"FFFFFFFFA0" & std_logic_vector(to_unsigned(rnd(64), 8)); ss_dat(2 downto 0) <= "000";
               when 2 => ss_dat(63 downto 31) <= (others => '0'); ss_dat(30) <= '1';
               when 3 => ss_dat(63 downto 31) <= (others => '1'); ss_dat(30) <= '0';
               when 4 => ss_dat(63 downto 8) <= (others => '0');
               when others => null;
            end case;
            tick(1);
         end loop;
         -- start address: boot ROM, cached or TLB mapped, often close to the end of a 4 KB page
         ss_adr <= x"000"; ss_dat <= x"FFFFFFFFBFC00000"; pc := to_unsigned(rnd(64) * 4096 + rnd(1024) * 4, 32);
         if rnd(2) = 0 then pc(11 downto 0) := to_unsigned(4096 - 4 * (1 + rnd(12)), 12); end if;
         case rnd(5) is
            when 0 => null;
            when 1 => ss_dat <= x"FFFFFFFF" & std_logic_vector(pc or x"80000000");
            when others => ss_dat <= x"00000000" & std_logic_vector(pc or x"40000000" or shift_left(to_unsigned(rnd(64), 32), 24));
         end case;
         tick(1);
         -- TLB: 16 MB pages for 0x40000000..0x7FFFFFFF, some invalid, some uncached
         for i in 0 to 31 loop
            ss_adr <= to_unsigned(256 + 2 * i, 12); ss_dat <= (others => '0');
            ss_dat(19 downto 12) <= "000" & std_logic_vector(to_unsigned(rnd(32), 5)); ss_dat(51 downto 44) <= "000" & std_logic_vector(to_unsigned(rnd(32), 5));
            ss_dat(60 downto 58) <= "01" & bit1(3); ss_dat(63 downto 61) <= "01" & bit1(3); tick(2);
            ss_adr <= to_unsigned(257 + 2 * i, 12); ss_dat <= (others => '0');
            ss_dat(26 downto 0) <= std_logic_vector(to_unsigned(16#20000# + i * 4096, 27)); ss_dat(51 downto 40) <= x"FFF"; ss_dat(56) <= '1';
            ss_dat(57) <= bit1(12); ss_dat(58) <= bit1(12); ss_dat(59) <= bit1(4); ss_dat(60) <= bit1(4); tick(2);
         end loop;
         ss_wr <= '0';
         tick(340); ce <= '1'; tick(4); reset <= '0'; started <= true; irq_en <= bit1(3);
         for i in 1 to LEN / 50 loop -- switch the instruction cache off and on, so that programs don't get stuck in a cached loop
            tick(50); if rnd(3) = 0 then icon <= bit1(3); end if;
         end loop;
      end loop;
      write(l, string'("RESULT seed ")); write(l, SEED); write(l, string'(" cycles ")); write(l, cycles); write(l, string'(" instructions ")); write(l, instr); write(l, string'(" mismatches ")); write(l, bad); write(l, string'(" codes 16:")); write(l, badpc);
      for i in 0 to 15 loop write(l, string'(" ")); write(l, i); write(l, string'(":")); write(l, hist(i)); end loop; for i in 0 to 13 loop write(l, string'(" ")); write(l, 17 + i); write(l, string'(":")); write(l, cov(i)); end loop; writeline(output, l);
      done <= true; std.env.stop; wait;
   end process;
end;
