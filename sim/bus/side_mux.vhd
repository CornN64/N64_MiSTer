-- one memorymux (old or new) with a CPU model like the clk1x process of cpu.vhd and the bus modules
-- MI, RI and RDRAMRegs are the real modules, all others are models with random delays that start at the fastest answer of the real module
library IEEE; use IEEE.std_logic_1164.all; use IEEE.numeric_std.all; use work.tb_pkg.all;
library old;
library mem;
entity side_mux is
   generic (ISOLD : boolean; SEED : integer; N : integer; CETEST : boolean);
   port (clk : in std_logic; chain : out t_u32(0 to N-1); lat : out t_int(0 to N-1) := (others => 0); dev_o : out t_int(0 to N-1); rnw_o : out std_logic_vector(0 to N-1);
         errors : out integer := 0; busevents, ramevents : out integer := 0; finished : out boolean := false);
end entity;
architecture a of side_mux is
   type t_adr is array(0 to 10) of unsigned(31 downto 0);
   type t_dat is array(0 to 10) of std_logic_vector(31 downto 0);
   constant MINRD : t_int(0 to 10) := (2, 4, 2, 1, 1, 2, 1, 1, 1, 2, 2); -- clocks from bus_read to bus_done of the real modules
   constant MINWR : t_int(0 to 10) := (1, 2, 2, 1, 1, 2, 1, 1, 1, 2, 1);
   signal ce : std_logic := '1'; signal reset : std_logic := '1';
   signal FASTBUS, FASTRAM, error, mem_done, clearRepeat, repeatOn : std_logic := '0';
   signal mem_request, mem_rnw, mem_req64 : std_logic := '0';
   signal mem_address : unsigned(31 downto 0) := (others => '0');
   signal mem_size : unsigned(2 downto 0) := "001";
   signal mem_writeMask, rdram_writeMask : std_logic_vector(7 downto 0) := (others => '0');
   signal mem_dataWrite, mem_dataRead, rdram_dataWrite : std_logic_vector(63 downto 0) := (others => '0');
   signal rdram_dataRead : std_logic_vector(63 downto 0) := (others => '0');
   signal rdram_request, rdram_rnw : std_logic; signal rdram_done : std_logic := '0';
   signal rdram_address : unsigned(27 downto 0); signal rdram_burstcount : unsigned(9 downto 0);
   signal repeatCount : unsigned(6 downto 0);
   signal badr : t_adr := (others => (others => '0')); signal bdw : t_dat; signal bdr : t_dat := (others => (others => '0'));
   signal brd, bwr : std_logic_vector(0 to 10); signal bdone : std_logic_vector(0 to 10) := (others => '0');
   signal idx : integer := 0; -- current access
