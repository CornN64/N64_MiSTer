-- VI_filter old (library old) against new (library work) with random inputs, every clock, all output fields.
-- new must be exactly old delayed by LAT clocks. Control bits reach the last stages of the filter directly,
-- so they are given to the new version LAT clocks later, otherwise a change would hit a neighbour pixel.
library old; library ieee; use ieee.std_logic_1164.all; use ieee.numeric_std.all; use ieee.math_real.all;
use std.env.all;

entity tb_filter is generic (SEED : integer := 1; N : integer := 100000; LAT : integer := 1); end entity;

architecture sim of tb_filter is
   signal clk : std_logic := '0';
   signal ctl, ctl_1 : std_logic_vector(7 downto 0) := (others => '0'); -- dedoff dedforce aaoff divotoff aamode(2) ded divot
   signal pix, border : std_logic := '0';
   signal x, y : unsigned(9 downto 0) := (others => '0');
   type tp is array(0 to 14) of unsigned(26 downto 0); -- mid, 6 AA, 8 DD: c r g b
   signal p : tp := (others => (others => '0'));
   signal omid : old.pVI.tfetchelement;  signal nmid : work.pVI.tfetchelement;
   signal oaa  : old.pVI.tfetcharray_AA; signal naa  : work.pVI.tfetcharray_AA;
   signal odd  : old.pVI.tfetcharray_DD; signal ndd  : work.pVI.tfetcharray_DD;
   signal ocol : old.pVI.tfetchelement;  signal ncol : work.pVI.tfetchelement;
   signal opix, npix : std_logic; signal ox, oy, nx, ny : unsigned(9 downto 0);
   function o(u : unsigned(26 downto 0)) return old.pVI.tfetchelement is
   begin return (c => u(26 downto 24), r => u(23 downto 16), g => u(15 downto 8), b => u(7 downto 0)); end;
   function n2(u : unsigned(26 downto 0)) return work.pVI.tfetchelement is
   begin return (c => u(26 downto 24), r => u(23 downto 16), g => u(15 downto 8), b => u(7 downto 0)); end;
