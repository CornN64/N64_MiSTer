library IEEE;
use IEEE.std_logic_1164.all;  
use IEEE.numeric_std.all;    
use STD.textio.all;

entity cpu_FPU is
   port 
   (
      clk93             : in  std_logic;
      reset             : in  std_logic;
      error_FPU         : out std_logic := '0';
      
      -- synthesis translate_off
      csr_export       : out unsigned(24 downto 0);
      -- synthesis translate_on
      
      fpuRegMode        : in  std_logic;

      command_ena       : in  std_logic;
      command_sel       : in  std_logic; -- instruction is a FPU command/transfer, independent of stall
      transfer_sel      : in  std_logic;
      command_code      : in  unsigned(31 downto 0);
      command_op1       : in  unsigned(63 downto 0);
      command_op2       : in  unsigned(63 downto 0);
      command_done      : out std_logic := '0';
      
      transfer_ena      : in  std_logic;
      transfer_code     : in  unsigned(3 downto 0);
      transfer_RD       : in  unsigned(4 downto 0);
      transfer_value    : in  unsigned(63 downto 0);
      transfer_data     : out unsigned(63 downto 0);
      
      mul_result        : in  unsigned(127 downto 0);
      
      exceptionFPU      : out std_logic := '0';
      exceptionFPUcause : out std_logic := '0'; -- same as exceptionFPU for the instruction that has an exception, otherwise undefined
      FPU_CF            : out std_logic := '0';
      
      FPUWriteTarget    : out unsigned(4 downto 0) := (others => '0');
      FPUWriteData      : out unsigned(63 downto 0) := (others => '0');
      FPUWriteEnable    : out std_logic := '0';
      FPUWriteMask      : out std_logic_vector(1 downto 0) := (others => '0');
      
      SS_FPU_CF         : in  std_logic;
      SS_CSR            : in  unsigned(24 downto 0)
   );
end entity;

