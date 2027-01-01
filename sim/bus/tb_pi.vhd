-- compares the DMAs of PI and PI_DD of REF (library old) with the current ones
library IEEE; use IEEE.std_logic_1164.all; use IEEE.numeric_std.all; use work.tb_pkg.all;
entity tb_pi is generic (SEED : integer := 1; N : integer := 100); end entity;
architecture a of tb_pi is
   signal clk : std_logic := '0'; signal co, cn : t_u32(0 to N-1); signal to1, tn, ho, hn, k : t_int(0 to N-1);
   signal eo, en, so, sn, flo, fln, ddo, ddn, wo, wn : integer; signal fo, fn, stop : boolean := false;
   type t_name is array(1 to 6) of string(1 to 8); constant NAME : t_name := ("SRAM    ", "FLASH   ", "64DD    ", "ignored ", "DMA read", "DDsector");
begin
   clk <= not clk after 8 ns when not stop;
   iold : entity work.side_pi generic map (true,  SEED, N) port map (clk, co, to1, ho, k,    eo, so, flo, ddo, wo, fo);
   inew : entity work.side_pi generic map (false, SEED, N) port map (clk, cn, tn,  hn, open, en, sn, fln, ddn, wn, fn);
   process
      variable mism, c, w, co1, cn1 : integer := 0;
   begin
      wait until fo and fn; wait for 100 ns;
      for i in 0 to N-1 loop if co(i) /= cn(i) or ho(i) /= hn(i) then mism := mism + 1; if mism = 1 then report "first difference at operation " & integer'image(i) & " " & NAME(k(i)); end if; end if; end loop;
      for m in 1 to 6 loop c := 0; w := 0; co1 := 0; cn1 := 0;
         for i in 0 to N-1 loop if k(i) = m then c := c + 1; w := w + hn(i); co1 := co1 + to1(i); cn1 := cn1 + tn(i); end if; end loop;
         if c > 0 then report "DMA " & NAME(m) & " " & integer'image(c) & " halfwords " & integer'image(w) & " clocks old " & integer'image(co1) & " new " & integer'image(cn1); end if;
      end loop;
      report "TB done seed " & integer'image(SEED) & " operations " & integer'image(N) & " sdram " & integer'image(sn) & "/" & integer'image(so) & " flash " & integer'image(fln) & "/" & integer'image(flo) & " 64dd " & integer'image(ddn) & "/" & integer'image(ddo)
         & " disk " & integer'image(wn) & "/" & integer'image(wo) & " errors old " & integer'image(eo) & " new " & integer'image(en) & " mismatches " & integer'image(mism + eo + en);
      stop <= true; wait;
   end process;
end architecture;
