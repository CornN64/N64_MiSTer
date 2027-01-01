-- VI_videoout old (library old) against new (library work): both get the same registers, clocks and memory
-- contents, each has its own memory model with the same random latencies.
-- Compared: video output every clkvid clock, line buffer writes behind VI_filter, pixels written by
-- VI_outProcess, writes to the direct framebuffer fifo, error output.
-- Measured: clocks between filter_y / line buffer writes and their use by VI_outProcess.
library ieee; use ieee.std_logic_1164.all; use ieee.numeric_std.all;

entity memmodel is
   port (
      clk1x, clk2x : in std_logic;
      kind, lat, seed : in integer;
      req : in std_logic; adr : in unsigned(27 downto 0); burst : in unsigned(9 downto 0);
      granted, done, rdy : out std_logic := '0'; dout : out std_logic_vector(63 downto 0) := (others => '0');
      sreq : in std_logic; sadr : in unsigned(26 downto 0); sburst : in unsigned(7 downto 0);
      sgranted, sdone, svalid : out std_logic := '0'; sdout : out std_logic_vector(31 downto 0) := (others => '0'));
end entity;

architecture sim of memmodel is
   function hash(a, s : unsigned(31 downto 0)) return unsigned is
      variable h : unsigned(31 downto 0);
   begin
      h := a xor (s(15 downto 0) & s(31 downto 16));
      for i in 0 to 2 loop
         h := h xor (h srl 16); h := resize(h * x"45d9f3b", 32);
      end loop;
      return h xor (h srl 16);
   end;
   -- wait time in clk2x clocks before the first word
   function delay(l : integer; h : unsigned(31 downto 0)) return integer is
   begin
      case l is
         when 0      => return 1;
         when 1      => return 20 + to_integer(h(7 downto 0));
         when 2      => return 50 + to_integer(h(10 downto 0));
         when others => return 2000 + to_integer(h(12 downto 0)); -- overload, lines run into each other
      end case;
   end;
   -- two 32 bit halves; bit 0/16 is the coverage bit of 16 bit pixels, 31..29 the coverage of 32 bit pixels
   function content(a : unsigned(31 downto 0); k : integer; s : unsigned(31 downto 0)) return unsigned is
      variable h, b, w : unsigned(31 downto 0);
   begin
      h := hash(a, s); b := hash(a srl 4, s + 1);
      case k is
         when 0      => w := h;                                          -- random
         when 1      => w := b xor (h and x"03010301");                  -- areas with nearly equal values
         when 2      => if (h(4) = '1') then w := b; else w := not b; end if; -- two values
         when others => w := hash(a srl 1, s) and x"FFF8F8F8";
      end case;
      if (h(31 downto 30) /= "00") then -- mostly full coverage
         w := w or x"E1000100"; -- byte swapped 16 bit pixels have coverage in bits 8/24
      end if;
      return w;
   end;
