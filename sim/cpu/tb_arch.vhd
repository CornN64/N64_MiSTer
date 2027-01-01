-- runs one CPU on a fixed random memory and writes all finished instructions and all memory writes to files.
-- run_arch.sh compares two CPUs that need a different number of clock cycles. Memory latency depends on LAT and has no influence on the result
library IEEE; use IEEE.std_logic_1164.all; use IEEE.numeric_std.all; use IEEE.math_real.all; use STD.textio.all;
entity tb_arch is generic(K : string := "0"; LAT : integer := 1; SEED : integer := 1; RUNS : integer := 10; LEN : integer := 1500; NAME : string := "x"); end;
architecture a of tb_arch is
   signal clk1x, clk93, clk2x : std_logic := '0'; signal done, started : boolean := false; signal cycles, instr : integer := 0;
   signal calm, ss_wr, reset, ss_reset, ce : std_logic := '0'; signal ss_adr : unsigned(11 downto 0) := x"000"; signal ss_dat : std_logic_vector(63 downto 0) := (others => '0');
   signal icon, dcon, dtlb, wb : std_logic := '1'; signal run : integer := 0;
   signal rd, ddr, wdat : std_logic_vector(63 downto 0) := (others => '0'); signal msk : std_logic_vector(7 downto 0);
   signal mdone, grant, dready, req, rnw, req64, cd : std_logic := '0'; signal size : unsigned(2 downto 0); signal adr : unsigned(31 downto 0);
   signal exp : work.pexport.cpu_export_type;
   type t_mem is array(0 to 65535) of std_logic_vector(31 downto 0);
   impure function load return t_mem is file f : text open read_mode is "op" & K & ".txt"; variable l : line; variable m : t_mem;
   begin for i in m'range loop readline(f, l); hread(l, m(i)); end loop; return m; end;
