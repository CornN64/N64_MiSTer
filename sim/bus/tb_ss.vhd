-- loads a savestate with the old (0) and the current (1) savestates.vhd and checks what the CPU receives and when. Also shows which modules a soft reset reaches
library IEEE; use IEEE.std_logic_1164.all; use IEEE.numeric_std.all; use work.tb_pkg.all;
library old;
entity tb_ss is generic (SEED : integer := 1; FAST : boolean := false); end entity;
architecture a of tb_ss is
   type t_d is array(0 to 1) of std_logic_vector(63 downto 0); type t_a is array(0 to 1) of unsigned(11 downto 0); type t_w is array(0 to 1) of std_logic_vector(13 downto 0); type t_r is array(0 to 1) of unsigned(27 downto 0);
   type t_time is array(0 to 1) of time;
   signal clk1x, clk93, reset_in, softreset, load : std_logic := '0'; signal r1, r93, sr93, ld, busy, pause, rq, rnw : std_logic_vector(0 to 1); signal rdone : std_logic_vector(0 to 1) := "00";
   signal d93, rdat : t_d := (others => (others => '0')); signal a93 : t_a; signal w93 : t_w; signal ra : t_r;
   signal lastwr, firstwr, rel, ssres : t_time := (others => 0 ns); signal cnt, bad, soft1x, soft93, distinct : t_int(0 to 1) := (0, 0); signal phase : integer := 0; signal stop : boolean := false;