begin
   process
      variable cnt : integer := 0; variable h, s, a : unsigned(31 downto 0); variable n : integer;
   begin
      wait until rising_edge(clk1x) and req = '1';
      s := to_unsigned(seed, 32); h := hash(to_unsigned(cnt, 32), s); cnt := cnt + 1;
      wait until falling_edge(clk1x); a := resize(adr, 32) srl 3; n := to_integer(burst);
      for i in 1 to 3 + to_integer(h(27 downto 24)) loop wait until rising_edge(clk2x); end loop;
      granted <= '1'; wait until rising_edge(clk2x); wait until rising_edge(clk2x); granted <= '0';
      for i in 1 to delay(lat, h) loop wait until rising_edge(clk2x); end loop;
      for i in 0 to n - 1 loop
         if (lat /= 0) then
            h := hash(h, s);
            if (h(4 downto 0) = 0) then rdy <= '0'; for j in 0 to to_integer(h(9 downto 5)) loop wait until rising_edge(clk2x); end loop; end if;
         end if;
         rdy <= '1'; dout <= std_logic_vector(content((a(30 downto 0) & '1'), kind, s) & content((a(30 downto 0) & '0'), kind, s));
         a := a + 1;
         wait until rising_edge(clk2x);
      end loop;
      rdy <= '0'; done <= '1'; wait until rising_edge(clk2x); wait until rising_edge(clk2x); done <= '0';
   end process;

   process
      variable cnt : integer := 0; variable h, s, a : unsigned(31 downto 0); variable n : integer;
   begin
      wait until rising_edge(clk1x) and sreq = '1';
      s := to_unsigned(seed, 32) + 77; h := hash(to_unsigned(cnt, 32), s); cnt := cnt + 1;
      wait until falling_edge(clk1x); a := resize(sadr, 32) srl 2; n := to_integer(sburst);
      for i in 0 to to_integer(h(26 downto 24)) loop wait until rising_edge(clk1x); end loop;
      sgranted <= '1'; wait until rising_edge(clk1x); sgranted <= '0';
      for i in 1 to delay(lat, h) / 2 + 3 loop wait until rising_edge(clk1x); end loop;
      for i in 0 to n - 1 loop
         svalid <= '1'; h := hash(a, s);
         sdout <= std_logic_vector(h or (hash(a, s + 1) or hash(a, s + 2)));
         a := a + 1;
         wait until rising_edge(clk1x);
         if (i mod 4 = 3) then svalid <= '0'; wait until rising_edge(clk1x); end if;
      end loop;
      svalid <= '0'; sdone <= '1'; wait until rising_edge(clk1x); sdone <= '0';
   end process;
end architecture;

-- margins in clk1x clocks: use clock edge minus the edge where the value was written. Line buffer: 1 is the
-- first safe value, 0 or less means VI_outProcess read before the pixel was written.
library ieee; use ieee.std_logic_1164.all; use ieee.numeric_std.all;
entity monitor is
   port (clk, startProc, startOut, fpix, fy0 : in std_logic; waddr, raddr : in unsigned(10 downto 0); newcfg : in std_logic;
         ymin, rmin, late, over : out integer);
end entity;
architecture sim of monitor is
begin
   process (clk)
      type ti is array(0 to 2047) of integer;
      variable wt, wrun, rt : ti := (others => -100000);
      variable t, tproc, tout, ty, runy : integer := 0; variable y1 : std_logic := '0';
      variable ym, rm, l, o, m : integer; variable a : integer;
   begin
      if rising_edge(clk) then
         t := t + 1;
         if (newcfg = '1') then ym := 9999; rm := 9999; l := 0; o := 0; end if;
         if (startProc = '1') then tproc := t; end if;
         if (startOut = '1') then tout := t; end if;
         -- buffer select for VI_outProcess: 1 = new value visible exactly at the edge that samples startOut
         if (fy0 /= y1) then
            ty := t;
            if (tout > tproc and tout < t) then ym := minimum(ym, tout - t + 1); end if; -- changed after its use
         end if;
         y1 := fy0;
         if (startOut = '1' and ty > tproc) then ym := minimum(ym, t - ty + 1); end if;
         if (fpix = '1' and not is_x(std_logic_vector(waddr))) then
            a := to_integer(waddr); wt(a) := t; wrun(a) := tproc;
            if (tproc < tout and rt(a) > tout) then l := l + 1; rm := minimum(rm, rt(a) - t); end if;
         end if;
         if (t > tout and t <= tout + 2560 and tout > 0) then
            a := to_integer(raddr); rt(a) := t;
            if (wrun(a) > tout) then o := o + 1;                       -- next line already in the buffer
            elsif (wrun(a) = tproc) then
               rm := minimum(rm, t - wt(a)); if (t - wt(a) < 1) then l := l + 1; end if;
            end if;
         end if;
         ymin <= ym; rmin <= rm; late <= l; over <= o;
      end if;
   end process;
end architecture;

library old; library ieee; use ieee.std_logic_1164.all; use ieee.numeric_std.all; use ieee.math_real.all;
use std.env.all;

entity tb is generic (SEED : integer := 1; N : integer := 20; FAST : integer := 1); end entity;

