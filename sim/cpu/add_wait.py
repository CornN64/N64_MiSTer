# makes the reference CPU for the lockstep test: adds only the operand wait cycle (stall2) to a cpu.vhd without it. usage: add_wait.py <in> <out>
import sys
s = open(sys.argv[1], newline='').read(); nl = '\r\n' if '\r\n' in s else '\n'; s = s.replace('\r\n', '\n')
def rep(a, b):
    global s
    assert s.count(a) == 1, (s.count(a), a)
    s = s.replace(a, b)
# instructions that need registered operands
rep("""   process (opcodeCacheMuxed, fpuRegMode, decOP)
   begin
      decFPUSource1""", """   waitproc : process (all)
      variable w1, w2 : std_logic;
      variable f, o : integer;
   begin
      f := to_integer(decFunct); o := to_integer(decOP); w1 := '0'; w2 := '0';
      if o = 0 then
         if f = 0 or f = 2 or f = 3 or f >= 16#38# then w2 := '1'; end if;
         if f = 8 or f = 9 or f = 16#11# or f = 16#13# then w1 := '1'; end if;
         if f = 4 or f = 6 or f = 7 or f = 16#14# or f = 16#16# or f = 16#17# or (f >= 16#18# and f <= 16#1F#) or f = 16#20# or f = 16#22# or f = 16#2C# or f = 16#2E# or (f >= 16#30# and f <= 16#37#) then w1 := '1'; w2 := '1'; end if;
      end if;
      if o = 1 or o = 6 or o = 7 or o = 8 or (o >= 16#16# and o <= 16#18#) or o = 16#1A# or o = 16#1B# or o >= 32 then w1 := '1'; end if;
      if o = 4 or o = 5 or o = 16#14# or o = 16#15# then w1 := '1'; w2 := '1'; end if;
      if o = 16#11# then w2 := '1'; end if;
      decWait <= '0';
      if decodeResultWriteEnable = '1' or (decodeMemReadEnable = '1' and decodeCOP1ReadEnable = '0') then
         if w1 = '1' and decSource1 > 0 and decodeTarget = decSource1 then decWait <= '1'; end if;
         if w2 = '1' and decSource2 > 0 and decodeTarget = decSource2 then decWait <= '1'; end if;
      end if;
   end process;

   process (opcodeCacheMuxed, fpuRegMode, decOP)
   begin
      decFPUSource1""")
rep("   signal stall2                       : std_logic := '0';\n", "   signal stall2                       : std_logic := '0';\n   signal decWait                      : std_logic;\n")
rep("                  decodeNew        <= '1'; \n", "                  decodeNew        <= '1'; \n                  stall2           <= decWait;\n")
rep("               -- operand forwarding in stall\n", "               if (stall3 = '0' and stall4 = '0') then stall2 <= '0'; end if;\n               -- operand forwarding in stall\n")
rep('''if (stall = "00100") then''', '''if (stall = "00100" or stall = "00110") then''')
rep("(stall(2) and (not executeStallFromMEM)) & stall(1 downto 0);", "(stall(2) and (not executeStallFromMEM)) & (stall(1) and not (stall(2) and executeStallFromMEM)) & stall(0);")
open(sys.argv[2], 'w', newline='').write(s.replace('\n', nl))