begin
   gold : if ISOLD generate
      imux : entity old.memorymux port map (
         clk1x => clk, ce => ce, reset => reset, FASTBUS => FASTBUS, FASTRAM => FASTRAM, error => error,
         mem_request => mem_request, mem_rnw => mem_rnw, mem_address => mem_address, mem_req64 => mem_req64, mem_size => mem_size, mem_writeMask => mem_writeMask,
         mem_dataWrite => mem_dataWrite, mem_dataRead => mem_dataRead, mem_done => mem_done,
         rdram_request => rdram_request, rdram_rnw => rdram_rnw, rdram_address => rdram_address, rdram_burstcount => rdram_burstcount, rdram_writeMask => rdram_writeMask,
         rdram_dataWrite => rdram_dataWrite, rdram_done => rdram_done, rdram_dataRead => rdram_dataRead,
         clearRepeat => clearRepeat, repeatCount => repeatCount, repeatOn => repeatOn,
         bus_RDR_addr => badr(0)(19 downto 0), bus_RDR_dataWrite => bdw(0), bus_RDR_read => brd(0), bus_RDR_write => bwr(0), bus_RDR_dataRead => bdr(0), bus_RDR_done => bdone(0),
         bus_RSP_addr => badr(1)(19 downto 0), bus_RSP_dataWrite => bdw(1), bus_RSP_read => brd(1), bus_RSP_write => bwr(1), bus_RSP_dataRead => bdr(1), bus_RSP_done => bdone(1),
         bus_RDP_addr => badr(2)(19 downto 0), bus_RDP_dataWrite => bdw(2), bus_RDP_read => brd(2), bus_RDP_write => bwr(2), bus_RDP_dataRead => bdr(2), bus_RDP_done => bdone(2),
         bus_MI_addr => badr(3)(19 downto 0), bus_MI_dataWrite => bdw(3), bus_MI_read => brd(3), bus_MI_write => bwr(3), bus_MI_dataRead => bdr(3), bus_MI_done => bdone(3),
         bus_VI_addr => badr(4)(19 downto 0), bus_VI_dataWrite => bdw(4), bus_VI_read => brd(4), bus_VI_write => bwr(4), bus_VI_dataRead => bdr(4), bus_VI_done => bdone(4),
         bus_AI_addr => badr(5)(19 downto 0), bus_AI_dataWrite => bdw(5), bus_AI_read => brd(5), bus_AI_write => bwr(5), bus_AI_dataRead => bdr(5), bus_AI_done => bdone(5),
         bus_PIreg_addr => badr(6)(19 downto 0), bus_PIreg_dataWrite => bdw(6), bus_PIreg_read => brd(6), bus_PIreg_write => bwr(6), bus_PIreg_dataRead => bdr(6), bus_PIreg_done => bdone(6),
         bus_RI_addr => badr(7)(19 downto 0), bus_RI_dataWrite => bdw(7), bus_RI_read => brd(7), bus_RI_write => bwr(7), bus_RI_dataRead => bdr(7), bus_RI_done => bdone(7),
         bus_SI_addr => badr(8)(19 downto 0), bus_SI_dataWrite => bdw(8), bus_SI_read => brd(8), bus_SI_write => bwr(8), bus_SI_dataRead => bdr(8), bus_SI_done => bdone(8),
         bus_PIcart_addr => badr(9), bus_PIcart_dataWrite => bdw(9), bus_PIcart_read => brd(9), bus_PIcart_write => bwr(9), bus_PIcart_dataRead => bdr(9), bus_PIcart_done => bdone(9),
         bus_PIF_addr => badr(10)(10 downto 0), bus_PIF_dataWrite => bdw(10), bus_PIF_read => brd(10), bus_PIF_write => bwr(10), bus_PIF_dataRead => bdr(10), bus_PIF_done => bdone(10));
   else generate
      imux : entity work.memorymux port map (
         clk1x => clk, ce => ce, reset => reset, FASTBUS => FASTBUS, FASTRAM => FASTRAM, error => error,
         mem_request => mem_request, mem_rnw => mem_rnw, mem_address => mem_address, mem_req64 => mem_req64, mem_size => mem_size, mem_writeMask => mem_writeMask,
         mem_dataWrite => mem_dataWrite, mem_dataRead => mem_dataRead, mem_done => mem_done,
         rdram_request => rdram_request, rdram_rnw => rdram_rnw, rdram_address => rdram_address, rdram_burstcount => rdram_burstcount, rdram_writeMask => rdram_writeMask,
         rdram_dataWrite => rdram_dataWrite, rdram_done => rdram_done, rdram_dataRead => rdram_dataRead,
         clearRepeat => clearRepeat, repeatCount => repeatCount, repeatOn => repeatOn,
         bus_RDR_addr => badr(0)(19 downto 0), bus_RDR_dataWrite => bdw(0), bus_RDR_read => brd(0), bus_RDR_write => bwr(0), bus_RDR_dataRead => bdr(0), bus_RDR_done => bdone(0),
         bus_RSP_addr => badr(1)(19 downto 0), bus_RSP_dataWrite => bdw(1), bus_RSP_read => brd(1), bus_RSP_write => bwr(1), bus_RSP_dataRead => bdr(1), bus_RSP_done => bdone(1),
         bus_RDP_addr => badr(2)(19 downto 0), bus_RDP_dataWrite => bdw(2), bus_RDP_read => brd(2), bus_RDP_write => bwr(2), bus_RDP_dataRead => bdr(2), bus_RDP_done => bdone(2),
         bus_MI_addr => badr(3)(19 downto 0), bus_MI_dataWrite => bdw(3), bus_MI_read => brd(3), bus_MI_write => bwr(3), bus_MI_dataRead => bdr(3), bus_MI_done => bdone(3),
         bus_VI_addr => badr(4)(19 downto 0), bus_VI_dataWrite => bdw(4), bus_VI_read => brd(4), bus_VI_write => bwr(4), bus_VI_dataRead => bdr(4), bus_VI_done => bdone(4),
         bus_AI_addr => badr(5)(19 downto 0), bus_AI_dataWrite => bdw(5), bus_AI_read => brd(5), bus_AI_write => bwr(5), bus_AI_dataRead => bdr(5), bus_AI_done => bdone(5),
         bus_PIreg_addr => badr(6)(19 downto 0), bus_PIreg_dataWrite => bdw(6), bus_PIreg_read => brd(6), bus_PIreg_write => bwr(6), bus_PIreg_dataRead => bdr(6), bus_PIreg_done => bdone(6),
         bus_RI_addr => badr(7)(19 downto 0), bus_RI_dataWrite => bdw(7), bus_RI_read => brd(7), bus_RI_write => bwr(7), bus_RI_dataRead => bdr(7), bus_RI_done => bdone(7),
         bus_SI_addr => badr(8)(19 downto 0), bus_SI_dataWrite => bdw(8), bus_SI_read => brd(8), bus_SI_write => bwr(8), bus_SI_dataRead => bdr(8), bus_SI_done => bdone(8),
         bus_PIcart_addr => badr(9), bus_PIcart_dataWrite => bdw(9), bus_PIcart_read => brd(9), bus_PIcart_write => bwr(9), bus_PIcart_dataRead => bdr(9), bus_PIcart_done => bdone(9),
         bus_PIF_addr => badr(10)(10 downto 0), bus_PIF_dataWrite => bdw(10), bus_PIF_read => brd(10), bus_PIF_write => bwr(10), bus_PIF_dataRead => bdr(10), bus_PIF_done => bdone(10));
   end generate;

   iRDR : entity work.RDRAMRegs port map (clk, ce, reset, badr(0)(19 downto 0), bdw(0), brd(0), bwr(0), bdr(0), bdone(0));
   iRI  : entity work.RI        port map (clk, ce, reset, badr(7)(19 downto 0), bdw(7), brd(7), bwr(7), bdr(7), bdone(7));
   iMI  : entity work.MI        port map (clk, ce, reset, "000000", open, clearRepeat, repeatCount, repeatOn, badr(3)(19 downto 0), bdw(3), brd(3), bwr(3), bdr(3), bdone(3),
                                          reset, 64x"0", '0', '0', open, open);

   badr(10)(31 downto 11) <= (others => '0');
   ghi : for i in 0 to 8 generate badr(i)(31 downto 20) <= (others => '0'); end generate;

   gmodel : for d in 0 to 10 generate
      gm : if d /= 0 and d /= 3 and d /= 7 generate
         process (clk)
            variable cnt : integer := 0; variable nwr : integer := 0; variable isrd : boolean;
         begin
            if rising_edge(clk) then
               if reset = '1' then cnt := 0; bdone(d) <= '0';
               elsif ce = '1' then
                  bdone(d) <= '0'; bdr(d) <= (others => '0');
                  if cnt > 0 then cnt := cnt - 1; end if;
                  if brd(d) = '1' or bwr(d) = '1' then
                     isrd := brd(d) = '1';
                     if isrd then cnt := MINRD(d); else cnt := MINWR(d); end if;
                     if not CETEST then
                        case rnd(SEED, idx, 100, 8) is
                           when 0 to 3 => null;                                    -- fastest answer
                           when 4 to 6 => cnt := cnt + rnd(SEED, idx, 101, 20);
                           when others => cnt := cnt + rnd(SEED, idx, 101, 300);
                        end case;
                     end if;
                     if not isrd then nwr := nwr + 1; end if;
                     if cnt = 1 then bdone(d) <= '1'; if isrd then bdr(d) <= std_logic_vector(hash(d, nwr, 5, badr(d))); end if; cnt := 0; end if;
                  elsif cnt = 1 then
                     bdone(d) <= '1'; if isrd then bdr(d) <= std_logic_vector(hash(d, nwr, 5, badr(d))); end if; cnt := 0; -- address used late, as most modules do
                  end if;
               end if;
            end if;
         end process;
      end generate;
   end generate;

   -- RDRAM, answer depends on address and number of writes before
   process (clk)
      variable cnt, nwr, nreq : integer := 0;
   begin
      if rising_edge(clk) then
         rdram_done <= '0'; rdram_dataRead <= h64(hash(1, nreq, cnt), hash(2, nreq, cnt));
         if cnt > 0 then cnt := cnt - 1;
            if cnt = 0 then rdram_done <= '1'; rdram_dataRead <= h64(hash(3, nwr, 0, "0000" & rdram_address), hash(4, nwr, 0, "0000" & rdram_address)); end if;
         end if;
         if rdram_request = '1' then cnt := 2 + rnd(SEED, nreq, 103, 30); nreq := nreq + 1; if rdram_rnw = '0' then nwr := nwr + 1; end if; end if;
      end if;
   end process;

   process
      variable h : u32 := (others => '0'); variable d, kind, k, t, nbus, err, bev, rev, pause : integer := 0;
      variable a : unsigned(31 downto 0); variable x : u32; variable expdw : std_logic_vector(31 downto 0); variable tdone, ceoff : integer; variable unmapped : boolean;
      procedure e(s : string) is begin err := err + 1; if err <= 10 then report s & " access " & integer'image(idx) & " addr " & to_hstring(a) & " old=" & boolean'image(ISOLD) severity note; end if; end procedure;
      function bs(v : std_logic_vector(31 downto 0)) return std_logic_vector is begin return v(7 downto 0) & v(15 downto 8) & v(23 downto 16) & v(31 downto 24); end function;
      procedure watch is begin -- everything the mux sends in this clock
         for i in 0 to 10 loop
            if brd(i) = '1' or bwr(i) = '1' then
               nbus := nbus + 1; bev := bev + 1;
               h := mix(h, std_logic_vector(to_unsigned(i, 8)) & brd(i) & bwr(i) & std_logic_vector(badr(i)) & bdw(i));
               if i /= d or (brd(i) = mem_rnw) = (bwr(i) = mem_rnw) or brd(i) /= mem_rnw then e("wrong bus access, module " & integer'image(i)); end if;
               if (i = 9 and badr(i) /= a) or (i = 10 and badr(i)(10 downto 2) /= a(10 downto 2)) or (i < 9 and badr(i)(19 downto 2) /= a(19 downto 2)) then e("wrong bus address"); end if;
               if bdw(i) /= expdw then e("wrong bus data"); end if;
            end if;
         end loop;
         if rdram_request = '1' then
            rev := rev + 1; h := mix(h, rdram_rnw & std_logic_vector(rdram_address) & std_logic_vector(rdram_burstcount) & rdram_writeMask);
            if rdram_rnw = '0' then h := mix(h, rdram_dataWrite); end if;
         end if;
         if error = '1' then h := mix(h, "101"); end if;
      end procedure;
   begin
      for i in 1 to 20 loop wait until rising_edge(clk); end loop; reset <= '0';
      for i in 1 to 5 loop wait until rising_edge(clk); end loop;
      for n1 in 0 to N-1 loop
         idx <= n1; unmapped := false;
         -- access
         kind := rnd(SEED, n1, 0, 30); x := hash(SEED, n1, 1);
         if CETEST then kind := (n1 / 2) mod 11; if kind = 9 then kind := 20; end if; end if;
         case kind is
            when 0 => d := 0; a := x"03F" & x(19 downto 0);
            when 1 => d := 1; a := x"040" & x(19 downto 0); if x(31) = '1' then a(19 downto 13) := (others => '0'); end if;
            when 2 => d := 2; a := x"041" & x(19 downto 0);
            when 3 | 11 | 12 | 13 | 14 => d := 3; a := x"043" & x(19 downto 0); if kind > 3 then a(19 downto 4) := (others => '0'); end if;
            when 4 => d := 4; a := x"044" & x(19 downto 0);
            when 5 => d := 5; a := x"045" & x(19 downto 0);
            when 6 => d := 6; a := x"046" & x(19 downto 0);
            when 7 => d := 7; a := x"047" & x(19 downto 0); a(19 downto 5) := (others => '0');
            when 8 => d := 8; a := x"048" & x(19 downto 0);
            when 9 => d := 10; a := x"1FC00" & '0' & x(10 downto 0); if x(31 downto 28) /= 0 then a(10 downto 0) := resize(a(10 downto 0) mod 16#7C0#, 11); end if;
            when 10 => d := 10; a := x"1FC00" & '0' & x(10 downto 0);
            when 20 => d := 9; a := x"05000000" + (x mod x"1AC00000"); if x(5) = '1' then a := x"10" & x(23 downto 0); end if;
            when 21 => d := 9; a := x"1FD00000" + (x mod x"60300000");
            when 22 => d := 11; a := x"042" & x(19 downto 0);                                                                -- DPS, no module
            when 23 => d := 12; unmapped := true; -- unmapped
               case x(31 downto 30) is when "00" => a := x"049" & x(19 downto 0); when "01" => a := x"1FC00800" + (x mod x"000FF800"); when others => a := '1' & x(30 downto 0); end case;
            when 24 => -- first and last address of the ranges
               case x(23 downto 20) is
                  when x"0" => a := x"03EFFFF8"; d := 13; when x"1" => a := x"03F00000"; d := 0; when x"2" => a := x"03FFFFFC"; d := 0; when x"3" => a := x"04000000"; d := 1;
                  when x"4" => a := x"040FFFFC"; d := 1;  when x"5" => a := x"04100000"; d := 2; when x"6" => a := x"041FFFFC"; d := 2; when x"7" => a := x"048FFFFC"; d := 8;
                  when x"8" => a := x"04900000"; d := 12; when x"9" => a := x"04FFFFFC"; d := 12; when x"A" => a := x"05000000"; d := 9; when x"B" => a := x"1FBFFFFC"; d := 9;
                  when x"C" => a := x"1FC00000"; d := 10; when x"D" => a := x"1FD00000"; d := 9; when x"E" => a := x"7FFFFFFC"; d := 9; when others => a := x"80000000"; d := 12;
               end case; unmapped := d = 12;
            when others => d := 13; a := x mod x"03F00000";
         end case;
         
         a(2 downto 0) := x(26 downto 24); if x(27) = '1' or d < 11 then if x(29 downto 28) /= "00" then a(1 downto 0) := "00"; end if; end if;
         if rnd(SEED, n1, 2, 4) = 0 then a(2 downto 0) := "000"; end if;
         -- request, address and data are random until then
         mem_rnw <= hash(SEED, n1, 3)(7); if CETEST then mem_rnw <= '1' when (n1 mod 2) = 0 else '0'; end if;
         mem_address <= a; mem_req64 <= hash(SEED, n1, 4)(9); mem_size <= "001"; if d = 13 then mem_size <= "00" & hash(SEED, n1, 4)(11); end if;
         mem_dataWrite <= h64(hash(SEED, n1, 5), hash(SEED, n1, 6));
         if kind > 10 and kind < 13 and not CETEST then -- switch repeat mode on
            mem_dataWrite(63 downto 32) <= bs(std_logic_vector((hash(SEED, n1, 5) and x"0000007F") or x"00000100")); mem_dataWrite(31 downto 0) <= bs(std_logic_vector((hash(SEED, n1, 5) and x"0000007F") or x"00000100")); mem_rnw <= '0'; a(3 downto 0) := "0000"; mem_address <= a; end if;
         mem_writeMask <= std_logic_vector(hash(SEED, n1, 7)(7 downto 0)); if hash(SEED, n1, 7)(10) = '1' then mem_writeMask <= std_logic_vector(shift_left(unsigned'(x"01"), rnd(SEED, n1, 8, 4))); end if;
         if hash(SEED, n1, 7)(12 downto 10) = "000" then mem_writeMask <= x"0F"; end if;
         FASTBUS <= to_unsigned(n1 / 500, 8)(0); FASTRAM <= to_unsigned(n1 / 500, 8)(1);
         mem_request <= '1'; dev_o(n1) <= d;
         if CETEST then FASTBUS <= '0'; FASTRAM <= '0'; end if;
         ceoff := (n1 / 22) mod 8; -- ce is off so many clocks after the request
         wait for 0 ns;
         expdw := bs(mem_dataWrite(31 downto 0)); if mem_req64 = '1' then expdw := bs(mem_dataWrite(63 downto 32)); end if; if d = 10 then expdw := bs(expdw); end if;
         nbus := 0; t := 0; tdone := -1;
         if CETEST and ceoff = 0 then ce <= '0'; end if;
         loop
            wait until rising_edge(clk); -- signal values of clock t
            watch;
            mem_request <= '0';
            if mem_done = '1' then tdone := t; exit; end if;
            t := t + 1;
            if CETEST then if t = ceoff then ce <= '0'; elsif t = 60 then ce <= '1'; end if; end if;
            if unmapped and t = 30 then exit; end if;
            if t = 2500 then if not CETEST then e("no mem_done"); end if; exit; end if;
         end loop;
         lat(n1) <= tdone; rnw_o(n1) <= mem_rnw;
         if not CETEST then
            h := mix(h, mem_dataRead);
            if nbus /= 1 and d < 11 then e("bus accesses before mem_done: " & integer'image(nbus)); elsif nbus /= 0 and d >= 11 then e("unexpected bus access"); end if;
            if unmapped /= (tdone < 0) then e("mem_done"); end if;
            wait until rising_edge(clk); watch; h := mix(h, mem_dataRead); -- CPU sees done, reads the data in its own clock domain
            if mem_done = '1' then e("mem_done two clocks"); end if;
            nbus := 0; d := -1; -- nothing may happen now
            k := rnd(SEED, n1, 9, 8); if k > 3 then k := 0; end if;
            for i in 1 to k loop mem_address <= hash(SEED, n1, 10 + i); mem_dataWrite <= h64(hash(SEED, n1, 20), hash(SEED, n1, 21)); wait until rising_edge(clk); watch; end loop;
         else
            ce <= '1'; for i in 1 to 100 loop wait until rising_edge(clk); reset <= '1' when i > 60 and i < 80 else '0'; end loop;
         end if;
         chain(n1) <= h; errors <= err; busevents <= bev; ramevents <= rev;
      end loop;
      finished <= true; wait;
   end process;
end architecture;
