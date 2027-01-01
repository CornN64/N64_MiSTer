library IEEE;
use IEEE.std_logic_1164.all;  
use IEEE.numeric_std.all;   

library mem;
use work.pFunctions.all;
use work.pRSP.all;

entity RSP_vector is
   generic 
   (
      V_INDEX : integer range 0 to 7
   );
   port 
   (
      clk1x                 : in  std_logic;
      
      CalcNew               : in  std_logic;
      CalcSign1             : in  std_logic;
      CalcSign2             : in  std_logic;
      VectorValue1          : in  std_logic_vector(15 downto 0);
      VectorValue2          : in  std_logic_vector(15 downto 0);
      destElement           : in  unsigned(2 downto 0);
      
      -- multiply and accumulate
      MulValue1             : in  signed(16 downto 0);
      MulValue2             : in  signed(17 downto 0);
      MulHigh               : in  std_logic;                     -- result shifted left by 16
      MulLow                : in  std_logic;                     -- result shifted right by 16
      MulAcc                : in  std_logic;                     -- accumulate
      MulRound              : in  std_logic;                     -- VMULF, VMULU
      MulVMULQ              : in  std_logic;
      MulVMACQ              : in  std_logic;
      MulVRND               : in  std_logic;                     -- VRNDP, VRNDN
      MulVRNDN              : in  std_logic;
      rdBit0                : in  std_logic;
      storeMACHigh          : in  std_logic;
      
      -- other calculations
      AddMode               : in  std_logic_vector(1 downto 0);  -- 00 = add, 01 = sub, 10 = VCL: depends on VCO, 11 = VCH/VCR: depends on signs
      AddCarry              : in  std_logic;                     -- use VCO as carry, for AddMode 11: add one's complement(VCR)
      AddFlags              : in  std_logic;                     -- VADDC, VSUBC: result to VCO
      CalcSub               : in  std_logic;                     -- VSUBC
      CalcCompare           : in  std_logic;                     -- VLT, VEQ, VNE, VGE
      CompareEqual          : in  std_logic;                     -- VEQ, VNE
      CompareInvert         : in  std_logic;                     -- VNE, VGE
      CalcClip              : in  std_logic;                     -- VCL, VCH, VCR
      CalcVCL               : in  std_logic;
      CalcVCH               : in  std_logic;
      CalcVMRG              : in  std_logic;
      CalcVABS              : in  std_logic;
      CalcSingle            : in  std_logic;                     -- writes only one element
      LogicTable            : in  std_logic_vector(3 downto 0);  -- result for each combination of both operand bits
      AccLowSelect          : in  std_logic_vector(1 downto 0);  -- 00 = mac, 01 = add/sub, 10 = logic/negate
      AccLowWrite           : in  std_logic;
      writeVCO              : in  std_logic;
      
      -- output, one clock cycle later
      OutSelect             : in  std_logic_vector(1 downto 0);  -- 00 = low, 01 = mid, 10 = high, 11 = mpeg
      OutZero               : in  std_logic;
      OutSigned             : in  std_logic;                     -- clamp to signed value
      OutClampMac           : in  std_logic;
      OutClampAdd           : in  std_logic;
      OutClampVMACU         : in  std_logic;
      OutClampMPEG          : in  std_logic;
      
      set_vco               : in  std_logic;
      set_vcc               : in  std_logic;
      set_vce               : in  std_logic;
      vco_in_lo             : in  std_logic;
      vco_in_hi             : in  std_logic;
      vcc_in_lo             : in  std_logic;
      vcc_in_hi             : in  std_logic;
      vce_in                : in  std_logic;
      
      -- synthesis translate_off
      export_accu           : out unsigned(47 downto 0) := (others => '0');
      export_vco_lo         : out std_logic := '0';
      export_vco_hi         : out std_logic := '0';
      export_vcc_lo         : out std_logic := '0';
      export_vcc_hi         : out std_logic := '0';
      export_vce            : out std_logic := '0';
      -- synthesis translate_on
      
      writebackEna          : out std_logic := '0';
      writebackData         : out std_logic_vector(15 downto 0) := (others => '0');
      
      flag_vco_lo           : out std_logic;
      flag_vco_hi           : out std_logic;
      flag_vcc_lo           : out std_logic;
      flag_vcc_hi           : out std_logic;
      flag_vce              : out std_logic
   );