architecture sim of tb is
   signal clk1x, clk2x, clkvid : std_logic := '0';
   signal reset : std_logic := '1';
   signal PAL, FIXB, BILOFF, DEBLUR, GAMOFF, NOISEOFF, DEDOFF, DEDFORCE, AAOFF, DIVOFF, BIT7, DIRECT, SERR, GAM, GAMD, BLOCKFB : std_logic := '0'; signal DIV, DED : std_logic := '1';
   signal CROP, AAM : unsigned(1 downto 0) := "00"; signal TYP : unsigned(1 downto 0) := "10";
   signal ORIGIN : unsigned(23 downto 0) := x"010000";
   signal WIDTH : unsigned(11 downto 0) := 12x"140"; signal XS : unsigned(11 downto 0) := x"200"; signal YS : unsigned(11 downto 0) := x"400";
   signal XO, YO : unsigned(11 downto 0) := (others => '0');
   signal VSYNC : unsigned(9 downto 0) := to_unsigned(33, 10); signal HLEN : unsigned(11 downto 0) := x"C15";
   signal HS : unsigned(9 downto 0) := to_unsigned(108, 10); signal HE : unsigned(9 downto 0) := to_unsigned(748, 10);
   signal VS : unsigned(9 downto 0) := to_unsigned(8, 10); signal VE : unsigned(9 downto 0) := to_unsigned(26, 10);
   signal kind, lat, mseed : integer := 0;
   signal newcfg : std_logic := '0';
   signal cur : unsigned(9 downto 0);

   -- index 0 old, 1 new
   type t2 is array(0 to 1) of std_logic; type tu28 is array(0 to 1) of unsigned(27 downto 0); type tu27 is array(0 to 1) of unsigned(26 downto 0);
   type tu10 is array(0 to 1) of unsigned(9 downto 0); type tu8 is array(0 to 1) of unsigned(7 downto 0); type tu11 is array(0 to 1) of unsigned(10 downto 0);
   type tv64 is array(0 to 1) of std_logic_vector(63 downto 0); type tv32 is array(0 to 1) of std_logic_vector(31 downto 0);
   type tv88 is array(0 to 1) of std_logic_vector(87 downto 0); type tv30 is array(0 to 1) of std_logic_vector(29 downto 0);
   type tv24 is array(0 to 1) of std_logic_vector(23 downto 0); type tint is array(0 to 1) of integer;
   signal req, gr, dn, rdy, sreq, sgr, sdn, sval, fbwr, err : t2; signal adr : tu28; signal bu : tu10; signal do : tv64;
   signal sadr : tu27; signal sbu : tu8; signal sdo : tv32; signal fbd : tv88; signal vid : tv30 := (others => (others => '0'));
   signal fpix, opix, startOut, startProc, fy0 : t2; signal fwa, fra : tu11; signal fwd, ocol : tv24; signal ox, oy, fy : tu10;
   signal ymin, rmin, late, over : tint;
