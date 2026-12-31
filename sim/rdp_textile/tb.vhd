-- compares RDP_TexTile with the reference version on random inputs, cycle by cycle
library IEEE; use IEEE.std_logic_1164.all; use IEEE.numeric_std.all; use IEEE.math_real.all;
library old;
entity tb is generic(SEED : integer := 1; N : integer := 1000000); end;
architecture a of tb is
   signal clk, trigger, step2, clamp, mirror : std_logic := '0';
   signal coord : signed(15 downto 0) := (others => '0');
   signal tmax, tmin : unsigned(11 downto 0) := (others => '0');
   signal mask, shift : unsigned(3 downto 0) := (others => '0');
   signal om0 : old.pRDP.tsettings_otherModes := old.pRDP.SETTINGSOTHERMODESINIT;
   signal om1 : work.pRDP.tsettings_otherModes := work.pRDP.SETTINGSOTHERMODESINIT;
   type t_out is array(0 to 1, 0 to 4) of unsigned(9 downto 0);
   type t_frac is array(0 to 1) of unsigned(4 downto 0);
   signal o : t_out; signal f : t_frac;
begin
   iold : entity old.RDP_TexTile port map(clk, trigger, step2, '0', om0, coord, tmax, tmin, clamp, mirror, mask, shift, o(0,0), o(0,1), o(0,2), o(0,3), o(0,4), f(0));
   inew : entity work.RDP_TexTile port map(clk, trigger, step2, '0', om1, coord, tmax, tmin, clamp, mirror, mask, shift, o(1,0), o(1,1), o(1,2), o(1,3), o(1,4), f(1));
   process
      variable s1, s2 : positive; variable r : real; variable bad, cl, zero, mir : integer := 0;
      impure function rnd(m : integer) return integer is begin uniform(s1, s2, r); return integer(trunc(r * real(m))); end;
      impure function bit1 return std_logic is begin if rnd(2) = 1 then return '1'; end if; return '0'; end;
      variable cyc : unsigned(1 downto 0); variable st : std_logic; variable lo : integer;
   begin
      s1 := SEED * 7 + 1; s2 := SEED * 13 + 5;
      for i in 1 to N loop
         if rnd(4) = 0 then
            clamp <= bit1; mirror <= bit1; mask <= to_unsigned(rnd(16), 4); shift <= to_unsigned(rnd(16), 4);
            if rnd(2) = 0 then shift <= x"0"; end if;
            lo := rnd(4096); if rnd(2) = 0 then lo := rnd(64); end if;
            tmin <= to_unsigned(lo, 12); tmax <= to_unsigned((lo + rnd(1024)) mod 4096, 12);
            if rnd(4) = 0 then tmax <= to_unsigned(rnd(4096), 12); end if;
            cyc := to_unsigned(rnd(4), 2); st := bit1;
            om0.cycleType <= cyc; om1.cycleType <= cyc; om0.sampleType <= st; om1.sampleType <= st;
         end if;
         coord <= to_signed(rnd(65536) - 32768, 16);
         if rnd(2) = 0 then coord <= to_signed((lo * 8 + rnd(16384) - 2048) mod 32768, 16); end if; -- near the tile
         trigger <= bit1; step2 <= bit1;
         wait for 1 ns; clk <= '1'; wait for 1 ns; clk <= '0'; wait for 1 ns;
         for k in 0 to 4 loop
            if o(0,k) /= o(1,k) then bad := bad + 1; if bad < 10 then report "mismatch output " & integer'image(k) & " step " & integer'image(i) severity error; end if; end if;
         end loop;
         if f(0) /= f(1) then bad := bad + 1; end if;
         if mirror = '1' and mask > 0 then mir := mir + 1; end if;
      end loop;
      report "TB done, steps " & integer'image(N) & " mirrored " & integer'image(mir) & " mismatches " & integer'image(bad);
      wait;
   end process;
end;