end entity;

architecture arch of RSP_vector is
          
   -- stage 3   
   signal value_in1       : signed(16 downto 0);
   signal value_in2       : signed(16 downto 0);
   
   signal add_sub         : std_logic;
   signal add_carryIn     : std_logic;
   signal add_value2      : signed(16 downto 0);
   signal add_sum         : signed(17 downto 0);
   signal add_result      : signed(16 downto 0);
   signal add_zero        : std_logic;
   signal add_ones        : std_logic;
   signal neg_carryIn     : std_logic;
   signal neg_sum         : signed(17 downto 0);
   signal neg_result      : signed(16 downto 0);
   
   signal compareTrue     : std_logic;
   signal clipTrue        : std_logic;
   signal pickValue1      : std_logic;
   signal value1Zero      : std_logic;
   signal selectNegate    : std_logic;
   signal logicMux        : std_logic_vector(3 downto 0);
   signal logic_result    : std_logic_vector(15 downto 0);
   
   signal mul_result      : signed(34 downto 0);
   signal mul_sign32      : signed(63 downto 0);
   signal mulAddValue     : signed(47 downto 0);
   signal mulSelect       : std_logic_vector(1 downto 0);
   signal mulShifted      : signed(47 downto 0);
   signal mpegPositive    : std_logic;
   signal mpegNegative    : std_logic;
   signal mac_result      : signed(47 downto 0);
   
   -- regs
   signal acc             : signed(47 downto 0) := (others => '0');
   alias acc_h              is acc(47 downto 32);
   alias acc_m              is acc(31 downto 16);
   alias acc_l              is acc(15 downto  0);
   
   signal vco_lo          : std_logic := '0';
   signal vco_hi          : std_logic := '0';
   signal vcc_lo          : std_logic := '0';
   signal vcc_hi          : std_logic := '0';
   signal vce             : std_logic := '0';
   
   signal add_sign        : std_logic := '0';
   
   -- stage 4 
   signal acc_anyOne      : std_logic;
   signal acc_allOnes     : std_logic;
   signal outValue        : std_logic_vector(15 downto 0);
   signal clampPos        : std_logic;
   signal clampNeg        : std_logic;
  
   -- synthesis translate_off
   signal acc_1           : signed(47 downto 0) := (others => '0');
   signal vco_lo_1        : std_logic := '0';
   signal vco_hi_1        : std_logic := '0';
   signal vcc_lo_1        : std_logic := '0';
   signal vcc_hi_1        : std_logic := '0';
   signal vce_1           : std_logic := '0';
   -- synthesis translate_on
   
begin 

   flag_vco_lo <= vco_lo;
   flag_vco_hi <= vco_hi;
   flag_vcc_lo <= vcc_lo;
   flag_vcc_hi <= vcc_hi;
   flag_vce    <= vce;   
   
