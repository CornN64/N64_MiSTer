-- runs the reference FPU and the changed FPU in lockstep with random numbers, all outputs that are in use must be identical in every clock cycle
library IEEE; use IEEE.std_logic_1164.all; use IEEE.numeric_std.all; use IEEE.math_real.all; use STD.textio.all;
library old;
entity tb_fpu is generic(SEED : integer := 1; OPS : integer := 4000); end;
architecture a of tb_fpu is
   signal clk : std_logic := '0'; signal reset : std_logic := '1'; signal frm : std_logic := '0'; signal done : boolean := false;
   signal cena, tena : std_logic := '0'; signal code : unsigned(31 downto 0) := x"44000000"; signal a1, a2, tv : unsigned(63 downto 0) := (others => '0'); signal tc : unsigned(3 downto 0) := x"0"; signal trd : unsigned(4 downto 0) := "00000";
   type t64 is array(0 to 1) of unsigned(63 downto 0); type t25 is array(0 to 1) of unsigned(24 downto 0); type t5 is array(0 to 1) of unsigned(4 downto 0); type t2 is array(0 to 1) of std_logic_vector(1 downto 0);
   signal td, wd : t64; signal csr : t25; signal wt : t5; signal wm : t2; signal cd, ex, cf, we, er : std_logic_vector(0 to 1); signal mul, m1, m2, m3 : unsigned(127 downto 0) := (others => '0');
   signal bad, n, wrs, exc : integer := 0; type t_h is array(0 to 63) of integer; signal h : t_h := (others => 0);
