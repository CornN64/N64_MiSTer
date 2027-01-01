-- compares memorymux of REF (library old) with the current one
library IEEE; use IEEE.std_logic_1164.all; use IEEE.numeric_std.all; use work.tb_pkg.all;
entity tb_mux is generic (SEED : integer := 1; N : integer := 1000; CETEST : boolean := false); end entity;
architecture a of tb_mux is
   signal clk : std_logic := '0'; signal co, cn : t_u32(0 to N-1); signal lo, ln, d : t_int(0 to N-1);
   signal rw : std_logic_vector(0 to N-1); signal eo, en, bo, bn, ro, rn : integer; signal fo, fn, stop : boolean := false;
   type t_name is array(0 to 13) of string(1 to 6);
   constant NAME : t_name := ("RDRreg", "RSP   ", "RDP   ", "MI    ", "VI    ", "AI    ", "PIreg ", "RI    ", "SI    ", "PIcart", "PIF   ", "DPS   ", "unmapd", "RDRAM ");
begin
   clk <= not clk after 8 ns when not stop;
   iold : entity work.side_mux generic map (true,  SEED, N, CETEST) port map (clk, co, lo, d, rw,    eo, bo, ro, fo);
   inew : entity work.side_mux generic map (false, SEED, N, CETEST) port map (clk, cn, ln, open, open, en, bn, rn, fn);
   process
      variable mism, cnt, mi, ma, off, x : integer := 0; type t_c is array(0 to 13, 0 to 7, 0 to 1) of integer; variable lost, late : t_c := (others => (others => (others => 0)));
   begin
      wait until fo and fn; wait for 100 ns;
      if CETEST then
         -- access is lost (no mem_done) or answered after the pause when ce goes off k clocks after mem_request
         for i in 0 to N-1 loop off := (i / 22) mod 8;
            for s in 0 to 1 loop x := lo(i); if s = 1 then x := ln(i); end if;
               if x < 0 then lost(d(i), off, s) := lost(d(i), off, s) + 1; elsif x >= 60 then late(d(i), off, s) := late(d(i), off, s) + 1; end if; end loop;
         end loop;
         for k in 0 to 7 loop for s in 0 to 1 loop mi := 0; ma := 0;
            for m in 0 to 10 loop mi := mi + lost(m, k, s); ma := ma + late(m, k, s); end loop;
            report "CE k=" & integer'image(k) & " new=" & integer'image(s) & " of " & integer'image(N / 8) & " accesses: lost " & integer'image(mi) & " late " & integer'image(ma);
            if k < 3 then for m in 0 to 10 loop if lost(m, k, s) + late(m, k, s) > 0 then report "CE    " & NAME(m) & " lost " & integer'image(lost(m, k, s)) & " late " & integer'image(late(m, k, s)); end if; end loop; end if;
         end loop; end loop;
      else
         for i in 0 to N-1 loop if co(i) /= cn(i) then mism := mism + 1; if mism = 1 then report "first difference at access " & integer'image(i) & " " & NAME(d(i)); end if; end if; end loop;
         for m in 0 to 13 loop for w in 0 to 1 loop for r in std_logic range '0' to '1' loop cnt := 0; mi := 99; ma := -99;
            for i in 0 to N-1 loop if d(i) = m and ((i / 500) mod 2) = w and rw(i) = r then cnt := cnt + 1; if ln(i) - lo(i) < mi then mi := ln(i) - lo(i); end if; if ln(i) - lo(i) > ma then ma := ln(i) - lo(i); end if; end if; end loop;
            if cnt > 0 then report "LAT " & NAME(m) & " FASTBUS=" & integer'image(w) & " rnw=" & std_logic'image(r) & " accesses " & integer'image(cnt) & " extra clocks " & integer'image(mi) & " to " & integer'image(ma); end if;
         end loop; end loop; end loop;
         report "TB done seed " & integer'image(SEED) & " accesses " & integer'image(N) & " bus " & integer'image(bn) & "/" & integer'image(bo) & " rdram " & integer'image(rn) & "/" & integer'image(ro)
            & " errors old " & integer'image(eo) & " new " & integer'image(en) & " mismatches " & integer'image(mism + abs(bn - bo) + abs(rn - ro) + eo + en);
      end if;
      stop <= true; wait;
   end process;
end architecture;