architecture arch of cpu_FPU is
   
   constant OP_ADD      : unsigned(5 downto 0) := 6x"00";
   constant OP_SUB      : unsigned(5 downto 0) := 6x"01";
   constant OP_MUL      : unsigned(5 downto 0) := 6x"02";
   constant OP_DIV      : unsigned(5 downto 0) := 6x"03";
   constant OP_SQRT     : unsigned(5 downto 0) := 6x"04";
   constant OP_ABS      : unsigned(5 downto 0) := 6x"05";
   constant OP_MOV      : unsigned(5 downto 0) := 6x"06";
   constant OP_NEG      : unsigned(5 downto 0) := 6x"07";
   constant OP_ROUND_L  : unsigned(5 downto 0) := 6x"08";
   constant OP_TRUNC_L  : unsigned(5 downto 0) := 6x"09";
   constant OP_CEIL_L   : unsigned(5 downto 0) := 6x"0A";
   constant OP_FLOOR_L  : unsigned(5 downto 0) := 6x"0B";
   constant OP_ROUND_W  : unsigned(5 downto 0) := 6x"0C";
   constant OP_TRUNC_W  : unsigned(5 downto 0) := 6x"0D";
   constant OP_CEIL_W   : unsigned(5 downto 0) := 6x"0E";
   constant OP_FLOOR_W  : unsigned(5 downto 0) := 6x"0F";
   constant OP_CVT_S    : unsigned(5 downto 0) := 6x"20";
   constant OP_CVT_D    : unsigned(5 downto 0) := 6x"21";
   constant OP_CVT_W    : unsigned(5 downto 0) := 6x"24";
   constant OP_CVT_L    : unsigned(5 downto 0) := 6x"25";
   constant OP_C_F      : unsigned(5 downto 0) := 6x"30";
   constant OP_C_UN     : unsigned(5 downto 0) := 6x"31";
   constant OP_C_EQ     : unsigned(5 downto 0) := 6x"32";
   constant OP_C_UEQ    : unsigned(5 downto 0) := 6x"33";
   constant OP_C_OLT    : unsigned(5 downto 0) := 6x"34";
   constant OP_C_ULT    : unsigned(5 downto 0) := 6x"35";
   constant OP_C_OLE    : unsigned(5 downto 0) := 6x"36";
   constant OP_C_ULE    : unsigned(5 downto 0) := 6x"37";
   constant OP_C_SF     : unsigned(5 downto 0) := 6x"38";
   constant OP_C_NGLE   : unsigned(5 downto 0) := 6x"39";
   constant OP_C_SEQ    : unsigned(5 downto 0) := 6x"3A";
   constant OP_C_NGL    : unsigned(5 downto 0) := 6x"3B";
   constant OP_C_LT     : unsigned(5 downto 0) := 6x"3C";
   constant OP_C_NGE    : unsigned(5 downto 0) := 6x"3D";
   constant OP_C_LE     : unsigned(5 downto 0) := 6x"3E";
   constant OP_C_NGT    : unsigned(5 downto 0) := 6x"3F";
   
   signal csr     : unsigned(24 downto 0) := (others => '0'); 
   alias csr_roundmode              is csr(1 downto 0);
   alias csr_flag_inexact           is csr(2);
   alias csr_flag_underflow         is csr(3);
   alias csr_flag_overflow          is csr(4);
   alias csr_flag_divisionByZero    is csr(5);
   alias csr_flag_invalidOperation  is csr(6);
   alias csr_ena_inexact            is csr(7);
   alias csr_ena_underflow          is csr(8);
   alias csr_ena_overflow           is csr(9);
   alias csr_ena_divisionByZero     is csr(10);
   alias csr_ena_invalidOperation   is csr(11);
   alias csr_cause_inexact          is csr(12);
   alias csr_cause_underflow        is csr(13);
   alias csr_cause_overflow         is csr(14);
   alias csr_cause_divisionByZero   is csr(15);
   alias csr_cause_invalidOperation is csr(16);
   alias csr_cause_unimplemented    is csr(17);
   alias csr_compare                is csr(23);
   alias csr_flushSubnormals        is csr(24);
   
   signal bit64   : std_logic;
   signal OPgroup : unsigned(4 downto 0);
   signal OP      : unsigned(5 downto 0);
   
   signal causeReset          : std_logic;
   signal checkInputs_dn      : std_logic;
   signal checkInputs_nan     : std_logic;   
   signal checkInputs2_dn     : std_logic;
   signal checkInputs2_nan    : std_logic;
   signal outputInvalid       : std_logic;
   signal excCommand          : std_logic;
   signal excTransfer         : std_logic;
   signal excResult           : std_logic;
   signal doneCommand         : std_logic;
   signal doneResult          : std_logic;
   signal resetCommand        : std_logic;
   signal resetTransfer       : std_logic;
   
   signal command_ena_1       : std_logic := '0';
   signal transfer_ena_1      : std_logic := '0';
   signal excCommand_1        : std_logic := '0';
   signal excTransfer_1       : std_logic := '0';
   signal excResult_1         : std_logic := '0';
   signal exceptionFPU_1      : std_logic;
   signal outputInvalidSel_1  : std_logic := '0';
   
   signal signA      : std_logic;
   signal signB      : std_logic;   
   signal expA       : unsigned(10 downto 0);
   signal expB       : unsigned(10 downto 0);   
   signal mantA      : unsigned(51 downto 0);
   signal mantB      : unsigned(51 downto 0);
   
   signal infA      : std_logic;
   signal infB      : std_logic;      
   signal nanA      : std_logic;
   signal nanB      : std_logic;   
   signal exp0A     : std_logic;
   signal exp0B     : std_logic;
   signal dnA       : std_logic;
   signal dnB       : std_logic;      
   signal zeroA     : std_logic;
   signal zeroB     : std_logic; 
   
   signal cmp_inputInvalid_a : std_logic;
   signal cmp_inputInvalid_b : std_logic;
   signal cmp_magA           : unsigned(62 downto 0);
   signal cmp_magB           : unsigned(62 downto 0);
   signal cmp_magGreater     : std_logic;
   signal cmp_magEqual       : std_logic;
   signal cmp_equal          : std_logic;
   signal cmp_lesser         : std_logic;

   -- calculation pipeline   
   signal flag_inexact     : std_logic := '0';
   signal flag_overflow    : std_logic := '0';
   signal flag_underflow   : std_logic := '0';
   signal flag_divbyzero   : std_logic := '0';
   
   signal signOut          : std_logic := '0';
   signal bit64Out         : std_logic := '0';
   signal roundmode_save   : unsigned(1 downto 0) := (others => '0');
   
   -- common stage 0
   signal bit64_1                         : std_logic := '0';
   signal signA_1                         : std_logic := '0';
   signal signB_1                         : std_logic := '0';  
   signal expA_1                          : unsigned(10 downto 0);
   signal mantA_1                         : unsigned(51 downto 0) := (others => '0');
   signal infA_1                          : std_logic := '0';
   signal infB_1                          : std_logic := '0';
   signal zeroA_1                         : std_logic := '0';
   signal zeroB_1                         : std_logic := '0';
   signal outputInvalid_1                 : std_logic;
   
   signal exception_checkInputConvert2F   : std_logic := '0';
   signal exception_inputInvalid          : std_logic := '0';
   
   -- common exponent calculation
   signal exp_calcToInt       : std_logic;
   signal exp_calcB           : unsigned(11 downto 0);
   signal exp_calcConst       : signed(12 downto 0);
   signal exp_calc            : signed(12 downto 0) := (others => '0');
   signal exp_start           : unsigned(10 downto 0);
   signal exp_startMax        : std_logic;
   signal calc_exp            : unsigned(10 downto 0) := (others => '0');
   signal calc_expLast        : std_logic := '0';
   
   -- common normalization for ADD/SUB and int to float
   signal int_sign            : std_logic;
   signal int_value           : unsigned(56 downto 0);
   signal int_invert          : unsigned(56 downto 0);
   signal int_abs             : unsigned(57 downto 0);
   signal normalize_expBase   : unsigned(11 downto 0) := (others => '0');
   signal normalize_index     : unsigned(5 downto 0);
   signal normalize_zero      : std_logic;
   signal normalize_shift     : unsigned(6 downto 0);
   signal normalize_exp       : unsigned(11 downto 0);
   
   -- common left/right shifter
   signal shifter_right       : std_logic := '0';
   signal shifter_rotate      : unsigned(5 downto 0) := (others => '0');
   signal shifter_input       : unsigned(56 downto 0) := (others => '0');
   signal shifter_output      : unsigned(56 downto 0) := (others => '0');
   signal shifter_lostbits    : std_logic := '0';
   signal shifter_lostbits_in : std_logic := '0';
      
   -- common rounding   
   signal round_store         : std_logic := '0';
   signal roundUp             : std_logic := '0';
   signal round_lowbits       : std_logic;
   signal round_negate        : std_logic := '0';
   signal round_invert        : unsigned(54 downto 0);
   signal round_sum           : unsigned(54 downto 0);
   signal round_carry         : std_logic;
   signal round_in_exp        : unsigned(10 downto 0) := (others => '0');
   signal round_out_exp       : unsigned(10 downto 0);
   signal round_exp_maxhi     : std_logic;
   signal round_exp_max       : std_logic;
   signal round_inexact       : std_logic := '0';
   signal round_overflow      : std_logic := '0';
   
   signal overflow_overwrite  : std_logic := '0';
   signal underflow_overwrite : std_logic := '0';
   
   -- result data
   signal write_early         : unsigned(63 downto 0);
   signal write_round         : unsigned(63 downto 0);
   signal write_const         : unsigned(63 downto 0);
   signal write_selectLow     : unsigned(1 downto 0);
   signal write_selectHigh    : unsigned(1 downto 0);
   
   -- shortcuts, e.g. add/mul with zeros, mantissa is always zero
   signal shortcut_store      : std_logic := '0';
   signal shortcut_exp        : unsigned(10 downto 0);
   
   -- ADD
   signal ADD_start           : std_logic := '0';
   signal SUB_start           : std_logic := '0';
   signal ADD_stage1          : std_logic := '0';
   signal ADD_stage2          : std_logic := '0';
   signal ADD_useADD          : std_logic := '0';
   signal ADD_swapped         : std_logic := '0';
   signal ADD_AGrB            : std_logic := '0';
   signal ADD_exp_initial     : unsigned(10 downto 0);
   signal ADD_expOffset       : unsigned(11 downto 0);
   signal ADD_value1          : unsigned(55 downto 0);
   signal ADD_shift_value     : unsigned(55 downto 0);
   signal ADD_shift_result    : unsigned(55 downto 0);
   signal ADD_shift_result_or : unsigned(55 downto 0);
   signal ADD_shift_amount    : unsigned(5 downto 0) := (others => '0');
   signal ADD_expdiffAB       : unsigned(11 downto 0);
   signal ADD_expdiffBA       : unsigned(11 downto 0);
   signal ADD_invert1         : std_logic;
   signal ADD_invert2         : std_logic;
   signal ADD_inverts1        : unsigned(56 downto 0);
   signal ADD_inverts2        : unsigned(56 downto 0);
   signal ADD_sum             : unsigned(57 downto 0);
   signal ADD_shift_lostbits  : std_logic;
   signal ADD_result          : unsigned(56 downto 0);
   
   -- MUL
   signal MUL_start           : std_logic := '0';
   signal MUL_stage1          : std_logic := '0';
   signal MUL_stage2          : std_logic := '0';
   signal mul_stage3          : std_logic := '0';
   signal MUL_carry           : std_logic;
   
   -- DIV
   signal DIV_start           : std_logic := '0';
   signal DIV_running         : std_logic := '0';
   signal DIV_done            : std_logic := '0';
   signal DIV_carry           : std_logic;
   
   -- SQRT 
   signal SQRT_start          : std_logic := '0';
   signal SQRT_running        : std_logic := '0';
   signal SQRT_done           : std_logic := '0';
   
   -- DIV/SQRT
   signal DIVSQRT_calc        : std_logic;
   signal DIVSQRT_complete    : std_logic;
   signal DIVSQRT_lostbits    : std_logic;
   signal DIVSQRT_result      : unsigned(55 downto 0);
   
   -- CDS
   signal CDS_start           : std_logic := '0';
   signal CDS_stage1          : std_logic := '0';
         
   -- CIS / CID      
   signal CIS_start           : std_logic := '0';
   signal CIS_stage1          : std_logic := '0';
   signal CID_start           : std_logic := '0';
   signal CID_stage1          : std_logic := '0';
   signal CISD_stage2         : std_logic := '0';
   signal CISD_stage3         : std_logic := '0';
         
   -- toInt    
   signal toInt_start         : std_logic := '0';
   signal toInt_stage1        : std_logic := '0';
   signal toInt_stage2        : std_logic := '0';
   signal toInt_store         : std_logic := '0';
   signal toInt_unimpl        : std_logic := '0';
   signal toInt_limitExp      : unsigned(10 downto 0) := (others => '0');
   signal toInt_Result        : unsigned(54 downto 0);

   -- right shift with 4:1 multiplexers
   function shiftRight(value : unsigned; amount : unsigned(5 downto 0)) return unsigned is
      variable v : unsigned(value'length - 1 downto 0) := value;
   begin
      case (amount(5 downto 4)) is
         when "01"   => v := shift_right(v, 16);
         when "10"   => v := shift_right(v, 32);
         when "11"   => v := shift_right(v, 48);
         when others => null;
      end case;
      case (amount(3 downto 2)) is
         when "01"   => v := shift_right(v, 4);
         when "10"   => v := shift_right(v, 8);
         when "11"   => v := shift_right(v, 12);
         when others => null;
      end case;
      case (amount(1 downto 0)) is
         when "01"   => v := shift_right(v, 1);
         when "10"   => v := shift_right(v, 2);
         when "11"   => v := shift_right(v, 3);
         when others => null;
      end case;
      return v;
   end function;
   
   -- '1' if any of the lowest [amount] bits is set, checked in groups of 8 bits
   function lostBits(value : unsigned; amount : unsigned(5 downto 0)) return std_logic is
      variable v         : unsigned(63 downto 0) := resize(value, 64);
      variable anyAll    : std_logic;
      variable anyPart   : std_logic;
      variable lost      : std_logic := '0';
   begin
      for g in 0 to 7 loop
         anyAll  := '0';
         anyPart := '0';
         for i in 0 to 7 loop
            anyAll := anyAll or v(g * 8 + i);
            if (i < amount(2 downto 0)) then
               anyPart := anyPart or v(g * 8 + i);
            end if;
         end loop;
         if (g < amount(5 downto 3)) then lost := lost or anyAll;  end if;
         if (g = amount(5 downto 3)) then lost := lost or anyPart; end if;
      end loop;
      return lost;
   end function;

   -- rotate left with 4:1 multiplexers
   function rotateLeft(value : unsigned; amount : unsigned(5 downto 0)) return unsigned is
      variable v : unsigned(63 downto 0) := resize(value, 64);
   begin
      case (amount(5 downto 4)) is
         when "01"   => v := rotate_left(v, 16);
         when "10"   => v := rotate_left(v, 32);
         when "11"   => v := rotate_left(v, 48);
         when others => null;
      end case;
      case (amount(3 downto 2)) is
         when "01"   => v := rotate_left(v, 4);
         when "10"   => v := rotate_left(v, 8);
         when "11"   => v := rotate_left(v, 12);
         when others => null;
      end case;
      case (amount(1 downto 0)) is
         when "01"   => v := rotate_left(v, 1);
         when "10"   => v := rotate_left(v, 2);
         when "11"   => v := rotate_left(v, 3);
         when others => null;
      end case;
      return v;
   end function;
   
   -- '1' if any bit is lost when shifting right by 64 - amount
   function lostBitsRotate(value : unsigned; amount : unsigned(5 downto 0)) return std_logic is
      variable v         : unsigned(63 downto 0) := resize(value, 64);
      variable anyAll    : std_logic;
      variable anyPart   : std_logic;
      variable lost      : std_logic := '0';
   begin
      for g in 0 to 7 loop
         anyAll  := '0';
         anyPart := '0';
         for i in 0 to 7 loop
            anyAll := anyAll or v(63 - g * 8 - i);
            if (i >= amount(2 downto 0)) then
               anyPart := anyPart or v(63 - g * 8 - i);
            end if;
         end loop;
         if (g > amount(5 downto 3)) then lost := lost or anyAll;  end if;
         if (g = amount(5 downto 3)) then lost := lost or anyPart; end if;
      end loop;
      return lost;
   end function;
   
   -- index of the highest bit that is set, searched in 3 levels with 4 elements each
   function highestOne(value : unsigned) return unsigned is
      variable any0   : unsigned(63 downto 0) := resize(value, 64);
      variable any1   : unsigned(15 downto 0);
      variable any2   : unsigned(3 downto 0);
      type tindex1 is array(0 to 15) of unsigned(1 downto 0);
      type tindex2 is array(0 to 3)  of unsigned(3 downto 0);
      variable index1 : tindex1;
      variable index2 : tindex2;
      variable high   : unsigned(1 downto 0);
      
      function any4(v : unsigned(3 downto 0)) return std_logic is
      begin
         return v(3) or v(2) or v(1) or v(0);
      end function;
      
      function highest4(v : unsigned(3 downto 0)) return unsigned is
      begin
         return (v(3) or v(2)) & (v(3) or ((not v(2)) and v(1)));
      end function;
   begin
      for i in 0 to 15 loop
         any1(i)   := any4(any0(i * 4 + 3 downto i * 4));
         index1(i) := highest4(any0(i * 4 + 3 downto i * 4));
      end loop;
      for i in 0 to 3 loop
         any2(i)   := any4(any1(i * 4 + 3 downto i * 4));
         high      := highest4(any1(i * 4 + 3 downto i * 4));
         index2(i) := high & index1(i * 4 + to_integer(high));
      end loop;
      high := highest4(any2);
      return high & index2(to_integer(high));
   end function;

   -- synthesis translate_off
   signal debug_calc_count : integer := 0;
   -- synthesis translate_on
   
begin 
   
   -- synthesis translate_off
   csr_export <= csr;
   -- synthesis translate_on
   
   FPU_CF <= csr_compare;
   

   bit64   <= command_code(21);
   OPgroup <= command_code(25 downto 21);
   OP      <= command_code( 5 downto  0);
   
   
   signA   <= command_op1(63) when (bit64 = '1') else command_op1(31);
   signB   <= command_op2(63) when (bit64 = '1') else command_op2(31);          
   expA    <= command_op1(62 downto 52) when (bit64 = '1') else "000" & command_op1(30 downto 23);
   expB    <= command_op2(62 downto 52) when (bit64 = '1') else "000" & command_op2(30 downto 23);   
   mantA   <= command_op1(51 downto 0) when (bit64 = '1') else 29x"0" & command_op1(22 downto 0);
   mantB   <= command_op2(51 downto 0) when (bit64 = '1') else 29x"0" & command_op2(22 downto 0);

   infA    <= '1' when ((bit64 = '1' and command_op1(62 downto 52) = 11x"7FF") or (bit64 = '0' and command_op1(30 downto 23) = x"FF")) else '0';
   infB    <= '1' when ((bit64 = '1' and command_op2(62 downto 52) = 11x"7FF") or (bit64 = '0' and command_op2(30 downto 23) = x"FF")) else '0';
   
   nanA    <= '1' when (infA = '1' and mantA > 0) else '0';
   nanB    <= '1' when (infB = '1' and mantB > 0) else '0';   
   
   exp0A   <= '1' when (expA = 0) else '0';
   exp0B   <= '1' when (expB = 0) else '0';   
   
   dnA     <= '1' when (exp0A = '1' and mantA > 0) else '0';
   dnB     <= '1' when (exp0B = '1' and mantB > 0) else '0';   
           
   zeroA   <= '1' when (exp0A = '1' and mantA = 0) else '0';
   zeroB   <= '1' when (exp0B = '1' and mantB = 0) else '0';

---------------------------------------------------------------------
--------------- Combinatorial ---------------------------------------
---------------------------------------------------------------------

   cmp_inputInvalid_a <= '1' when (nanA = '1' and OP(3) = '1') else
                         '1' when (nanA = '1' and OP(3) = '0' and bit64 = '1' and command_op1(51) = '1') else
                         '1' when (nanA = '1' and OP(3) = '0' and bit64 = '0' and command_op1(22) = '1') else 
                         '0';
                         
   cmp_inputInvalid_b <= '1' when (nanB = '1' and OP(3) = '1') else
                         '1' when (nanB = '1' and OP(3) = '0' and bit64 = '1' and command_op2(51) = '1') else
                         '1' when (nanB = '1' and OP(3) = '0' and bit64 = '0' and command_op2(22) = '1') else 
                         '0';
   
   -- magnitude of both operands, a 32 bit number leaves the upper bits at zero. Exponent and mantissa are compared at once
   cmp_magA <= command_op1(62 downto 0) when (bit64 = '1') else 32x"0" & command_op1(30 downto 0);
   cmp_magB <= command_op2(62 downto 0) when (bit64 = '1') else 32x"0" & command_op2(30 downto 0);
   
   cmp_magGreater <= '1' when (cmp_magA > cmp_magB) else '0';
   cmp_magEqual   <= '1' when (cmp_magA = cmp_magB) else '0';
   
   cmp_equal <= (zeroA and zeroB) or ((signA xnor signB) and cmp_magEqual);
                
   cmp_lesser <= '0'   when (zeroA = '1' and zeroB = '1') else
                 signA when (signA /= signB) else
                 cmp_magGreater when (signA = '1') else
                 (not cmp_magGreater) and (not cmp_magEqual);

   process (all)
   begin
        
      doneCommand       <= '0';
      doneResult        <= '0';
      excCommand        <= '0';
      excTransfer       <= '0';
      excResult         <= '0';
      resetCommand      <= '0';
      resetTransfer     <= '0';
      checkInputs_dn    <= '0';
      checkInputs_nan   <= '0';      
      checkInputs2_dn   <= '0';
      checkInputs2_nan  <= '0';
      outputInvalid     <= '0';

      -- depends on stall, so command_ena and transfer_ena are only added in the last step
      if (OPgroup = 16 or OPgroup = 17) then
         case (op) is
            
            when OP_ADD | OP_SUB  =>
               resetCommand        <= '1';
               checkInputs_dn    <= '1';
               checkInputs_nan   <= '1';                  
               checkInputs2_dn   <= '1';
               checkInputs2_nan  <= '1';
               outputInvalid     <= nanA or nanB;
               if (infA = '1' and infB = '1') then 
                  if (op(0) = '0' and signA /= signB) then outputInvalid <= '1'; end if;
                  if (op(0) = '1' and signA = signB)  then outputInvalid <= '1'; end if;
               end if;
       
            when OP_MUL  =>
               resetCommand        <= '1';
               checkInputs_dn    <= '1';
               checkInputs_nan   <= '1';                  
               checkInputs2_dn   <= '1';
               checkInputs2_nan  <= '1';
               outputInvalid     <= nanA or nanB or (infA and zeroB) or (infB and zeroA);
            
            when OP_DIV  =>
               resetCommand        <= '1';
               checkInputs_dn    <= '1';
               checkInputs_nan   <= '1';                  
               checkInputs2_dn   <= '1';
               checkInputs2_nan  <= '1';
               outputInvalid     <= nanA or nanB or (infA and infB) or (zeroA and zeroB);
            
            when OP_SQRT =>
               resetCommand        <= '1';
               checkInputs_dn    <= '1';
               checkInputs_nan   <= '1';                  
               outputInvalid     <= nanA or ((not zeroA) and signA);
         
            when OP_ABS | OP_NEG =>
               doneCommand      <= not nanA;
               resetCommand        <= '1';
               checkInputs_dn    <= '1';
               checkInputs_nan   <= '1';
               outputInvalid     <= nanA;   

            when OP_MOV =>
               doneCommand <= '1';
            
            when OP_ROUND_L | OP_TRUNC_L | OP_CEIL_L | OP_FLOOR_L | OP_ROUND_W | OP_TRUNC_W | OP_CEIL_W | OP_FLOOR_W | OP_CVT_W | OP_CVT_L =>
               resetCommand        <= '1';
               checkInputs_dn    <= '1';          
            
            when OP_CVT_S    =>            
               outputInvalid <= nanA;
               if (bit64 = '1') then
                  resetCommand      <= '1';
                  checkInputs_dn  <= '1';
                  checkInputs_nan <= '1';
               else
                  doneCommand <= '1';
                  excCommand <= '1';
               end if;
            
            when OP_CVT_D    =>
               doneCommand  <= not (nanA);
               outputInvalid <= nanA;
               if (bit64 = '0') then
                  resetCommand     <= '1';
                  checkInputs_dn <= '1';
                  checkInputs_nan   <= '1';
               else
                  excCommand <= '1';
               end if;
               
            when OP_C_F | OP_C_UN | OP_C_EQ | OP_C_UEQ | OP_C_OLT | OP_C_ULT | OP_C_OLE | OP_C_ULE | OP_C_SF | OP_C_NGLE | OP_C_SEQ | OP_C_NGL | OP_C_LT | OP_C_NGE | OP_C_LE | OP_C_NGT =>
               doneCommand <= '1';
               resetCommand   <= '1';
               if (cmp_inputInvalid_a = '1' or cmp_inputInvalid_b = '1') then
                  if (csr_ena_invalidOperation = '1') then
                     excCommand <= '1';
                  end if;
               end if;
            
            when others =>
               doneCommand <= '1';
               excCommand <= '1';
            
         end case;
      end if;
      
      if (OPgroup = 20 or OPgroup = 21) then
         case (op) is
                      
            when OP_CVT_S    => 
               resetCommand   <= '1';
            
            when OP_CVT_D    => 
               resetCommand   <= '1';
            
            when others =>
               excCommand <= '1';
               doneCommand <= '1';
            
         end case;
      end if;
      
      
      transfer_data <= command_op1;
      
      case (transfer_code) is
         when x"0" => -- mfc1
            transfer_data <= unsigned(resize(signed(command_op1(31 downto 0)), 64));
            if (fpuRegMode = '0' and transfer_RD(0) = '1') then
               transfer_data <= unsigned(resize(signed(command_op1(63 downto 32)), 64));
            end if;
         
         when x"2" => -- cfc1
            transfer_data <= (others => '0');
            if (transfer_RD = 0) then
               transfer_data(11 downto 8) <= x"A";  -- revision
            end if;
            if (transfer_RD = 31) then
               transfer_data(24 downto 0) <= csr; 
            end if;
            
         when x"3" | x"7" => -- DCFC1 / DCTC1
            excTransfer   <= '1';
            resetTransfer <= '1';
            
         when x"6" => -- ctc1
            if (transfer_RD = 31) then
               if (transfer_value(17) = '1')                              then excTransfer  <= '1'; end if;
               if (transfer_value(16) = '1' and transfer_value(11) = '1') then excTransfer  <= '1'; end if;
               if (transfer_value(15) = '1' and transfer_value(10) = '1') then excTransfer  <= '1'; end if;
               if (transfer_value(14) = '1' and transfer_value( 9) = '1') then excTransfer  <= '1'; end if;
               if (transfer_value(13) = '1' and transfer_value( 8) = '1') then excTransfer  <= '1'; end if;
               if (transfer_value(12) = '1' and transfer_value( 7) = '1') then excTransfer  <= '1'; end if;
            end if;
            
         when x"8" =>  -- BC1 
            resetTransfer <= '1';
            
         when others => null;
      end case;
      
      if (checkInputs_dn = '1' and dnA = '1') then
         excCommand <= '1';
         doneCommand <= '1';
      end if;
      
      if (checkInputs2_dn = '1' and dnB = '1') then
         excCommand <= '1';
         doneCommand <= '1';
      end if;
      
      if (checkInputs_nan = '1' and nanA = '1') then
         if ((bit64 = '1' and command_op1(51) = '1') or (bit64 = '0' and command_op1(22) = '1')) then
            if (csr_ena_invalidOperation = '1') then
               excCommand <= '1';
               doneCommand <= '1';
            end if;
         else
            excCommand <= '1';
            doneCommand <= '1';
         end if;
      end if;      
      
      if (checkInputs2_nan = '1' and nanB = '1') then
         if ((bit64 = '1' and command_op2(51) = '1') or (bit64 = '0' and command_op2(22) = '1')) then
            if (csr_ena_invalidOperation = '1') then
               excCommand <= '1';
               doneCommand <= '1';
            end if;
         else
            excCommand <= '1';
            doneCommand <= '1';
         end if;
      end if;
      
      if (exception_checkInputConvert2F = '1') then
         excResult <= '1';
         doneResult <= '1';
      end if;
      
      if (toInt_unimpl = '1') then
         excResult <= '1';
         doneResult <= '1';
      end if;
      
      if (shortcut_store = '1') then
         doneResult <= '1';
         
         if (flag_divbyzero = '1' and csr_ena_divisionByZero = '1') then
            excResult <= '1';
         end if;     
      end if;
         
      if (outputInvalid_1 = '1') then
         doneResult <= '1';
         if (csr_ena_invalidOperation = '1') then
            excResult <= '1';
         end if;    
      end if;
         
      if (toInt_store = '1' or round_store = '1') then
      
         doneResult <= '1';
      
         if (flag_underflow = '1' and (csr_flushSubnormals = '0' or csr_ena_underflow = '1' or csr_ena_inexact = '1')) then
            excResult <= '1';
         end if;
         
         if ((round_inexact = '1' or flag_inexact = '1') and csr_ena_inexact = '1') then
            excResult <= '1';
         end if;
         
         if ((round_overflow = '1' or flag_overflow = '1') and csr_ena_overflow = '1') then
            excResult <= '1';
         end if;
         
      end if;
  
   end process;
   
   exceptionFPU      <= (command_ena and excCommand)  or (transfer_ena and excTransfer) or excResult;
   exceptionFPUcause <= (command_sel and excCommand)  or (transfer_sel and excTransfer) or excResult;
   command_done      <= (command_ena and doneCommand) or doneResult;
   causeReset        <= (command_ena and resetCommand) or (transfer_ena and resetTransfer);
   
   -- registered in parts, so the registers don't depend on the check of the operands and on stall at the same time
   exceptionFPU_1    <= (command_ena_1 and excCommand_1) or (transfer_ena_1 and excTransfer_1) or excResult_1;
   outputInvalid_1   <= outputInvalidSel_1 and command_ena_1 and (not excCommand_1) and (not excResult_1);
   error_FPU         <= exceptionFPU_1;
   
---------------------------------------------------------------------
--------------- result data  ----------------------------------------
---------------------------------------------------------------------

   -- data of commands/transfers that are done without calculation
   process (all)
   begin
      
      if (OPgroup(4) = '0') then
         write_early <= transfer_value;
         if (transfer_code = x"4" and fpuRegMode = '0' and transfer_RD(0) = '1') then -- mtc1
            write_early(63 downto 32) <= transfer_value(31 downto 0);
         end if;
      elsif (op(5) = '1') then -- OP_CVT_D from 32 bit, NAN is never written from here
         write_early(63)           <= signA;
         write_early(62)           <= command_op1(30); -- exponent + 1023 - 127
         write_early(61 downto 59) <= (others => ((not command_op1(30)) or infA) and (not exp0A));
         write_early(58 downto 52) <= command_op1(29 downto 23);
         write_early(51 downto  0) <= command_op1(22 downto 0) & 29x"0";
      else -- OP_ABS, OP_MOV, OP_NEG
         write_early <= command_op1;
         if (op(1) = '0' or op(0) = '1') then -- not OP_MOV
            if (bit64 = '1') then
               write_early(63) <= op(1) and (not command_op1(63));
            else
               write_early(63 downto 32) <= (others => '0');
               write_early(31)           <= op(1) and (not command_op1(31));
            end if;
         end if;
      end if;
      
   end process;
   
   -- rounded value, mantissa is at the same position for 32 and 64 bit
   write_round(63)           <= signOut;
   write_round(62 downto 52) <= round_out_exp;
   write_round(51 downto 32) <= round_sum(51 downto 32);
   write_round(31 downto 23) <= round_sum(31 downto 23) when (bit64Out = '1') else signOut & round_out_exp(7 downto 0);
   write_round(22 downto  0) <= round_sum(22 downto 0);
   
   -- zero, smallest, largest, infinite and NAN. An overflow from rounding up has the correct value without replacing
   process (all)
      variable constSign : std_logic;
      variable constExp  : unsigned(10 downto 0);
      variable constMant : std_logic;
   begin
      
      constSign := signOut;
      constMant := '0';
      if (round_store = '1') then
         constExp  := (others => not flag_underflow);
         if (flag_underflow = '1') then
            constExp(0) := underflow_overwrite;
         elsif (overflow_overwrite = '1') then
            constExp(0) := '0';
            constMant   := '1';
         end if;
      elsif (shortcut_store = '1') then
         constExp  := shortcut_exp;
      else
         constSign := '0';
         constExp  := (others => '1');
         constMant := '1';
      end if;
      
      write_const <= constSign & constExp & 52x"0";
      write_const(51 downto 0) <= (others => constMant);
      if (bit64Out = '0') then
         write_const(63 downto 32) <= (others => '0');
         write_const(31 downto 23) <= constSign & constExp(7 downto 0);
      end if;
      if (round_store = '0') then -- NAN
         if (bit64Out = '1') then
            write_const(51) <= '0';
         else
            write_const(22) <= '0';
         end if;
      end if;
      
   end process;
   
   write_selectLow <= "11" when (shortcut_store = '1' or outputInvalid_1 = '1' or (round_store = '1' and (flag_underflow = '1' or flag_overflow = '1' or round_exp_max = '1'))) else
                      "10" when (round_store = '1') else
                      "01" when (toInt_store = '1') else
                      "00";

   write_selectHigh <= "11" when (bit64Out = '0' and (round_store = '1' or toInt_store = '1')) else write_selectLow;
   
---------------------------------------------------------------------
--------------- new command/transfer and result writeback  ----------
---------------------------------------------------------------------
   

   process (clk93)
   begin
      if (rising_edge(clk93)) then
      
         bit64_1         <= bit64;
         signA_1         <= signA;
         signB_1         <= signB;
         expA_1          <= expA;
         mantA_1         <= mantA;
         infA_1          <= infA;
         infB_1          <= infB;
         zeroA_1         <= zeroA;
         zeroB_1         <= zeroB;
         command_ena_1      <= command_ena;
         transfer_ena_1     <= transfer_ena;
         excCommand_1       <= excCommand;
         excTransfer_1      <= excTransfer;
         excResult_1        <= excResult;
         outputInvalidSel_1 <= outputInvalid;
      
         FPUWriteEnable                <= '0';
         ADD_start                     <= '0';
         SUB_start                     <= '0';
         MUL_start                     <= '0';
         DIV_start                     <= '0';
         SQRT_start                    <= '0';
         CDS_start                     <= '0';
         CIS_start                     <= '0';
         CID_start                     <= '0';
         toInt_start                   <= '0';
         exception_checkInputConvert2F <= '0';
         exception_inputInvalid        <= '0';
      
         if (reset = '1') then
         
            csr         <= SS_CSR; -- (others => '0');
            csr_compare <= SS_FPU_CF;  -- '0';
           
         else 
         
            if (causeReset = '1') then
               csr_cause_inexact          <= '0';
               csr_cause_underflow        <= '0';
               csr_cause_overflow         <= '0';
               csr_cause_divisionByZero   <= '0';
               csr_cause_invalidOperation <= '0';
               csr_cause_unimplemented    <= '0';
            end if;
         
            if (command_ena = '1') then
            
               FPUWriteTarget <= command_code(10 downto 6);
               FPUWriteMask   <= "11";
               bit64Out       <= bit64;
               roundmode_save <= csr_roundmode;
            
               if (OPgroup = 16 or OPgroup = 17) then
                  case (op) is
                        
                     when OP_ADD  => ADD_start  <= '1';
                     when OP_SUB  => SUB_start  <= '1';
                     when OP_MUL  => MUL_start  <= '1';
                     when OP_DIV  => DIV_start  <= '1';
                     when OP_SQRT => SQRT_start <= '1';
                  
                     when OP_ABS => 
                        FPUWriteEnable <= '1';

                     when OP_MOV =>
                        FPUWriteEnable <= '1';

                     when OP_NEG => 
                        FPUWriteEnable <= '1';
                     
                     when OP_ROUND_L  =>
                        toInt_start    <= '1';
                        bit64Out       <= '1'; 
                        roundmode_save <= "00";                    
                        
                     when OP_TRUNC_L  =>
                        toInt_start    <= '1';
                        bit64Out       <= '1';   
                        roundmode_save <= "01"; 
                        
                     when OP_CEIL_L   =>
                        toInt_start    <= '1';
                        bit64Out       <= '1';
                        roundmode_save <= "10"; 
                        
                     when OP_FLOOR_L  =>
                        toInt_start    <= '1';
                        bit64Out       <= '1'; 
                        roundmode_save <= "11";                        
                     
                     when OP_ROUND_W  => 
                        toInt_start    <= '1';
                        bit64Out       <= '0';
                        roundmode_save <= "00";  
                        
                     when OP_TRUNC_W  =>
                        toInt_start    <= '1';
                        bit64Out       <= '0';
                        roundmode_save <= "01";  
                        
                     when OP_CEIL_W   =>
                        toInt_start    <= '1';
                        bit64Out       <= '0';
                        roundmode_save <= "10";  
                        
                     when OP_FLOOR_W  =>
                        toInt_start    <= '1';
                        bit64Out       <= '0';   
                        roundmode_save <= "11";                          
                     
                     when OP_CVT_S    => 
                        if (bit64 = '1') then
                           CDS_start <= '1';
                           bit64Out  <= '0';
                        else
                           csr_cause_unimplemented <= '1';
                        end if;
                     
                     when OP_CVT_D    =>
                        FPUWriteEnable <= '1';
                        bit64Out       <= '1'; 
                        if (bit64 = '1') then
                           csr_cause_unimplemented <= '1';
                        end if;
                     
                     when OP_CVT_W    => 
                        toInt_start <= '1';
                        bit64Out    <= '0';
                     
                     when OP_CVT_L    =>
                        toInt_start <= '1';
                        bit64Out    <= '1';                     
                        
                     when OP_C_F | OP_C_UN | OP_C_EQ | OP_C_UEQ | OP_C_OLT | OP_C_ULT | OP_C_OLE | OP_C_ULE | OP_C_SF | OP_C_NGLE | OP_C_SEQ | OP_C_NGL | OP_C_LT | OP_C_NGE | OP_C_LE | OP_C_NGT =>
                        if (nanA = '1' or nanB = '1') then
                           if (cmp_inputInvalid_a = '1' or cmp_inputInvalid_b = '1') then
                              csr_cause_invalidOperation <= '1';
                              if (csr_ena_invalidOperation = '0') then
                                 csr_flag_invalidOperation <= '1';
                                 csr_compare               <= op(0);
                              end if;
                           else
                              csr_compare <= op(0);
                           end if;
                        else
                           case (op(2 downto 1)) is
                              when "00" => csr_compare <= '0'; -- CF0
                              when "01" => csr_compare <= cmp_equal; -- EQ
                              when "10" => csr_compare <= cmp_lesser; -- LT
                              when "11" => csr_compare <= cmp_equal or cmp_lesser; -- LE
                              when others => null;
                           end case;
                        end if;   
                        
                     when others =>
                        csr_cause_unimplemented <= '1';

                  end case;
               end if;
               
               if (OPgroup = 20 or OPgroup = 21) then
               
                  if (command_op1(63 downto 55) /= 9x"000" and command_op1(63 downto 55) /= 9x"1FF") then -- not in the range of a signed 56 bit number
                     exception_checkInputConvert2F <= bit64;
                  end if;
               
                  case (op) is
                        
                     when OP_CVT_S =>
                        CIS_start <= '1';
                        bit64Out  <= '0';
                     
                     when OP_CVT_D =>
                        CID_start <= '1';
                        bit64Out  <= '1';
                        
                     when others =>
                        csr_cause_unimplemented <= '1';

                  end case;
               end if;
               
               if (
                     (checkInputs_dn   = '1' and dnA = '1') or 
                     (checkInputs2_dn  = '1' and dnB = '1') or
                     (checkInputs_nan  = '1' and nanA = '1' and not((bit64 = '1' and command_op1(51) = '1') or (bit64 = '0' and command_op1(22) = '1'))) or
                     (checkInputs2_nan = '1' and nanB = '1' and not((bit64 = '1' and command_op2(51) = '1') or (bit64 = '0' and command_op2(22) = '1')))
                  ) then
                  csr_cause_unimplemented <= '1';
                  exception_inputInvalid  <= '1';
               else
                  if ((checkInputs_nan = '1' and nanA = '1') or (checkInputs2_nan = '1' and nanB = '1')) then
                     csr_cause_invalidOperation <= '1';
                     if (csr_ena_invalidOperation = '1') then
                        exception_inputInvalid <= '1';
                     else
                        csr_flag_invalidOperation <= '1';
                     end if;
                  end if;
               end if;
 
            end if;
            
            if (exceptionFPU = '1') then
               FPUWriteEnable <= '0';
            end if;
            
            if (transfer_ena = '1') then
            
               FPUWriteTarget <= transfer_RD;
               FPUWriteMask   <= "11";
               
               if (fpuRegMode = '0') then
                  FPUWriteTarget(0) <= '0';
               end if;
            
               case (transfer_code) is
                  when x"0" => null; -- mfc1
                  when x"1" => null; -- dmfc1
                  when x"2" => null; -- cfc1
                     
                  when x"3" | x"7" => -- DCFC1 / DCTC1
                     csr_cause_unimplemented    <= '1';
                  
                  when x"4" => -- mtc1
                     FPUWriteEnable      <= '1';
                     if (fpuRegMode = '1') then
                        FPUWriteMask        <= "01"; 
                     else
                        if (transfer_RD(0) = '1') then
                           FPUWriteMask   <= "10";
                        else
                           FPUWriteMask   <= "01";
                        end if;
                     end if;
                  
                  when x"5" => -- dmtc1
                     FPUWriteEnable      <= '1';
                     
                  when x"6" => -- ctc1
                     if (transfer_RD = 31) then
                        csr(17 downto  0) <= transfer_value(17 downto  0);
                        csr(24 downto 23) <= transfer_value(24 downto 23);
                     end if;
                  
                  when x"8" => null; -- BC1 
                  
                  when others => null;
               end case;
            end if;
                  
         end if;
         
         if (exception_checkInputConvert2F = '1') then
            csr_cause_unimplemented <= '1';
         end if;
         
         -- data is only used together with FPUWriteEnable, so it can be selected in every clock cycle without checking command_ena or transfer_ena
         case (write_selectLow) is
            when "00"   => FPUWriteData(31 downto 0) <= write_early(31 downto 0);
            when "01"   => FPUWriteData(31 downto 0) <= toInt_Result(31 downto 0);
            when "10"   => FPUWriteData(31 downto 0) <= write_round(31 downto 0);
            when others => FPUWriteData(31 downto 0) <= write_const(31 downto 0);
         end case;
         case (write_selectHigh) is
            when "00"   => FPUWriteData(63 downto 32) <= write_early(63 downto 32);
            when "01"   => FPUWriteData(63 downto 32) <= unsigned(resize(signed(toInt_Result(54 downto 32)), 32));
            when "10"   => FPUWriteData(63 downto 32) <= write_round(63 downto 32);
            when others => FPUWriteData(63 downto 32) <= write_const(63 downto 32);
         end case;
         
         -- writeback toInt
         if (toInt_store = '1') then
            FPUWriteEnable <= '1';
         end if;
         
         if (toInt_unimpl = '1') then
            csr_cause_unimplemented  <= '1';
         end if;
         
         -- writeback shortcut
         if (shortcut_store = '1') then
            FPUWriteEnable <= '1';
            if (flag_divbyzero = '1') then
               csr_cause_divisionByZero <= '1';
               if (csr_ena_divisionByZero = '1') then
                  FPUWriteEnable    <= '0';
               else
                  csr_flag_divisionByZero <= '1';
               end if;
            end if;  
         end if;
         
         -- writeback invalid
         if (outputInvalid = '1' and command_ena = '1') then
            FPUWriteEnable <= '0';
         end if;
         if (outputInvalid_1 = '1') then
            
            csr_cause_invalidOperation <= '1';
            if (csr_ena_invalidOperation = '1') then
               FPUWriteEnable    <= '0';
            else
               csr_flag_invalidOperation <= '1';
               FPUWriteEnable    <= '1';
            end if;
            
         end if;
         
         -- writeback after rounding
         if (round_store = '1') then
            FPUWriteEnable <= '1';
            
         end if;
            
         if (toInt_store = '1' or round_store = '1') then
            -- update flags
            if (flag_underflow = '1' and (csr_flushSubnormals = '0' or csr_ena_underflow = '1' or csr_ena_inexact = '1')) then
            
               csr_cause_unimplemented    <= '1';
               FPUWriteEnable             <= '0';
            
            else
            
               if (round_inexact = '1' or flag_inexact = '1') then
                  csr_cause_inexact <= '1';
                  if (csr_ena_inexact = '1') then
                     FPUWriteEnable    <= '0';
                  else
                     csr_flag_inexact <= '1';
                  end if;
               end if;
               
               if (flag_underflow = '1') then
                  csr_cause_underflow <= '1';
                  if (csr_ena_underflow = '1') then
                     FPUWriteEnable    <= '0';
                  else
                     csr_flag_underflow <= '1';
                  end if;
               end if;                       
               
               if (round_overflow = '1' or flag_overflow = '1') then
                  csr_cause_overflow <= '1';
                  if (csr_ena_overflow = '1') then
                     FPUWriteEnable    <= '0';
                  else
                     csr_flag_overflow <= '1';
                  end if;
               end if;  
               
            end if;
            
         end if;

      end if;
   end process;
   
---------------------------------------------------------------------
--------------- shared processing  ----------------------------------
---------------------------------------------------------------------
   
   -- position of the highest 1 for ADD/SUB and int to float. In 32 bit mode all bits above 27 are zero
   normalize_index <= highestOne(ADD_result);
   normalize_zero  <= '1' when (ADD_result = 0) else '0';
   
   -- shift the highest 1 to bit 55 (64 bit) or bit 26 (32 bit). Only -1 for ADD/SUB in case of a carry or up to -29 for 64 bit int to 32 bit float
   normalize_shift <= 7x"37" - ('0' & normalize_index) when (bit64Out = '1') else 7x"1A" - ('0' & normalize_index);
   
   -- exponent is zero or negative if the value is too small
   normalize_exp   <= normalize_expBase + normalize_index;
   
   -- shifter: rotate left, then remove the bits that wrapped around. Shifting right by n is a rotate left by 64 - n
   process (clk93)
      variable rotated  : unsigned(63 downto 0);
      variable wrapped  : std_logic;
   begin
      if (rising_edge(clk93)) then
      
         rotated := rotateLeft(shifter_input, shifter_rotate);
         
         for i in 0 to 56 loop
            wrapped := '0';
            if (i / 8 < shifter_rotate(5 downto 3) or (i / 8 = shifter_rotate(5 downto 3) and (i mod 8) < shifter_rotate(2 downto 0))) then
               wrapped := '1';
            end if;
            shifter_output(i) <= rotated(i) and (wrapped xnor shifter_right);
         end loop;
         
         shifter_lostbits <= shifter_lostbits_in or (shifter_right and lostBitsRotate(shifter_input, shifter_rotate));

      end if;
   end process;
   
   -- rounding
   -- overflow/underflow_overwrite include the sign of the result: round to zero/away from zero, none of them is round to nearest
   round_lowbits <= '1' when (shifter_output(2 downto 0) > 0 or shifter_lostbits = '1') else '0';
   
   roundUp <= round_lowbits when (underflow_overwrite = '1') else
              '0'           when (overflow_overwrite = '1') else
              shifter_output(2) and (shifter_output(3) or shifter_output(1) or shifter_output(0) or shifter_lostbits);
   
   -- rounding and negation for toInt with one adder: -(x + 1) = (not x) + 0, -x = (not x) + 1
   round_invert <= (others => round_negate);
   round_sum    <= resize(((('0' & shifter_output(56 downto 3)) xor round_invert) & '1') + ("" & (roundUp xor round_negate)), 56)(55 downto 1);
   
   -- mantissa is zero in case of a carry, so only the exponent must be changed
   round_carry   <= round_sum(53) when (bit64Out = '1') else round_sum(24);
   round_out_exp <= round_in_exp + 1 when (round_carry = '1') else round_in_exp;
   
   round_exp_maxhi <= '1' when (round_in_exp(7 downto 1) = 7x"7F" and (bit64Out = '0' or round_in_exp(10 downto 8) = "111")) else '0';
   round_exp_max   <= round_exp_maxhi and round_in_exp(0);
   
   round_overflow <= round_store and round_exp_maxhi and (round_in_exp(0) or round_carry);
   round_inexact  <= (round_store and round_lowbits) or round_overflow;
   
---------------------------------------------------------------------
--------------- special processing  ---------------------------------
---------------------------------------------------------------------
   
   -- ADD/SUB
   ADD_expdiffAB <= ('0' & expA) - ('0' & expB);
   ADD_expdiffBA <= ('0' & expB) - ('0' & expA);
   
   ADD_shift_result   <= shiftRight(ADD_shift_value, ADD_shift_amount);
   ADD_shift_lostbits <= lostBits(ADD_shift_value, ADD_shift_amount);
   
   ADD_shift_result_or <= ADD_shift_result(ADD_shift_result'left downto 1) & (ADD_shift_result(0) or ADD_shift_lostbits);
   
   ADD_useADD <= '1' when (signA_1  = signB_1 and SUB_start = '0') else
                 '1' when (signA_1 /= signB_1 and SUB_start = '1') else
                 '0';
   
   -- one adder for value1 + shifted, value1 - shifted and shifted - value1. The last is only required with identical exponents
   ADD_invert1 <= (not ADD_useADD) and (ADD_AGrB xnor ADD_swapped);
   ADD_invert2 <= (not ADD_useADD) and (ADD_AGrB xor  ADD_swapped);
   ADD_inverts1 <= (others => ADD_invert1);
   ADD_inverts2 <= (others => ADD_invert2);
   ADD_sum      <= ((('0' & ADD_value1) xor ADD_inverts1) & '1') + ((('0' & ADD_shift_result_or) xor ADD_inverts2) & (not ADD_useADD));
   
   ADD_expOffset <= to_unsigned(55, 12) when (bit64Out = '1') else to_unsigned(26, 12);
   
   -- common exponent calculation, selected by command only
   exp_calcToInt <= op(3) or (op(5) and op(2));
   
   exp_calcB <= (others => '0') when (exp_calcToInt = '1' or op(5) = '1' or op(2) = '1') else -- toInt, CDS, SQRT
                '0' & expB      when (op(0) = '0') else                                       -- MUL
                not ('0' & expB);                                                             -- DIV, value is -expB - 1
   
   exp_calcConst <= to_signed(-1023 - 49, 13) when (exp_calcToInt = '1' and bit64 = '1') else
                    to_signed( -127 - 20, 13) when (exp_calcToInt = '1') else
                    to_signed(127 - 1023, 13) when (op(5) = '1') else -- CDS
                    to_signed(      1023, 13) when ((op(2) = '1' or op(0) = '1') and bit64 = '1') else -- SQRT, DIV
                    to_signed(       127, 13) when (op(2) = '1' or op(0) = '1') else
                    to_signed(     -1023, 13) when (bit64 = '1') else -- MUL
                    to_signed(      -127, 13);
   
   exp_startMax <= '1' when (bit64Out = '1' and exp_calc(12) = '0' and (exp_calc(11) = '1' or exp_calc(10 downto 0) = "11111111111")) else
                   '1' when (bit64Out = '0' and exp_calc(12) = '0' and (exp_calc(11 downto 8) /= "0000" or exp_calc(7 downto 0) = x"FF")) else
                   '0';
   
   process (all)
   begin
      if (SQRT_start = '1') then
         exp_start <= unsigned(exp_calc(11 downto 1));
      elsif (exp_calc(12) = '1') then
         exp_start <= (others => '0');
      elsif (exp_startMax = '1') then
         exp_start    <= (others => '1');
         exp_start(0) <= not DIV_start;
      else
         exp_start <= unsigned(exp_calc(10 downto 0));
      end if;
   end process;
   
   -- absolute value for int to float
   int_sign  <= command_op1(55) when (bit64 = '1') else command_op1(31);
   int_value <= unsigned(resize(signed(command_op1(55 downto 0)), 57)) when (bit64 = '1') else unsigned(resize(signed(command_op1(31 downto 0)), 57));
   int_invert <= (others => int_sign);
   int_abs   <= ((int_value xor int_invert) & '1') + ("" & int_sign);
   
   MUL_carry <= mul_result(105) when (bit64Out = '1') else mul_result(47);
   DIV_carry <= '0' when (SQRT_running = '1') else DIVSQRT_result(55) when (bit64Out = '1') else DIVSQRT_result(26);
   
   -- DIV/SQRT, operands are loaded in every clock cycle while not running, so loading does not depend on command_ena
   DIVSQRT_calc <= DIV_running or SQRT_running or ((DIV_start or SQRT_start) and (not exception_inputInvalid));

   icpu_FPU_sqrt : entity work.cpu_FPU_sqrt
   port map
   (
      clk               => clk93,
                        
      calc              => DIVSQRT_calc,
      sqrt              => op(2),
      bit64             => bit64,
      exp0              => expA(0),
      mant              => mantA,
      mantDiv           => mantB,
      result            => DIVSQRT_result,
      lostBits          => DIVSQRT_lostbits,
      done              => DIVSQRT_complete
   );

---------------------------------------------------------------------
--------------- clocked calculations --------------------------------
---------------------------------------------------------------------

   process (clk93)
   begin
      if (rising_edge(clk93)) then
      
         toInt_store     <= '0';
         toInt_unimpl    <= '0';
         shortcut_store  <= '0';
         
         if (command_ena = '1') then
            flag_inexact        <= '0';
            flag_overflow       <= '0';
            flag_underflow      <= '0';
            flag_divbyzero      <= '0';
            shifter_lostbits_in <= '0';
         end if;
         
         overflow_overwrite <= '0';
         if (roundmode_save = 1)                   then overflow_overwrite <= '1'; end if;
         if (roundmode_save = 2 and signOut = '1') then overflow_overwrite <= '1'; end if;
         if (roundmode_save = 3 and signOut = '0') then overflow_overwrite <= '1'; end if;         
         
         underflow_overwrite <= '0';
         if (roundmode_save = 2 and signOut = '0') then underflow_overwrite <= '1'; end if;
         if (roundmode_save = 3 and signOut = '1') then underflow_overwrite <= '1'; end if;
      
         ---------------------------------
         --------------- common  ---------
         ---------------------------------
         
         -- stage 0, toInt: shift amount, all others: exponent. Division starts with an exponent that is 1 too small
         exp_calc <= resize(signed('0' & expA), 13) + resize(signed(exp_calcB), 13) + exp_calcConst;
         
         -- stage 1
         if (MUL_start = '1' or DIV_start = '1' or SQRT_start = '1' or CDS_start = '1') then
            calc_exp     <= exp_start;
            calc_expLast <= exp_startMax;
         end if;
         
         -- mantissa of MUL/DIV is 1.0 or larger -> exponent + 1. Exponent stays at the maximum if it is already there
         if ((MUL_stage2 = '1' and MUL_carry = '1') or (DIV_running = '1' and DIVSQRT_complete = '1' and DIV_carry = '1')) then
            if (calc_expLast = '0' or calc_exp(0) = '0') then
               calc_exp <= calc_exp + 1;
            end if;
         end if;
         
         if (ADD_stage1 = '1' or CIS_start = '1' or CID_start = '1') then
            calc_exp <= normalize_exp(10 downto 0);
            if (normalize_zero = '1' or normalize_exp(11) = '1') then
               calc_exp <= (others => '0');
            end if;
         end if;
         
         round_in_exp <= calc_exp;
         
         if (MUL_stage3 = '1' or DIV_done = '1') then
            if (calc_exp = 0) then
               flag_underflow <= '1';
               flag_inexact   <= '1';
            end if;
         end if;
         
         round_store <= ADD_stage2 or MUL_stage3 or DIV_done or SQRT_done or CDS_stage1 or CISD_stage3;
         
         -- shifter input must be stable while int to float is waiting
         if (CIS_stage1 = '0' and CID_stage1 = '0' and CISD_stage2 = '0') then
            shifter_right <= '1';
            if (ADD_stage1 = '1' or CIS_start = '1' or CID_start = '1') then
               shifter_input  <= ADD_result;
               shifter_rotate <= normalize_shift(5 downto 0);
               shifter_right  <= normalize_shift(6);
            elsif (MUL_stage2 = '1') then
               if (bit64Out = '1') then
                  shifter_input  <= mul_result(104 downto 48);
                  shifter_rotate <= "11111" & (not MUL_carry);  -- right by 2 or 1
               else
                  shifter_input  <= 10x"0" & mul_result(46 downto 0);
                  shifter_rotate <= "101" & (not MUL_carry) & MUL_carry & MUL_carry; -- right by 21 or 20
               end if;
            elsif (DIV_running = '1' or SQRT_running = '1') then
               shifter_input  <= '0' & DIVSQRT_result;
               shifter_rotate <= "00000" & (not DIV_carry);
               shifter_right  <= '0';
            else -- CDS and toInt
               shifter_input <= 5x"0" & mantA_1;
               if (zeroA_1 = '0' and bit64_1 = '1') then shifter_input(52) <= '1'; end if;
               if (zeroA_1 = '0' and bit64_1 = '0') then shifter_input(23) <= '1'; end if;
               if (toInt_start = '1') then
                  shifter_rotate <= unsigned(exp_calc(5 downto 0));
                  shifter_right  <= exp_calc(12);
                  if (exp_calc(12) = '1' and exp_calc(11 downto 6) /= "111111") then -- everything is shifted out
                     shifter_rotate <= "000001";
                  end if;
               else
                  shifter_rotate <= "100110"; -- right by 26
                  if (exp_calc = 0) then
                     shifter_rotate   <= "100101"; -- right by 27, lowest bit is not checked for inexact
                     shifter_input(0) <= '0';
                  end if;
               end if;
            end if;
         end if;
      
         ---------------------------------
         --------------- ADD/SUB ---------
         ---------------------------------
         ADD_stage1 <= (ADD_start or SUB_start) and (not exception_inputInvalid) and (not outputInvalid_1);
         ADD_stage2 <= ADD_stage1;
         
         -- stage 0
         if (ADD_expdiffBA(11) = '1') then -- expA > expB
            ADD_exp_initial <= expA;
            ADD_value1      <= '0' & mantA & "000";
            ADD_shift_value <= '0' & mantB & "000";
            ADD_swapped     <= '0';
            if (bit64 = '1') then
               ADD_value1(55)      <= not exp0A;
               ADD_shift_value(55) <= not exp0B;
            else
               ADD_value1(26)      <= not exp0A;
               ADD_shift_value(26) <= not exp0B;
            end if;
            ADD_shift_amount <= ADD_expdiffAB(5 downto 0);
            if (ADD_expdiffAB(10 downto 6) > 0 or ADD_expdiffAB(5 downto 3) = "111") then
               ADD_shift_amount <= to_unsigned(55, 6);
            end if;   
         else
            ADD_exp_initial <= expB;
            ADD_value1      <= '0' & mantB & "000";
            ADD_shift_value <= '0' & mantA & "000";
            ADD_swapped     <= '1';
            if (bit64 = '1') then
               ADD_value1(55)      <= not exp0B;
               ADD_shift_value(55) <= not exp0A;
            else
               ADD_value1(26)      <= not exp0B;
               ADD_shift_value(26) <= not exp0A;
            end if;
            ADD_shift_amount <= ADD_expdiffBA(5 downto 0);
            if (ADD_expdiffBA(10 downto 6) > 0 or ADD_expdiffBA(5 downto 3) = "111") then
               ADD_shift_amount <= to_unsigned(55, 6);
            end if;  
         end if;
         
         ADD_AGrB <= cmp_magGreater;

         -- stage 1, register is also used for int to float, where the absolute value is required in the clock cycle after the command
         if ((ADD_start = '1' or SUB_start = '1') and exception_inputInvalid = '0') then
            ADD_result        <= ADD_sum(57 downto 1);
            normalize_expBase <= ('0' & ADD_exp_initial) - ADD_expOffset;
         else
            ADD_result        <= int_abs(57 downto 1);
            normalize_expBase <= (others => '0');
            if (op(0) = '1') then
               normalize_expBase(9 downto 0) <= (others => '1'); -- 1023
            else
               normalize_expBase(6 downto 0) <= (others => '1'); -- 127
            end if;
         end if;
         
         if (ADD_start = '1' or SUB_start = '1') then
            signOut      <= ((not signA_1) and (not ADD_AGrB) and (SUB_start xor signB_1)) or ((signA_1) and (ADD_AGrB or (SUB_start xor signB_1)));
            flag_inexact <= ADD_shift_lostbits;
            
            if (exception_inputInvalid = '0' and outputInvalid_1 = '0' and (infA_1 = '1' or infB_1 = '1')) then
               shortcut_store <= '1';
               shortcut_exp   <= (others => '1');
               ADD_stage1     <= '0';
            end if;
         end if;
         
         -- stage 2
         if (ADD_stage1 = '1') then
            if (normalize_zero = '1') then
               signout <= '0';
            elsif (normalize_exp(11) = '1' or normalize_exp = 0) then
               flag_underflow <= '1';
               flag_inexact   <= '1';
            end if;
         end if;

         ---------------------------------
         --------------- MUL  ------------
         ---------------------------------
         MUL_stage1 <= MUL_start and (not exception_inputInvalid) and (not outputInvalid_1);
         MUL_stage2 <= MUL_stage1;
         MUL_stage3 <= MUL_stage2;
         
         -- stage 1 - DSP delay
         if (MUL_start = '1') then
            signOut        <= signA_1 xor signB_1;
            
            if (exception_inputInvalid = '0' and outputInvalid_1 = '0' and (zeroA_1 = '1' or zeroB_1 = '1' or infA_1 = '1' or infB_1 = '1')) then
               shortcut_store <= '1';
               MUL_stage1     <= '0';
               shortcut_exp   <= (others => not (zeroA_1 or zeroB_1));
            end if;
            
            if (exp_calc(12) = '1') then
               flag_underflow <= '1';
               flag_inexact   <= '1';
            end if;
         end if;
         
         -- stage 2 -> mul/dsp delay
      
         -- stage 3
         if (MUL_stage2 = '1') then
            if (bit64Out = '1' and mul_result(47 downto 0) > 0) then
               flag_inexact        <= '1';
               shifter_lostbits_in <= '1';
            end if;
         end if;
         
         ---------------------------------
         --------------- DIV  ------------
         ---------------------------------

         -- stage 1
         if (DIV_start = '1') then
            signOut        <= signA_1 xor signB_1;
            
            DIV_running <= (not exception_inputInvalid) and (not outputInvalid_1);
            
            if (exception_inputInvalid = '0' and outputInvalid_1 = '0' and (zeroA_1 = '1' or zeroB_1 = '1' or infA_1 = '1' or infB_1 = '1')) then
               shortcut_store <= '1';
               shortcut_exp   <= (others => infA_1 or zeroB_1);
               DIV_running    <= '0';
               if (zeroB_1 = '1') then
                  flag_divbyzero <= '1';
               end if;
            end if;

            if (exp_calc(12) = '1') then
               flag_underflow <= '1';
               flag_inexact   <= '1';
            elsif (exp_startMax = '1') then
               flag_overflow <= (not infA_1) and (not infB_1);
            end if;
            
         end if;
         
         -- stage n- 1
         DIV_done <= '0';
         if (DIV_running = '1' and DIVSQRT_complete = '1') then
            DIV_running    <= '0';
            DIV_done       <= '1';
         end if;
         
         ---------------------------------
         --------------- SQRT ------------
         ---------------------------------       
         
         -- stage 1
         if (SQRT_start = '1') then
            signOut        <= signA_1;
            SQRT_running <= (not exception_inputInvalid) and (not outputInvalid_1);
            
            if (exception_inputInvalid = '0' and outputInvalid_1 = '0' and (zeroA_1 = '1' or infA_1 = '1')) then
               shortcut_store <= '1';
               shortcut_exp   <= (others => infA_1);
               SQRT_running   <= '0';
            end if;
         end if;
         
         -- stage n- 1
         SQRT_done <= '0';
         if (SQRT_running = '1' and DIVSQRT_complete = '1') then
            SQRT_running    <= '0';
            SQRT_done       <= '1';
            flag_inexact    <= '0';
         end if;
         
         if ((DIV_running = '1' or SQRT_running = '1') and DIVSQRT_complete = '1' and DIVSQRT_lostbits = '1') then
            flag_inexact        <= '1';
            shifter_lostbits_in <= '1';
         end if;
         
         ---------------------------------
         --------------- CDS  ------------
         ---------------------------------
         CDS_stage1 <= CDS_start and (not exception_inputInvalid) and (not outputInvalid_1);
         
         -- stage 1
         if (CDS_start = '1') then
         
            if (exception_inputInvalid = '0' and outputInvalid_1 = '0' and infA_1 = '1') then
               shortcut_store <= '1';
               shortcut_exp   <= (others => '1');
               CDS_stage1     <= '0';
            end if;
         
            signOut        <= signA_1;
            if (exp_calc(12) = '1') then
               if (zeroA_1 = '0') then
                  flag_inexact   <= '1';
                  flag_underflow <= '1';
               end if;
            elsif (exp_startMax = '1') then
               if (infA_1 = '0') then
                  flag_inexact   <= '1';
                  flag_overflow  <= '1';
               end if;
            elsif (exp_calc = 0) then
               flag_underflow <= '1';
            end if;
         end if;
         
         ---------------------------------
         --------------- CIS / CID -------
         ---------------------------------
         CIS_stage1 <= CIS_start and (not exception_checkInputConvert2F);
         CID_stage1 <= CID_start and (not exception_checkInputConvert2F);
         CISD_stage2 <= CIS_stage1 or CID_stage1;
         CISD_stage3 <= CISD_stage2;
         
         -- stage 1
         if (CIS_start = '1' or CID_start = '1') then
            signOut       <= signA_1;
         end if;
         
         ---------------------------------
         --------------- toInt     -------
         ---------------------------------
         toInt_stage1 <= toInt_start and (not exception_inputInvalid);
         toInt_stage2 <= toInt_stage1;
         round_negate <= toInt_stage1 and signOut;
         
         -- stage 0
         if (bit64 = '1') then
            if ((op >= 8 and op <= 11) or op = 16#25#) then -- 64bit output
               toInt_limitExp <= 11x"434";
            else
               toInt_limitExp <= 11x"41E";
            end if;
         else
            if ((op >= 8 and op <= 11) or op = 16#25#) then -- 64bit output
               toInt_limitExp <= 11x"0B4";
            else
               toInt_limitExp <= 11x"09E";
            end if;
         end if;
                  
         -- stage 1
         if (toInt_start = '1') then
         
            signOut <= signA_1;
            
            -- check overflow
            if (expA_1 >= toInt_limitExp) then
               if (signA_1 = '0' or expA_1 > toInt_limitExp or mantA_1 > 0 or bit64Out = '1') then
                  toInt_unimpl <= '1';
                  toInt_stage1 <= '0';
               end if;
            end if;
            
         end if;
         
         -- stage 2 -- shifting
         
         -- stage 3
         if (toInt_stage2 = '1') then
         
            -- store result
            toInt_store  <= '1';
            flag_inexact <= round_lowbits;
            toInt_Result <= round_sum;
            
            -- overflow check
            if ((round_sum(31) = '1' and bit64Out = '0') and signOut = '0') then
               toInt_store   <= '0';
               toInt_unimpl  <= '1';
            end if;

         end if;
         
         -- don't finish a long calculation after reset
         if (reset = '1') then
            DIV_running  <= '0';
            SQRT_running <= '0';
         end if;
         
      end if;
   end process;

   -- synthesis translate_off
   process (clk93)
   begin
      if (rising_edge(clk93)) then

         if (reset = '1') then
            debug_calc_count <= 0;
         else  
            if (command_ena = '1') then
               debug_calc_count <= debug_calc_count + 1;
            end if;
         end if;
      end if;
   end process;
   
   goutput : if 1 = 1 generate
   begin
   
      process
         file outfile      : text;
         variable f_status : FILE_OPEN_STATUS;
         variable line_out : line;
         
         variable export_op   : unsigned(31 downto 0);
         variable export_rm   : std_logic;
         variable export_r1   : unsigned(63 downto 0);
         variable export_r2   : unsigned(63 downto 0);
         variable export_rs   : unsigned(63 downto 0);
         variable export_csrb : unsigned(31 downto 0);
         variable export_csra : unsigned(31 downto 0);
         variable export_cfb  : std_logic;
         variable export_cfa  : std_logic;
         variable export_e    : std_logic;
         
         variable export_next : std_logic := '0';
      begin
   
         file_open(f_status, outfile, "R:\\fpu_fpga.txt", write_mode);
         file_close(outfile);
         
         file_open(f_status, outfile, "R:\\fpu_fpga.txt", append_mode);
         
         while (true) loop
            
            wait until rising_edge(clk93);
            
            if (FPUWriteEnable = '1') then
               export_rs   := FPUWriteData;
            end if;
            
            if (export_next = '1') then
               export_next := '0';
            
               export_csra := 7x"0" & csr;
               export_cfa  := csr_compare;
               
               write(line_out, string'("OP ")); 
               write(line_out, to_hstring(export_op));              
               if (export_rm = '1') then write(line_out, string'(" RM 1")); else write(line_out, string'(" RM 0")); end if;              
               write(line_out, string'(" R1 ")); 
               write(line_out, to_hstring(export_r1));               
               write(line_out, string'(" R2 ")); 
               write(line_out, to_hstring(export_r2));               
               write(line_out, string'(" RS ")); 
               write(line_out, to_hstring(export_rs));               
               write(line_out, string'(" CSRB ")); 
               write(line_out, to_hstring(export_csrb));               
               write(line_out, string'(" CSRA ")); 
               write(line_out, to_hstring(export_csra));     
               if (export_cfb = '1') then write(line_out, string'(" CFB 1")); else write(line_out, string'(" CFB 0")); end if;
               if (export_cfa = '1') then write(line_out, string'(" CFA 1")); else write(line_out, string'(" CFA 0")); end if;
               if (export_e   = '1') then write(line_out, string'(" E 1"));   else write(line_out, string'(" E 0")); end if;
               
               writeline(outfile, line_out);
            end if;

            if (command_ena = '1') then
               export_op   := command_code;
               export_rm   := fpuRegMode;
               export_r1   := command_op1;
               export_r2   := command_op2;
               export_rs   := (others => '0');
               export_csrb := 7x"0" & csr;
               export_cfb  := csr_compare;
               export_e    := '0';
            end if;
            
            if (exceptionFPU = '1') then
               export_e    := '1';
               export_next := '1';
            end if;
            
            if (command_done = '1') then
               export_next := '1';
            end if;
            
         end loop;
         
      end process;
   
   end generate goutput;
   
  -- synthesis translate_on

end architecture;