begin
   -- 93.75 or 62.5 MHz, clkvid 48.68 / 49.66 MHz
   process
      variable h : time;
   begin
      if (FAST = 1) then h := 2667 ps; else h := 4000 ps; end if;
      clk1x <= '1'; clk2x <= '1'; wait for h; clk2x <= '0'; wait for h;
      clk1x <= '0'; clk2x <= '1'; wait for h; clk2x <= '0'; wait for h;
   end process;
   process begin
      if (PAL = '1') then wait for 10069 ps; else wait for 10271 ps; end if;
      clkvid <= not clkvid;
   end process;

   iold : entity old.VI_videoout generic map ('1', '0') port map (
      clk1x, clk2x, clkvid, '1', reset, err(0), PAL, FIXB, CROP, BILOFF, DEBLUR, GAMOFF, NOISEOFF, DEDOFF, DEDFORCE, AAOFF, DIVOFF, BIT7, DIRECT,
      '0', 32x"0", '0', 8x"0", TYP, AAM, SERR, GAM, GAMD, DIV, DED, ORIGIN, WIDTH, XS, XO, YS, YO, VSYNC, HLEN, HS, HE, VS, VE, 8x"39", 4x"5",
      open, open, cur, req(0), open, adr(0), bu(0), gr(0), dn(0), do(0), rdy(0), fbd(0), fbwr(0),
      sreq(0), open, sadr(0), sbu(0), sgr(0), sdn(0), sdo(0), sval(0),
      vid(0)(29), vid(0)(28), vid(0)(27), vid(0)(26), vid(0)(25), vid(0)(24), vid(0)(23 downto 16), vid(0)(15 downto 8), vid(0)(7 downto 0),
      BLOCKFB, open, open, open, open, 10x"0", 12x"0");
   inew : entity work.VI_videoout generic map ('1', '0') port map (
      clk1x, clk2x, clkvid, '1', reset, err(1), PAL, FIXB, CROP, BILOFF, DEBLUR, GAMOFF, NOISEOFF, DEDOFF, DEDFORCE, AAOFF, DIVOFF, BIT7, DIRECT,
      '0', 32x"0", '0', 8x"0", TYP, AAM, SERR, GAM, GAMD, DIV, DED, ORIGIN, WIDTH, XS, XO, YS, YO, VSYNC, HLEN, HS, HE, VS, VE, 8x"39", 4x"5",
      open, open, open, req(1), open, adr(1), bu(1), gr(1), dn(1), do(1), rdy(1), fbd(1), fbwr(1),
      sreq(1), open, sadr(1), sbu(1), sgr(1), sdn(1), sdo(1), sval(1),
      vid(1)(29), vid(1)(28), vid(1)(27), vid(1)(26), vid(1)(25), vid(1)(24), vid(1)(23 downto 16), vid(1)(15 downto 8), vid(1)(7 downto 0),
      BLOCKFB, open, open, open, open, 10x"0", 12x"0");

   gm : for i in 0 to 1 generate
      imem : entity work.memmodel port map (clk1x, clk2x, kind, lat, mseed, req(i), adr(i), bu(i), gr(i), dn(i), rdy(i), do(i),
         sreq(i), sadr(i), sbu(i), sgr(i), sdn(i), sval(i), sdo(i));
      imon : entity work.monitor port map (clk1x, startProc(i), startOut(i), fpix(i), fy0(i), fwa(i), fra(i), newcfg, ymin(i), rmin(i), late(i), over(i));
      fy0(i) <= fy(i)(0);
   end generate;

   -- probes
   b0 : block begin
      fpix(0) <= <<signal .tb.iold.filter_pixel : std_logic>>; fwa(0) <= unsigned(<<signal .tb.iold.filterram_addr_A : std_logic_vector(10 downto 0)>>);
      fwd(0) <= <<signal .tb.iold.filterram_di_A : std_logic_vector(23 downto 0)>>; fra(0) <= <<signal .tb.iold.filterAddr : unsigned(10 downto 0)>>;
      fy(0) <= <<signal .tb.iold.filter_y_out : unsigned(9 downto 0)>>;
      startOut(0) <= <<signal .tb.iold.startOut : std_logic>>; startProc(0) <= <<signal .tb.iold.startProc : std_logic>>;
      opix(0) <= <<signal .tb.iold.out_pixel : std_logic>>; ox(0) <= <<signal .tb.iold.out_x : unsigned(9 downto 0)>>;
      oy(0) <= <<signal .tb.iold.out_y : unsigned(9 downto 0)>>; ocol(0) <= <<signal .tb.iold.outram_di_A : std_logic_vector(23 downto 0)>>;
      fpix(1) <= <<signal .tb.inew.filter_pixel : std_logic>>; fwa(1) <= unsigned(<<signal .tb.inew.filterram_addr_A : std_logic_vector(10 downto 0)>>);
      fwd(1) <= <<signal .tb.inew.filterram_di_A : std_logic_vector(23 downto 0)>>; fra(1) <= <<signal .tb.inew.filterAddr : unsigned(10 downto 0)>>;
      fy(1) <= <<signal .tb.inew.filter_y_out : unsigned(9 downto 0)>>;
      startOut(1) <= <<signal .tb.inew.startOut : std_logic>>; startProc(1) <= <<signal .tb.inew.startProc : std_logic>>;
      opix(1) <= <<signal .tb.inew.out_pixel : std_logic>>; ox(1) <= <<signal .tb.inew.out_x : unsigned(9 downto 0)>>;
      oy(1) <= <<signal .tb.inew.out_y : unsigned(9 downto 0)>>; ocol(1) <= <<signal .tb.inew.outram_di_A : std_logic_vector(23 downto 0)>>;
   end block;

   -- sequence compare: 0 line buffer writes, 1 outProcess pixels, 2 direct framebuffer writes, 3 startOut
   process
      type tq is array(0 to 3, 0 to 1, 0 to 8191) of std_logic_vector(87 downto 0); variable q : tq;
      type tt is array(0 to 3, 0 to 1, 0 to 8191) of integer; variable qt : tt;
      type tc is array(0 to 3, 0 to 1) of integer; variable cnt, tot : tc := (others => (others => 0));
      type t4 is array(0 to 3) of integer; variable cmp, bad, smin, smax, tbad : t4 := (others => 0);
      variable t, mism, vbad, vpix, vtot, vnz, badcfg, gy, gr2, oy2, or2, fbfirst, overl : integer := 0;
      variable errs : tint := (0, 0);
      variable s1, s2 : positive; variable r : real;
      impure function ri(m : positive) return integer is begin uniform(s1, s2, r); return integer(floor(r * real(m))); end;
      impure function rb(m : positive) return std_logic is begin if (ri(m) = 0) then return '1'; else return '0'; end if; end; -- 1 of m
      variable cur1 : unsigned(8 downto 0) := (others => '1'); variable frames : integer := -1; variable cfg : integer := 0; variable vid1 : tv30; variable clkvid1 : std_logic := '0';
      procedure put(k, i : integer; v : std_logic_vector) is
      begin
         q(k, i, cnt(k, i) mod 8192) := std_logic_vector(resize(unsigned(v), 88)); qt(k, i, cnt(k, i) mod 8192) := t; cnt(k, i) := cnt(k, i) + 1;
      end;
      function im(i : integer) return string is begin return integer'image(i); end;
   begin
      s1 := SEED; s2 := SEED * 104729 + 7; gy := 9999; gr2 := 9999; oy2 := 9999; or2 := 9999;
      if (SEED >= 100) then frames := 1000; end if; -- short runs: leave the fixed first configurations out, only random ones
      mseed <= SEED; newcfg <= '1';
      for i in 0 to 20 loop wait until rising_edge(clk1x); end loop;
      newcfg <= '0'; reset <= '0';
      for k in 0 to 3 loop smin(k) := 9999; smax(k) := -9999; end loop;
      while (cfg < N) loop
         wait on clk1x, clkvid;
         if (clkvid'event and clkvid = '1' and reset = '0') then
            if (vid(0) /= vid(1)) then vbad := vbad + 1; end if;
            if (vid(0)(25) = '1' and vid(0)(27 downto 26) = "00") then vpix := vpix + 1; if (vid(0)(23 downto 0) /= 24x"0") then vnz := vnz + 1; end if; end if;
         end if;
         if (clk1x'event and clk1x = '1') then
            t := t + 1;
            for i in 0 to 1 loop
               if (fpix(i) = '1') then put(0, i, std_logic_vector(fy(i)) & std_logic_vector(fwa(i)) & fwd(i)); end if;
               if (opix(i) = '1') then put(1, i, std_logic_vector(oy(i)) & std_logic_vector(ox(i)) & ocol(i)); end if;
               if (fbwr(i) = '1') then put(2, i, fbd(i)); end if;
               if (startOut(i) = '1') then put(3, i, "0"); end if;
               if (err(i) = '1') then errs(i) := errs(i) + 1; end if;
            end loop;
            for k in 0 to 3 loop
               if (cnt(k, 0) > cmp(k) and cnt(k, 1) > cmp(k)) then
                  if (q(k, 0, cmp(k) mod 8192) /= q(k, 1, cmp(k) mod 8192)) then
                     -- VI_lineProcess blanks the direct framebuffer outside of line_x_min/max of VI_outProcess, which change with
                     -- startOut while a line is written: the first line after new registers can differ, counted separately
                     if (k = 2 and frames <= 0) then fbfirst := fbfirst + 1; else bad(k) := bad(k) + 1; end if;
                     if (bad(k) + fbfirst < 5) then report "DIFF stream " & im(k) & " cfg " & im(cfg) & " frame " & im(frames) & " word " & im(cmp(k)) & " old " & to_hstring(q(k, 0, cmp(k) mod 8192)) & " new " & to_hstring(q(k, 1, cmp(k) mod 8192)) severity note; end if;
                  end if;
                  smin(k) := minimum(smin(k), qt(k, 1, cmp(k) mod 8192) - qt(k, 0, cmp(k) mod 8192));
                  smax(k) := maximum(smax(k), qt(k, 1, cmp(k) mod 8192) - qt(k, 0, cmp(k) mod 8192));
                  cmp(k) := cmp(k) + 1;
               end if;
            end loop;
            newcfg <= '0';
            -- new registers in the blanking after every frame, interlaced after both fields, direct mode after 3 frames
            if (cur(9 downto 1) = 1 and cur1 /= 1) then
               frames := frames + 1;
               if (frames >= 3 or (frames = 2 and DIRECT = '0') or (frames = 1 and SERR = '0' and DIRECT = '0')) then
                  frames := 0;
                  for k in 0 to 3 loop
                     if (cnt(k, 0) /= cnt(k, 1)) then bad(k) := bad(k) + abs(cnt(k, 0) - cnt(k, 1)); end if;
                     tot(k, 0) := tot(k, 0) + cnt(k, 0); cnt(k, 0) := 0; cnt(k, 1) := 0; cmp(k) := 0; tbad(k) := tbad(k) + bad(k);
                  end loop;
                  report "cfg " & im(cfg) & " type " & im(to_integer(TYP)) & " aa " & im(to_integer(AAM)) & " width " & im(to_integer(WIDTH)) &
                     " xs " & to_hstring(XS) & "+" & to_hstring(XO) & " ys " & to_hstring(YS) & "+" & to_hstring(YO) & " div/ded/gam/gamd/ser/pal/dir " &
                     to_string(DIV) & to_string(DED) & to_string(GAM) & to_string(GAMD) & to_string(SERR) & to_string(PAL) & to_string(DIRECT) &
                     " lat " & im(lat) & " | bad filter/out/fb/startOut/video " & im(bad(0)) & "/" & im(bad(1)) & "/" & im(bad(2)) & "/" & im(bad(3)) & "/" & im(vbad) &
                     " | margin y old/new " & im(ymin(0)) & "/" & im(ymin(1)) & " read " & im(rmin(0)) & "/" & im(rmin(1)) &
                     " late " & im(late(0)) & "/" & im(late(1)) & " over " & im(over(0)) & "/" & im(over(1)) & " err " & im(errs(0)) & "/" & im(errs(1)) severity note;
                  gy := minimum(gy, ymin(1)); oy2 := minimum(oy2, ymin(0)); gr2 := minimum(gr2, rmin(1)); or2 := minimum(or2, rmin(0));
                  -- error output = lines run into each other, picture is already broken in the old version
                  if (errs(0) > 0) then overl := overl + vbad; vbad := 0; end if;
                  if (errs(0) /= errs(1)) then vbad := vbad + 1; end if;
                  if (bad(0) + bad(1) + bad(2) + bad(3) + vbad > 0) then badcfg := badcfg + 1; end if;
                  mism := mism + bad(0) + bad(1) + bad(2) + bad(3) + vbad; vtot := vtot + vpix;
                  bad := (others => 0); vbad := 0; vpix := 0; errs := (0, 0); newcfg <= '1'; cfg := cfg + 1;

                  TYP <= "1" & rb(2); AAM <= to_unsigned(ri(4), 2); if (ri(3) = 0) then AAM <= "00"; end if;
                  PAL <= rb(3); DIV <= rb(2); DED <= rb(2); GAM <= rb(2); GAMD <= rb(3); SERR <= rb(4); DIRECT <= rb(6); BLOCKFB <= rb(4); FIXB <= rb(4);
                  BILOFF <= rb(8); DEBLUR <= rb(8); GAMOFF <= rb(8); NOISEOFF <= rb(8); DEDOFF <= rb(8); DEDFORCE <= rb(8); AAOFF <= rb(8); DIVOFF <= rb(8); BIT7 <= rb(8);
                  CROP <= to_unsigned(ri(3), 2); kind <= ri(4); lat <= ri(3); if (ri(8) = 0) then lat <= 3; end if;
                  ORIGIN <= to_unsigned(65536 + 8 * ri(100000), 24); if (ri(4) = 0) then ORIGIN <= to_unsigned(65536 + 2 * ri(400000), 24); end if;
                  case ri(8) is
                     when 0 | 1 | 2 => WIDTH <= to_unsigned(320, 12); XS <= x"200"; YS <= x"400";
                     when 3 | 4     => WIDTH <= to_unsigned(640, 12); XS <= x"400"; YS <= x"800"; if (ri(2) = 0) then YS <= x"400"; end if;
                     when 5         => WIDTH <= to_unsigned(200 + ri(600), 12); XS <= to_unsigned(ri(1200), 12); YS <= to_unsigned(ri(2048), 12);
                     when 6         => WIDTH <= to_unsigned(640, 12); XS <= x"FFF"; YS <= to_unsigned(256 + ri(3300), 12);    -- reader as fast as the filter
                     when others    => WIDTH <= to_unsigned(320, 12); XS <= to_unsigned(300 + ri(300), 12); YS <= to_unsigned(300 + ri(800), 12);
                  end case;
                  XO <= x"000"; YO <= x"000"; if (ri(3) = 0) then XO <= to_unsigned(ri(4096), 12); if (ri(3) = 0) then XO <= x"FFF"; end if; end if; if (ri(3) = 0) then YO <= to_unsigned(ri(1024), 12); end if;
                  wait for 0 ns;
                  if (PAL = '1') then HLEN <= x"C69"; HS <= to_unsigned(128, 10); HE <= to_unsigned(768, 10);
                  else HLEN <= x"C15"; HS <= to_unsigned(108, 10); HE <= to_unsigned(748, 10); end if;
                  if (ri(4) = 0) then HS <= to_unsigned(90 + ri(60), 10); HE <= to_unsigned(700 + ri(60), 10); end if;
                  if (SEED < 100 and (cfg = 1 or cfg = 2)) then -- least time between filter and its reader: large x offset, short latency
                     TYP <= "11"; AAM <= "00"; DIRECT <= '0'; SERR <= '0'; BILOFF <= '0'; GAMD <= '0'; lat <= 0; kind <= 0; WIDTH <= to_unsigned(640, 12);
                     XO <= x"FFF"; YO <= x"000"; YS <= x"400"; XS <= x"400"; if (cfg = 2) then XS <= x"FFF"; end if;
                  end if;
                  VS <= to_unsigned(8 + ri(3), 10); VE <= to_unsigned(24 + ri(7), 10);
               end if;
            end if;
            cur1 := cur(9 downto 1);
         end if;
      end loop;
      report "TB done videoout seed " & im(SEED) & " fast " & im(FAST) & " configs " & im(N) & " filter pixels " & im(tot(0, 0)) & " out pixels " & im(tot(1, 0)) &
         " fb writes " & im(tot(2, 0)) & " lines " & im(tot(3, 0)) & " video pixels " & im(vtot) & " (not black " & im(vnz) & ")" &
         " | shift new-old filter " & im(smin(0)) & ".." & im(smax(0)) & " out " & im(smin(1)) & ".." & im(smax(1)) & " startOut " & im(smin(3)) & ".." & im(smax(3)) &
         " | smallest margin filter_y old/new " & im(oy2) & "/" & im(gy) & " line buffer read " & im(or2) & "/" & im(gr2) &
         " | configs with differences " & im(badcfg) & " errors filter/out/fb " & im(tbad(0)) & "/" & im(tbad(1)) & "/" & im(tbad(2)) & " fb words after mode change " & im(fbfirst) & " video clocks in overload " & im(overl) & " mismatches " & im(mism) severity note;
      finish;
   end process;
end architecture;