begin
   process begin -- 62.5/93.75 MHz or 93.75/125 MHz, both edges in the same delta cycle
      if FAST then for i in 0 to 23 loop clk1x <= '1' when i mod 8 < 4 else '0'; clk93 <= '1' when i mod 6 < 3 else '0'; wait for 1.333 ns; end loop;
      else for i in 0 to 5 loop clk1x <= '1' when i < 3 else '0'; clk93 <= '1' when i mod 4 < 2 else '0'; wait for 2.667 ns; end loop; for i in 6 to 11 loop clk1x <= '1' when i < 9 else '0'; clk93 <= '1' when i mod 4 < 2 else '0'; wait for 2.667 ns; end loop; end if;
      if stop then wait; end if;
   end process;
   iold : entity old.savestates generic map (FASTSIM => '1') port map (clk1x => clk1x, clk93 => clk93, reset_in => reset_in, softreset => softreset, reset_out_1x => r1(0), reset_out_93 => r93(0), ss_reset_1x => open, ss_reset_93 => sr93(0), cpu_PRENMI => open, PIF_Softreset => open,
         RAMSIZE8 => '1', hps_busy => '0', sdrammux_idle => '1', load_done => ld(0), increaseSSHeaderCount => '0', save => '0', load => load, savestate_address => 0, savestate_busy => busy(0), SS_idle => '1', system_paused => '1', savestate_pause => pause(0),
         SS_DataWrite => open, SS_Adr => open, SS_wren => open, SS_rden => open, SS_DataWrite_93 => d93(0), SS_Adr_93 => a93(0), SS_wren_93 => w93(0), loading_savestate => open, saving_savestate => open,
         romcopy_start => '0', romcopy_size => 27x"0", romcopy_nearFull => '0', romcopy_active => open, rdram_request => rq(0), rdram_rnw => rnw(0), rdram_address => ra(0), rdram_burstcount => open, rdram_writeMask => open, rdram_dataWrite => open,
         rdram_done => rdone(0), rdram_dataRead => rdat(0));
   inew : entity work.savestates generic map (FASTSIM => '1') port map (clk1x => clk1x, clk93 => clk93, reset_in => reset_in, softreset => softreset, reset_out_1x => r1(1), reset_out_93 => r93(1), ss_reset_1x => open, ss_reset_93 => sr93(1), cpu_PRENMI => open, PIF_Softreset => open,
         RAMSIZE8 => '1', hps_busy => '0', sdrammux_idle => '1', load_done => ld(1), increaseSSHeaderCount => '0', save => '0', load => load, savestate_address => 0, savestate_busy => busy(1), SS_idle => '1', system_paused => '1', savestate_pause => pause(1),
         SS_DataWrite => open, SS_Adr => open, SS_wren => open, SS_rden => open, SS_DataWrite_93 => d93(1), SS_Adr_93 => a93(1), SS_wren_93 => w93(1), loading_savestate => open, saving_savestate => open,
         romcopy_start => '0', romcopy_size => 27x"0", romcopy_nearFull => '0', romcopy_active => open, rdram_request => rq(1), rdram_rnw => rnw(1), rdram_address => ra(1), rdram_burstcount => open, rdram_writeMask => open, rdram_dataWrite => open,
         rdram_done => rdone(1), rdram_dataRead => rdat(1));
   g : for s in 0 to 1 generate
      process (clk1x) variable c, n : integer := 0; begin
         if rising_edge(clk1x) then rdone(s) <= '0'; rdat(s) <= h64(hash(c, n), hash(n, c));
            if c > 0 then c := c - 1; if c = 0 then rdone(s) <= '1'; if ra(s) = 0 then rdat(s) <= x"0040000000000001"; else rdat(s) <= h64(hash(SEED, to_integer(ra(s))), hash(SEED, to_integer(ra(s)), 1)); end if; end if; end if;
            if rq(s) = '1' then n := n + 1; c := 1 + rnd(SEED, n, 3, 5); end if;
            if phase = 2 and r1(s) = '1' then soft1x(s) <= soft1x(s) + 1; end if;
         end if;
      end process;
      process (clk93) type t_seen is array(0 to 4095) of boolean; variable seen : t_seen := (others => false); variable r_1, ss_1 : std_logic := '0'; variable adr : integer; begin
         if rising_edge(clk93) then
            if phase = 1 then
               if w93(s)(10) = '1' then
                  adr := 16#20000# + to_integer(a93(s)) * 8; cnt(s) <= cnt(s) + 1; lastwr(s) <= now; if cnt(s) = 0 then firstwr(s) <= now; end if;
                  if not seen(to_integer(a93(s))) then seen(to_integer(a93(s))) := true; distinct(s) <= distinct(s) + 1; end if;
                  if d93(s) /= h64(hash(SEED, adr), hash(SEED, adr, 1)) or r93(s) = '1' or sr93(s) = '1' then bad(s) <= bad(s) + 1; end if;
               end if;
               if r93(s) = '1' then rel(s) <= now; end if;
               if sr93(s) = '1' then ssres(s) <= now; end if;
            end if;
            if phase = 2 and r93(s) = '1' then soft93(s) <= soft93(s) + 1; end if;
         end if;
      end process;
   end generate;
   process variable f : integer := 0; begin
      wait for 1 us; wait until rising_edge(clk1x); phase <= 1; load <= '1'; wait until rising_edge(clk1x); load <= '0';
      wait until busy = "11"; wait until busy = "00"; wait for 1 us;
      for s in 0 to 1 loop
         report "SS new=" & integer'image(s) & " CPU words " & integer'image(distinct(s)) & " bad " & integer'image(bad(s)) & ", last ss_reset to first write " & time'image(firstwr(s) - ssres(s)) & ", last write to last clock of reset " & time'image(rel(s) - lastwr(s));
         if distinct(s) /= 4096 or bad(s) /= 0 or rel(s) - lastwr(s) < 1 us or firstwr(s) - ssres(s) < 1 us then f := f + 1; end if;
      end loop;
      phase <= 2; softreset <= '1'; wait for 1 us; softreset <= '0'; wait until busy = "00"; wait for 1 us;
      for s in 0 to 1 loop report "SOFTRESET new=" & integer'image(s) & " clocks of reset_out_1x " & integer'image(soft1x(s)) & " reset_out_93 " & integer'image(soft93(s)); end loop;
      report "TB done seed " & integer'image(SEED) & " savestate mismatches " & integer'image(f);
      stop <= true; wait;
   end process;
end architecture;
