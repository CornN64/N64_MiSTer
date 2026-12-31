library IEEE;
use IEEE.std_logic_1164.all;  
use IEEE.numeric_std.all;     

package pRSP is

   -- instruction properties for issue, stored together with the instruction in IMEM
   type tRSPclass is record
      isVU     : std_logic;                     -- vector unit instruction, all others are executed by scalar unit
      isBranch : std_logic;
      alone    : std_logic;                     -- never issued together with another instruction
      vecUse   : std_logic;                     -- scalar unit instruction reads or writes vector register
      vecWrite : std_logic;                     -- scalar unit instruction writes vector register
      vecGroup : std_logic;                     -- LTV/STV: vector register is group of 8 registers
      flags    : std_logic_vector(2 downto 0);  -- used VCE, VCC, VCO
   end record;
   
   constant RSPCLASSBITS : integer := 8;
   
   function RSPclassEncode(op : unsigned(31 downto 0)) return std_logic_vector;
   function RSPclassDecode(bits : std_logic_vector(RSPCLASSBITS - 1 downto 0)) return tRSPclass;

   type tDMEMarray is array(0 to 15) of std_logic_vector(7 downto 0);

   type VECTOR_CALCTYPE is
   (
      VCALC_VMULF,
      VCALC_VMULU,
      VCALC_VRNDP,
      VCALC_VMULQ,
      VCALC_VMUDL,
      VCALC_VMUDM,
      VCALC_VMUDN,
      VCALC_VMUDH,
      VCALC_VMACF,
      VCALC_VMACU,
      VCALC_VRNDN,
      VCALC_VMACQ,
      VCALC_VMADL,
      VCALC_VMADM,
      VCALC_VMADN,
      VCALC_VMADH,
      VCALC_VADD,
      VCALC_VSUB,
      VCALC_VADDC,
      VCALC_VSUBC,
      VCALC_VABS,
      VCALC_VSAR,
      VCALC_VLT,
      VCALC_VEQ,
      VCALC_VNE,
      VCALC_VGE,
      VCALC_VCL,
      VCALC_VCH,
      VCALC_VCR,
      VCALC_VMRG,
      VCALC_VAND,
      VCALC_VNAND,
      VCALC_VOR,
      VCALC_VNOR,
      VCALC_VXOR,
      VCALC_VNXOR,
      VCALC_VRCP,
      VCALC_VRCPL,
      VCALC_VRCPH,
      VCALC_VMOV,
      VCALC_VSRQ,
      VCALC_VSRQL,
      VCALC_VRSQH,
      VCALC_VZERO,
      VCALC_VNOP
   );
   
   type toutputSelect is
   (
      OUTPUT_ZERO,
      OUTPUT_ACCL,
      OUTPUT_ACCM,
      OUTPUT_ACCH,
      CLAMP_SIGNED,
      CLAMP_UNSIGNED,
      CLAMP_VMACU,
      CLAMP_MPEG,
      CLAMP_RND,
      CLAMP_ADDSUB
   );

end package;

package body pRSP is

   -- bit 0    : VU instruction
   -- bit 1    : branch
   -- bit 2    : issue alone
   -- bit 3    : SU instruction using vector register: bit 4 = write, bit 5 = group
   -- bits 7..5: without bit 3: used flags
   function RSPclassEncode(op : unsigned(31 downto 0)) return std_logic_vector is
      variable bits  : std_logic_vector(RSPCLASSBITS - 1 downto 0);
      variable major : integer range 0 to 63;
      variable funct : integer range 0 to 63;
   begin
      bits  := (others => '0');
      major := to_integer(op(31 downto 26));
      funct := to_integer(op(5 downto 0));
   
      case (major) is
      
         when 16#00# =>
            if (funct = 16#08# or funct = 16#09#) then bits(1) := '1'; end if; -- JR, JALR
            if (funct = 16#0D#)                   then bits(2) := '1'; end if; -- BREAK: RSP halts in next cycle, so nothing else can be in flight
            
         when 16#01# to 16#07# => bits(1) := '1';
         
         when 16#10# => 
            if (op(25 downto 21) = 4) then bits(2) := '1'; end if; -- MTC0: can halt RSP, same as BREAK
            
         when 16#12# =>
            if (op(25) = '1') then
               bits(0) := '1';
               case (funct) is
                  when 16#10# | 16#11# | 16#14# | 16#15# => bits(7 downto 5) := "001"; -- VADD, VSUB, VADDC, VSUBC
                  when 16#20# to 16#23#                  => bits(7 downto 5) := "011"; -- VLT, VEQ, VNE, VGE
                  when 16#24# to 16#26#                  => bits(7 downto 5) := "111"; -- VCL, VCH, VCR
                  when 16#27#                            => bits(7 downto 5) := "011"; -- VMRG, clears VCO
                  when others                            => null;
               end case;
            else
               case (op(24 downto 21)) is
                  when x"0" => bits(3) := '1';                 -- MFC2
                  when x"4" => bits(3) := '1'; bits(4) := '1'; -- MTC2
                  when x"2" | x"6" =>                          -- CFC2, CTC2
                     case (op(12 downto 11)) is
                        when "00"   => bits(7 downto 5) := "001";
                        when "01"   => bits(7 downto 5) := "010";
                        when others => bits(7 downto 5) := "100";
                     end case;
                  when others => null;
               end case;
            end if;
            
         when 16#32# => -- LWC2
            bits(3) := '1';
            bits(4) := '1';
            if (op(15 downto 11) = 16#0B#) then bits(5) := '1'; end if;
            
         when 16#3A# => -- SWC2
            bits(3) := '1';
            if (op(15 downto 11) = 16#0B#) then bits(5) := '1'; end if;
            
         when others => null;
         
      end case;
      
      return bits;
   end function;
   
   function RSPclassDecode(bits : std_logic_vector(RSPCLASSBITS - 1 downto 0)) return tRSPclass is
      variable c : tRSPclass;
   begin
      c.isVU     := bits(0);
      c.isBranch := bits(1);
      c.alone    := bits(2);
      c.vecUse   := bits(3);
      c.vecWrite := bits(3) and bits(4);
      c.vecGroup := bits(3) and bits(5);
      c.flags    := bits(7 downto 5);
      if (bits(3) = '1') then
         c.flags := "000";
      end if;
      return c;
   end function;

end package body;
