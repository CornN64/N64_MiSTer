-- one PI with PI_DD (old or new), models of SDRAM, RDRAM and DDR3 with random delays, and a CPU that starts random DMAs
library IEEE; use IEEE.std_logic_1164.all; use IEEE.numeric_std.all; use work.tb_pkg.all;
library old;
library mem;
entity side_pi is
   generic (ISOLD : boolean; SEED : integer; N : integer);
   port (clk : in std_logic; chain : out t_u32(0 to N-1); dur, halfs, kind_o : out t_int(0 to N-1) := (others => 0);
         errors, nsd, nflash, ndd, nddr : out integer := 0; finished : out boolean := false);
end entity;
architecture a of side_pi is
   signal reset : std_logic := '1'; signal FASTROM, irq, dd_irq, change_sram, change_flash, ipl : std_logic := '0'; signal SAVETYPE : std_logic_vector(2 downto 0) := "000";
   signal sdram_request, sdram_rnw, rdram_request, rdram_rnw, ddram_request, ddram_rnw, PIfifo_Wr : std_logic; signal sdram_done, rdram_done, ddram_done : std_logic := '0';
   signal sdram_address : unsigned(26 downto 0); signal rdram_address, ddram_address : unsigned(27 downto 0); signal sdram_writeMask : std_logic_vector(3 downto 0); signal ddram_writeMask : std_logic_vector(7 downto 0);
   signal sdram_dataWrite : std_logic_vector(31 downto 0); signal sdram_dataRead : std_logic_vector(31 downto 0) := (others => '0');
   signal ddram_dataWrite : std_logic_vector(63 downto 0); signal rdram_dataRead, ddram_dataRead : std_logic_vector(63 downto 0) := (others => '0'); signal PIfifo_Din : std_logic_vector(92 downto 0);
   signal adr : unsigned(31 downto 0) := (others => '0'); signal dw, rd, cd : std_logic_vector(31 downto 0) := (others => '0'); signal rr, rw, cr, cw, rdone, cdone : std_logic := '0';
   signal hdma, hbus, hdd, hddr, hfifo : u32 := (others => '0'); signal cntall, err1 : integer := 0; -- everything that was sent, in order
   function ramdata(adr8 : integer) return std_logic_vector is begin return h64(hash(SEED, adr8, 31), hash(SEED, adr8, 32)); end function;
   function ramhalf(adr : unsigned(23 downto 0)) return std_logic_vector is variable d : std_logic_vector(63 downto 0) := ramdata(to_integer(adr(23 downto 3))); variable k : integer := to_integer(adr(2 downto 1)); begin return d(k*16+15 downto k*16); end function;