begin
   clk <= not clk after 5 ns;
   omid <= o(p(0)); nmid <= n2(p(0));
   g1 : for i in 0 to 5 generate oaa(i) <= o(p(1 + i)); naa(i) <= n2(p(1 + i)); end generate;
   g2 : for i in 0 to 7 generate odd(i) <= o(p(7 + i)); ndd(i) <= n2(p(7 + i)); end generate;

   iold : entity old.VI_filter port map (clk, '0', ctl(7), ctl(6), ctl(5), ctl(4), unsigned(ctl(3 downto 2)), ctl(1), ctl(0),
      pix, border, x, y, omid, oaa, odd, opix, ox, oy, ocol);
   inew : entity work.VI_filter port map (clk, '0', ctl_1(7), ctl_1(6), ctl_1(5), ctl_1(4), unsigned(ctl_1(3 downto 2)), ctl_1(1), ctl_1(0),
      pix, border, x, y, nmid, naa, ndd, npix, nx, ny, ncol);

   process
      variable s1, s2 : positive; variable r : real;
      impure function ri(m : positive) return integer is begin uniform(s1, s2, r); return integer(floor(r * real(m))); end;
      variable kind, ck, hold, gap : integer := 0;
      variable base, alt : unsigned(23 downto 0);
      type tout is array(0 to LAT) of std_logic_vector(47 downto 0);
      variable q : tout := (others => (others => '0'));
      variable nv, d : std_logic_vector(47 downto 0);
      variable e_pix, e_x, e_y, e_c, mism, pixels, n_aa, n_ded, n_div, n_bord : integer := 0;
   begin
      s1 := SEED; s2 := SEED * 7919 + 13;
      for t in 0 to N - 1 loop
         -- stimulus
         ctl_1 <= ctl after 0 ns;
         if (hold = 0) then
            hold := 1 + ri(200);
            ctl  <= std_logic_vector(to_unsigned(ri(256), 8));
            if (ri(2) = 0) then ctl(7 downto 4) <= "0000"; ctl(3) <= '0'; end if;
            kind := ri(5); ck := ri(3);
         else hold := hold - 1; end if;
         if (gap > 0) then gap := gap - 1; pix <= '0'; else pix <= '1'; if (ri(12) = 0) then gap := ri(9); end if; end if;
         border <= '0'; if (ri(10) = 0) then border <= '1'; end if;
         x <= x + 1; if (ri(100) = 0) then x <= to_unsigned(ri(1024), 10); y <= y + 1; end if;
         if (ri(500) = 0) then y <= to_unsigned(ri(1024), 10); end if;
         base := to_unsigned(ri(4096), 12) & to_unsigned(ri(4096), 12);
         alt  := to_unsigned(ri(4096), 12) & to_unsigned(ri(4096), 12);
         for i in 0 to 14 loop
            for c in 0 to 2 loop
               case kind is
                  when 0 | 4 => p(i)(c*8+7 downto c*8) <= to_unsigned(ri(256), 8);                        -- random
                  when 1 => p(i)(c*8+7 downto c*8) <= base(c*8+7 downto c*8) + ri(4);                     -- near, wraps
                  when 2 => if (ri(2) = 0) then p(i)(c*8+7 downto c*8) <= base(c*8+7 downto c*8);         -- two values
                            else p(i)(c*8+7 downto c*8) <= alt(c*8+7 downto c*8); end if;
                  when others => p(i)(c*8+7 downto c*8) <= to_unsigned((ri(2) * 248 + ri(8)), 8);         -- extremes
               end case;
            end loop;
            if (ck = 0 or ri(4) < ck) then p(i)(26 downto 24) <= "111"; else p(i)(26 downto 24) <= to_unsigned(ri(8), 3); end if;
         end loop;
         wait until rising_edge(clk);
         -- check: values before this edge
         q(1 to LAT) := q(0 to LAT - 1);
         q(0) := opix & std_logic_vector(ox) & std_logic_vector(oy) & std_logic_vector(unsigned'(ocol.c & ocol.r & ocol.g & ocol.b));
         nv   := npix & std_logic_vector(nx) & std_logic_vector(ny) & std_logic_vector(unsigned'(ncol.c & ncol.r & ncol.g & ncol.b));
         if (t > 20) then
            d := q(LAT) xor nv;
            if (d(47) /= '0') then e_pix := e_pix + 1; end if;
            if (d(46 downto 37) /= 10x"0") then e_x := e_x + 1; end if;
            if (d(36 downto 27) /= 10x"0") then e_y := e_y + 1; end if;
            if (d(26 downto 0) /= 27x"0") then e_c := e_c + 1; end if;
            if (d /= 48x"0") then
               mism := mism + 1;
               if (mism <= 3) then report "DIFF t=" & integer'image(t) & " expected " & to_hstring(q(LAT)) & " got " & to_hstring(nv) severity note; end if;
            end if;
            if (npix = '1') then pixels := pixels + 1; end if;
            if (border = '1') then n_bord := n_bord + 1; end if;
            if (p(0)(26 downto 24) = 7 and (ctl(6) = '1' or (ctl(1) = '1' and ctl(7) = '0'))) then n_ded := n_ded + 1; end if;
            if (p(0)(26 downto 24) < 7 and ctl(3) = '0' and ctl(5) = '0') then n_aa := n_aa + 1; end if;
            if (ctl(0) = '1' and ctl(4) = '0') then n_div := n_div + 1; end if;
         end if;
      end loop;
      report "TB done filter seed " & integer'image(SEED) & " clocks " & integer'image(N) & " pixels " & integer'image(pixels) &
         " (AA " & integer'image(n_aa) & " dedither " & integer'image(n_ded) & " divot on " & integer'image(n_div) & " border " & integer'image(n_bord) &
         ") errors pixel/x/y/color " & integer'image(e_pix) & "/" & integer'image(e_x) & "/" & integer'image(e_y) & "/" & integer'image(e_c) &
         " mismatches " & integer'image(mism) severity note;
      finish;
   end process;
end architecture;
