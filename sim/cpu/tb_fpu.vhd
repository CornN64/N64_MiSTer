-- runs the reference FPU and the changed FPU in lockstep with random numbers, all outputs that are in use must be identical in every clock cycle
-- CVT.D of a double NAN never signals done, also in the reference: not reported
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
         if b then bad <= bad + 1; if bad < 3 then report "MISMATCH op " & integer'image(to_integer(code(25 downto 21))) & " " & integer'image(to_integer(code(5 downto 0))) & " a " & to_hstring(a1) & " b " & to_hstring(a2) & " wd " & to_hstring(wd(0)) & " " & to_hstring(wd(1)) & " csr " & to_hstring(csr(0)) & " " & to_hstring(csr(1)) & " we " & to_string(we) & " cd " & to_string(cd) & " ex " & to_string(ex) & " " & integer'image(n); end if; end if;
      end if;
   end process;
   process
      variable s1 : positive := SEED * 31 + 1; variable s2 : positive := SEED * 37 + 2; variable r : real; variable l : line; variable f, k, w : integer;
      impure function rnd(n : integer) return integer is begin uniform(s1, s2, r); return integer(trunc(r * real(n))); end;
      impure function bits return unsigned is variable x : unsigned(63 downto 0); begin for i in 0 to 3 loop x(i * 16 + 15 downto i * 16) := to_unsigned(rnd(65536), 16); end loop; return x; end;
      variable last : unsigned(63 downto 0) := (others => '0');
      impure function num(d : std_logic) return unsigned is variable x, m : unsigned(63 downto 0) := bits; variable k : integer; begin
         m := bits;
         case rnd(8) is when 0 => m := (others => '0'); when 1 => m := (others => '1'); when 2 => m := (others => '0'); m(rnd(52)) := '1'; when 3 => m := (others => '1'); m(rnd(52)) := '0';
            when 4 => k := rnd(52); m(k downto 0) := (others => '0'); when 5 => k := rnd(52); m(k downto 0) := (others => '1'); when others => null; end case;
         if d = '1' then
            x(51 downto 0) := m(51 downto 0);
            case rnd(12) is when 0 => x(62 downto 52) := to_unsigned(rnd(4), 11); when 1 => x(62 downto 52) := to_unsigned(2043 + rnd(5), 11); when 2 => x(62 downto 52) := to_unsigned(rnd(2048), 11); when 3 => x(62 downto 52) := to_unsigned(1023 + 127 - 2 + rnd(5), 11); when 4 => x(62 downto 52) := to_unsigned(1023 - 127 - 2 + rnd(5), 11);
               when 5 => x(62 downto 52) := to_unsigned(1020 + rnd(60), 11); when 6 => x(62 downto 52) := to_unsigned(1023 + 30 + rnd(3), 11); when 7 => x(62 downto 52) := to_unsigned(1023 + 51 + rnd(4), 11); when 8 => x(62 downto 52) := last(62 downto 52) + rnd(3) - 1; when 9 => x := last; x(63) := m(63); x(1 downto 0) := x(1 downto 0) + rnd(3); when 10 => x(62 downto 52) := 2046 - last(62 downto 52) + rnd(5) - 2; when others => x(62 downto 52) := to_unsigned(1023 - 3 + rnd(7), 11); end case;
            if x(62 downto 52) = 0 and rnd(4) > 0 then x(51 downto 0) := (others => '0'); end if;
            if x(62 downto 52) = 2047 and rnd(4) > 0 then x(51 downto 0) := (others => '0'); end if;
         else
            x(22 downto 0) := m(22 downto 0); if rnd(2) = 0 then x(63 downto 32) := (others => '0'); end if;
            case rnd(12) is when 0 => x(30 downto 23) := to_unsigned(rnd(4), 8); when 1 => x(30 downto 23) := to_unsigned(251 + rnd(5), 8); when 2 => x(30 downto 23) := to_unsigned(rnd(256), 8);
               when 3 | 4 => x(30 downto 23) := to_unsigned(125 + rnd(60), 8); when 5 => x(30 downto 23) := to_unsigned(127 + 30 + rnd(3), 8); when 6 => x(30 downto 23) := to_unsigned(127 + 51 + rnd(4), 8); when 7 | 8 => x(30 downto 23) := last(30 downto 23) + rnd(3) - 1; when 9 => x := last; x(63) := m(63); x(31) := m(31); x(1 downto 0) := x(1 downto 0) + rnd(3); when 10 => x(30 downto 23) := 254 - last(30 downto 23) + rnd(5) - 2; when others => x(30 downto 23) := to_unsigned(127 - 3 + rnd(7), 8); end case;
            if x(30 downto 23) = 0 and rnd(4) > 0 then x(22 downto 0) := (others => '0'); end if;
            if x(30 downto 23) = 255 and rnd(4) > 0 then x(22 downto 0) := (others => '0'); end if;
         end if;
         last := x; return x; end;
      impure function int return unsigned is variable x : unsigned(63 downto 0) := bits; variable k : integer; begin
         k := rnd(64); x := unsigned(shift_right(signed(x), k));
         case rnd(8) is when 0 => x := (others => '0'); x(k) := '1'; when 1 => x := (others => '1'); x(k) := '0'; when 2 => x := (others => '0'); x(k downto 0) := (others => '1'); when 3 => x := (others => '1'); x(k downto 0) := (others => '0'); when 4 => x := to_unsigned(rnd(5), 64) - 2; when others => null; end case;
         return x; end;
      impure function pick return integer is begin case rnd(12) is when 0 | 1 => return rnd(2); when 2 => return 2; when 3 => return 3; when 4 => return 4; when 5 => return 5 + rnd(3); when 6 | 7 => return 8 + rnd(8); when 8 => return 32 + rnd(8); when 9 => return 32 + rnd(2); when 10 => return 36 + rnd(2); when others => return 48 + rnd(16); end case; end;
   begin
      for i in 1 to 5 loop wait until rising_edge(clk); end loop; reset <= '0'; wait until rising_edge(clk);
      for i in 1 to OPS loop
         n <= n + 1; frm <= '0'; if rnd(2) = 0 then frm <= '1'; end if;
         if rnd(4) = 0 then -- transfer. CTC1 sets rounding mode and exception enables
            tc <= to_unsigned(rnd(9), 4); trd <= to_unsigned(rnd(32), 5); if rnd(3) = 0 then trd <= "11111"; end if;
            tv <= bits; if rnd(8) > 0 then tv(17 downto 12) <= (others => '0'); if rnd(4) > 0 then tv(11 downto 7) <= (others => '0'); end if; end if; a1 <= bits; code <= unsigned'("0100010") & bits(24 downto 0); tena <= '1'; wait until rising_edge(clk); tena <= '0';
            if rnd(2) = 0 then wait until rising_edge(clk); end if;
         else
            k := pick;
            f := 16 + rnd(2); if k = 32 or k = 33 then f := 16 + rnd(2) + 4 * rnd(2); end if;
            code <= to_unsigned(17, 6) & to_unsigned(f, 5) & to_unsigned(rnd(32768), 15) & to_unsigned(k, 6);
            if f >= 20 then a1 <= int; else a1 <= num(to_unsigned(f, 5)(0)); if k = 4 and rnd(6) > 0 then a1(63) <= '0'; a1(31) <= '0'; end if; end if; a2 <= num(to_unsigned(f, 5)(0));
            h(k) <= h(k) + 1; cena <= '1'; w := 0; wait until falling_edge(clk);
            if ex(0) = '1' then exc <= exc + 1; end if;
            if cd(0) = '1' then wait until rising_edge(clk); cena <= '0';
            else
               wait until rising_edge(clk); cena <= '0';
               loop wait until falling_edge(clk); w := w + 1; exit when cd(0) = '1' or w > 200; end loop;
               if w > 200 and not (k = 33 and f = 17) then report "NOT DONE " & integer'image(k); end if;
               wait until rising_edge(clk);
            end if;
         end if;
         for j in 1 to rnd(3) loop wait until rising_edge(clk); end loop;
      end loop;
      write(l, string'("RESULT operations ")); write(l, n); write(l, string'(" results ")); write(l, wrs); write(l, string'(" mismatches ")); write(l, bad); write(l, string'(" exceptions ")); write(l, exc); write(l, string'(" div ")); write(l, h(3)); write(l, string'(" sqrt ")); write(l, h(4)); writeline(output, l);
      done <= true; wait;
   end process;
end;