begin
   g : if ISOLD generate
      ipi : entity old.PI port map (
         clk1x => clk, ce => '1', reset => reset, second_ena => '0', FASTROM => FASTROM, SAVETYPE => SAVETYPE, fastDecay => '0', cartAvailable => '1', cartSize => 27x"400000",
         ddDiskAvailable => '1', ddIplAvailable => ipl, ddDevMode => '0', hpsRTC => 65x"0", irq_out => irq, dd_irq_out => dd_irq, error_PI => open, change_sram => change_sram, change_flash => change_flash,
         sdram_request => sdram_request, sdram_rnw => sdram_rnw, sdram_address => sdram_address, sdram_burstcount => open, sdram_writeMask => sdram_writeMask,
         sdram_dataWrite => sdram_dataWrite, sdram_done => sdram_done, sdram_dataRead => sdram_dataRead,
         rdram_request => rdram_request, rdram_rnw => rdram_rnw, rdram_address => rdram_address, rdram_burstcount => open, rdram_done => rdram_done, rdram_dataRead => rdram_dataRead,
         ddram_request => ddram_request, ddram_rnw => ddram_rnw, ddram_address => ddram_address, ddram_burstcount => open, ddram_writeMask => ddram_writeMask,
         ddram_dataWrite => ddram_dataWrite, ddram_done => ddram_done, ddram_dataRead => ddram_dataRead,
         PIfifo_Din => PIfifo_Din, PIfifo_Wr => PIfifo_Wr, PIfifo_nearfull => '0', PIfifo_empty => '1',
         bus_reg_addr => adr(19 downto 0), bus_reg_dataWrite => dw, bus_reg_read => rr, bus_reg_write => rw, bus_reg_dataRead => rd, bus_reg_done => rdone,
         bus_cart_addr => adr, bus_cart_dataWrite => dw, bus_cart_read => cr, bus_cart_write => cw, bus_cart_dataRead => cd, bus_cart_done => cdone,
         SS_reset => reset, SS_DataWrite => 64x"0", SS_Adr => "000", SS_wren => '0', SS_rden => '0', SS_DataRead => open, SS_idle => open);
   else generate
      ipi : entity work.PI port map (
         clk1x => clk, ce => '1', reset => reset, second_ena => '0', FASTROM => FASTROM, SAVETYPE => SAVETYPE, fastDecay => '0', cartAvailable => '1', cartSize => 27x"400000",
         ddDiskAvailable => '1', ddIplAvailable => ipl, ddDevMode => '0', hpsRTC => 65x"0", irq_out => irq, dd_irq_out => dd_irq, error_PI => open, change_sram => change_sram, change_flash => change_flash,
         sdram_request => sdram_request, sdram_rnw => sdram_rnw, sdram_address => sdram_address, sdram_burstcount => open, sdram_writeMask => sdram_writeMask,
         sdram_dataWrite => sdram_dataWrite, sdram_done => sdram_done, sdram_dataRead => sdram_dataRead,
         rdram_request => rdram_request, rdram_rnw => rdram_rnw, rdram_address => rdram_address, rdram_burstcount => open, rdram_done => rdram_done, rdram_dataRead => rdram_dataRead,
         ddram_request => ddram_request, ddram_rnw => ddram_rnw, ddram_address => ddram_address, ddram_burstcount => open, ddram_writeMask => ddram_writeMask,
         ddram_dataWrite => ddram_dataWrite, ddram_done => ddram_done, ddram_dataRead => ddram_dataRead,
         PIfifo_Din => PIfifo_Din, PIfifo_Wr => PIfifo_Wr, PIfifo_nearfull => '0', PIfifo_empty => '1',
         bus_reg_addr => adr(19 downto 0), bus_reg_dataWrite => dw, bus_reg_read => rr, bus_reg_write => rw, bus_reg_dataRead => rd, bus_reg_done => rdone,
         bus_cart_addr => adr, bus_cart_dataWrite => dw, bus_cart_read => cr, bus_cart_write => cw, bus_cart_dataRead => cd, bus_cart_done => cdone,
         SS_reset => reset, SS_DataWrite => 64x"0", SS_Adr => "000", SS_wren => '0', SS_rden => '0', SS_DataRead => open, SS_idle => open);
   end generate;

   -- memories. read data is only valid together with done
   process (clk)
      variable sc, rc, dc, sn, rn, dn : integer := 0; type t_mem is array(0 to 32767) of std_logic_vector(31 downto 0); variable m : t_mem := (others => (others => '0')); variable k : integer; variable w : std_logic_vector(31 downto 0);
   begin
      if rising_edge(clk) then
         sdram_done <= '0'; rdram_done <= '0'; ddram_done <= '0';
         sdram_dataRead <= std_logic_vector(hash(sc, sn, 1)); rdram_dataRead <= h64(hash(rc, rn, 2), hash(rc, rn, 3)); ddram_dataRead <= h64(hash(dc, dn, 4), hash(dc, dn, 5));
         if sc > 0 then sc := sc - 1; if sc = 0 then sdram_done <= '1'; if sdram_rnw = '1' then sdram_dataRead <= w; end if; end if; end if;
         if rc > 0 then rc := rc - 1; if rc = 0 then rdram_done <= '1'; rdram_dataRead <= ramdata(to_integer(rdram_address(23 downto 3))); end if; end if;
         if dc > 0 then dc := dc - 1; if dc = 0 then ddram_done <= '1'; ddram_dataRead <= h64(hash(SEED, to_integer(ddram_address), 6), hash(SEED, to_integer(ddram_address), 7)); end if; end if;
         if sdram_request = '1' then
            sn := sn + 1; sc := 1 + rnd(SEED, sn, 41, 4); if rnd(SEED, sn, 42, 8) = 0 then sc := sc + 20; end if;
            if sdram_address >= 16#1000000# then w := std_logic_vector(hash(SEED, to_integer(sdram_address), 8));
            else k := to_integer(sdram_address(16 downto 2)); w := m(k); if sdram_address(1) = '1' then w := w(15 downto 0) & w(31 downto 16); end if;
               if sdram_rnw = '0' then for i in 0 to 3 loop if sdram_writeMask(i) = '1' then m(k)(i*8+7 downto i*8) := sdram_dataWrite(i*8+7 downto i*8); end if; end loop; end if;
            end if;
         end if;
         if rdram_request = '1' then rn := rn + 1; rc := 1 + rnd(SEED, rn, 43, 6); if rnd(SEED, rn, 44, 8) = 0 then rc := rc + 30; end if; end if;
         if ddram_request = '1' then dn := dn + 1; dc := 1 + rnd(SEED, dn, 45, 12); end if;
      end if;
   end process;

   -- record everything the PI sends and check the data of DMA writes against the RDRAM content
   process (clk)
      alias dram is <<signal g.ipi.PI_DRAM_ADDR : unsigned(23 downto 0)>>;
      alias cart is <<signal g.ipi.PI_CART_ADDR : unsigned(31 downto 0)>>;
      alias ddw  is <<signal g.ipi.dd_dma_write : std_logic>>;
      alias ddd  is <<signal g.ipi.dd_dma_dataWrite : std_logic_vector(15 downto 0)>>;
      alias flw  is <<signal g.ipi.flash_wrenA : std_logic>>;
      alias fla  is <<signal g.ipi.flash_addrA : std_logic_vector(5 downto 0)>>;
      alias fld  is <<signal g.ipi.flash_DataInA : std_logic_vector(15 downto 0)>>;
      variable err, n1, n2, n3, n4 : integer := 0; variable half : std_logic_vector(15 downto 0); variable c2 : unsigned(31 downto 0);
      procedure e(s : string) is begin err := err + 1; if err <= 10 then report s & " cart " & to_hstring(cart) & " dram " & to_hstring(dram) & " old=" & boolean'image(ISOLD); end if; end procedure;
   begin
      if rising_edge(clk) and reset = '0' then
         if ddw = '1' then
            n3 := n3 + 1; hdd <= mix(hdd, std_logic_vector(cart(28 downto 0)) & ddd);
            if ddd /= ramhalf(dram) then e("wrong data for 64DD write"); end if;
         end if;
         c2 := cart - 2;
         if flw = '1' then
            n2 := n2 + 1; hdma <= mix(hdma, "1" & fla & fld);
            if fld /= ramhalf(dram - 2) or unsigned(fla) /= c2(6 downto 1) then e("wrong flash write"); end if;
         end if;
         if sdram_request = '1' and sdram_rnw = '0' then
            if sdram_writeMask = "1111" then hbus <= mix(hbus, sdram_writeMask & std_logic_vector(sdram_address) & sdram_dataWrite);
            else n1 := n1 + 1; hdma <= mix(hdma, change_sram & sdram_writeMask & std_logic_vector(sdram_address) & sdram_dataWrite); half := ramhalf(dram - 2);
               if sdram_dataWrite /= half & half or sdram_address(14 downto 2) /= c2(14 downto 2) or (sdram_writeMask = "1100") /= (c2(1) = '1') then e("wrong SDRAM write"); end if;
            end if;
         end if;
         if ddram_request = '1' then n4 := n4 + 1; hddr <= mix(hddr, ddram_rnw & ddram_writeMask & std_logic_vector(ddram_address)); if ddram_rnw = '0' then hddr <= mix(hddr, std_logic_vector(ddram_address(19 downto 0)) & ddram_dataWrite); end if; end if;
         if PIfifo_Wr = '1' then for i in 0 to 7 loop if PIfifo_Din(85 + i) = '1' then hfifo <= mix(mix(hfifo, PIfifo_Din(92 downto 64)), PIfifo_Din(i*8+7 downto i*8)); end if; end loop; end if;
         cntall <= n1 + n2 + n3; err1 <= err; nsd <= n1; nflash <= n2; ndd <= n3; nddr <= n4;
      end if;
   end process;

   process
      variable h, x : u32 := (others => '0'); variable kind, t, n0, len, err : integer := 0; variable c : unsigned(31 downto 0); variable dir : integer; variable acc : integer := 0; variable size : unsigned(7 downto 0);
      procedure clocks(n : integer) is begin for i in 1 to n loop wait until rising_edge(clk); end loop; end procedure;
      -- like memorymux: request for one clock, address and data stay until done
      procedure bus_acc(a : unsigned(31 downto 0); d : std_logic_vector(31 downto 0); isreg, isread : boolean; log : boolean := true) is variable w : integer := 0; begin
         adr <= a; dw <= d; if isreg then rr <= '1' when isread else '0'; rw <= '0' when isread else '1'; else cr <= '1' when isread else '0'; cw <= '0' when isread else '1'; end if;
         wait until rising_edge(clk); rr <= '0'; rw <= '0'; cr <= '0'; cw <= '0';
         loop wait until rising_edge(clk); if irq = '0' then t := t + 1; end if; w := w + 1; exit when rdone = '1' or cdone = '1';
            if w > 100000 then err := err + 1; report "no answer for " & to_hstring(a) & " old=" & boolean'image(ISOLD); exit; end if; end loop;
         if isread and log then if isreg then h := mix(h, rd); else h := mix(h, cd); end if; end if;
         clocks(2);
      end procedure;
      procedure regw(a : integer; d : u32) is begin bus_acc(to_unsigned(16#4600000# + a, 32), std_logic_vector(d), true, false); end procedure;
      procedure cartw(a, d : u32) is begin bus_acc(a, std_logic_vector(d), false, false); end procedure;
      procedure cartr(a : u32) is begin bus_acc(a, x"00000000", false, true); end procedure;
      procedure dma(ram, cart : u32; len1 : integer; dirreg : integer; busy : boolean) is variable left, gap : integer := 0; begin
         regw(0, ram); regw(4, cart); regw(dirreg, to_unsigned(len1, 32)); t := 0; acc := acc + 1;
         if busy then left := rnd(SEED, acc, 59, 12); end if; -- the number of CPU accesses does not depend on the DMA time
         while irq = '0' or left > 0 loop
            clocks(1); if irq = '0' then t := t + 1; end if; if gap > 0 then gap := gap - 1; end if;
            if t > 200000 then err := err + 1; report "DMA does not end old=" & boolean'image(ISOLD); exit; end if;
            if left > 0 and gap = 0 then -- CPU uses the PI during the DMA, in an area the DMA does not write
               acc := acc + 1; left := left - 1; gap := rnd(SEED, acc, 60, 60);
               case rnd(SEED, acc, 61, 4) is
                  when 0 => bus_acc(x"04600010", x"00000000", true, true, false); -- busy flag depends on the time
                  when 1 => bus_acc(x"08007000" + (hash(SEED, acc, 62) and x"00018FFC"), x"00000000", false, true);
                  when 2 => bus_acc(x"08007000" + (hash(SEED, acc, 62) and x"00018FFC"), std_logic_vector(hash(SEED, acc, 63) and x"00FFFFFF"), false, false);
                  when others => bus_acc(x"05000514", x"00000000", false, true);
               end case;
            end if;
         end loop;
         clocks(3); regw(16#10#, x"00000002"); -- clear interrupt
      end procedure;
   begin
      clocks(20); reset <= '0'; clocks(20);
      for i in 0 to 7 loop regw(16#14# + i*4, hash(SEED, i, 50) and x"0000001F"); end loop;
      for n1 in 0 to N-1 loop
         kind := rnd(SEED, n1, 0, 20); x := hash(SEED, n1, 1); n0 := cntall; kind_o(n1) <= 0; acc := n1 * 100000;
         ipl <= '1'; if rnd(SEED, n1, 2, 10) = 0 then ipl <= '0'; end if; FASTROM <= x(31);
         len := 1 + rnd(SEED, n1, 3, 64); if x(30 downto 29) = "00" then len := 1 + rnd(SEED, n1, 3, 900); elsif x(30 downto 29) = "01" then len := 128 * (1 + rnd(SEED, n1, 3, 3)) - 2 + rnd(SEED, n1, 4, 5); end if;
         dir := 8;
         case kind is
            when 0 to 4 =>   kind_o(n1) <= 1; SAVETYPE <= "011"; c := x"08000000" + (x and x"07FFFFFF" and x"0001DFFF");
            when 5 to 7 =>   kind_o(n1) <= 1; SAVETYPE <= "100"; c := x"08000000" + (x and x"0001DFFF");
            when 8 to 10 =>  kind_o(n1) <= 2; SAVETYPE <= "101"; c := x"08000000" + (x and x"0000007F");
            when 11 to 15 => kind_o(n1) <= 3; c := x"05000380" + (x and x"000001FF");
            when 16 =>       kind_o(n1) <= 4; c := x"06000000" + (x and x"000FFFFF"); if x(28) = '1' then c := x"08000000" + (x and x"0000DFFF"); SAVETYPE <= "000"; end if; -- target ignores the write
            when 17 =>       kind_o(n1) <= 5; dir := 12; c := x"08000000" + (x and x"0000DFFF"); SAVETYPE <= "011";
            when 18 =>       kind_o(n1) <= 5; dir := 12; c := x"05000400" + (x and x"0000007F"); len := 1 + rnd(SEED, n1, 3, 128); if x(28) = '1' then c := x"10000000" + (x and x"000FFFFF"); end if;
            when others =>   kind_o(n1) <= 6; ipl <= '1';
         end case;
         clocks(2);
         if kind < 19 then
            if kind >= 8 and kind <= 10 then cartw(x"08010000", x"B4000000"); end if;
            dma(hash(SEED, n1, 5) and x"00FFFFFF", c, len - 1, dir, x(27) = '1' and kind < 17);
            dur(n1) <= t;
            if kind >= 8 and kind <= 10 and x(26) = '1' then cartw(x"08010000", x"A5000000" or (x and x"0000007F")); cartw(x"08010000", x"D2000000"); end if;  -- program the flash page
            if kind >= 11 and kind <= 15 and x(26 downto 25) = "00" then for i in 0 to 63 loop cartr(x"05000400" + i*4); end loop; end if;
         else -- 64DD writes sectors to disk
            size := x"E7"; if x(20) = '1' then size := x"3F"; elsif x(21) = '1' then size := x"FF"; end if;
            cartw(x"05000528", x"00" & size & x"0000"); cartw(x"05000510", x"8000" & x"0000"); t := 0;
            for s in 0 to 3 loop
               while dd_irq = '0' loop clocks(1); t := t + 1; if t > 100000 then err := err + 1; report "no 64DD interrupt old=" & boolean'image(ISOLD); exit; end if; end loop;
               if x(s) = '1' then cartr(x"05000508"); end if; -- status, starts the next sector
               dma(hash(SEED, n1, 6 + s) and x"00FFFFF8", x"05000400", to_integer(size), 8, x(4) = '1');
               cartr(x"05000514"); if x(s) = '0' then cartr(x"05000508"); end if;
            end loop;
            cartw(x"05000510", x"10000000"); cartw(x"05000510", x"00000000"); clocks(500);
         end if;
         clocks(200);
         for i in 0 to 12 loop bus_acc(to_unsigned(16#4600000# + i*4, 32), x"00000000", true, true); end loop;
         halfs(n1) <= cntall - n0;
         chain(n1) <= mix(h, std_logic_vector(hdma xor (hbus rol 7) xor (hdd rol 13) xor (hddr rol 19) xor (hfifo rol 23))); errors <= err + err1;
      end loop;
      finished <= true; wait;
   end process;
end architecture;