begin
   clk <= not clk after 4 ns when not done;
   u0 : entity old.cpu_FPU port map(clk93 => clk, reset => reset, error_FPU => er(0), csr_export => csr(0), fpuRegMode => frm, command_ena => cena, command_code => code, command_op1 => a1, command_op2 => a2, command_done => cd(0), transfer_ena => tena, transfer_code => tc, transfer_RD => trd, transfer_value => tv, transfer_data => td(0), mul_result => mul, exceptionFPU => ex(0), FPU_CF => cf(0), FPUWriteTarget => wt(0), FPUWriteData => wd(0), FPUWriteEnable => we(0), FPUWriteMask => wm(0), SS_FPU_CF => '0', SS_CSR => (others => '0'));
   u1 : entity work.cpu_FPU port map(clk93 => clk, reset => reset, error_FPU => er(1), csr_export => csr(1), fpuRegMode => frm, command_ena => cena, command_sel => cena, transfer_sel => tena, command_code => code, command_op1 => a1, command_op2 => a2, command_done => cd(1), transfer_ena => tena, transfer_code => tc, transfer_RD => trd, transfer_value => tv, transfer_data => td(1), mul_result => mul, exceptionFPU => ex(1), FPU_CF => cf(1), FPUWriteTarget => wt(1), FPUWriteData => wd(1), FPUWriteEnable => we(1), FPUWriteMask => wm(1), SS_FPU_CF => '0', SS_CSR => (others => '0'));
   -- multiplier of the CPU, mantissas are registered in stage 3
   process(clk) variable x, y : unsigned(63 downto 0); begin
      if rising_edge(clk) then
         if code(21) = '0' then x := 40x"0" & '0' & a1(22 downto 0); y := 40x"0" & '0' & a2(22 downto 0); if a1(30 downto 23) > 0 then x(23) := '1'; end if; if a2(30 downto 23) > 0 then y(23) := '1'; end if;
         else x := 12x"0" & a1(51 downto 0); y := 12x"0" & a2(51 downto 0); if a1(62 downto 52) > 0 then x(52) := '1'; end if; if a2(62 downto 52) > 0 then y(52) := '1'; end if; end if;
         m1 <= x * y; m2 <= m1; m3 <= m2; mul <= m3;
      end if;
   end process;
   process(clk) variable b : boolean; begin
      if falling_edge(clk) and reset = '0' then
         b := cd(0) /= cd(1) or ex(0) /= ex(1) or cf(0) /= cf(1) or csr(0) /= csr(1) or we(0) /= we(1) or er(0) /= er(1) or td(0) /= td(1);
         if we(0) = '1' then wrs <= wrs + 1; b := b or wd(0) /= wd(1) or wt(0) /= wt(1) or wm(0) /= wm(1); end if;
         if b then bad <= bad + 1; if bad < 3 then report "MISMATCH op " & integer'image(to_integer(code(25 downto 21))) & " " & integer'image(to_integer(code(5 downto 0))); end if; end if;
      end if;
   end process;
   process
      variable s1 : positive := SEED * 31 + 1; variable s2 : positive := SEED * 37 + 2; variable r : real; variable l : line; variable f, k, w : integer;
      impure function rnd(n : integer) return integer is begin uniform(s1, s2, r); return integer(trunc(r * real(n))); end;
      impure function bits return unsigned is variable x : unsigned(63 downto 0); begin for i in 0 to 3 loop x(i * 16 + 15 downto i * 16) := to_unsigned(rnd(65536), 16); end loop; return x; end;
      impure function num(d : std_logic) return unsigned is variable x : unsigned(63 downto 0) := bits; begin
         if d = '1' then
            case rnd(12) is when 0 => null; when 1 => x(62 downto 0) := (others => '0'); when 2 => x(62 downto 0) := 11x"7FF" & 52x"0"; when 3 => x(62 downto 52) := to_unsigned(rnd(2000) + 1, 11); when others => x(62 downto 52) := to_unsigned(1023 - 40 + rnd(80), 11); end case;
            if rnd(4) = 0 then x(47 downto 0) := (others => '0'); end if;
         else
            case rnd(12) is when 0 => null; when 1 => x(30 downto 0) := (others => '0'); when 2 => x(30 downto 0) := 8x"FF" & 23x"0"; when 3 => x(30 downto 23) := to_unsigned(rnd(253) + 1, 8); when others => x(30 downto 23) := to_unsigned(127 - 20 + rnd(40), 8); end case;
            if rnd(4) = 0 then x(18 downto 0) := (others => '0'); end if;
         end if;
         if rnd(40) > 0 and x(62 downto 52) = 11x"7FF" and d = '1' and x(51 downto 0) /= 0 then x(62) := '0'; end if;
         return x; end;
   begin
      for i in 1 to 5 loop wait until rising_edge(clk); end loop; reset <= '0'; wait until rising_edge(clk);
      for i in 1 to OPS loop
         n <= n + 1; frm <= '0'; if rnd(2) = 0 then frm <= '1'; end if;
         if rnd(4) = 0 then -- transfer. CTC1 sets rounding mode and exception enables
            tc <= to_unsigned(rnd(9), 4); trd <= to_unsigned(rnd(32), 5); if rnd(3) = 0 then trd <= "11111"; end if;
            tv <= bits; if rnd(3) > 0 then tv(17 downto 7) <= (others => '0'); end if; a1 <= bits; code <= unsigned'("0100010") & bits(24 downto 0); tena <= '1'; wait until rising_edge(clk); tena <= '0';
            if rnd(2) = 0 then wait until rising_edge(clk); end if;
         else
            case rnd(10) is when 0 to 2 => k := 3; when 3 | 4 => k := 4; when 5 => k := rnd(3); when 6 => k := 5 + rnd(3); when 7 => k := 8 + rnd(8); when 8 => k := 48 + rnd(16); when others => k := 32 + rnd(8); end case;
            f := 16 + rnd(2); if k = 32 or k = 33 then f := 16 + rnd(2) + 4 * rnd(2); end if;
            code <= to_unsigned(17, 6) & to_unsigned(f, 5) & to_unsigned(rnd(32768), 15) & to_unsigned(k, 6);
            if f >= 20 then a1 <= bits; if rnd(2) = 0 then a1(63 downto 40) <= (others => '0'); end if; else a1 <= num(to_unsigned(f, 5)(0)); if k = 4 and rnd(6) > 0 then a1(63) <= '0'; a1(31) <= '0'; end if; end if; a2 <= num(to_unsigned(f, 5)(0));
            h(k) <= h(k) + 1; cena <= '1'; w := 0; wait until falling_edge(clk);
            if ex(0) = '1' then exc <= exc + 1; end if;
            if cd(0) = '1' then wait until rising_edge(clk); cena <= '0';
            else
               wait until rising_edge(clk); cena <= '0';
               loop wait until falling_edge(clk); w := w + 1; exit when cd(0) = '1' or w > 200; end loop;
               if w > 200 then report "NOT DONE " & integer'image(k); end if;
               wait until rising_edge(clk);
            end if;
         end if;
         for j in 1 to rnd(3) loop wait until rising_edge(clk); end loop;
      end loop;
      write(l, string'("RESULT operations ")); write(l, n); write(l, string'(" results ")); write(l, wrs); write(l, string'(" mismatches ")); write(l, bad); write(l, string'(" exceptions ")); write(l, exc); write(l, string'(" div ")); write(l, h(3)); write(l, string'(" sqrt ")); write(l, h(4)); writeline(output, l);
      done <= true; wait;
   end process;
end;