--##############################################################
--############################### stage 3
--##############################################################
   
   -- signed/unsigned
   value_in1 <= resize(signed(VectorValue1), 17) when (CalcSign1 = '1') else '0' & signed(VectorValue1);
   value_in2 <= resize(signed(VectorValue2), 17) when (CalcSign2 = '1') else '0' & signed(VectorValue2);
   
   -- a single adder for add and sub, VCL/VCH/VCR only need one of them
   add_sub     <= '0'                                       when (AddMode = "00") else
                  '1'                                       when (AddMode = "01") else
                  not vco_lo                                when (AddMode = "10") else
                  not (VectorValue1(15) xor VectorValue2(15));
   
   add_carryIn <= '1'                 when (AddMode = "11" and AddCarry = '1') else -- VCR
                  add_sub xor vco_lo  when (AddCarry = '1') else
                  add_sub;
   
   add_value2  <= value_in2 xor (0 to 16 => add_sub);
   add_sum     <= (value_in1 & '1') + (add_value2 & add_carryIn);
   add_result  <= add_sum(17 downto 1);
   
   add_zero    <= '1' when (add_result(15 downto 0) = 0) else '0';
   add_ones    <= '1' when (add_result(15 downto 0) = x"FFFF") else '0';
   
   -- negated value, one's complement for VCR
   neg_carryIn <= not AddCarry;
   neg_sum     <= ((not resize(signed(VectorValue2), 17)) & '1') + (16x"0" & neg_carryIn);
   neg_result  <= neg_sum(17 downto 1);
   
   -- compares
   compareTrue <= CompareInvert xor (add_zero and (not vco_hi)) when (CompareEqual = '1') else
                  CompareInvert xor (add_result(16) or (add_zero and vco_lo and vco_hi));
   
   process (all)
   begin
      if (CalcVCL = '1' and vco_hi = '1') then
         if (add_sub = '1') then clipTrue <= vcc_hi; else clipTrue <= vcc_lo; end if;
      elsif (add_sub = '1') then
         clipTrue <= not add_result(16);
      elsif (CalcVCL = '1') then
         if (vce = '1') then
            clipTrue <= add_zero or (not add_result(16));
         else
            clipTrue <= add_zero and (not add_result(16));
         end if;
      else
         clipTrue <= add_zero or add_result(16);
      end if;
   end process;
   
   -- selection between operand 1, operand 2 and logical operations
   pickValue1   <= (CalcCompare and compareTrue) or (CalcClip and (not clipTrue)) or (CalcVMRG and vcc_lo);
   value1Zero   <= '1' when (unsigned(VectorValue1) = 0) else '0';
   selectNegate <= (CalcClip and clipTrue and (not add_sub)) or (CalcVABS and VectorValue1(15));
   
   process (all)
   begin
      logicMux <= LogicTable;
      if (CalcCompare = '1' or CalcClip = '1' or CalcVMRG = '1') then
         logicMux(2) <= pickValue1;
         logicMux(1) <= not pickValue1;
      end if;
      if (CalcVABS = '1') then
         logicMux(1) <= not value1Zero;
      end if;
      
      for i in 0 to 15 loop
         logic_result(i) <= logicMux(to_integer(unsigned'(VectorValue1(i) & VectorValue2(i))));
      end loop;
   end process;
   
   -- mul
   mul_result   <= MulValue1 * MulValue2;
   
   mulAddValue(47 downto 21) <= acc(47 downto 21) and (0 to 26 => MulAcc);
   mulAddValue(20 downto 16) <= (acc(20 downto 16) and (0 to 4 => MulAcc)) or (0 to 4 => (MulVMULQ and mul_result(34)));
   mulAddValue(15)           <= (acc(15) and MulAcc) or MulRound;
   mulAddValue(14 downto  0) <= acc(14 downto 0) and (0 to 14 => MulAcc);
   
   mulSelect    <= "00" when (MulVMACQ = '1') else
                   "00" when (MulVRND = '1' and acc(47) /= MulVRNDN) else
                   "11" when (MulVRND = '1' and rdBit0 = '1') else
                   "11" when (MulHigh = '1') else
                   "10" when (MulLow = '1') else
                   "01";
   
   -- VMACQ: +-0x200000 when bit 21 isn't set
   mpegPositive <= MulVMACQ and (not acc(21)) and acc(47);
   mpegNegative <= '1' when (MulVMACQ = '1' and acc(21) = '0' and acc(47) = '0' and (acc_anyOne = '1' or acc(31 downto 22) /= 0)) else '0';
   
   mul_sign32   <= resize(mul_result, 64);
   
   process (all)
   begin
      for i in 0 to 47 loop
         case (mulSelect) is
            when "01"   => mulShifted(i) <= mul_sign32(i);
            when "10"   => mulShifted(i) <= mul_sign32(i + 16);
            when "11"   => if (i > 15) then mulShifted(i) <= mul_result(i - 16); else mulShifted(i) <= '0'; end if;
            when others => 
               mulShifted(i) <= '0';
               if (i = 21) then mulShifted(i) <= mpegPositive or mpegNegative; end if;
               if (i > 21) then mulShifted(i) <= mpegNegative;                 end if;
         end case;
      end loop;
   end process;
                   
   mac_result   <= mulShifted + mulAddValue;
   
   process (clk1x)
   begin
      if (rising_edge(clk1x)) then
      
         writebackEna <= '0';
         
         if (set_vco = '1') then
            vco_lo <= vco_in_lo;
            vco_hi <= vco_in_hi;
         end if;
         
         if (set_vcc = '1') then
            vcc_lo <= vcc_in_lo;
            vcc_hi <= vcc_in_hi;
         end if;
         
         if (set_vce = '1') then
            vce <= vce_in;
         end if; 
         
         -- sign of the result for clamping
         add_sign <= add_result(16);
         if (CalcVABS = '1') then
            if (VectorValue1(15) = '1') then
               add_sign <= neg_result(16);
            else
               add_sign <= VectorValue2(15) and (not value1Zero);
            end if;
         end if;
      
         if (CalcNew = '1') then
         
            writebackEna <= '1';
            if (CalcSingle = '1' and destElement /= V_INDEX) then
               writebackEna <= '0';
            end if;
            
            if (storeMACHigh = '1') then
               acc(47 downto 16) <= mac_result(47 downto 16);
            end if;
            
            if (AccLowWrite = '1') then
               if (AccLowSelect = "00") then
                  acc(15 downto 0) <= mac_result(15 downto 0);
               elsif (AccLowSelect(0) = '1') then
                  acc(15 downto 0) <= add_result(15 downto 0);
               elsif (selectNegate = '1') then
                  acc(15 downto 0) <= neg_result(15 downto 0);
               else
                  acc(15 downto 0) <= signed(logic_result);
               end if;
            end if;
            
            if (writeVCO = '1') then
               vco_lo <= (AddFlags and add_result(16)) or (CalcVCH and (not add_sub));
               vco_hi <= (CalcSub or (CalcVCH and (add_sub or (not add_ones)))) and (not add_zero);
            end if;
            
            if (CalcCompare = '1') then
               vcc_lo <= compareTrue;
               vcc_hi <= '0';
            end if;
            
            if (CalcClip = '1') then
               if (add_sub = '0') then
                  vcc_lo <= clipTrue;
                  if (CalcVCL = '0') then vcc_hi <= VectorValue2(15); end if;
               else
                  vcc_hi <= clipTrue;
                  if (CalcVCL = '0') then vcc_lo <= VectorValue2(15); end if;
               end if;
               vce <= CalcVCH and (not add_sub) and add_ones;
            end if;
         
         end if;
         
      end if; -- clock
   end process;
   
   
--##############################################################
--############################### stage 4
--##############################################################
   
   acc_anyOne  <= '1' when (acc(46 downto 32) /= 0) else '0';
   acc_allOnes <= '1' when (acc(46 downto 32) = 15x"7FFF") else '0';
   
   clampPos <= (OutClampMac and (not acc(47)) and (acc_anyOne or (acc(31) and (not OutClampMPEG)))) or
               (OutClampAdd and (not add_sign) and acc(15));
   
   clampNeg <= (OutClampMac and acc(47) and (OutClampVMACU or (not acc_allOnes) or ((not acc(31)) and (not OutClampMPEG)))) or
               (OutClampAdd and add_sign and (not acc(15))) or
               OutZero;
   
   with OutSelect select outValue <=
      std_logic_vector(acc_l)                       when "00",
      std_logic_vector(acc_m)                       when "01",
      std_logic_vector(acc_h)                       when "10",
      std_logic_vector(acc(32 downto 21)) & x"0"    when others;
   
   writebackData(15)           <= (not OutSigned) when (clampPos = '1') else OutSigned when (clampNeg = '1') else outValue(15);
   writebackData(14 downto 4)  <= (outValue(14 downto 4) or (0 to 10 => clampPos)) and (0 to 10 => (not clampNeg));
   writebackData( 3 downto 0)  <= (outValue( 3 downto 0) or (0 to 3 => (clampPos and (not OutClampMPEG)))) and (0 to 3 => (not clampNeg));
   
--##############################################################
--############################### export
--############################################################## 
   
-- synthesis translate_off
   process (clk1x)
   begin
      if (rising_edge(clk1x)) then
      
         acc_1 <= acc;
         export_accu <= unsigned(acc_1);
         
         vco_lo_1 <= vco_lo;
         vco_hi_1 <= vco_hi;
         vcc_lo_1 <= vcc_lo;
         vcc_hi_1 <= vcc_hi;
         vce_1    <= vce;
         export_vco_lo <= vco_lo_1;
         export_vco_hi <= vco_hi_1;
         export_vcc_lo <= vcc_lo_1;
         export_vcc_hi <= vcc_hi_1;
         export_vce    <= vce_1;
         
      end if;
   end process;
-- synthesis translate_on

end architecture;





