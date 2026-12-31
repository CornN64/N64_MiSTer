library IEEE; use IEEE.std_logic_1164.all; use IEEE.numeric_std.all; use STD.textio.all;
library old;
entity tb is generic(K: string:="0"; DBG: boolean:=false); end;
architecture a of tb is
 signal clk1,clk2,idx,tg,tg2: std_logic:='0'; signal ce,rst: std_logic:='0'; signal done: boolean:=false;
 signal ba: unsigned(19 downto 0):=(others=>'0'); signal bd: std_logic_vector(31 downto 0):=(others=>'0'); signal bw: std_logic:='0';
 signal sd: std_logic_vector(63 downto 0):=(others=>'0'); signal sa: unsigned(8 downto 0):=(others=>'0'); signal sr,si,sm: std_logic:='0'; signal snap: std_logic:='0';
 type tb2 is array(0 to 1) of integer; signal act,nst,nw: tb2:=(0,0);
 type th is array(0 to 1) of unsigned(31 downto 0); signal hs,hr: th:=(others=>x"00000000");
 type tdm is array(0 to 15) of std_logic_vector(7 downto 0);
 signal ei: std_logic_vector(0 to 1); signal logon: boolean:=false;
 function mix(h:unsigned(31 downto 0); v:unsigned) return unsigned is begin return (rotate_left(h,5) xor resize(v,32)) + x"9E3779B9"; end;