begin
   -- 93.75 / 125 / 187.5 MHz
   process variable n : natural := 0;
      function lvl(n, p : natural) return std_logic is begin if n mod p < p / 2 then return '1'; end if; return '0'; end;
   begin
      if done then wait; end if;
      clk1x <= lvl(n, 24); clk2x <= lvl(n, 12); clk93 <= lvl(n, 18); n := (n + 1) mod 144; wait for 444 ps;
   end process;

   icpu : entity work.cpu port map(clk1x => clk1x, clk93 => clk93, clk2x => clk2x, ce_1x => ce, ce_93 => ce, reset_1x => reset, reset_93 => reset, preNMI => '0',
      INSTRCACHEON => icon, DATACACHEON => dcon, DATACACHESLOW => x"0", DATACACHEFORCEWEB => wb, DATACACHETLBON => dtlb, RANDOMMISS => x"0", DISABLE_BOOTCOUNT => '1', DISABLE_DTLBMINI => '0',
      irqRequest => '0', irqCartRequest => '0', cpuPaused => '0',
      mem_request => req, mem_rnw => rnw, mem_address => adr, mem_req64 => req64, mem_size => size, mem_writeMask => msk, mem_dataWrite => wdat,
      mem_dataRead => rd, mem_done => mdone, rdram_granted2x => grant, rdram_done => '0', ddr3_DOUT => ddr, ddr3_DOUT_READY => dready, ram_done => '0', ram_rnw => '0', ram_dataRead => x"00000000",
      cpu_done => cd, cpu_export => exp,
      SS_reset => ss_reset, loading_savestate => '0', SS_DataWrite => ss_dat, SS_Adr => ss_adr, SS_wren_CPU => ss_wr, SS_rden_CPU => '0', SS_DataRead_CPU => open, SS_idle => open);

   -- memory: content only depends on address, table and run
   process
      variable m : t_mem := load; variable s1 : positive := LAT * 11 + 3; variable s2 : positive := LAT * 17 + 9; variable r : real; variable beats : integer; variable a : unsigned(31 downto 0);
      file f : text open write_mode is NAME & "_w" & K & ".txt"; variable l : line;
      impure function rnd(n : integer) return integer is begin uniform(s1, s2, r); return integer(trunc(r * real(n))); end;
      impure function w(a : unsigned(31 downto 0)) return std_logic_vector is variable x : std_logic_vector(31 downto 0); variable h, g : integer; variable p, d, e, c : std_logic_vector(4 downto 0); variable im, bo : std_logic_vector(15 downto 0); begin
         h := to_integer(a(17 downto 2) xor (a(27 downto 18) & "101010") xor to_unsigned(run * 7919 mod 65536, 16)); h := (h * 32749 / 37) mod 65536; x := m(h);
         if calm = '1' then
            -- programs that keep running: r1, r2 are pointers, r4..r6 data, so most instructions depend on the one before. Branches go forward
            g := to_integer(unsigned(x) mod 65521); p := std_logic_vector(to_unsigned(1 + g mod 2, 5));
            d := std_logic_vector(to_unsigned(4 + g / 3 mod 3, 5)); e := std_logic_vector(to_unsigned(4 + g / 18 mod 3, 5)); c := std_logic_vector(to_unsigned(4 + g / 108 mod 3, 5));
            im := std_logic_vector(to_unsigned(g mod 256, 14)) & "00"; bo := std_logic_vector(to_unsigned(1 + g mod 6, 16));
            if a(28 downto 12) = 0 or a(28 downto 12) = 17x"1FC00" then -- exception vectors: continue behind the instruction with the exception, new pointers
               case to_integer(a(6 downto 2)) is
                  when 0 => x := x"401A7000"; -- mfc0 k0, EPC
                  when 1 => x := x"275A0008"; -- addiu k0, k0, 8
                  when 2 => x := x"001AD2C0"; -- sll k0, k0, 11
                  when 3 => x := x"001AD342"; -- srl k0, k0, 13
                  when 4 => x := x"001AD080"; -- sll k0, k0, 2
                  when 5 => x := x"3C1B8000"; -- lui k1, 0x8000
                  when 6 => x := x"035BD025"; -- or k0, k0, k1
                  when 7 => x := x"375A1000"; -- ori k0, k0, 0x1000
                  when 8 => x := x"409A7000"; -- mtc0 k0, EPC
                  when 9 => x := x"3C018010"; when 10 => x := x"3C02A020"; when 11 => x := x"3C038030"; -- pointers, one of them uncached
                  when 12 => x := x"3C1B3000"; when 13 => x := x"409B6000"; -- SR = 0x30000000, clears also EXL
                  when 14 => x := x"03400008"; -- jr k0
                  when others => x := x"00000000";
               end case;
            else
               case h mod 32 is
                  when 0 | 1   => x := "00010" & x(26) & d & e & bo;                                    -- beq, bne
                  when 2       => x := "00011" & x(26) & d & "00000" & bo;                              -- blez, bgtz
                  when 3       => x := "000001" & d & "0000" & x(16) & bo;                              -- bltz, bgez
                  when 4       => x := "01010" & x(26) & d & e & bo;                                    -- beql, bnel
                  when 5 | 6   => x := "001001" & p & p & im;                                           -- addiu pointer
                  when 7 | 8   => x := "001001" & d & e & x(15 downto 0);                               -- addiu
                  when 9 | 10  => x := "000000" & d & e & c & "00000" & "1000" & x(1) & "1";            -- addu, subu
                  when 11      => x := "000000" & d & e & c & "00000" & "10010" & x(0);                 -- and, or
                  when 12 | 13 => x := "000000" & d & e & c & "00000" & "10101" & x(0);                 -- slt, sltu
                  when 14      => x := "00101" & x(26) & d & e & x(15 downto 0);                        -- slti, sltiu
                  when 15 | 16 => x := "000000" & "00000" & e & c & x(10 downto 6) & x(5) & "11" & x(4) & (x(3) or x(5)) & '0'; if x(5) = '0' then x(5 downto 0) := "0000" & x(1) & '0'; end if; -- shifts
                  when 17      => x := "000000" & d & e & c & "00000" & "0001" & x(1) & '0';            -- sllv, srlv
                  when 18 | 19 => x := "100011" & p & e & im;                                           -- lw
                  when 20      => x := "100" & x(28) & "00" & p & e & x(15) & "0000000" & x(7 downto 0);     -- lb, lbu
                  when 21      => x := "110111" & p & e & im(15 downto 3) & "000";                      -- ld
                  when 22 | 23 => x := "101011" & p & e & im;                                           -- sw
                  when 24      => x := "101000" & p & e & "00000000" & x(7 downto 0);                   -- sb
                  when 25      => x := "000000" & d & e & "0000000000" & "01100" & x(0);                -- mult, multu
                  when 26      => x := "000000" & "0000000000" & c & "00000" & "0100" & x(1) & '0';     -- mfhi, mflo
                  when 27      => x := "000000" & d & e & c & "00000" & "1000" & x(1) & '0';            -- add, sub with overflow exception
                  when 28      => x := "001000" & d & e & x(15 downto 0);                               -- addi with overflow exception
                  when 29      => if x(5 downto 4) = "00" then x := "000000" & d & e & "0000000000" & "1100" & x(1 downto 0); else x := "000000" & d & e & c & "00000" & "1011" & x(1 downto 0); end if; -- traps, 64 bit add, sub
                  when 30      => if x(5) = '1' then x := "010001" & "0010" & x(21) & e & c & "00000000000"; else x := "010001" & "0000" & x(21) & e & c & "00000000000"; end if; -- mtc1, mfc1
                  when others  => if x(31 downto 28) = "0000" or x(31 downto 28) = "0001" or x(31 downto 28) = "0101" then x := x"00000000"; end if;
                     if x(31 downto 23) = "010000001" then x := x"00000000"; end if; -- mtc0
               end case;
            end if;
         end if;
         return x(7 downto 0) & x(15 downto 8) & x(23 downto 16) & x(31 downto 24); end;
   begin
      wait until rising_edge(clk1x);
      if reset = '0' and req = '1' then
         beats := 0; a := adr;
         if size = "010" then beats := 2; elsif size = "100" then beats := 4; end if;
         if rnw = '0' then write(l, run); write(l, ' '); hwrite(l, std_logic_vector(adr)); write(l, ' '); hwrite(l, wdat); write(l, ' '); hwrite(l, msk); write(l, ' '); write(l, req64); writeline(f, l); end if;
         if rnw = '1' and beats > 0 then
            for i in 0 to 2 + rnd(4) loop wait until rising_edge(clk1x); end loop;
            wait until rising_edge(clk2x); grant <= '1'; wait until rising_edge(clk2x); grant <= '0';
            for i in 0 to rnd(4) loop wait until rising_edge(clk2x); end loop;
            for i in 0 to beats - 1 loop ddr <= w(a + i * 8 + 4) & w(a + i * 8); dready <= '1'; wait until rising_edge(clk2x); dready <= '0'; if rnd(4) = 0 then wait until rising_edge(clk2x); end if; end loop;
            wait until rising_edge(clk1x);
         else
            for i in 0 to rnd(5) loop wait until rising_edge(clk1x); end loop;
         end if;
         rd <= w(a + 4) & w(a); mdone <= '1'; wait until rising_edge(clk1x); mdone <= '0';
      end if;
   end process;

   -- log
   process
      file f : text open write_mode is NAME & "_i" & K & ".txt"; variable l : line; variable s : unsigned(63 downto 0); variable n : integer := 0;
   begin
      wait until falling_edge(clk93);
      if started and reset = '0' then
         cycles <= cycles + 1;
         if cd = '1' then
            instr <= instr + 1; s := (others => '0');
            for i in 1 to 31 loop s := rotate_left(s, 3) xor exp.regs(i); end loop;
            write(l, run); write(l, ' '); hwrite(l, std_logic_vector(exp.pc(31 downto 0))); write(l, ' '); hwrite(l, std_logic_vector(exp.opcode)); write(l, ' '); hwrite(l, std_logic_vector(s)); write(l, ' '); hwrite(l, std_logic_vector(exp.hi xor rotate_left(exp.lo, 5)));
            for i in 2 to 20 loop if i /= 9 and i /= 11 and i /= 13 then write(l, ' '); hwrite(l, std_logic_vector(exp.cop0regs(i))); end if; end loop; writeline(f, l);
         end if;
      end if;
   end process;

   process
      variable s1 : positive := SEED * 23 + 1; variable s2 : positive := SEED * 29 + 2; variable r : real; variable l : line; variable pc : unsigned(31 downto 0);
      impure function rnd(n : integer) return integer is begin uniform(s1, s2, r); return integer(trunc(r * real(n))); end;
      procedure tick(n : integer) is begin for i in 1 to n loop wait until rising_edge(clk1x); end loop; end;
      impure function bit1(p : integer) return std_logic is begin if rnd(p) = 0 then return '0'; end if; return '1'; end;
   begin
      for n in 1 to RUNS loop
         ce <= '0'; reset <= '1'; tick(20); ss_reset <= '1'; tick(4); ss_reset <= '0'; ss_adr <= x"000";
         run <= n; icon <= bit1(4); dcon <= bit1(4); dtlb <= bit1(3); wb <= not bit1(4); 
         if SEED mod 8 /= 0 then calm <= '1'; end if; tick(60);
         -- random start state through the savestate interface: SR and registers
         ss_adr <= to_unsigned(64 + 12, 12); ss_dat <= x"00000000" & x"30000000"; if rnd(8) = 0 then ss_dat(29) <= '0'; end if;
         if rnd(2) = 0 then ss_dat(7) <= '1'; end if; if rnd(4) = 0 then ss_dat(4 downto 3) <= std_logic_vector(to_unsigned(rnd(3), 2)); end if;
         if rnd(2) = 0 then ss_dat(15 downto 8) <= x"FF"; ss_dat(0) <= '1'; end if;
         ss_dat(26) <= bit1(2); ss_dat(22) <= not bit1(6); if calm = '1' then ss_dat <= x"0000000030000000"; end if; ss_wr <= '1'; tick(1);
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
         ss_adr <= to_unsigned(64 + 11, 12); ss_dat <= x"000000007FFFFFFF"; tick(1); -- COMPARE: no timer interrupt
         -- start address: boot ROM, cached or TLB mapped, often close to the end of a 4 KB page
         ss_adr <= x"000"; ss_dat <= x"FFFFFFFFBFC00000"; pc := to_unsigned(rnd(64) * 4096 + rnd(1024) * 4, 32);
         if rnd(2) = 0 then pc(11 downto 0) := to_unsigned(4096 - 4 * (1 + rnd(12)), 12); end if;
         case rnd(5) is
            when 0 => null;
            when 1 => ss_dat <= x"FFFFFFFF" & std_logic_vector(pc or x"80000000");
            when others => ss_dat <= x"00000000" & std_logic_vector(pc or x"40000000" or shift_left(to_unsigned(rnd(64), 32), 24));
         end case;
         if calm = '1' then ss_dat <= x"FFFFFFFF80001000"; if SEED mod 8 = 7 then ss_dat <= x"FFFFFFFFA0001000"; end if; end if;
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
         tick(340); ce <= '1'; tick(4); reset <= '0'; started <= true; 
         tick(LEN);
      end loop;
      write(l, string'("RESULT cycles ")); write(l, cycles); write(l, string'(" instructions ")); write(l, instr); writeline(output, l);
      done <= true; std.env.stop; wait;
   end process;
end;