begin
 process begin
  if done then wait; end if;
  clk1<='1'; clk2<='1'; wait for 4 ns; clk2<='0'; wait for 4 ns; clk1<='0'; clk2<='1'; wait for 4 ns; clk2<='0'; wait for 4 ns; end process;
 process(clk1) begin if rising_edge(clk1) then tg<=not tg; end if; end process;
 process(clk2) begin if rising_edge(clk2) then tg2<=tg; idx<='0'; if tg2=tg then idx<='1'; end if; end if; end process;
 g: for n in 0 to 1 generate begin
  o: if n=0 generate d: entity old.RSP generic map(use2Xclock=>'1') port map(clk1x=>clk1,clk2x=>clk2,clk2xIndex=>idx,ce=>ce,reset=>rst,irq_out=>open,error_instr=>ei(0),error_stall=>open,error_Fifo=>open,error_Addr=>open,error_PCON=>open,
   bus_addr=>ba,bus_dataWrite=>bd,bus_read=>'0',bus_write=>bw,rdram_granted=>'0',rdram_done=>'0',ddr3_DOUT=>sd,ddr3_DOUT_READY=>'0',RSP_RDP_reg_dataIn=>x"12345678",
   RSP2RDP_rdaddr=>x"000",RSP2RDP_len=>"00000",RSP2RDP_req=>'0',fifoout_nearfull=>'0',fifoout_empty=>'1',SS_reset=>'0',SS_DataWrite=>sd,SS_Adr=>sa,SS_wren_RSP=>sr,SS_rden_RSP=>'0',SS_wren_IMEM=>si,SS_rden_IMEM=>'0',SS_wren_DMEM=>sm,SS_rden_DMEM=>'0'); end generate;
  w: if n=1 generate d: entity work.RSP generic map(use2Xclock=>'1') port map(clk1x=>clk1,clk2x=>clk2,clk2xIndex=>idx,ce=>ce,reset=>rst,irq_out=>open,error_instr=>ei(1),error_stall=>open,error_Fifo=>open,error_Addr=>open,error_PCON=>open,
   bus_addr=>ba,bus_dataWrite=>bd,bus_read=>'0',bus_write=>bw,rdram_granted=>'0',rdram_done=>'0',ddr3_DOUT=>sd,ddr3_DOUT_READY=>'0',RSP_RDP_reg_dataIn=>x"12345678",
   RSP2RDP_rdaddr=>x"000",RSP2RDP_len=>"00000",RSP2RDP_req=>'0',fifoout_nearfull=>'0',fifoout_empty=>'1',SS_reset=>'0',SS_DataWrite=>sd,SS_Adr=>sa,SS_wren_RSP=>sr,SS_rden_RSP=>'0',SS_wren_IMEM=>si,SS_rden_IMEM=>'0',SS_wren_DMEM=>sm,SS_rden_DMEM=>'0'); end generate;
 end generate;
 mon0: process
  file o: text open write_mode is "out0_"&K&".txt"; file q: text open write_mode is "dbg0_"&K&".txt"; variable ql: line; variable ol: line; variable a0: integer:=0;
  type tR is array(0 to 31) of unsigned(31 downto 0); variable hh,hq: unsigned(31 downto 0):=x"00000000"; variable cnt,na: integer:=0;
  alias halt is <<signal .tb.g(0).o.d.SP_STATUS_halt : std_logic>>; alias spc is <<signal .tb.g(0).o.d.SP_PC : unsigned(11 downto 0)>>;
  alias we is <<signal .tb.g(0).o.d.dmem_128_wren_b : std_logic_vector(15 downto 0)>>;
  alias da is <<signal .tb.g(0).o.d.dmem_128_address_b : old.pRSP.tDMEMarray>>; alias dd is <<signal .tb.g(0).o.d.dmem_128_data_b : old.pRSP.tDMEMarray>>;
  alias rw is <<signal .tb.g(0).o.d.core_reg_RSP_write : std_logic>>; alias rd2 is <<signal .tb.g(0).o.d.RSP_RDP_reg_write : std_logic>>;
  alias ra is <<signal .tb.g(0).o.d.core_reg_addr : unsigned(4 downto 0)>>; alias rdat is <<signal .tb.g(0).o.d.core_reg_dataWrite : unsigned(31 downto 0)>>;
  alias x_vco is <<signal .tb.g(0).o.d.iRSP_core.vco : unsigned(15 downto 0)>>; alias x_vcc is <<signal .tb.g(0).o.d.iRSP_core.vcc : unsigned(15 downto 0)>>; alias x_vce is <<signal .tb.g(0).o.d.iRSP_core.vce : unsigned(7 downto 0)>>;
  alias fn is <<signal .tb.g(0).o.d.iRSP_core.fetchNew : std_logic>>; alias s2 is <<signal .tb.g(0).o.d.iRSP_core.stall2 : std_logic>>; alias s3 is <<signal .tb.g(0).o.d.iRSP_core.stall3 : std_logic>>; alias pc is <<signal .tb.g(0).o.d.iRSP_core.PC : unsigned(11 downto 0)>>;
  alias brk is <<signal .tb.g(0).o.d.iRSP_core.break_out : std_logic>>;
  alias rfw is <<signal .tb.g(0).o.d.iRSP_core.regs_wren_a : std_logic>>; alias rfa is <<signal .tb.g(0).o.d.iRSP_core.regs_address_a : std_logic_vector(4 downto 0)>>; alias rfd is <<signal .tb.g(0).o.d.iRSP_core.regs_data_a : std_logic_vector(31 downto 0)>>;
  alias op is <<signal .tb.g(0).o.d.iRSP_core.opcodeCacheMuxed : unsigned(31 downto 0)>>;
  alias ac0 is <<signal .tb.g(0).o.d.iRSP_core.gVectorUnits(0).iRSP_vector.acc : signed(47 downto 0)>>;
  alias ac1 is <<signal .tb.g(0).o.d.iRSP_core.gVectorUnits(1).iRSP_vector.acc : signed(47 downto 0)>>;
  alias ac2 is <<signal .tb.g(0).o.d.iRSP_core.gVectorUnits(2).iRSP_vector.acc : signed(47 downto 0)>>;
  alias ac3 is <<signal .tb.g(0).o.d.iRSP_core.gVectorUnits(3).iRSP_vector.acc : signed(47 downto 0)>>;
  alias ac4 is <<signal .tb.g(0).o.d.iRSP_core.gVectorUnits(4).iRSP_vector.acc : signed(47 downto 0)>>;
  alias ac5 is <<signal .tb.g(0).o.d.iRSP_core.gVectorUnits(5).iRSP_vector.acc : signed(47 downto 0)>>;
  alias ac6 is <<signal .tb.g(0).o.d.iRSP_core.gVectorUnits(6).iRSP_vector.acc : signed(47 downto 0)>>;
  alias ac7 is <<signal .tb.g(0).o.d.iRSP_core.gVectorUnits(7).iRSP_vector.acc : signed(47 downto 0)>>;
  alias calc is <<signal .tb.g(0).o.d.iRSP_core.exeVectorStartCalc : std_logic>>; alias sm is <<signal .tb.g(0).o.d.iRSP_core.decodeVectorStoreMACHigh : std_logic>>;
  alias p0 is <<signal .tb.g(0).o.d.iRSP_core.gVectorUnits(0).iRSP_vector.VectorValue1 : std_logic_vector(15 downto 0)>>; alias q0 is <<signal .tb.g(0).o.d.iRSP_core.gVectorUnits(0).iRSP_vector.VectorValue2 : std_logic_vector(15 downto 0)>>;
  alias p1 is <<signal .tb.g(0).o.d.iRSP_core.gVectorUnits(1).iRSP_vector.VectorValue1 : std_logic_vector(15 downto 0)>>; alias q1 is <<signal .tb.g(0).o.d.iRSP_core.gVectorUnits(1).iRSP_vector.VectorValue2 : std_logic_vector(15 downto 0)>>;
  alias p2 is <<signal .tb.g(0).o.d.iRSP_core.gVectorUnits(2).iRSP_vector.VectorValue1 : std_logic_vector(15 downto 0)>>; alias q2 is <<signal .tb.g(0).o.d.iRSP_core.gVectorUnits(2).iRSP_vector.VectorValue2 : std_logic_vector(15 downto 0)>>;
  alias p3 is <<signal .tb.g(0).o.d.iRSP_core.gVectorUnits(3).iRSP_vector.VectorValue1 : std_logic_vector(15 downto 0)>>; alias q3 is <<signal .tb.g(0).o.d.iRSP_core.gVectorUnits(3).iRSP_vector.VectorValue2 : std_logic_vector(15 downto 0)>>;
  alias p4 is <<signal .tb.g(0).o.d.iRSP_core.gVectorUnits(4).iRSP_vector.VectorValue1 : std_logic_vector(15 downto 0)>>; alias q4 is <<signal .tb.g(0).o.d.iRSP_core.gVectorUnits(4).iRSP_vector.VectorValue2 : std_logic_vector(15 downto 0)>>;
  alias p5 is <<signal .tb.g(0).o.d.iRSP_core.gVectorUnits(5).iRSP_vector.VectorValue1 : std_logic_vector(15 downto 0)>>; alias q5 is <<signal .tb.g(0).o.d.iRSP_core.gVectorUnits(5).iRSP_vector.VectorValue2 : std_logic_vector(15 downto 0)>>;
  alias p6 is <<signal .tb.g(0).o.d.iRSP_core.gVectorUnits(6).iRSP_vector.VectorValue1 : std_logic_vector(15 downto 0)>>; alias q6 is <<signal .tb.g(0).o.d.iRSP_core.gVectorUnits(6).iRSP_vector.VectorValue2 : std_logic_vector(15 downto 0)>>;
  alias p7 is <<signal .tb.g(0).o.d.iRSP_core.gVectorUnits(7).iRSP_vector.VectorValue1 : std_logic_vector(15 downto 0)>>; alias q7 is <<signal .tb.g(0).o.d.iRSP_core.gVectorUnits(7).iRSP_vector.VectorValue2 : std_logic_vector(15 downto 0)>>;
  alias pcx is <<signal .tb.g(0).o.d.iRSP_core.pcOld1 : unsigned(11 downto 0)>>;
  type tPC is array(0 to 4) of integer;
  variable sr: tR:=(others=>(others=>'0'));
 begin
  wait until rising_edge(clk1);
  if rfw='1' then sr(to_integer(unsigned(rfa))):=unsigned(rfd); end if;
  if DBG and rfw='1' then write(ql,string'("R ")); write(ql,to_integer(unsigned(rfa))); write(ql,string'(" ")); hwrite(ql,rfd); writeline(q,ql); end if;
  if DBG and (we/=x"0000") then write(ql,string'("M ")); hwrite(ql,we); write(ql,string'(" ")); for i in 0 to 15 loop if we(i)='1' then hwrite(ql,da(i)); hwrite(ql,dd(i)); write(ql,string'(" ")); end if; end loop; writeline(q,ql); end if;
  if DBG and calc='1' then write(ql,string'("V ")); hwrite(ql,p0); hwrite(ql,p1); hwrite(ql,p2); hwrite(ql,p3); hwrite(ql,p4); hwrite(ql,p5); hwrite(ql,p6); hwrite(ql,p7); write(ql,string'(" ")); hwrite(ql,q0); hwrite(ql,q1); hwrite(ql,q2); hwrite(ql,q3); hwrite(ql,q4); hwrite(ql,q5); hwrite(ql,q6); hwrite(ql,q7); write(ql,string'(" A")); write(ql,string'(" ")); hwrite(ql,std_logic_vector(ac0)); write(ql,string'(" ")); hwrite(ql,std_logic_vector(ac1)); write(ql,string'(" ")); hwrite(ql,std_logic_vector(ac2)); write(ql,string'(" ")); hwrite(ql,std_logic_vector(ac3)); write(ql,string'(" ")); hwrite(ql,std_logic_vector(ac4)); write(ql,string'(" ")); hwrite(ql,std_logic_vector(ac5)); write(ql,string'(" ")); hwrite(ql,std_logic_vector(ac6)); write(ql,string'(" ")); hwrite(ql,std_logic_vector(ac7));  write(ql,string'(" F ")); hwrite(ql,std_logic_vector(x_vco)); hwrite(ql,std_logic_vector(x_vcc)); hwrite(ql,std_logic_vector(x_vce)); writeline(q,ql); end if;
  if logon then
   if halt='0' then a0:=a0+1;
    if fn='1' and s2='0' and s3='0' and brk='0' then write(ol,string'("I ")); write(ol,to_integer(pc)); write(ol,string'(" ")); hwrite(ol,std_logic_vector(op)); elsif s2='1' and s3='0' then write(ol,string'("S")); else write(ol,string'("C")); end if; writeline(o,ol);
   end if;
   for i in 0 to 15 loop if we(i)='1' then hh:=mix(mix(hh,unsigned(da(i))),resize(unsigned(dd(i)),16)+to_unsigned(i*256,16)); cnt:=cnt+1; end if; end loop;
   if rw='1' or rd2='1' then hq:=mix(hq,rdat); hq:=mix(hq,ra); end if;
  end if;
  if snap='1' then
   write(ol,string'("T ")); write(ol,a0); write(ol,string'(" ")); write(ol,cnt); write(ol,string'(" ")); hwrite(ol,std_logic_vector(hh)); write(ol,string'(" ")); hwrite(ol,std_logic_vector(hq)); write(ol,string'(" pc ")); hwrite(ol,std_logic_vector(spc));
   write(ol,string'(" f ")); hwrite(ol,std_logic_vector(x_vco)); hwrite(ol,std_logic_vector(x_vcc)); hwrite(ol,std_logic_vector(x_vce)); write(ol,string'(" r"));
   for i in 0 to 31 loop write(ol,string'(" ")); hwrite(ol,std_logic_vector(sr(i))); end loop; write(ol,string'(" a"));
   write(ol,string'(" ")); hwrite(ol,std_logic_vector(ac0));
   write(ol,string'(" ")); hwrite(ol,std_logic_vector(ac1));
   write(ol,string'(" ")); hwrite(ol,std_logic_vector(ac2));
   write(ol,string'(" ")); hwrite(ol,std_logic_vector(ac3));
   write(ol,string'(" ")); hwrite(ol,std_logic_vector(ac4));
   write(ol,string'(" ")); hwrite(ol,std_logic_vector(ac5));
   write(ol,string'(" ")); hwrite(ol,std_logic_vector(ac6));
   write(ol,string'(" ")); hwrite(ol,std_logic_vector(ac7));
   writeline(o,ol); a0:=0;
  end if;
 end process;
 mon1: process
  file o: text open write_mode is "out1_"&K&".txt"; file q: text open write_mode is "dbg1_"&K&".txt"; variable ql: line; variable ol: line; variable a0: integer:=0;
  type tR is array(0 to 31) of unsigned(31 downto 0); variable hh,hq: unsigned(31 downto 0):=x"00000000"; variable cnt,na: integer:=0;
  alias halt is <<signal .tb.g(1).w.d.SP_STATUS_halt : std_logic>>; alias spc is <<signal .tb.g(1).w.d.SP_PC : unsigned(11 downto 0)>>;
  alias we is <<signal .tb.g(1).w.d.dmem_128_wren_b : std_logic_vector(15 downto 0)>>;
  alias da is <<signal .tb.g(1).w.d.dmem_128_address_b : work.pRSP.tDMEMarray>>; alias dd is <<signal .tb.g(1).w.d.dmem_128_data_b : work.pRSP.tDMEMarray>>;
  alias rw is <<signal .tb.g(1).w.d.core_reg_RSP_write : std_logic>>; alias rd2 is <<signal .tb.g(1).w.d.RSP_RDP_reg_write : std_logic>>;
  alias ra is <<signal .tb.g(1).w.d.core_reg_addr : unsigned(4 downto 0)>>; alias rdat is <<signal .tb.g(1).w.d.core_reg_dataWrite : unsigned(31 downto 0)>>;
  alias x_vco is <<signal .tb.g(1).w.d.iRSP_core.vco : unsigned(15 downto 0)>>; alias x_vcc is <<signal .tb.g(1).w.d.iRSP_core.vcc : unsigned(15 downto 0)>>; alias x_vce is <<signal .tb.g(1).w.d.iRSP_core.vce : unsigned(7 downto 0)>>;
  alias fn is <<signal .tb.g(1).w.d.iRSP_core.fetchNew : std_logic>>; alias s2 is <<signal .tb.g(1).w.d.iRSP_core.stall2 : std_logic>>; alias s3 is <<signal .tb.g(1).w.d.iRSP_core.stall3 : std_logic>>; alias pc is <<signal .tb.g(1).w.d.iRSP_core.PC : unsigned(11 downto 0)>>;
  alias brk is <<signal .tb.g(1).w.d.iRSP_core.break_out : std_logic>>;
  alias rfw is <<signal .tb.g(1).w.d.iRSP_core.regs_wren_a : std_logic>>; alias rfa is <<signal .tb.g(1).w.d.iRSP_core.regs_address_a : std_logic_vector(4 downto 0)>>; alias rfd is <<signal .tb.g(1).w.d.iRSP_core.regs_data_a : std_logic_vector(31 downto 0)>>;
  alias ac0 is <<signal .tb.g(1).w.d.iRSP_core.gVectorUnits(0).iRSP_vector.acc : signed(47 downto 0)>>;
  alias ac1 is <<signal .tb.g(1).w.d.iRSP_core.gVectorUnits(1).iRSP_vector.acc : signed(47 downto 0)>>;
  alias ac2 is <<signal .tb.g(1).w.d.iRSP_core.gVectorUnits(2).iRSP_vector.acc : signed(47 downto 0)>>;
  alias ac3 is <<signal .tb.g(1).w.d.iRSP_core.gVectorUnits(3).iRSP_vector.acc : signed(47 downto 0)>>;
  alias ac4 is <<signal .tb.g(1).w.d.iRSP_core.gVectorUnits(4).iRSP_vector.acc : signed(47 downto 0)>>;
  alias ac5 is <<signal .tb.g(1).w.d.iRSP_core.gVectorUnits(5).iRSP_vector.acc : signed(47 downto 0)>>;
  alias ac6 is <<signal .tb.g(1).w.d.iRSP_core.gVectorUnits(6).iRSP_vector.acc : signed(47 downto 0)>>;
  alias ac7 is <<signal .tb.g(1).w.d.iRSP_core.gVectorUnits(7).iRSP_vector.acc : signed(47 downto 0)>>;
  alias calc is <<signal .tb.g(1).w.d.iRSP_core.exeVectorStartCalc : std_logic>>; alias sm is <<signal .tb.g(1).w.d.iRSP_core.decodeVectorStoreMACHigh : std_logic>>;
  alias p0 is <<signal .tb.g(1).w.d.iRSP_core.gVectorUnits(0).iRSP_vector.VectorValue1 : std_logic_vector(15 downto 0)>>; alias q0 is <<signal .tb.g(1).w.d.iRSP_core.gVectorUnits(0).iRSP_vector.VectorValue2 : std_logic_vector(15 downto 0)>>;
  alias p1 is <<signal .tb.g(1).w.d.iRSP_core.gVectorUnits(1).iRSP_vector.VectorValue1 : std_logic_vector(15 downto 0)>>; alias q1 is <<signal .tb.g(1).w.d.iRSP_core.gVectorUnits(1).iRSP_vector.VectorValue2 : std_logic_vector(15 downto 0)>>;
  alias p2 is <<signal .tb.g(1).w.d.iRSP_core.gVectorUnits(2).iRSP_vector.VectorValue1 : std_logic_vector(15 downto 0)>>; alias q2 is <<signal .tb.g(1).w.d.iRSP_core.gVectorUnits(2).iRSP_vector.VectorValue2 : std_logic_vector(15 downto 0)>>;
  alias p3 is <<signal .tb.g(1).w.d.iRSP_core.gVectorUnits(3).iRSP_vector.VectorValue1 : std_logic_vector(15 downto 0)>>; alias q3 is <<signal .tb.g(1).w.d.iRSP_core.gVectorUnits(3).iRSP_vector.VectorValue2 : std_logic_vector(15 downto 0)>>;
  alias p4 is <<signal .tb.g(1).w.d.iRSP_core.gVectorUnits(4).iRSP_vector.VectorValue1 : std_logic_vector(15 downto 0)>>; alias q4 is <<signal .tb.g(1).w.d.iRSP_core.gVectorUnits(4).iRSP_vector.VectorValue2 : std_logic_vector(15 downto 0)>>;
  alias p5 is <<signal .tb.g(1).w.d.iRSP_core.gVectorUnits(5).iRSP_vector.VectorValue1 : std_logic_vector(15 downto 0)>>; alias q5 is <<signal .tb.g(1).w.d.iRSP_core.gVectorUnits(5).iRSP_vector.VectorValue2 : std_logic_vector(15 downto 0)>>;
  alias p6 is <<signal .tb.g(1).w.d.iRSP_core.gVectorUnits(6).iRSP_vector.VectorValue1 : std_logic_vector(15 downto 0)>>; alias q6 is <<signal .tb.g(1).w.d.iRSP_core.gVectorUnits(6).iRSP_vector.VectorValue2 : std_logic_vector(15 downto 0)>>;
  alias p7 is <<signal .tb.g(1).w.d.iRSP_core.gVectorUnits(7).iRSP_vector.VectorValue1 : std_logic_vector(15 downto 0)>>; alias q7 is <<signal .tb.g(1).w.d.iRSP_core.gVectorUnits(7).iRSP_vector.VectorValue2 : std_logic_vector(15 downto 0)>>;
  alias pcx is <<signal .tb.g(1).w.d.iRSP_core.pcOld1 : unsigned(11 downto 0)>>;
  type tPC is array(0 to 4) of integer;
  alias op is <<signal .tb.g(1).w.d.iRSP_core.opcodeSU : unsigned(31 downto 0)>>; alias opv is <<signal .tb.g(1).w.d.iRSP_core.opcodeVU : unsigned(31 downto 0)>>; alias isu is <<signal .tb.g(1).w.d.iRSP_core.issueSU : std_logic>>; alias ivu is <<signal .tb.g(1).w.d.iRSP_core.issueVU : std_logic>>;
  variable sr: tR:=(others=>(others=>'0'));
 begin
  wait until rising_edge(clk1);
  if rfw='1' then sr(to_integer(unsigned(rfa))):=unsigned(rfd); end if;
  if DBG and rfw='1' then write(ql,string'("R ")); write(ql,to_integer(unsigned(rfa))); write(ql,string'(" ")); hwrite(ql,rfd); writeline(q,ql); end if;
  if DBG and (we/=x"0000") then write(ql,string'("M ")); hwrite(ql,we); write(ql,string'(" ")); for i in 0 to 15 loop if we(i)='1' then hwrite(ql,da(i)); hwrite(ql,dd(i)); write(ql,string'(" ")); end if; end loop; writeline(q,ql); end if;
  if DBG and calc='1' then write(ql,string'("V ")); hwrite(ql,p0); hwrite(ql,p1); hwrite(ql,p2); hwrite(ql,p3); hwrite(ql,p4); hwrite(ql,p5); hwrite(ql,p6); hwrite(ql,p7); write(ql,string'(" ")); hwrite(ql,q0); hwrite(ql,q1); hwrite(ql,q2); hwrite(ql,q3); hwrite(ql,q4); hwrite(ql,q5); hwrite(ql,q6); hwrite(ql,q7); write(ql,string'(" A")); write(ql,string'(" ")); hwrite(ql,std_logic_vector(ac0)); write(ql,string'(" ")); hwrite(ql,std_logic_vector(ac1)); write(ql,string'(" ")); hwrite(ql,std_logic_vector(ac2)); write(ql,string'(" ")); hwrite(ql,std_logic_vector(ac3)); write(ql,string'(" ")); hwrite(ql,std_logic_vector(ac4)); write(ql,string'(" ")); hwrite(ql,std_logic_vector(ac5)); write(ql,string'(" ")); hwrite(ql,std_logic_vector(ac6)); write(ql,string'(" ")); hwrite(ql,std_logic_vector(ac7));  write(ql,string'(" F ")); hwrite(ql,std_logic_vector(x_vco)); hwrite(ql,std_logic_vector(x_vcc)); hwrite(ql,std_logic_vector(x_vce)); writeline(q,ql); end if;
  if logon then
   if halt='0' then a0:=a0+1;
    if DBG then if fn='1' and s2='0' and s3='0' and brk='0' then write(ol,string'("I ")); write(ol,to_integer(pc)); if isu='1' then write(ol,string'(" S ")); hwrite(ol,std_logic_vector(op)); end if; if ivu='1' then write(ol,string'(" V ")); hwrite(ol,std_logic_vector(opv)); end if; elsif s2='1' and s3='0' then write(ol,string'("S")); else write(ol,string'("C")); end if; writeline(o,ol); end if;
   end if;
   for i in 0 to 15 loop if we(i)='1' then hh:=mix(mix(hh,unsigned(da(i))),resize(unsigned(dd(i)),16)+to_unsigned(i*256,16)); cnt:=cnt+1; end if; end loop;
   if rw='1' or rd2='1' then hq:=mix(hq,rdat); hq:=mix(hq,ra); end if;
  end if;
  if snap='1' then
   write(ol,string'("T ")); write(ol,a0); write(ol,string'(" ")); write(ol,cnt); write(ol,string'(" ")); hwrite(ol,std_logic_vector(hh)); write(ol,string'(" ")); hwrite(ol,std_logic_vector(hq)); write(ol,string'(" pc ")); hwrite(ol,std_logic_vector(spc));
   write(ol,string'(" f ")); hwrite(ol,std_logic_vector(x_vco)); hwrite(ol,std_logic_vector(x_vcc)); hwrite(ol,std_logic_vector(x_vce)); write(ol,string'(" r"));
   for i in 0 to 31 loop write(ol,string'(" ")); hwrite(ol,std_logic_vector(sr(i))); end loop; write(ol,string'(" a"));
   write(ol,string'(" ")); hwrite(ol,std_logic_vector(ac0));
   write(ol,string'(" ")); hwrite(ol,std_logic_vector(ac1));
   write(ol,string'(" ")); hwrite(ol,std_logic_vector(ac2));
   write(ol,string'(" ")); hwrite(ol,std_logic_vector(ac3));
   write(ol,string'(" ")); hwrite(ol,std_logic_vector(ac4));
   write(ol,string'(" ")); hwrite(ol,std_logic_vector(ac5));
   write(ol,string'(" ")); hwrite(ol,std_logic_vector(ac6));
   write(ol,string'(" ")); hwrite(ol,std_logic_vector(ac7));
   writeline(o,ol); a0:=0;
  end if;
 end process;

 process
  file f: text open read_mode is "prog"&K&".txt"; variable l: line; variable n,st: integer; variable w: std_logic_vector(63 downto 0); variable g: integer;
  procedure tick(c:integer:=1) is begin for i in 1 to c loop wait until rising_edge(clk1); end loop; end;
  procedure bus_wr(a:unsigned(19 downto 0); d:std_logic_vector(31 downto 0)) is begin ba<=a; bd<=d; bw<='1'; tick; bw<='0'; tick(5); end;
  alias h0 is <<signal .tb.g(0).o.d.SP_STATUS_halt : std_logic>>; alias h1 is <<signal .tb.g(1).w.d.SP_STATUS_halt : std_logic>>;
 begin
  tick(4); rst<='1'; tick(4); rst<='0'; tick(4);
  for i in 0 to 511 loop sm<='1'; sa<=to_unsigned(i,9); sd<=std_logic_vector(to_unsigned(i*7919+13,32) xor x"5A17C3E9") & std_logic_vector(to_unsigned(i*104729+77,32) xor x"91F03B62"); tick; end loop; sm<='0'; tick(2);
  while not endfile(f) loop
   ce<='0'; tick(3);
   readline(f,l); read(l,n); read(l,st);
   for i in 0 to n/2-1 loop readline(f,l); hread(l,w); si<='1'; sa<=to_unsigned(i,9);
     sd<=w; tick; end loop; si<='0'; tick(2);
   for i in 32 to 63 loop readline(f,l); hread(l,w); sr<='1'; sa<=to_unsigned(i,9); sd<=w; tick; end loop;
   for i in 256 to 511 loop readline(f,l); hread(l,w); sr<='1'; sa<=to_unsigned(i,9); sd<=w; tick; end loop; sr<='0'; tick(3);
   ce<='1'; tick(3);
   -- last pair of instructions once more over the bus
   readline(f,l); hread(l,w); bus_wr(to_unsigned(16#1000#+n*4-8,20),w(63 downto 32)); bus_wr(to_unsigned(16#1000#+n*4-4,20),w(31 downto 0));
   bus_wr(x"80000",std_logic_vector(to_unsigned(st,32))); logon<=true; bus_wr(x"40010",x"00000005");
   g:=0; while h0='0' or h1='0' loop tick; g:=g+1; assert g<30000 report "hang" severity failure; end loop;
   tick(8); logon<=false; snap<='1'; tick; snap<='0'; tick(2);
  end loop; report "TB done"; done<=true; wait;
 end process;
end;
