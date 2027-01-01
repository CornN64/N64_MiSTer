library IEEE;
use IEEE.std_logic_1164.all;  
use IEEE.numeric_std.all;   
use STD.textio.all;

library mem;
use work.pFunctions.all;
use work.pRSP.all;

entity RSP_core is
   port 
   (
      clk1x                 : in  std_logic;
      clk2x                 : in  std_logic;
      clk2xIndex            : in  std_logic;
      ce_1x                 : in  std_logic;
      reset_1x              : in  std_logic;
      
      PC_trigger            : in  std_logic;
      PC_in                 : in  unsigned(11 downto 0);
      PC_out                : out unsigned(11 downto 0);
      break_out             : out std_logic;
      
      imem_addr_even        : out std_logic_vector(8 downto 0);
      imem_addr_odd         : out std_logic_vector(8 downto 0);
      imem_data_even        : in  std_logic_vector(31 downto 0);
      imem_data_odd         : in  std_logic_vector(31 downto 0);
      imem_class_even       : in  tRSPclass;
      imem_class_odd        : in  tRSPclass;
      
      dmem_addr             : out tDMEMarray;
      dmem_dataWrite        : out tDMEMarray;
      dmem_ReadEnable       : out std_logic;
      dmem_WriteEnable      : out std_logic_vector(15 downto 0);
      dmem_dataRead         : in  tDMEMarray;
      
      reg_addr              : out unsigned(4 downto 0);
      reg_dataWrite         : out unsigned(31 downto 0);
      reg_RSP_read          : out std_logic;
      reg_RDP_read          : out std_logic;
      reg_RSP_write         : out std_logic;
      reg_RDP_write         : out std_logic;
      reg_RSP_dataRead      : in  unsigned(31 downto 0);
      reg_RDP_dataRead      : in  unsigned(31 downto 0);
      
      error_instr           : out std_logic := '0';
      error_stall           : out std_logic := '0';
      
      ss_reg_we             : in  std_logic;
      ss_vreg_we            : in  std_logic;
      ss_regs_addr          : in  unsigned(4 downto 0);
      ss_vregs_addr         : in  unsigned(2 downto 0);
      ss_regs_data          : in  std_logic_vector(31 downto 0)
   );
end entity;

architecture arch of RSP_core is
     
   -- register file
   signal regs_address_a               : std_logic_vector(4 downto 0);
   signal regs_data_a                  : std_logic_vector(31 downto 0);
   signal regs_wren_a                  : std_logic;
   signal regs1_address_b              : std_logic_vector(4 downto 0);
   signal regs1_q_b                    : std_logic_vector(31 downto 0);
   signal regs2_address_b              : std_logic_vector(4 downto 0);
   signal regs2_q_b                    : std_logic_vector(31 downto 0);  
   
   -- vector regs
   type t_vec_addr is array(0 to 7) of std_logic_vector(4 downto 0);
   signal vec_addr_a                   : t_vec_addr;
   signal vec_addr_b_1                 : std_logic_vector(4 downto 0);
   signal vec_addr_b_2                 : std_logic_vector(4 downto 0);
   signal vec_addr_b_3                 : t_vec_addr;
   
   type t_vec_data is array(0 to 15) of std_logic_vector(7 downto 0);
   signal vec_data_a                   : t_vec_data;
   signal vec_data_b_1                 : t_vec_data;
   signal vec_data_b_2                 : t_vec_data;
   signal vec_data_b_3                 : t_vec_data;
   
   signal vec_writeEna                 : std_logic_vector(15 downto 0);
   
   -- vector register writeback, both can happen in the same clk1x cycle
   signal vecSU_addr                   : t_vec_addr;
   signal vecSU_data                   : t_vec_data;
   signal vecSU_writeEna               : std_logic_vector(15 downto 0) := (others => '0');
   signal vecVU_addr                   : std_logic_vector(4 downto 0);
   signal vecVU_data                   : t_vec_data;
   signal vecVU_writeEna               : std_logic_vector(7 downto 0) := (others => '0');
   
   -- other register
   signal PC                           : unsigned(11 downto 0) := (others => '0');               
   
   signal stall2                       : std_logic := '0';
   signal stall3                       : std_logic := '0';
   signal stall                        : unsigned(2 downto 1) := (others => '0');           
               
-- synthesis translate_off
   signal opcode1                      : unsigned(31 downto 0) := (others => '0');
   signal opcode2                      : unsigned(31 downto 0) := (others => '0');
   signal opcode3                      : unsigned(31 downto 0) := (others => '0');
   signal opcode4                      : unsigned(31 downto 0) := (others => '0');
   -- second instruction, when issued together
   signal pair1                        : std_logic := '0';
   signal pair2                        : std_logic := '0';
   signal pair3                        : std_logic := '0';
   signal pair4                        : std_logic := '0';
   signal opcodeB1                     : unsigned(31 downto 0) := (others => '0');
   signal opcodeB2                     : unsigned(31 downto 0) := (others => '0');
   signal opcodeB3                     : unsigned(31 downto 0) := (others => '0');
   signal opcodeB4                     : unsigned(31 downto 0) := (others => '0');
-- synthesis translate_on  
  
-- synthesis translate_off
   signal PCold1                       : unsigned(11 downto 0) := (others => '0');
   signal PCold2                       : unsigned(11 downto 0) := (others => '0');
   signal PCold3                       : unsigned(11 downto 0) := (others => '0');
   signal PCold4                       : unsigned(11 downto 0) := (others => '0');
-- synthesis translate_on
   
   signal value1                       : unsigned(31 downto 0) := (others => '0');
   signal value2                       : unsigned(31 downto 0) := (others => '0');
               
   -- stage 1          
   
   -- regs           
   signal fetchNew                     : std_logic := '0';
   signal fetchNoPair                  : std_logic := '0';  -- first instruction at branch target can only be paired when 8 byte aligned
            
   -- stage 2  
   -- wires
   signal opcodeSU                     : unsigned(31 downto 0) := (others => '0');
   signal opcodeVU                     : unsigned(31 downto 0) := (others => '0');
   signal classSU                      : tRSPclass;
   signal class0                       : tRSPclass;
   signal class1                       : tRSPclass;
   signal selectSUodd                  : std_logic;
   signal issuePair                    : std_logic;
   signal issueSU                      : std_logic;
   signal issueVU                      : std_logic;
   signal vectorConflict               : std_logic;
   signal flagConflict                 : std_logic;
   
   signal decImmData                   : unsigned(15 downto 0);
   signal decSource1                   : unsigned(4 downto 0);
   signal decSource2                   : unsigned(4 downto 0);
   signal decOP                        : unsigned(5 downto 0);
   signal decFunct                     : unsigned(5 downto 0);
   signal decShamt                     : unsigned(4 downto 0);
   signal decRD                        : unsigned(4 downto 0);
   signal decTarget                    : unsigned(4 downto 0);
   signal decJumpTarget                : unsigned(25 downto 0);
   
   signal decVT                        : unsigned(4 downto 0);
   signal decVS                        : unsigned(4 downto 0);
   signal decVD                        : unsigned(4 downto 0);
   signal decVectorFunct               : unsigned(5 downto 0);
   signal decVectorElement             : unsigned(3 downto 0);
   signal decVectorDestEle             : unsigned(2 downto 0);
   signal decVectorMfcE                : unsigned(3 downto 0);
   signal decSUVectorReg               : unsigned(4 downto 0);   -- vector register that is read or written by SU instruction
   signal decSUVectorGroup             : std_logic;              -- LTV/STV: accesses group of 8 vector registers
   
   signal hazardVU                     : unsigned(1 to 3);
   signal hazardSU                     : unsigned(1 to 3);
   
   --regs    
   signal decodeStallcount             : integer range 0 to 2 := 0;
   
   signal decodeNew                    : std_logic := '0';
   signal decodeImmData                : unsigned(15 downto 0) := (others => '0');
   signal decodeSource1                : unsigned(4 downto 0) := (others => '0');
   signal decodeSource2                : unsigned(4 downto 0) := (others => '0');
   signal decodeValue1                 : unsigned(31 downto 0) := (others => '0');
   signal decodeValue2                 : unsigned(31 downto 0) := (others => '0');
   signal decodeShamt                  : unsigned(4 downto 0) := (others => '0');
   signal decodeRD                     : unsigned(4 downto 0) := (others => '0');
   signal decodeTarget                 : unsigned(4 downto 0) := (others => '0');
   signal decodeJumpTarget             : unsigned(25 downto 0) := (others => '0');
   signal decodeForwardValue1          : std_logic := '0';
   signal decodeForwardValue2          : std_logic := '0';
   signal decodeUseImmidateValue2      : std_logic := '0';
   signal decodeImmidateExtend         : std_logic := '0';  -- upper half of immidiate value
   signal decodeSubtract               : std_logic := '0';
   signal decodeCompareSigned          : std_logic := '0';
   signal decodeShiftRight             : std_logic := '0';
   signal decodeShiftSigned            : std_logic := '0';
   signal decodeShiftAmountType        : std_logic := '0';
   signal decodeWriteEnable            : std_logic := '0';
   signal decode_break                 : std_logic := '0';
   signal decodeReadEnable             : std_logic := '0';
   signal decodeReadRSPReg             : std_logic := '0';
   signal decodeReadRDPReg             : std_logic := '0';   
   signal decodeWriteRSPReg            : std_logic := '0';
   signal decodeWriteRDPReg            : std_logic := '0';
   signal decodeRegAddr                : unsigned(4 downto 0) := (others => '0');
   signal decodeMemOffset              : signed(15 downto 0) := (others => '0');
   
   signal decodeVectorNew              : std_logic := '0';
   signal decodeVectorNext             : std_logic := '0';
   signal decodeVectorSign1            : std_logic := '0';
   signal decodeVectorSign2            : std_logic := '0';
   signal decodeVectorValue1           : t_vec_data;
   signal decodeVectorValue2           : t_vec_data;
   signal decodeSUVectorValue          : t_vec_data;
   -- operands for the multipliers: sign extension, shift for fractional calculation and rounding(multiply by 1) already applied
   type t_vec_mul1 is array(0 to 7) of signed(16 downto 0);
   type t_vec_mul2 is array(0 to 7) of signed(17 downto 0);
   signal decodeVectorMul1             : t_vec_mul1 := (others => (others => '0'));
   signal decodeVectorMul2             : t_vec_mul2 := (others => (others => '0'));
   signal decodeVectorFunct            : unsigned(5 downto 0) := (others => '0');
   -- decoded calculation type for RSP_vector, see there
   signal decodeVectorMulAcc           : std_logic := '0';
   signal decodeVectorMulHigh          : std_logic := '0';
   signal decodeVectorMulLow           : std_logic := '0';
   signal decodeVectorMulRound         : std_logic := '0';
   signal decodeVectorMulVMULQ         : std_logic := '0';
   signal decodeVectorMulVMACQ         : std_logic := '0';
   signal decodeVectorMulVRND          : std_logic := '0';
   signal decodeVectorMulVRNDN         : std_logic := '0';
   signal decodeVectorAddCarry         : std_logic := '0';
   signal decodeVectorAddFlags         : std_logic := '0';
   signal decodeVectorCalcSub          : std_logic := '0';
   signal decodeVectorCalcCompare      : std_logic := '0';
   signal decodeVectorCompareEqual     : std_logic := '0';
   signal decodeVectorCompareInvert    : std_logic := '0';
   signal decodeVectorCalcClip         : std_logic := '0';
   signal decodeVectorCalcVCL          : std_logic := '0';
   signal decodeVectorCalcVCH          : std_logic := '0';
   signal decodeVectorCalcVMRG         : std_logic := '0';
   signal decodeVectorCalcVABS         : std_logic := '0';
   signal decodeVectorCalcSingle       : std_logic := '0';
   signal decodeVectorAccLowWrite      : std_logic := '0';
   signal decodeVectorWriteVCO         : std_logic := '0';
   signal decodeVectorOutZero          : std_logic := '0';
   signal decodeVectorOutSigned        : std_logic := '0';
   signal decodeVectorOutClampMac      : std_logic := '0';
   signal decodeVectorOutClampAdd      : std_logic := '0';
   signal decodeVectorOutClampVMACU    : std_logic := '0';
   signal decodeVectorOutClampMPEG     : std_logic := '0';
   signal decodeVectorAddMode          : std_logic_vector(1 downto 0) := (others => '0');
   signal decodeVectorLogicTable       : std_logic_vector(3 downto 0) := (others => '0');
   signal decodeVectorAccLowSelect     : std_logic_vector(1 downto 0) := (others => '0');
   signal decodeVectorOutSelect        : std_logic_vector(1 downto 0) := (others => '0');
   signal decodeVectorDivCalc          : std_logic := '0';  -- VRCP, VRCPL, VSRQ, VSRQL
   signal decodeVectorDivHigh          : std_logic := '0';  -- VRCPH, VRSQH
   signal decodeVectorDivSqrt          : std_logic := '0';
   signal decodeVectorDivSingle        : std_logic := '0';
   signal decodeVectorValueDiv         : std_logic_vector(15 downto 0) := (others => '0');
   signal decodeVectorAddrWrap         : std_logic := '0';
   signal decodeVectorAddrWrap8        : std_logic := '0';
   signal decodeVectorWriteEnable      : std_logic := '0';
   signal decodeVectorWriteMux         : std_logic := '0';
   signal decodeVectorReadEnable       : std_logic := '0';
   signal decodeVectorShiftEnable      : unsigned(15 downto 0) := (others => '0');
   signal decodeVectorShiftLftEna      : unsigned(15 downto 0) := (others => '0');
   signal decodeVectorElement          : unsigned(3 downto 0);
   signal decodeVectorDestEle          : unsigned(2 downto 0);
   signal decodeVectorMfcE             : unsigned(3 downto 0);
   signal decodeVectorMFC2Even         : unsigned(2 downto 0);
   signal decodeVectorBEShift          : unsigned(3 downto 0);
   signal decodeVectorSFVHigh          : std_logic := '0';
   signal decodeVectorTranspose        : std_logic := '0';
   signal decodeVectorMTC2             : std_logic := '0';
   signal decode_set_vco               : std_logic := '0';
   signal decode_set_vcc               : std_logic := '0';
   signal decode_set_vce               : std_logic := '0';
   signal decodeVectorStoreMACHigh     : std_logic := '0';
   
   signal decodeIsBranch               : std_logic := '0';
   signal decodeVT                     : unsigned(4 downto 0);
   signal decodeVS                     : unsigned(4 downto 0);
   signal decodeVD                     : unsigned(4 downto 0);
   signal decodeSUVectorReg            : unsigned(4 downto 0);
   signal decodeSUVectorGroup          : std_logic;
   signal decodeVectorOffsetMfcE       : unsigned(3 downto 0);
   
   signal decUseVT                     : unsigned(4 downto 0);
   signal decUseVS                     : unsigned(4 downto 0);
   signal decUseSUVectorReg            : unsigned(4 downto 0);
   signal decUseSUVectorGroup          : std_logic; 
   signal decUseVectorMfcE             : unsigned(3 downto 0);
   
   -- vector registers written by the last 3 issued groups
   type t_lastTarget is array(1 to 3) of unsigned(4 downto 0);
   signal lastVUWrite                  : std_logic_vector(1 to 3) := (others => '0');
   signal lastVUTarget                 : t_lastTarget := (others => (others => '0'));
   signal lastSUWrite                  : std_logic_vector(1 to 3) := (others => '0');
   signal lastSUGroup                  : std_logic_vector(1 to 3) := (others => '0');
   signal lastSUTarget                 : t_lastTarget := (others => (others => '0'));
   
   type t_decodeLogicFuncType is
   (
      LOGICFUNC_AND,
      LOGICFUNC_OR,
      LOGICFUNC_XOR,
      LOGICFUNC_NOR
   );
   signal decodeLogicFuncType : t_decodeLogicFuncType;    

   type t_decodeBranchType is
   (
      BRANCH_OFF,
      BRANCH_ALWAYS_REG,
      BRANCH_JUMPIMM,
      BRANCH_BRANCH_BLTZ,
      BRANCH_BRANCH_BGEZ, 
      BRANCH_BRANCH_BEQ,
      BRANCH_BRANCH_BNE,
      BRANCH_BRANCH_BLEZ,
      BRANCH_BRANCH_BGTZ
   );
   signal decodeBranchType    : t_decodeBranchType;   

   -- encoded by hand, otherwise synthesis uses one hot encoding with much larger multiplexers
   constant RESULTMUX_ADD        : std_logic_vector(1 downto 0) := "00";
   constant RESULTMUX_LOGIC      : std_logic_vector(1 downto 0) := "01";
   constant RESULTMUX_SHIFT      : std_logic_vector(1 downto 0) := "10";
   constant RESULTMUX_OTHER      : std_logic_vector(1 downto 0) := "11";
   signal decodeResultMux        : std_logic_vector(1 downto 0) := (others => '0');
   
   constant RESULTOTHER_VECTOR   : std_logic_vector(2 downto 0) := "000";
   constant RESULTOTHER_VCO      : std_logic_vector(2 downto 0) := "001";
   constant RESULTOTHER_VCC      : std_logic_vector(2 downto 0) := "010";
   constant RESULTOTHER_VCE      : std_logic_vector(2 downto 0) := "011";
   constant RESULTOTHER_PC       : std_logic_vector(2 downto 0) := "100";
   constant RESULTOTHER_BIT      : std_logic_vector(2 downto 0) := "101";
   constant RESULTOTHER_LUI      : std_logic_vector(2 downto 0) := "110";
   signal decodeResultOther      : std_logic_vector(2 downto 0) := (others => '0');

   type CPU_LOADTYPE is
   (
      LOADTYPE_SBYTE,
      LOADTYPE_SWORD,
      LOADTYPE_DWORD,
      LOADTYPE_BYTE,
      LOADTYPE_WORD
   );
   signal decodeLoadType               : CPU_LOADTYPE;   
   
   type VECTOR_LOADTYPE is
   (
      VECTORLOADTYPE_LBV,
      VECTORLOADTYPE_LSV,
      VECTORLOADTYPE_LLV,
      VECTORLOADTYPE_LDV,
      VECTORLOADTYPE_LQV,
      VECTORLOADTYPE_LRV,
      VECTORLOADTYPE_LPV,
      VECTORLOADTYPE_LUV,
      VECTORLOADTYPE_LHV,
      VECTORLOADTYPE_LFV,
      VECTORLOADTYPE_LTV
   );
   signal decodeVectorLoadType         : VECTOR_LOADTYPE;   
   
   type VECTORBETYPE is
   (
      VECTORBETYPE_ROTATELEFTADDR,
      VECTORBETYPE_SHIFTLEFTADDR,
      VECTORBETYPE_SHIFTLEFTADDRNOT
   );
   signal decodeVectorBEType          : VECTORBETYPE;   
   
   type VECTORMEMMUXTYPE is
   (
      VECTORMEMMUXTYPE_MOD_ADDR_E,
      VECTORMEMMUXTYPE_MOD_ADDR_E2,
      VECTORMEMMUXTYPE_MOD_ADDR_E3
   );
   signal decodeVectorMemMuxType      : VECTORMEMMUXTYPE;
   
   type VECTORSTORE7MODETYPE is
   (
      VECTORSTORE7MODETYPE_NONE,
      VECTORSTORE7MODETYPE_HIGH,
      VECTORSTORE7MODETYPE_LOW,
      VECTORSTORE7MODETYPE_ALL
   );
   signal decodeVectorStore7Mode      : VECTORSTORE7MODETYPE;
      
   -- stage 3   
   signal value2_muxed                 : unsigned(31 downto 0);
   signal value2_adder                 : unsigned(31 downto 0);
   signal calcResult_sum               : unsigned(33 downto 0);
   signal calcResult_add               : unsigned(31 downto 0);
   signal calcResult_logic             : unsigned(31 downto 0);
   signal calcMemAddr                  : unsigned(31 downto 0);
   
   signal calcResult_bit               : unsigned(31 downto 0);
   
   signal executeShamt                 : unsigned(4 downto 0);
   signal shiftValue                   : signed(32 downto 0);
   signal calcResult_shiftL            : unsigned(31 downto 0);
   signal calcResult_shiftR            : unsigned(31 downto 0);
   
   signal cmpEqual                     : std_logic;
   signal cmpNegative                  : std_logic;
   signal cmpZero                      : std_logic;
   signal PCnext                       : unsigned(11 downto 0) := (others => '0');
   signal PCnextBranch                 : unsigned(17 downto 0) := (others => '0');
   signal PCnextIssue                  : unsigned(11 downto 0) := (others => '0');
   signal FetchAddr                    : unsigned(11 downto 0) := (others => '0');
   signal branchTaken                  : std_logic;
   
   signal calcResult_shift             : unsigned(31 downto 0);
   signal resultOther                  : unsigned(31 downto 0);
   signal resultDataMuxed              : unsigned(31 downto 0);
   
   signal vco                          : unsigned(15 downto 0);
   signal vcc                          : unsigned(15 downto 0);
   signal vce                          : unsigned(7 downto 0);
   signal MFC2_value                   : std_logic_vector(15 downto 0);
   
   -- precalc
   signal exeVectorBE                  : std_logic_vector(15 downto 0) := (others => '0');
   signal exeMemRotate                 : unsigned(3 downto 0);   -- rotation between DMEM address and vector element
   signal exeVectorStartCalc           : std_logic;
   
   --regs         
   signal executeNew                   : std_logic := '0';
   signal executeStallFromMEM          : std_logic := '0';
   signal resultWriteEnable            : std_logic := '0';
   signal resultTarget                 : unsigned(4 downto 0) := (others => '0');
   signal resultData                   : unsigned(31 downto 0) := (others => '0');
   signal executeMemReadEnable         : std_logic := '0';
   signal executeLoadType              : CPU_LOADTYPE;
   signal executeReadRSPReg            : std_logic := '0';
   signal executeReadRDPReg            : std_logic := '0';
   
   signal executeVectorNew             : std_logic := '0';
   signal executeVectorTarget          : unsigned(4 downto 0) := (others => '0');
   signal executeVectorReadEnable      : std_logic := '0';
   signal executeVectorBE              : std_logic_vector(15 downto 0) := (others => '0');
   signal executeVectorClearLower      : std_logic := '0';
   signal executeVectorShiftDown       : std_logic := '0';
   signal executeVectorTranspose       : std_logic := '0';
   signal executeVectorReadTarget      : unsigned(4 downto 0) := (others => '0');
   signal executeVectorWritebackEna    : std_logic_vector(7 downto 0);
   type texecuteVectorWritebackData is array(0 to 7) of std_logic_vector(15 downto 0);
   signal executeVectorWritebackData   : texecuteVectorWritebackData;
   signal executeVectorMfcE            : unsigned(3 downto 0) := (others => '0');
   signal executeVectorMTC2            : std_logic := '0';
   signal ss_vreg_we_1                 : std_logic := '0';
   signal ss_vregs_addr_1              : unsigned(2 downto 0) := (others => '0');
   signal executeVectorMTC2Data        : std_logic_vector(15 downto 0) := (others => '0');
   signal executeVectorOutSelect       : std_logic_vector(1 downto 0) := (others => '0');
   signal executeVectorOutZero         : std_logic := '0';
   signal executeVectorOutSigned       : std_logic := '0';
   signal executeVectorOutClampMac     : std_logic := '0';
   signal executeVectorOutClampAdd     : std_logic := '0';
   signal executeVectorOutClampVMACU   : std_logic := '0';
   signal executeVectorOutClampMPEG    : std_logic := '0';
   signal executeDivSqrtWritebackEna   : std_logic := '0';
   signal executeDivSqrtWritebackData  : std_logic_vector(15 downto 0) := (others => '0');
   
   
   signal executeReadRotate            : unsigned(3 downto 0) := (others => '0');
   signal executeVectorSource          : std_logic_vector(1 downto 0) := (others => '0'); -- upper byte of element: 00 = every 2nd byte, 01 = every byte, 10 = every 4th byte, 11 = MTC2
   
   -- stage 4 
   -- reg      
   signal writebackNew                 : std_logic := '0';
   signal writebackStallFromMEM        : std_logic := '0';
   signal writebackTarget              : unsigned(4 downto 0) := (others => '0');
   signal writebackData                : unsigned(31 downto 0) := (others => '0');
   signal writebackWriteEnable         : std_logic := '0';
   signal dmem_dataRotated             : tDMEMarray;
   signal dmem_dataRead32              : std_logic_vector(31 downto 0);

   signal debugStallcounter            : unsigned(12 downto 0);
   
   -- export
-- synthesis translate_off
   type tRegs is array(0 to 31) of unsigned(31 downto 0);
   signal regs                         : tRegs := (others => (others => '0'));
   
   type tVregs is array(0 to 31, 0 to 7) of unsigned(15 downto 0);
   signal Vregs : tVregs :=  (others => (others => (others => '0')));   
   
   type tAccu is array(0 to 7) of unsigned(47 downto 0);
   signal accu : tAccu :=  (others => (others => '0'));
      
   signal dmem_addr_1            : tDMEMarray;
   signal dmem_addr_2            : tDMEMarray;
   signal dmem_addr_3            : tDMEMarray;
   signal dmem_dataWrite_1       : tDMEMarray;
   signal dmem_dataWrite_2       : tDMEMarray;
   signal dmem_dataWrite_3       : tDMEMarray;
   signal dmem_WriteEnable_1     : std_logic_vector(15 downto 0);
   signal dmem_WriteEnable_2     : std_logic_vector(15 downto 0);
   signal dmem_WriteEnable_3     : std_logic_vector(15 downto 0);
   
   signal export_vco             : unsigned(15 downto 0);
   signal export_vcc             : unsigned(15 downto 0);
   signal export_vce             : unsigned(7 downto 0);
   
   signal ce_1x_1                : std_logic := '0';
   signal writeDoneNew           : std_logic := '0';
-- synthesis translate_on
   
begin 

   -- common
   stall        <= stall3 & stall2;

--##############################################################
--############################### register file
--##############################################################
   iregisterfile1 : entity mem.RamMLAB
	GENERIC MAP 
   (
      width      => 32,
      widthad    => 5
	)
	PORT MAP (
      inclock    => clk1x,
      wren       => regs_wren_a,
      data       => regs_data_a,
      wraddress  => regs_address_a,
      rdaddress  => regs1_address_b,
      q          => regs1_q_b
	);
   
   regs_wren_a    <= writebackWriteEnable;
   
   regs_data_a    <= std_logic_vector(writebackData);
                     
   regs_address_a <= std_logic_vector(writebackTarget);
   
   regs1_address_b <= std_logic_vector(decSource1);
   regs2_address_b <= std_logic_vector(decSource2);
   
   iregisterfile2 : entity mem.RamMLAB
	GENERIC MAP 
   (
      width      => 32,
      widthad    => 5
	)
	PORT MAP (
      inclock    => clk1x,
      wren       => regs_wren_a,
      data       => regs_data_a,
      wraddress  => regs_address_a,
      rdaddress  => regs2_address_b,
      q          => regs2_q_b
	);
   
--##############################################################
--############################### vector regs
--##############################################################

   -- 2 write ports: SU result is written in the first half of the clk1x cycle, VU result in the second half
   -- instructions writing to the same register are never issued together, so the order doesn't matter
   process (all)
   begin
      for i in 0 to 7 loop
         if (clk2xIndex = '1') then
            vec_addr_a(i)               <= vecSU_addr(i);
            vec_data_a((i * 2) + 0)     <= vecSU_data((i * 2) + 0);
            vec_data_a((i * 2) + 1)     <= vecSU_data((i * 2) + 1);
            vec_writeEna((i * 2) + 0)   <= vecSU_writeEna((i * 2) + 0);
            vec_writeEna((i * 2) + 1)   <= vecSU_writeEna((i * 2) + 1);
         else
            vec_addr_a(i)               <= vecVU_addr;
            vec_data_a((i * 2) + 0)     <= vecVU_data((i * 2) + 0);
            vec_data_a((i * 2) + 1)     <= vecVU_data((i * 2) + 1);
            vec_writeEna((i * 2) + 0)   <= vecVU_writeEna(i);
            vec_writeEna((i * 2) + 1)   <= vecVU_writeEna(i);
         end if;
      end loop;
   end process;

   -- both bytes of an element share one MLAB with byte enables
   gVectorRegs : for i in 0 to 7 generate
      signal ram_data : std_logic_vector(15 downto 0);
      signal ram_be   : std_logic_vector(1 downto 0);
      signal ram_q1   : std_logic_vector(15 downto 0);
      signal ram_q2   : std_logic_vector(15 downto 0);
      signal ram_q3   : std_logic_vector(15 downto 0);
   begin
      ram_data   <= vec_data_a((i * 2) + 1) & vec_data_a(i * 2);
      ram_be     <= vec_writeEna((i * 2) + 1) & vec_writeEna(i * 2);
      
      iregisterfile1 : entity mem.RamMLAB_be
      GENERIC MAP 
      (
         width         => 16,
         width_byteena => 2,
         widthad       => 5
      )
      PORT MAP (
         inclock    => clk2x,
         byteena    => ram_be,
         data       => ram_data,
         wraddress  => vec_addr_a(i),
         rdaddress  => vec_addr_b_1,
         q          => ram_q1
      );
      vec_data_b_1((i * 2) + 1) <= ram_q1(15 downto 8);
      vec_data_b_1((i * 2) + 0) <= ram_q1( 7 downto 0);
      
      iregisterfile2 : entity mem.RamMLAB_be
      GENERIC MAP 
      (
         width         => 16,
         width_byteena => 2,
         widthad       => 5
      )
      PORT MAP (
         inclock    => clk2x,
         byteena    => ram_be,
         data       => ram_data,
         wraddress  => vec_addr_a(i),
         rdaddress  => vec_addr_b_2,
         q          => ram_q2
      );
      vec_data_b_2((i * 2) + 1) <= ram_q2(15 downto 8);
      vec_data_b_2((i * 2) + 0) <= ram_q2( 7 downto 0);
      
      iregisterfile3 : entity mem.RamMLAB_be
      GENERIC MAP 
      (
         width         => 16,
         width_byteena => 2,
         widthad       => 5
      )
      PORT MAP (
         inclock    => clk2x,
         byteena    => ram_be,
         data       => ram_data,
         wraddress  => vec_addr_a(i),
         rdaddress  => vec_addr_b_3(i),
         q          => ram_q3
      );
      vec_data_b_3((i * 2) + 1) <= ram_q3(15 downto 8);
      vec_data_b_3((i * 2) + 0) <= ram_q3( 7 downto 0);
      
   end generate;
   
--##############################################################
--############################### stage 1
--##############################################################
   
   PC_out <= PC;
   
   -- always fetch 2 instructions: FetchAddr and the one behind
   imem_addr_even <= std_logic_vector(FetchAddr(11 downto 3) + ("" & FetchAddr(2)));
   imem_addr_odd  <= std_logic_vector(FetchAddr(11 downto 3));
   
   process (clk1x)
   begin
      if (rising_edge(clk1x)) then
      
         if (ce_1x = '0') then
         
            fetchNew    <= '0';
            fetchNoPair <= PC_in(2);
            PC          <= PC_in;
         
         else
            
            if (stall = 0) then
               PC       <= FetchAddr;
               fetchNew <= '1';
               if (fetchNew = '1') then
                  fetchNoPair <= branchTaken and FetchAddr(2);
               end if;
            end if;
            
         end if;
         
         if (PC_trigger = '1') then
            PC          <= PC_in;
            fetchNoPair <= PC_in(2);
         end if;
         
      end if;
   end process;
   
--##############################################################
--############################### stage 2
--##############################################################
   
   -- One scalar(SU) and one vector(VU) instruction can be issued together, see https://n64brew.dev/wiki/Reality_Signal_Processor/CPU_Pipeline
   -- class of the instructions is determined when writing to IMEM, so the operand addresses only depend on a single multiplexer
   class0           <= imem_class_odd  when (PC(2) = '1') else imem_class_even;
   class1           <= imem_class_even when (PC(2) = '1') else imem_class_odd;
   
   -- if both are of the same type, then the second one isn't issued and the value for the unused type doesn't matter
   selectSUodd      <= PC(2) xor class0.isVU;
   
   opcodeSU         <= byteswap32(unsigned(imem_data_odd))  when (selectSUodd = '1') else byteswap32(unsigned(imem_data_even));
   opcodeVU         <= byteswap32(unsigned(imem_data_even)) when (selectSUodd = '1') else byteswap32(unsigned(imem_data_odd));
   classSU          <= imem_class_odd  when (selectSUodd = '1') else imem_class_even;
                       
   decImmData       <= opcodeSU(15 downto 0);
   decJumpTarget    <= opcodeSU(25 downto 0);
   decSource1       <= opcodeSU(25 downto 21);
   decSource2       <= opcodeSU(20 downto 16);
   decOP            <= opcodeSU(31 downto 26);
   decFunct         <= opcodeSU(5 downto 0);
   decShamt         <= opcodeSU(10 downto 6);
   decRD            <= opcodeSU(15 downto 11);
   decTarget        <= opcodeSU(20 downto 16) when (opcodeSU(31 downto 26) > 0) else opcodeSU(15 downto 11);                  
   decVectorMfcE    <= opcodeSU(10 downto 7);
   decSUVectorReg   <= opcodeSU(20 downto 16) when (opcodeSU(31) = '1') else opcodeSU(15 downto 11); -- LWC2/SWC2 : MFC2/MTC2
   decSUVectorGroup <= classSU.vecGroup;
   
   decVectorElement <= opcodeVU(24 downto 21);
   decVT            <= opcodeVU(20 downto 16);
   decVS            <= opcodeVU(15 downto 11);
   decVectorDestEle <= opcodeVU(13 downto 11);
   decVD            <= opcodeVU(10 downto  6);
   decVectorFunct   <= opcodeVU( 5 downto  0);
   
   -- pairing
   process (all)
      variable matchVD : std_logic;
      variable matchVS : std_logic;
      variable matchVT : std_logic;
   begin
   
      matchVD := '0';
      matchVS := '0';
      matchVT := '0';
      if (decSUVectorReg(4 downto 3) = decVD(4 downto 3) and (decSUVectorGroup = '1' or decSUVectorReg(2 downto 0) = decVD(2 downto 0))) then matchVD := '1'; end if;
      if (decSUVectorReg(4 downto 3) = decVS(4 downto 3) and (decSUVectorGroup = '1' or decSUVectorReg(2 downto 0) = decVS(2 downto 0))) then matchVS := '1'; end if;
      if (decSUVectorReg(4 downto 3) = decVT(4 downto 3) and (decSUVectorGroup = '1' or decSUVectorReg(2 downto 0) = decVT(2 downto 0))) then matchVT := '1'; end if;
      
      -- second instruction can't read or write a vector register that is written by the first
      -- VS is also compared if it's not a register(VMOV, VRCP,...), same as in the real hardware
      if (class0.isVU = '1') then
         vectorConflict <= classSU.vecUse and matchVD;
      else
         vectorConflict <= classSU.vecWrite and (matchVD or matchVS or matchVT);
      end if;
      
      flagConflict <= '0';
      if ((class0.flags and class1.flags) /= "000") then
         flagConflict <= '1';
      end if;
      
      issuePair <= (class0.isVU xor class1.isVU)
                   and (not class0.isBranch) and (not decodeIsBranch)  -- delay slot is always issued alone
                   and (not class0.alone) and (not class1.alone)
                   and (not fetchNoPair)
                   and (not vectorConflict) and (not flagConflict);
      
   end process;
   
   issueSU <= (not class0.isVU) or issuePair;
   issueVU <= class0.isVU       or issuePair;
   
   -- stall when reading a vector register that is written by one of the last 3 groups
   process (all)
      variable matchVU : boolean;
      variable matchSU : boolean;
   begin
      for i in 1 to 3 loop
      
         matchVU := lastVUWrite(i) = '1' and (lastVUTarget(i) = decVS or lastVUTarget(i) = decVT);
         matchSU := lastSUWrite(i) = '1' and (
                    (lastSUTarget(i)(4 downto 3) = decVS(4 downto 3) and (lastSUGroup(i) = '1' or lastSUTarget(i)(2 downto 0) = decVS(2 downto 0))) or
                    (lastSUTarget(i)(4 downto 3) = decVT(4 downto 3) and (lastSUGroup(i) = '1' or lastSUTarget(i)(2 downto 0) = decVT(2 downto 0))));
         hazardVU(i) <= '0';
         if (matchVU or matchSU) then hazardVU(i) <= '1'; end if;
         
         matchVU := lastVUWrite(i) = '1' and
                    lastVUTarget(i)(4 downto 3) = decSUVectorReg(4 downto 3) and (decSUVectorGroup = '1' or lastVUTarget(i)(2 downto 0) = decSUVectorReg(2 downto 0));
         matchSU := lastSUWrite(i) = '1' and
                    lastSUTarget(i)(4 downto 3) = decSUVectorReg(4 downto 3) and (decSUVectorGroup = '1' or lastSUGroup(i) = '1' or lastSUTarget(i)(2 downto 0) = decSUVectorReg(2 downto 0));
         hazardSU(i) <= '0';
         if (classSU.vecUse = '1' and classSU.vecWrite = '0' and (matchVU or matchSU)) then hazardSU(i) <= '1'; end if;
      
      end loop;
   end process;

   -- fetch vector
   decUseVT             <= decodeVT                when (stall2 = '1') else decVT;            
   decUseVS             <= decodeVS                when (stall2 = '1') else decVS;            
   decUseSUVectorReg    <= decodeSUVectorReg       when (stall2 = '1') else decSUVectorReg;
   decUseSUVectorGroup  <= decodeSUVectorGroup     when (stall2 = '1') else decSUVectorGroup;
   decUseVectorMfcE     <= decodeVectorOffsetMfcE  when (stall2 = '1') else decVectorMfcE;
   
   vec_addr_b_1 <= std_logic_vector(decUseVS);
   vec_addr_b_2 <= std_logic_vector(decUseVT);
   
   process (all)
   begin
   
      for i in 0 to 7 loop
         if (decUseSUVectorGroup = '1') then
            vec_addr_b_3(i) <= std_logic_vector(decUseSUVectorReg(4 downto 3)) & std_logic_vector(to_unsigned(i, 3) + decUseVectorMfcE(3 downto 1));
         else
            vec_addr_b_3(i) <= std_logic_vector(decUseSUVectorReg);
         end if;
      end loop;
   
   end process;
   
   process (clk1x)
      variable decVectorFunctSel : unsigned(5 downto 0) := (others => '0');
      type t_vec_half is array(0 to 7) of std_logic_vector(15 downto 0);
      variable decVectorHalf     : t_vec_half;
      variable decElementIndex   : unsigned(2 downto 0);
      variable decVectorValue2   : t_vec_data;
      variable decVectorSignBit2 : std_logic;
      variable decVectorSelect : unsigned(3 downto 0);
   begin
      if (rising_edge(clk1x)) then
      
         error_instr     <= '0';
         decVectorSelect   := decVectorElement;
         decVectorFunctSel := decVectorFunct;
         if (stall2 = '1') then
            decVectorSelect   := decodeVectorElement;
            decVectorFunctSel := decodeVectorFunct;
         end if;
         
         if (stall3 = '0') then
            decodeNew                  <= '0';
            decodeVectorNew            <= '0';
            decode_set_vco             <= '0';
            decode_set_vcc             <= '0';
            decode_set_vce             <= '0';
            
            lastVUWrite(2 to 3)        <= lastVUWrite(1 to 2);
            lastVUTarget(2 to 3)       <= lastVUTarget(1 to 2);
            lastSUWrite(2 to 3)        <= lastSUWrite(1 to 2);
            lastSUGroup(2 to 3)        <= lastSUGroup(1 to 2);
            lastSUTarget(2 to 3)       <= lastSUTarget(1 to 2);
         end if;
      
         if (ce_1x = '0') then
         
            stall2           <= '0';
            decodeBranchType <= BRANCH_OFF;
            decodeIsBranch   <= '0';
            lastVUWrite      <= (others => '0');
            lastSUWrite      <= (others => '0');
            
         else
         
            if (stall2 = '1' and stall3 = '0') then
               if (decodeStallcount > 0) then
                  decodeStallcount <= decodeStallcount - 1;
               else
                  stall2          <= '0';
                  decodeVectorNew <= decodeVectorNext;
                  decodeNew       <= '1';
               end if;
            end if;
         
            if (stall = 0) then
            
               if (PC(1 downto 0) /= "00") then
                  error_instr <= '1';
               end if;
            
               if (fetchNew = '1') then
               
                  decodeNew               <= '1'; 
                        
-- synthesis translate_off       
                  pcOld1                  <= PC;
                  opcode1                 <= opcodeSU;
                  if (class0.isVU = '1') then opcode1 <= opcodeVU; end if;
                  opcodeB1                <= opcodeVU;
                  if (class0.isVU = '1') then opcodeB1 <= opcodeSU; end if;
                  pair1                   <= issuePair;
-- synthesis translate_on        
                                             
                  decodeImmData           <= decImmData;   
                  decodeJumpTarget        <= decJumpTarget;
                  decodeSource1           <= decSource1;
                  decodeSource2           <= decSource2; 
                  decodeShamt             <= decShamt;          
                  decodeRD                <= decRd;          
                  decodeTarget            <= decTarget;   
                  decodeRegAddr           <= decRD(2 downto 0) & "00";
                     
                  decodeVectorElement     <= decVectorElement;
                  decodeVectorDestEle     <= decVectorDestEle;
                  decodeVectorMfcE        <= decVectorMfcE;
                  decodeVectorMFC2Even    <= decVectorMfcE(3 downto 1) + ("" & decVectorMfcE(0));
                  decodeVectorOffsetMfcE  <= decVectorMfcE;
                  decodeVectorBEShift     <= decVectorMfcE;
                  
                  decodeVT                <= decVT;            
                  decodeVS                <= decVS;            
                  decodeVD                <= decVD;
                  decodeSUVectorReg       <= decSUVectorReg;
                  decodeSUVectorGroup     <= decSUVectorGroup;
                  
                  decodeIsBranch          <= issueSU and classSU.isBranch;
                  
                  -- operand fetching
                  decodeValue1     <= unsigned(regs1_q_b);
                  if    (decSource1 > 0 and resultTarget    = decSource1 and resultWriteEnable    = '1') then decodeValue1 <= resultData;
                  elsif (decSource1 > 0 and writebackTarget = decSource1 and writebackWriteEnable = '1') then decodeValue1 <= writebackData;
                  end if;
                  
                  decodeValue2     <= unsigned(regs2_q_b);
                  if    (decSource2 > 0 and resultTarget    = decSource2 and resultWriteEnable    = '1') then decodeValue2 <= resultData;
                  elsif (decSource2 > 0 and writebackTarget = decSource2 and writebackWriteEnable = '1') then decodeValue2 <= writebackData;
                  end if;
                  
                  decodeForwardValue1 <= '0';
                  decodeForwardValue2 <= '0';
                  if (decSource1 > 0 and decodeTarget = decSource1) then decodeForwardValue1 <= '1'; end if;
                  if (decSource2 > 0 and decodeTarget = decSource2) then decodeForwardValue2 <= '1'; end if;

                  -- decoding default
                  decodeUseImmidateValue2    <= '0';
                  decodeImmidateExtend       <= '0';
                  decodeSubtract             <= '0';
                  decodeShiftSigned          <= '0';
                  decodeBranchType           <= BRANCH_OFF;
                  decodeWriteEnable          <= '0';
                  decode_break               <= '0';
                  decodeReadEnable           <= '0';
                  decodeReadRSPReg           <= '0';
                  decodeReadRDPReg           <= '0';
                  decodeWriteRSPReg          <= '0';
                  decodeWriteRDPReg          <= '0';
                           
                  decodeVectorNext           <= '0';
                  decodeMemOffset            <= signed(decImmData);
                  decodeVectorSign1          <= '0';
                  decodeVectorSign2          <= '0';
                  decodeVectorReadEnable     <= '0';
                  decodeVectorAddrWrap       <= '0';
                  decodeVectorAddrWrap8      <= '0';
                  decodeVectorWriteEnable    <= '0';
                  decodeVectorWriteMux       <= '0';
                  decodeVectorMTC2           <= '0';
                  decodeVectorTranspose      <= '0';
                  decode_set_vco             <= '0';
                  decode_set_vcc             <= '0';
                  decode_set_vce             <= '0';
                  decodeVectorStore7Mode     <= VECTORSTORE7MODETYPE_NONE;
                  decodeVectorStoreMACHigh   <= '0';
                      
                  lastSUWrite(1)             <= issueSU and classSU.vecWrite;
                  lastSUGroup(1)             <= decSUVectorGroup;
                  lastSUTarget(1)            <= decSUVectorReg;
                  lastVUWrite(1)             <= issueVU;
                  lastVUTarget(1)            <= decVD;
                  
                  -- decoding scalar unit
                  if (issueSU = '1') then
                  case (to_integer(decOP)) is
         
                     when 16#00# =>
                        case (to_integer(decFunct)) is
                        
                           when 16#00# => -- SLL
                              decodeResultMux         <= RESULTMUX_SHIFT;
                              decodeShiftRight        <= '0';
                              decodeShiftAmountType   <= '0';
                              decodeWriteEnable       <= '1';
                              
                           when 16#02# => -- SRL
                              decodeResultMux         <= RESULTMUX_SHIFT;
                              decodeShiftRight        <= '1';
                              decodeShiftAmountType   <= '0';
                              decodeWriteEnable       <= '1';
                           
                           when 16#03# => -- SRA
                              decodeResultMux         <= RESULTMUX_SHIFT;
                              decodeShiftRight        <= '1';
                              decodeShiftSigned       <= '1';
                              decodeShiftAmountType   <= '0';
                              decodeWriteEnable       <= '1';
                              
                           when 16#04# => -- SLLV
                              decodeResultMux         <= RESULTMUX_SHIFT;
                              decodeShiftRight        <= '0';
                              decodeShiftAmountType   <= '1';
                              decodeWriteEnable       <= '1';
                              
                           when 16#06# => -- SRLV
                              decodeResultMux         <= RESULTMUX_SHIFT;
                              decodeShiftRight        <= '1';
                              decodeShiftAmountType   <= '1';
                              decodeWriteEnable       <= '1';
                           
                           when 16#07# => -- SRAV
                              decodeResultMux         <= RESULTMUX_SHIFT;
                              decodeShiftRight        <= '1';
                              decodeShiftSigned       <= '1';
                              decodeShiftAmountType   <= '1';
                              decodeWriteEnable       <= '1';
                              
                           when 16#08# => -- JR
                              decodeBranchType        <= BRANCH_ALWAYS_REG;
                              
                           when 16#09# => -- JALR
                              decodeResultMux         <= RESULTMUX_OTHER;
                              decodeResultOther       <= RESULTOTHER_PC;
                              decodeTarget            <= decRD;
                              decodeBranchType        <= BRANCH_ALWAYS_REG;
                              decodeWriteEnable       <= '1';
                              
                           when 16#0D# => -- break
                              decode_break            <= '1';
                           
                           when 16#20#| 16#21# => -- ADD/ADDU
                              decodeResultMux         <= RESULTMUX_ADD;
                              decodeWriteEnable       <= '1';
                              
                           when 16#22# | 16#23# => -- SUB/SUBU
                              decodeResultMux         <= RESULTMUX_ADD;
                              decodeSubtract          <= '1';
                              decodeWriteEnable       <= '1';
                           
                           when 16#24# => -- AND
                              decodeResultMux         <= RESULTMUX_LOGIC;
                              decodeLogicFuncType     <= LOGICFUNC_AND;
                              decodeWriteEnable       <= '1';
                           
                           when 16#25# => -- OR
                              decodeResultMux         <= RESULTMUX_LOGIC;
                              decodeLogicFuncType     <= LOGICFUNC_OR;
                              decodeWriteEnable       <= '1';
                              
                           when 16#26# => -- XOR
                              decodeResultMux         <= RESULTMUX_LOGIC;
                              decodeLogicFuncType     <= LOGICFUNC_XOR;
                              decodeWriteEnable       <= '1';
                              
                           when 16#27# => -- NOR
                              decodeResultMux         <= RESULTMUX_LOGIC;
                              decodeLogicFuncType     <= LOGICFUNC_NOR;
                              decodeWriteEnable       <= '1';
                              
                           when 16#2A# => -- SLT
                              decodeResultMux         <= RESULTMUX_OTHER;
                              decodeResultOther       <= RESULTOTHER_BIT;
                              decodeSubtract          <= '1';
                              decodeCompareSigned     <= '1';
                              decodeWriteEnable       <= '1';
                           
                           when 16#2B# => -- SLTU
                              decodeResultMux         <= RESULTMUX_OTHER;
                              decodeResultOther       <= RESULTOTHER_BIT;
                              decodeSubtract          <= '1';
                              decodeCompareSigned     <= '0';
                              decodeWriteEnable       <= '1';

                           when others =>
                              -- synthesis translate_off
                              report to_hstring(decFunct);
                              -- synthesis translate_on
                              --report "Unknown extended opcode" severity failure; 
                              error_instr  <= '1';
                        end case;
  
                     when 16#01# => -- B: BLTZ, BGEZ
                        if (decSource2(4 downto 1) = "1000") then 
                           decodeResultMux      <= RESULTMUX_OTHER;
                           decodeResultOther    <= RESULTOTHER_PC;
                           decodeTarget         <= to_unsigned(31, 5);
                           decodeWriteEnable    <= '1';
                        end if;
                        if (decSource2(0) = '1') then
                           decodeBranchType     <= BRANCH_BRANCH_BGEZ;
                        else
                           decodeBranchType     <= BRANCH_BRANCH_BLTZ;
                        end if;
                        
                     when 16#02# => -- J
                        decodeBranchType        <= BRANCH_JUMPIMM;
               
                     when 16#03# => -- JAL
                        decodeResultMux         <= RESULTMUX_OTHER;
                        decodeResultOther       <= RESULTOTHER_PC;
                        decodeTarget            <= to_unsigned(31, 5);
                        decodeBranchType        <= BRANCH_JUMPIMM;
                        decodeWriteEnable       <= '1';
                        
                     when 16#04# => -- BEQ
                        decodeBranchType        <= BRANCH_BRANCH_BEQ;
                     
                     when 16#05# => -- BNE
                        decodeBranchType        <= BRANCH_BRANCH_BNE;
                     
                     when 16#06# => -- BLEZ
                        decodeBranchType        <= BRANCH_BRANCH_BLEZ;
                        
                     when 16#07# => -- BGTZ
                        decodeBranchType        <= BRANCH_BRANCH_BGTZ;
                        
                     when 16#08# | 16#09#  => -- ADDI / ADDIU
                        decodeResultMux         <= RESULTMUX_ADD;
                        decodeImmidateExtend    <= decImmData(15);
                        decodeUseImmidateValue2 <= '1';
                        decodeWriteEnable       <= '1';
                        
                     when 16#0A# => -- SLTI
                        decodeResultMux         <= RESULTMUX_OTHER;
                        decodeResultOther       <= RESULTOTHER_BIT;
                        decodeSubtract          <= '1';
                        decodeCompareSigned     <= '1';
                        decodeUseImmidateValue2 <= '1';
                        decodeImmidateExtend    <= decImmData(15);
                        decodeWriteEnable       <= '1';
                        
                     when 16#0B# => -- SLTIU
                        decodeResultMux         <= RESULTMUX_OTHER;
                        decodeResultOther       <= RESULTOTHER_BIT;
                        decodeSubtract          <= '1';
                        decodeCompareSigned     <= '0';
                        decodeUseImmidateValue2 <= '1';
                        decodeImmidateExtend    <= decImmData(15);
                        decodeWriteEnable       <= '1';
                        
                     when 16#0C# => -- ANDI
                        decodeResultMux         <= RESULTMUX_LOGIC;
                        decodeLogicFuncType     <= LOGICFUNC_AND;
                        decodeUseImmidateValue2 <= '1';
                        decodeWriteEnable       <= '1';
                        
                     when 16#0D# => -- ORI
                        decodeResultMux         <= RESULTMUX_LOGIC;
                        decodeLogicFuncType     <= LOGICFUNC_OR;
                        decodeUseImmidateValue2 <= '1';
                        decodeWriteEnable       <= '1';
                        
                     when 16#0E# => -- XORI
                        decodeResultMux         <= RESULTMUX_LOGIC;
                        decodeLogicFuncType     <= LOGICFUNC_XOR;
                        decodeUseImmidateValue2 <= '1';
                        decodeWriteEnable       <= '1';
                        
                     when 16#0F# => -- LUI
                        decodeResultMux         <= RESULTMUX_OTHER;
                        decodeResultOther       <= RESULTOTHER_LUI;
                        decodeWriteEnable       <= '1';
                        
                     when 16#10# => -- COP0
                        if (decSource1 = 0) then
                           if (decRD(3) = '1') then
                              decodeReadRDPReg <= '1';
                           else
                              decodeReadRSPReg <= '1';
                           end if;
                        elsif (decSource1 = 4) then
                           if (decRD(3) = '1') then
                              decodeWriteRDPReg <= '1';
                           else
                              decodeWriteRSPReg <= '1';
                           end if;
                        end if;
                        
                     when 16#12# => -- COP2: MFC2, CFC2, MTC2, CTC2
                        case (decSource1(3 downto 0)) is
                           
                           when x"0" => --mfc2
                              decodeWriteEnable    <= '1';
                              decodeResultMux      <= RESULTMUX_OTHER;
                              decodeResultOther    <= RESULTOTHER_VECTOR;
                           
                           when x"2" => --cfc2
                              decodeWriteEnable       <= '1';
                              decodeResultMux         <= RESULTMUX_OTHER;
                              case (decRd(1 downto 0)) is
                                 when "00"   => decodeResultOther <= RESULTOTHER_VCO;
                                 when "01"   => decodeResultOther <= RESULTOTHER_VCC;
                                 when others => decodeResultOther <= RESULTOTHER_VCE;
                              end case;
                           
                           when x"4" => --mtc2
                              decodeVectorMTC2 <= '1';
                           
                           when x"6" => --ctc2
                              case (decRd(1 downto 0)) is
                                 when "00"   => decode_set_vco <= '1';
                                 when "01"   => decode_set_vcc <= '1';
                                 when others => decode_set_vce <= '1';
                              end case;
                           
                           when others =>
                              -- synthesis translate_off
                              report to_hstring(decOP);
                              -- synthesis translate_on
                              error_instr  <= '1';    
                           
                        end case;

                     when 16#20# => -- LB
                        decodeLoadType       <= LOADTYPE_SBYTE;
                        decodeReadEnable     <= '1';
                        decodeVectorMfcE     <= x"0";
                        
                     when 16#21# => -- LH
                        decodeLoadType       <= LOADTYPE_SWORD;
                        decodeReadEnable     <= '1';
                        decodeVectorMfcE     <= x"0";
                        
                     when 16#23# | 16#27# => -- LW / LWU
                        decodeLoadType       <= LOADTYPE_DWORD;
                        decodeReadEnable     <= '1';
                        decodeVectorMfcE     <= x"0";
         
                     when 16#24# => -- LBU
                        decodeLoadType       <= LOADTYPE_BYTE;
                        decodeReadEnable     <= '1';
                        decodeVectorMfcE     <= x"0";
         
                     when 16#25# => -- LHU
                        decodeLoadType       <= LOADTYPE_WORD;
                        decodeReadEnable     <= '1';
                        decodeVectorMfcE     <= x"0";
                     
                     -- scalar stores use the same byte rotation as the vector stores, decodeVectorMfcE selects the first byte of the register
                     when 16#28# => -- SB
                        decodeVectorBEType      <= VECTORBETYPE_ROTATELEFTADDR;
                        decodeVectorShiftEnable <= x"0001";
                        decodeVectorWriteEnable <= '1';
                        decodeVectorMfcE        <= x"3";
                     
                     when 16#29# => -- SH
                        decodeVectorBEType      <= VECTORBETYPE_ROTATELEFTADDR;
                        decodeVectorShiftEnable <= x"0003";
                        decodeVectorWriteEnable <= '1';
                        decodeVectorMfcE        <= x"2";
                        
                     when 16#2B# => -- SW
                        decodeVectorBEType      <= VECTORBETYPE_ROTATELEFTADDR;
                        decodeVectorShiftEnable <= x"000F";
                        decodeVectorWriteEnable <= '1';
                        decodeVectorMfcE        <= x"0";
                     
                     when 16#32# => -- LWC2
                        case (to_integer(decRD)) is
                        
                           when 16#00# =>
                              decodeVectorLoadType    <= VECTORLOADTYPE_LBV;
                              decodeVectorReadEnable  <= '1';
                              decodeMemOffset         <= resize(signed(decImmData(6 downto 0)), 16);
                              decodeVectorShiftLftEna <= x"0001";  
                              
                           when 16#01# =>
                              decodeVectorLoadType    <= VECTORLOADTYPE_LSV;
                              decodeVectorReadEnable  <= '1';
                              decodeMemOffset         <= resize(signed(decImmData(6 downto 0)) & "0", 16);
                              decodeVectorShiftLftEna <= x"0003";  
                              
                           when 16#02# =>
                              decodeVectorLoadType    <= VECTORLOADTYPE_LLV;
                              decodeVectorReadEnable  <= '1';
                              decodeMemOffset         <= resize(signed(decImmData(6 downto 0)) & "00", 16);
                              decodeVectorShiftLftEna <= x"000F";  
                        
                           when 16#03# =>
                              decodeVectorLoadType    <= VECTORLOADTYPE_LDV;
                              decodeVectorReadEnable  <= '1';
                              decodeMemOffset         <= resize(signed(decImmData(6 downto 0)) & "000", 16);
                              decodeVectorShiftLftEna <= x"00FF";                           
                              
                           when 16#04# =>
                              decodeVectorLoadType    <= VECTORLOADTYPE_LQV;
                              decodeVectorReadEnable  <= '1';
                              decodeMemOffset         <= resize(signed(decImmData(6 downto 0)) & "0000", 16);
                              decodeVectorAddrWrap    <= '1';                         
                              
                           when 16#05# =>
                              decodeVectorLoadType    <= VECTORLOADTYPE_LRV;
                              decodeVectorReadEnable  <= '1';
                              decodeMemOffset         <= resize(signed(decImmData(6 downto 0)) & "0000", 16);
                              decodeVectorAddrWrap    <= '1';
                           
                           when 16#06# =>
                              decodeVectorLoadType    <= VECTORLOADTYPE_LPV;
                              decodeVectorReadEnable  <= '1';
                              decodeMemOffset         <= resize(signed(decImmData(6 downto 0)) & "000", 16);
                              decodeVectorAddrWrap8   <= '1';
                              decodeVectorShiftLftEna <= x"FFFF";
                              decodeVectorBEShift     <= x"0";

                           when 16#07# =>
                              decodeVectorLoadType    <= VECTORLOADTYPE_LUV;
                              decodeVectorReadEnable  <= '1';
                              decodeMemOffset         <= resize(signed(decImmData(6 downto 0)) & "000", 16);
                              decodeVectorAddrWrap8   <= '1';
                              decodeVectorShiftLftEna <= x"FFFF";
                              decodeVectorBEShift     <= x"0";

                           when 16#08# =>
                              decodeVectorLoadType    <= VECTORLOADTYPE_LHV;
                              decodeVectorReadEnable  <= '1';
                              decodeMemOffset         <= resize(signed(decImmData(6 downto 0)) & "0000", 16);
                              decodeVectorAddrWrap8   <= '1';
                              decodeVectorShiftLftEna <= x"FFFF";  
                              decodeVectorBEShift     <= x"0";                              
                              
                           when 16#09# =>
                              decodeVectorLoadType    <= VECTORLOADTYPE_LFV;
                              decodeVectorReadEnable  <= '1';
                              decodeMemOffset         <= resize(signed(decImmData(6 downto 0)) & "0000", 16);
                              decodeVectorAddrWrap8   <= '1';
                              decodeVectorShiftLftEna <= x"00FF";                             

                           when 16#0A# => null; -- LWV does not exist, but should not trigger any error flag
                           
                           when 16#0B# =>
                              decodeVectorLoadType       <= VECTORLOADTYPE_LTV;
                              decodeVectorTranspose      <= '1';
                              decodeVectorReadEnable     <= '1';
                              decodeMemOffset            <= resize(signed(decImmData(6 downto 0)) & "0000", 16);
                              decodeVectorAddrWrap8      <= '1';
                              decodeVectorShiftLftEna    <= x"FFFF";   
                              decodeVectorBEShift        <= x"0";                              
                        
                           when others =>
                              -- synthesis translate_off
                              report to_hstring(decOP);
                              -- synthesis translate_on
                              error_instr  <= '1';    
                           
                        end case;
                     
                     when 16#3A# => -- SWC2
                     
                        case (to_integer(decRD)) is
                        
                           when 16#00# => -- SBV
                              decodeVectorBEType      <= VECTORBETYPE_ROTATELEFTADDR;
                              decodeVectorMemMuxType  <= VECTORMEMMUXTYPE_MOD_ADDR_E;
                              decodeMemOffset         <= resize(signed(decImmData(6 downto 0)), 16);
                              decodeVectorShiftEnable <= x"0001"; 
                              decodeVectorWriteEnable <= '1';
                              decodeVectorWriteMux    <= '1';
                              decodeVectorAddrWrap    <= '1';   
                              
                           when 16#01# => -- SSV
                              decodeVectorBEType      <= VECTORBETYPE_ROTATELEFTADDR;
                              decodeVectorMemMuxType  <= VECTORMEMMUXTYPE_MOD_ADDR_E;
                              decodeMemOffset         <= resize(signed(decImmData(6 downto 0)) & "0", 16);
                              decodeVectorShiftEnable <= x"0003"; 
                              decodeVectorWriteEnable <= '1';                           
                              decodeVectorWriteMux    <= '1';                           
                              
                           when 16#02# => -- SLV
                              decodeVectorBEType      <= VECTORBETYPE_ROTATELEFTADDR;
                              decodeVectorMemMuxType  <= VECTORMEMMUXTYPE_MOD_ADDR_E;
                              decodeMemOffset         <= resize(signed(decImmData(6 downto 0)) & "00", 16);
                              decodeVectorShiftEnable <= x"000F"; 
                              decodeVectorWriteEnable <= '1';                           
                              decodeVectorWriteMux    <= '1';                           
                              
                           when 16#03# => -- SDV
                              decodeVectorBEType      <= VECTORBETYPE_ROTATELEFTADDR;
                              decodeVectorMemMuxType  <= VECTORMEMMUXTYPE_MOD_ADDR_E;
                              decodeMemOffset         <= resize(signed(decImmData(6 downto 0)) & "000", 16);
                              decodeVectorShiftEnable <= x"00FF"; 
                              decodeVectorWriteEnable <= '1';
                              decodeVectorWriteMux    <= '1';
                        
                           when 16#04# => -- SQV
                              decodeVectorBEType      <= VECTORBETYPE_SHIFTLEFTADDR;
                              decodeVectorMemMuxType  <= VECTORMEMMUXTYPE_MOD_ADDR_E;
                              decodeMemOffset         <= resize(signed(decImmData(6 downto 0)) & "0000", 16);
                              decodeVectorShiftEnable <= x"FFFF"; 
                              decodeVectorWriteEnable <= '1';                           
                              decodeVectorWriteMux    <= '1';                           
                              
                           when 16#05# => -- SRV
                              decodeVectorBEType      <= VECTORBETYPE_SHIFTLEFTADDRNOT;
                              decodeVectorMemMuxType  <= VECTORMEMMUXTYPE_MOD_ADDR_E;
                              decodeMemOffset         <= resize(signed(decImmData(6 downto 0)) & "0000", 16);
                              decodeVectorShiftEnable <= x"FFFF"; 
                              decodeVectorWriteEnable <= '1';
                              decodeVectorWriteMux    <= '1';
                              decodeVectorAddrWrap    <= '1'; 
                              
                           when 16#06# => -- SPV
                              decodeVectorBEType      <= VECTORBETYPE_ROTATELEFTADDR;
                              decodeVectorMemMuxType  <= VECTORMEMMUXTYPE_MOD_ADDR_E2;
                              decodeVectorStore7Mode  <= VECTORSTORE7MODETYPE_HIGH;
                              decodeMemOffset         <= resize(signed(decImmData(6 downto 0)) & "000", 16);
                              decodeVectorShiftEnable <= x"00FF"; 
                              decodeVectorWriteEnable <= '1';                           
                              decodeVectorWriteMux    <= '1';                           
                              
                           when 16#07# => -- SUV
                              decodeVectorBEType      <= VECTORBETYPE_ROTATELEFTADDR;
                              decodeVectorMemMuxType  <= VECTORMEMMUXTYPE_MOD_ADDR_E2;
                              decodeVectorStore7Mode  <= VECTORSTORE7MODETYPE_LOW;
                              decodeMemOffset         <= resize(signed(decImmData(6 downto 0)) & "000", 16);
                              decodeVectorShiftEnable <= x"00FF"; 
                              decodeVectorWriteEnable <= '1';                           
                              decodeVectorWriteMux    <= '1';                           
                              
                           when 16#08# => -- SHV
                              decodeVectorBEType      <= VECTORBETYPE_ROTATELEFTADDR;
                              decodeVectorMemMuxType  <= VECTORMEMMUXTYPE_MOD_ADDR_E;
                              decodeVectorStore7Mode  <= VECTORSTORE7MODETYPE_ALL;
                              decodeMemOffset         <= resize(signed(decImmData(6 downto 0)) & "0000", 16);
                              decodeVectorShiftEnable <= x"5555"; 
                              decodeVectorWriteEnable <= '1';
                              decodeVectorWriteMux    <= '1';
                              decodeVectorAddrWrap8   <= '1';                           
                              
                           when 16#09# => -- SFV
                              decodeVectorBEType      <= VECTORBETYPE_ROTATELEFTADDR;
                              decodeVectorMemMuxType  <= VECTORMEMMUXTYPE_MOD_ADDR_E3;
                              decodeVectorStore7Mode  <= VECTORSTORE7MODETYPE_ALL;
                              decodeMemOffset         <= resize(signed(decImmData(6 downto 0)) & "0000", 16);
                              decodeVectorShiftEnable <= x"1111"; 
                              decodeVectorWriteEnable <= '1';
                              decodeVectorWriteMux    <= '1';
                              decodeVectorAddrWrap8   <= '1';
                              decodeVectorMfcE(1 downto 0) <= "00";
                              case (to_integer(decVectorMfcE)) is
                                 when 0 | 15 => decodeVectorMfcE(3 downto 2) <= 2x"0"; decodeVectorSFVHigh <= '0';
                                 when 1      => decodeVectorMfcE(3 downto 2) <= 2x"2"; decodeVectorSFVHigh <= '1';
                                 when 4      => decodeVectorMfcE(3 downto 2) <= 2x"1"; decodeVectorSFVHigh <= '0';
                                 when 5      => decodeVectorMfcE(3 downto 2) <= 2x"3"; decodeVectorSFVHigh <= '1';
                                 when 8      => decodeVectorMfcE(3 downto 2) <= 2x"0"; decodeVectorSFVHigh <= '1';
                                 when 11     => decodeVectorMfcE(3 downto 2) <= 2x"3"; decodeVectorSFVHigh <= '0';
                                 when 12     => decodeVectorMfcE(3 downto 2) <= 2x"1"; decodeVectorSFVHigh <= '1';
                                 when others => 
                                    -- need to write zeros in these cases, so lets do a ressource saving hack:
                                    -- feed dmem datamux via MFC2 data by hijacking the operand forward bus
                                    decodeValue2         <= (others => '0');
                                    decodeSource2        <= (others => '0');
                                    decodeForwardValue2  <= '0';
                                    decodeVectorWriteMux <= '0';
                              end case;
                              
                           when 16#0A# => -- SWV
                              decodeVectorBEType      <= VECTORBETYPE_ROTATELEFTADDR;
                              decodeVectorMemMuxType  <= VECTORMEMMUXTYPE_MOD_ADDR_E;
                              decodeMemOffset         <= resize(signed(decImmData(6 downto 0)) & "0000", 16);
                              decodeVectorShiftEnable <= x"FFFF"; 
                              decodeVectorWriteEnable <= '1';                           
                              decodeVectorWriteMux    <= '1'; 
                              decodeVectorAddrWrap8   <= '1';
                              
                           when 16#0B# => -- STV
                              decodeVectorBEType      <= VECTORBETYPE_ROTATELEFTADDR;
                              decodeVectorMemMuxType  <= VECTORMEMMUXTYPE_MOD_ADDR_E;
                              decodeMemOffset         <= resize(signed(decImmData(6 downto 0)) & "0000", 16);
                              decodeVectorShiftEnable <= x"FFFF"; 
                              decodeVectorWriteEnable <= '1';                           
                              decodeVectorWriteMux    <= '1'; 
                              decodeVectorAddrWrap8   <= '1';
                              decodeVectorMfcE        <= x"0";
                        
                           when others =>
                              -- synthesis translate_off
                              report to_hstring(decOP);
                              -- synthesis translate_on
                              error_instr  <= '1';    
                           
                        end case;
                          
                     when others =>
                        -- synthesis translate_off
                        report to_hstring(decOP);
                        -- synthesis translate_on
                        --report "Unknown opcode" severity failure; 
                        error_instr  <= '1';                     
                     
                  end case;
                  end if; -- issueSU
                  
                  -- decoding vector unit
                  if (issueVU = '1') then
                  
                     decodeVectorNew            <= '1';
                     decodeVectorNext           <= '1';
                     decodeVectorFunct          <= decVectorFunct;
                     
                     -- default: logical operation, result from lower accumulator
                     decodeVectorMulAcc         <= '0';
                     decodeVectorMulHigh        <= '0';
                     decodeVectorMulLow         <= '0';
                     decodeVectorMulRound       <= '0';
                     decodeVectorMulVMULQ       <= '0';
                     decodeVectorMulVMACQ       <= '0';
                     decodeVectorMulVRND        <= '0';
                     decodeVectorMulVRNDN       <= '0';
                     decodeVectorAddCarry       <= '0';
                     decodeVectorAddFlags       <= '0';
                     decodeVectorCalcSub        <= '0';
                     decodeVectorCalcCompare    <= '0';
                     decodeVectorCompareEqual   <= '0';
                     decodeVectorCompareInvert  <= '0';
                     decodeVectorCalcClip       <= '0';
                     decodeVectorCalcVCL        <= '0';
                     decodeVectorCalcVCH        <= '0';
                     decodeVectorCalcVMRG       <= '0';
                     decodeVectorCalcVABS       <= '0';
                     decodeVectorCalcSingle     <= '0';
                     decodeVectorAccLowWrite    <= '1';
                     decodeVectorWriteVCO       <= '0';
                     decodeVectorOutZero        <= '0';
                     decodeVectorOutSigned      <= '0';
                     decodeVectorOutClampMac    <= '0';
                     decodeVectorOutClampAdd    <= '0';
                     decodeVectorOutClampVMACU  <= '0';
                     decodeVectorOutClampMPEG   <= '0';
                     decodeVectorAddMode        <= "00";
                     decodeVectorLogicTable     <= "1010"; -- operand 2
                     decodeVectorAccLowSelect   <= "10";
                     decodeVectorOutSelect      <= "00";
                     decodeVectorDivCalc        <= '0';
                     decodeVectorDivHigh        <= '0';
                     decodeVectorDivSqrt        <= decVectorFunct(2);
                     
                     -- multiplications
                     if (decVectorFunct(5 downto 4) = "00") then
                        decodeVectorAccLowSelect <= "00";
                        decodeVectorStoreMACHigh <= '1';
                        decodeVectorOutClampMac  <= '1';
                     end if;
                     
                     case (to_integer(decVectorFunct)) is

                        when 16#00# => -- VMULF
                           decodeVectorSign1          <= '1';
                           decodeVectorSign2          <= '1';
                           decodeVectorMulRound       <= '1';
                           decodeVectorOutSelect      <= "01";
                           decodeVectorOutSigned      <= '1';

                        when 16#01# => -- VMULU
                           decodeVectorSign1          <= '1';
                           decodeVectorSign2          <= '1';
                           decodeVectorMulRound       <= '1';
                           decodeVectorOutSelect      <= "01";
                           decodeVectorOutClampVMACU  <= '1';

                        when 16#02# => -- VRNDP
                           decodeVectorSign2          <= '1';
                           decodeVectorMulAcc         <= '1';
                           decodeVectorMulVRND        <= '1';
                           decodeVectorOutSelect      <= "01";
                           decodeVectorOutSigned      <= '1';

                        when 16#03# => -- VMULQ
                           decodeVectorSign1          <= '1';
                           decodeVectorSign2          <= '1';
                           decodeVectorMulHigh        <= '1';
                           decodeVectorMulVMULQ       <= '1';
                           decodeVectorOutSelect      <= "11";
                           decodeVectorOutSigned      <= '1';
                           decodeVectorOutClampMPEG   <= '1';

                        when 16#04# => -- VMUDL
                           decodeVectorMulLow         <= '1';
                           decodeVectorOutClampMac    <= '0';

                        when 16#05# => -- VMUDM
                           decodeVectorSign1          <= '1';
                           decodeVectorOutSelect      <= "01";
                           decodeVectorOutClampMac    <= '0';

                        when 16#06# => -- VMUDN
                           decodeVectorSign2          <= '1';
                           decodeVectorOutClampMac    <= '0';

                        when 16#07# => -- VMUDH
                           decodeVectorSign1          <= '1';
                           decodeVectorSign2          <= '1';
                           decodeVectorMulHigh        <= '1';
                           decodeVectorOutSelect      <= "01";
                           decodeVectorOutSigned      <= '1';

                        when 16#08# => -- VMACF
                           decodeVectorSign1          <= '1';
                           decodeVectorSign2          <= '1';
                           decodeVectorMulAcc         <= '1';
                           decodeVectorOutSelect      <= "01";
                           decodeVectorOutSigned      <= '1';

                        when 16#09# => -- VMACU
                           decodeVectorSign1          <= '1';
                           decodeVectorSign2          <= '1';
                           decodeVectorMulAcc         <= '1';
                           decodeVectorOutSelect      <= "01";
                           decodeVectorOutClampVMACU  <= '1';

                        when 16#0A# => -- VRNDN
                           decodeVectorSign2          <= '1';
                           decodeVectorMulAcc         <= '1';
                           decodeVectorMulVRND        <= '1';
                           decodeVectorMulVRNDN       <= '1';
                           decodeVectorOutSelect      <= "01";
                           decodeVectorOutSigned      <= '1';

                        when 16#0B# => -- VMACQ: lower accumulator isn't modified, because zero is added
                           decodeVectorMulAcc         <= '1';
                           decodeVectorMulVMACQ       <= '1';
                           decodeVectorOutSelect      <= "11";
                           decodeVectorOutSigned      <= '1';
                           decodeVectorOutClampMPEG   <= '1';

                        when 16#0C# => -- VMADL
                           decodeVectorMulAcc         <= '1';
                           decodeVectorMulLow         <= '1';

                        when 16#0D# => -- VMADM
                           decodeVectorSign1          <= '1';
                           decodeVectorMulAcc         <= '1';
                           decodeVectorOutSelect      <= "01";
                           decodeVectorOutSigned      <= '1';

                        when 16#0E# => -- VMADN
                           decodeVectorSign2          <= '1';
                           decodeVectorMulAcc         <= '1';

                        when 16#0F# => -- VMADH
                           decodeVectorSign1          <= '1';
                           decodeVectorSign2          <= '1';
                           decodeVectorMulAcc         <= '1';
                           decodeVectorMulHigh        <= '1';
                           decodeVectorOutSelect      <= "01";
                           decodeVectorOutSigned      <= '1';

                        when 16#10# => -- VADD
                           decodeVectorSign1          <= '1';
                           decodeVectorSign2          <= '1';
                           decodeVectorAccLowSelect   <= "01";
                           decodeVectorAddCarry       <= '1';
                           decodeVectorWriteVCO       <= '1';
                           decodeVectorOutClampAdd    <= '1';
                           decodeVectorOutSigned      <= '1';

                        when 16#11# => -- VSUB
                           decodeVectorSign1          <= '1';
                           decodeVectorSign2          <= '1';
                           decodeVectorAccLowSelect   <= "01";
                           decodeVectorAddMode        <= "01";
                           decodeVectorAddCarry       <= '1';
                           decodeVectorWriteVCO       <= '1';
                           decodeVectorOutClampAdd    <= '1';
                           decodeVectorOutSigned      <= '1';

                        when 16#13# => -- VABS: clamping is only used for -0x8000
                           decodeVectorCalcVABS       <= '1';
                           decodeVectorLogicTable     <= "1000";
                           decodeVectorOutClampAdd    <= '1';
                           decodeVectorOutSigned      <= '1';

                        when 16#14# => -- VADDC
                           decodeVectorAccLowSelect   <= "01";
                           decodeVectorAddFlags       <= '1';
                           decodeVectorWriteVCO       <= '1';

                        when 16#15# => -- VSUBC
                           decodeVectorAccLowSelect   <= "01";
                           decodeVectorAddMode        <= "01";
                           decodeVectorAddFlags       <= '1';
                           decodeVectorCalcSub        <= '1';
                           decodeVectorWriteVCO       <= '1';

                        when 16#1D# => -- VSAR
                           decodeVectorAccLowWrite    <= '0';
                           case (decVectorElement) is
                              when x"8"   => decodeVectorOutSelect <= "10";
                              when x"9"   => decodeVectorOutSelect <= "01";
                              when x"A"   => decodeVectorOutSelect <= "00";
                              when others => decodeVectorOutZero   <= '1';
                           end case;

                        when 16#20# => -- VLT
                           decodeVectorSign1          <= '1';
                           decodeVectorSign2          <= '1';
                           decodeVectorAddMode        <= "01";
                           decodeVectorCalcCompare    <= '1';
                           decodeVectorWriteVCO       <= '1';
                           decodeVectorLogicTable     <= "1000";

                        when 16#21# => -- VEQ
                           decodeVectorAddMode        <= "01";
                           decodeVectorCalcCompare    <= '1';
                           decodeVectorCompareEqual   <= '1';
                           decodeVectorWriteVCO       <= '1';
                           decodeVectorLogicTable     <= "1000";

                        when 16#22# => -- VNE
                           decodeVectorAddMode        <= "01";
                           decodeVectorCalcCompare    <= '1';
                           decodeVectorCompareEqual   <= '1';
                           decodeVectorCompareInvert  <= '1';
                           decodeVectorWriteVCO       <= '1';
                           decodeVectorLogicTable     <= "1000";

                        when 16#23# => -- VGE
                           decodeVectorSign1          <= '1';
                           decodeVectorSign2          <= '1';
                           decodeVectorAddMode        <= "01";
                           decodeVectorCalcCompare    <= '1';
                           decodeVectorCompareInvert  <= '1';
                           decodeVectorWriteVCO       <= '1';
                           decodeVectorLogicTable     <= "1000";

                        when 16#24# => -- VCL
                           decodeVectorAddMode        <= "10";
                           decodeVectorCalcClip       <= '1';
                           decodeVectorCalcVCL        <= '1';
                           decodeVectorWriteVCO       <= '1';
                           decodeVectorLogicTable     <= "1000";

                        when 16#25# => -- VCH
                           decodeVectorSign1          <= '1';
                           decodeVectorSign2          <= '1';
                           decodeVectorAddMode        <= "11";
                           decodeVectorCalcClip       <= '1';
                           decodeVectorCalcVCH        <= '1';
                           decodeVectorWriteVCO       <= '1';
                           decodeVectorLogicTable     <= "1000";

                        when 16#26# => -- VCR
                           decodeVectorSign1          <= '1';
                           decodeVectorSign2          <= '1';
                           decodeVectorAddMode        <= "11";
                           decodeVectorAddCarry       <= '1';
                           decodeVectorCalcClip       <= '1';
                           decodeVectorWriteVCO       <= '1';
                           decodeVectorLogicTable     <= "1000";

                        when 16#27# => -- VMRG
                           decodeVectorCalcVMRG       <= '1';
                           decodeVectorWriteVCO       <= '1';
                           decodeVectorLogicTable     <= "1000";

                        when 16#28# => -- VAND
                           decodeVectorLogicTable     <= "1000";

                        when 16#29# => -- VNAND
                           decodeVectorLogicTable     <= "0111";

                        when 16#2A# => -- VOR
                           decodeVectorLogicTable     <= "1110";

                        when 16#2B# => -- VNOR
                           decodeVectorLogicTable     <= "0001";

                        when 16#2C# => -- VXOR
                           decodeVectorLogicTable     <= "0110";

                        when 16#2D# => -- VNXOR
                           decodeVectorLogicTable     <= "1001";

                        when 16#30# | 16#31# | 16#34# | 16#35# => -- VRCP, VRCPL, VSRQ, VSRQL
                           decodeVectorCalcSingle     <= '1';
                           decodeVectorDivCalc        <= '1';

                        when 16#32# | 16#36# => -- VRCPH, VRSQH
                           decodeVectorCalcSingle     <= '1';
                           decodeVectorDivHigh        <= '1';

                        when 16#33# => -- VMOV
                           decodeVectorCalcSingle     <= '1';

                        when 16#37# | 16#3F# => -- VNOP
                           decodeVectorNew            <= '0';
                           decodeVectorNext           <= '0';

                        when others => -- not existing: sum to lower accumulator, returns zero
                           decodeVectorAccLowSelect   <= "01";
                           decodeVectorOutZero        <= '1';

                     end case;
                     
                  end if; -- issueVU
                  
                  -- vector register not available yet: stalls both instructions
                  for i in 3 downto 1 loop
                     if ((issueVU = '1' and hazardVU(i) = '1') or (issueSU = '1' and hazardSU(i) = '1')) then
                        stall2           <= '1';
                        decodeNew        <= '0';
                        decodeVectorNew  <= '0';
                        decodeStallCount <= 3 - i;
                     end if;
                  end loop;
                  
               end if; -- fetchReady
      
            else
               
               -- operand forwarding in stall
               if (decodeSource1 > 0 and writebackTarget = decodeSource1 and writebackWriteEnable = '1') then 
                  decodeValue1 <= writebackData; 
               end if;

               if (decodeSource2 > 0 and writebackTarget = decodeSource2 and writebackWriteEnable = '1') then 
                  decodeValue2 <= writebackData; 
               end if;
      
            end if; -- stall

         end if; -- ce
         
         if (break_out = '1') then
            decodeNew       <= '0';
            decodeVectorNew <= '0';
         end if;
         
         -- vector operand fetching: also loads unused values when nothing is issued, last load is when the operands are available
         if (stall3 = '0') then
         
            decodeVectorValueDiv( 7 downto 0) <= vec_data_b_2(to_integer(decVectorSelect(2 downto 0)) * 2 + 0);
            decodeVectorValueDiv(15 downto 8) <= vec_data_b_2(to_integer(decVectorSelect(2 downto 0)) * 2 + 1);
         
            for i in 0 to 15 loop
               decodeVectorValue1(i)  <= vec_data_b_1(i);
               decodeSUVectorValue(i) <= vec_data_b_3(i);
            end loop;
         
            -- broadcast: x0/x1: 0,1,2,3,4,5,6,7   x2/x3: 0,0,2,2,4,4,6,6 + x   x4..x7: 0,0,0,0,4,4,4,4 + x   x8..xF: single element for all units
            -- each of the 3 bits of the element index is either from the unit or from the instruction
            for i in 0 to 7 loop
               decElementIndex := to_unsigned(i, 3);
               if (decVectorSelect(3) = '1')          then decElementIndex(2) := decVectorSelect(2); end if;
               if (decVectorSelect(3 downto 2) > 0)   then decElementIndex(1) := decVectorSelect(1); end if;
               decVectorHalf(i) := vec_data_b_2(to_integer(decElementIndex) * 2 + 1) & vec_data_b_2(to_integer(decElementIndex) * 2);
            end loop;
            for i in 0 to 7 loop
               decElementIndex := to_unsigned(i, 3);
               if (decVectorSelect(3 downto 1) > 0)   then decElementIndex(0) := decVectorSelect(0); end if;
               decVectorValue2(i * 2 + 0) := decVectorHalf(to_integer(decElementIndex))( 7 downto 0);
               decVectorValue2(i * 2 + 1) := decVectorHalf(to_integer(decElementIndex))(15 downto 8);
            end loop;
            
            for i in 0 to 15 loop
               decodeVectorValue2(i) <= decVectorValue2(i);
            end loop;
            
            -- only the lower 3 bits of the function are different for the multiplications, value is unused for all other functions
            for i in 0 to 7 loop
               decodeVectorMul1(i) <= ((decVectorFunctSel(0) or (not decVectorFunctSel(2))) and vec_data_b_1(i * 2 + 1)(7)) & signed(vec_data_b_1(i * 2 + 1)) & signed(vec_data_b_1(i * 2));
               if (decVectorFunctSel(2 downto 0) = "010") then -- VRNDP, VRNDN
                  decodeVectorMul1(i) <= 17x"00001";
               end if;
               
               decVectorSignBit2 := (decVectorFunctSel(1) or (not decVectorFunctSel(2))) and decVectorValue2(i * 2 + 1)(7);
               if (decVectorFunctSel(2 downto 1) = "00") then -- VMULF, VMULU, VMACF, VMACU
                  decodeVectorMul2(i) <= decVectorSignBit2 & signed(decVectorValue2(i * 2 + 1)) & signed(decVectorValue2(i * 2)) & '0';
               else
                  decodeVectorMul2(i) <= decVectorSignBit2 & decVectorSignBit2 & signed(decVectorValue2(i * 2 + 1)) & signed(decVectorValue2(i * 2));
               end if;
            end loop;
            
            -- VRCP, VSRQ
            decodeVectorDivSingle <= '0';
            if (decVectorFunctSel(1 downto 0) = "00") then
               decodeVectorDivSingle <= '1';
            end if;
            
         end if;
         
      end if; -- clk
   end process;
   
   
--##############################################################
--############################### stage 3
--##############################################################
   
   ---------------------- Operand forward ------------------
   
   value1 <= resultData when (decodeForwardValue1 = '1' and resultWriteEnable = '1') else decodeValue1;
   value2 <= resultData when (decodeForwardValue2 = '1' and resultWriteEnable = '1') else decodeValue2;
   
   ---------------------- Adder ------------------
   -- immidiate value is sign extended for calculation and compare, zero extended for logical functions
   value2_muxed(31 downto 16) <= (31 downto 16 => decodeImmidateExtend) when (decodeUseImmidateValue2 = '1') else value2(31 downto 16);
   value2_muxed(15 downto  0) <= decodeImmData                          when (decodeUseImmidateValue2 = '1') else value2(15 downto  0);
   
   -- same adder for add, sub and compare
   value2_adder       <= value2_muxed xor (0 to 31 => decodeSubtract);
   calcResult_sum     <= ('0' & value1 & '1') + ('0' & value2_adder & decodeSubtract);
   calcResult_add     <= calcResult_sum(32 downto 1);
   
   calcMemAddr        <= value1 + unsigned(resize(decodeMemOffset, 32));
   
   ---------------------- Shifter ------------------
   -- multiplex immidiate and register based shift amount, so both types can use the same shifters
   executeShamt <= decodeShamt when (decodeShiftAmountType = '0') else
                   value1(4 downto 0);
   
   -- multiplex high bit of rightshift so arithmetic shift can be reused for logical shift
   shiftValue(31 downto 0)  <= signed(value2(31 downto 0));
   shiftValue(32) <= value2(31) when (decodeShiftSigned = '1') else '0';

   calcResult_shiftL <= value2 sll to_integer(executeShamt);
   calcResult_shiftR <= resize(unsigned(shift_right(shiftValue,to_integer(executeShamt))), 32);  

   calcResult_shift  <= calcResult_shiftR when (decodeShiftRight = '1') else calcResult_shiftL;

   ---------------------- logical calcs ------------------
   calcResult_logic  <= value1 and value2_muxed when (decodeLogicFuncType = LOGICFUNC_AND) else
                        value1 or  value2_muxed when (decodeLogicFuncType = LOGICFUNC_OR)  else
                        value1 xor value2_muxed when (decodeLogicFuncType = LOGICFUNC_XOR) else
                        value1 nor value2_muxed;

   ---------------------- bit functions ------------------
   calcResult_bit(31 downto 1) <= (others => '0');
   calcResult_bit(0) <= value1(31) when (decodeCompareSigned = '1' and value1(31) /= value2_muxed(31)) else
                        not calcResult_sum(33);
   
   ---------------------- branching ------------------
   PCnext       <= PC + 4;
   PCnextIssue  <= PC + 8 when (issuePair = '1') else PCnext;
   PCnextBranch <= ("000000" & PC) + (decodeImmData & "00");
   
   cmpEqual    <= '1' when (value1 = value2) else '0';
   cmpNegative <= value1(31);
   cmpZero     <= '1' when (value1 = 0) else '0';
   
   branchTaken <= '0'                                 when (decodeNew = '0') else
                  '1'                                 when (decodeBranchType = BRANCH_ALWAYS_REG) else
                  '1'                                 when (decodeBranchType = BRANCH_JUMPIMM) else
                  '1'                                 when (decodeBranchType = BRANCH_BRANCH_BGEZ and (cmpZero = '1' or cmpNegative = '0'))  else
                  '1'                                 when (decodeBranchType = BRANCH_BRANCH_BLTZ and cmpNegative = '1')                     else
                  '1'                                 when (decodeBranchType = BRANCH_BRANCH_BEQ  and cmpEqual = '1')                        else
                  '1'                                 when (decodeBranchType = BRANCH_BRANCH_BNE  and cmpEqual = '0')                        else
                  '1'                                 when (decodeBranchType = BRANCH_BRANCH_BLEZ and (cmpZero = '1' or cmpNegative = '1'))  else
                  '1'                                 when (decodeBranchType = BRANCH_BRANCH_BGTZ and (cmpZero = '0' and cmpNegative = '0')) else
                  '0';
   
   -- the delay slot is never paired, so PC always points to the delay slot when a branch is executed
   FetchAddr   <= PC                                  when (fetchNew = '0' or stall > 0) else
                  PCnextIssue                         when (branchTaken = '0') else
                  value1(11 downto 0)                 when (decodeBranchType = BRANCH_ALWAYS_REG) else
                  decodeJumpTarget(9 downto 0) & "00" when (decodeBranchType = BRANCH_JUMPIMM) else
                  PCnextBranch(11 downto 0);
  
   ---------------------- MFC2 muxing ------------------
   
   -- 2 bytes behind each other in memory order, starting at element
   process (all)
      variable byteEven : std_logic_vector(7 downto 0);
      variable byteOdd  : std_logic_vector(7 downto 0);
   begin
      byteEven := decodeSUVectorValue(to_integer(decodeVectorMFC2Even) * 2 + 1);
      byteOdd  := decodeSUVectorValue(to_integer(decodeVectorMfcE(3 downto 1)) * 2);
      if (decodeVectorMfcE(0) = '1') then
         MFC2_value <= byteOdd & byteEven;
      else
         MFC2_value <= byteEven & byteOdd;
      end if;
   end process;
 
   ---------------------- result muxing ------------------
   resultOther     <= unsigned(resize(signed(MFC2_value), 32))  when (decodeResultOther = RESULTOTHER_VECTOR) else
                      unsigned(resize(signed(vco), 32))         when (decodeResultOther = RESULTOTHER_VCO)    else
                      unsigned(resize(signed(vcc), 32))         when (decodeResultOther = RESULTOTHER_VCC)    else
                      24x"0" & vce                              when (decodeResultOther = RESULTOTHER_VCE)    else
                      20x"0" & PCnext                           when (decodeResultOther = RESULTOTHER_PC)     else
                      calcResult_bit                            when (decodeResultOther = RESULTOTHER_BIT)    else
                      decodeImmData & x"0000"; -- LUI
   
   with decodeResultMux select resultDataMuxed <=
      calcResult_add                                                            when RESULTMUX_ADD,
      calcResult_logic                                                          when RESULTMUX_LOGIC,
      calcResult_shift                                                          when RESULTMUX_SHIFT,
      resultOther                                                               when others;
   
   reg_addr      <= decodeRegAddr;
   reg_dataWrite <= value2;

   dmem_ReadEnable <= decodeVectorReadEnable;

   -- DMEM mux precalc
   process (all)
      variable vectorEnableLeftshift  : unsigned(15 downto 0);
   begin
   
      -- vector write enables
      vectorEnableLeftshift := x"FFFF" sll to_integer(calcMemAddr(3 downto 0));
      case (decodeVectorBEType) is
      
         when VECTORBETYPE_ROTATELEFTADDR =>
            exeVectorBE <= std_logic_vector(decodeVectorShiftEnable rol to_integer(calcMemAddr(3 downto 0)));         
            
         when VECTORBETYPE_SHIFTLEFTADDR =>
            exeVectorBE <= std_logic_vector(vectorEnableLeftshift);         
            
         when VECTORBETYPE_SHIFTLEFTADDRNOT =>
            exeVectorBE <= std_logic_vector(not vectorEnableLeftshift);
      
      end case;
      
      exeMemRotate <= decodeVectorMfcE - calcMemAddr(3 downto 0);

   end process;

   -- DMEM address muxing 
   process (all)
      variable storeSource  : tDMEMarray;
      variable storeRotated : tDMEMarray;
      variable storeByte    : std_logic_vector(8 downto 0);  -- including the following bit, for 7 bit modes
      variable storeIndex   : integer range 0 to 15;
      variable store7Bit    : std_logic;
   begin     
   
      if (decodeVectorAddrWrap = '1') then
         for i in 0 to 15 loop
            dmem_addr(i)      <= std_logic_vector(calcMemAddr(11 downto 4));
         end loop;
      else
         for i in 0 to 15 loop
            if ((decodeVectorAddrWrap8 = '1' and calcMemAddr(3) = '1' and i < 8) or 
                (decodeVectorAddrWrap8 = '0' and calcMemAddr(3 downto 0) > i)) then
               dmem_addr(i)      <= std_logic_vector(calcMemAddr(11 downto 4) + 1);
            else
               dmem_addr(i)      <= std_logic_vector(calcMemAddr(11 downto 4));
            end if;
         end loop;
      end if;

      -- select the data for each byte before the rotation
      for i in 0 to 15 loop
      
         storeIndex := i;
         store7Bit  := '0';
         if (decodeVectorStore7Mode = VECTORSTORE7MODETYPE_ALL) then
            store7Bit := '1';
         end if;
         
         if (decodeVectorMemMuxType = VECTORMEMMUXTYPE_MOD_ADDR_E2) then
            storeIndex := (i * 2) mod 16;
            if ((decodeVectorStore7Mode = VECTORSTORE7MODETYPE_HIGH and i > 7) or (decodeVectorStore7Mode = VECTORSTORE7MODETYPE_LOW and i < 8)) then
               store7Bit := '1';
            end if;
         end if;
         
         storeByte := decodeSUVectorValue(to_integer(to_unsigned(storeIndex, 4) xor "0001")) & decodeSUVectorValue(to_integer(to_unsigned(storeIndex + 1, 4) xor "0001"))(7);
         
         -- SFV only writes every 4th byte, others don't matter
         if (i mod 4 = 0 and decodeVectorMemMuxType = VECTORMEMMUXTYPE_MOD_ADDR_E3) then
            if (decodeVectorSFVHigh = '1') then
               storeByte := decodeSUVectorValue(i / 2 + 9) & decodeSUVectorValue(i / 2 + 8)(7);
            else
               storeByte := decodeSUVectorValue(i / 2 + 1) & decodeSUVectorValue(i / 2)(7);
            end if;
         end if;
         
         if (decodeVectorWriteMux = '0') then
            storeSource(i) := std_logic_vector(value2(31 - (i mod 4) * 8 downto 24 - (i mod 4) * 8));
         elsif (store7Bit = '1') then
            storeSource(i) := storeByte(7 downto 0);
         else
            storeSource(i) := storeByte(8 downto 1);
         end if;
         
      end loop;
      
      -- rotation in 2 steps of 4:1 multiplexers
      for i in 0 to 15 loop
         storeRotated(i) := storeSource(to_integer(to_unsigned(i, 4) + exeMemRotate(1 downto 0)));
      end loop;
      for i in 0 to 15 loop
         dmem_dataWrite(i) <= storeRotated(to_integer(to_unsigned(i, 4) + (exeMemRotate(3 downto 2) & "00")));
      end loop;
      
      dmem_WriteEnable <= (others => '0'); 
      if (stall3 = '0' and decodeNew = '1' and decodeVectorWriteEnable = '1') then
         dmem_WriteEnable <= exeVectorBE; 
      end if;
          
   end process;  
      
   -- I/O bus
   process (all)
   begin
   
      break_out         <= '0';      
      reg_RSP_read      <= '0';      
      reg_RDP_read      <= '0';      
      reg_RSP_write     <= '0';      
      reg_RDP_write     <= '0';    
      
      if (stall3 = '0' and decodeNew = '1') then
      
         break_out     <= decode_break;
         
         reg_RSP_read  <= decodeReadRSPReg; 
         reg_RDP_read  <= decodeReadRDPReg; 
         reg_RSP_write <= decodeWriteRSPReg;
         reg_RDP_write <= decodeWriteRDPReg;
             
      end if;
      
   end process;
   
   
   process (clk1x)
      variable vectorEnableRightshift : unsigned(15 downto 0);
      variable vectorEnableBEMux      : unsigned(15 downto 0);
   begin
      if (rising_edge(clk1x)) then
      
         executeNew        <= '0';
         executeVectorNew  <= '0';
         
         -- only used together with executeVectorNew
         executeVectorOutSelect     <= decodeVectorOutSelect;
         executeVectorOutZero       <= decodeVectorOutZero;
         executeVectorOutSigned     <= decodeVectorOutSigned;
         executeVectorOutClampMac   <= decodeVectorOutClampMac;
         executeVectorOutClampAdd   <= decodeVectorOutClampAdd;
         executeVectorOutClampVMACU <= decodeVectorOutClampVMACU;
         executeVectorOutClampMPEG  <= decodeVectorOutClampMPEG;
         
         if (ce_1x = '0') then
         
            stall3                        <= '0';
            
            executeStallFromMEM           <= '0';
            resultWriteEnable             <= '0';
            
         else
            
            -- load delay block
            if (stall3 = '1') then
            
               executeStallFromMEM <= '0';
               if (writebackStallFromMEM = '1' and writebackNew = '1') then
                  stall3 <= '0';
               end if;
               
            else 

               executeVectorMfcE       <= decodeVectorMfcE; 
               if (decodeVectorMfcE(0) = '1') then
                  executeVectorMTC2Data   <= std_logic_vector(value2(7 downto 0)) & std_logic_vector(value2(15 downto 8));  
               else
                  executeVectorMTC2Data   <= std_logic_vector(value2(15 downto 0));  
               end if;
               
               
               -- vector load write enable
               executeVectorClearLower <= '0';
               if (decodeVectorLoadType = VECTORLOADTYPE_LPV) then
                  executeVectorClearLower <= '1';
               end if;
               
               executeVectorShiftDown  <= '0';
               if (decodeVectorMTC2 = '0' and (decodeVectorLoadType = VECTORLOADTYPE_LUV or decodeVectorLoadType = VECTORLOADTYPE_LHV or decodeVectorLoadType = VECTORLOADTYPE_LFV)) then
                  executeVectorShiftDown <= '1';
               end if;
               
               executeVectorTranspose <= decodeVectorTranspose;
               
               vectorEnableRightshift := shift_right(x"FFFF", to_integer(calcMemAddr(3 downto 0)));
               vectorEnableBEMux := decodeVectorShiftLftEna;
               case (decodeVectorLoadType) is
                  when VECTORLOADTYPE_LBV | VECTORLOADTYPE_LSV | VECTORLOADTYPE_LLV | VECTORLOADTYPE_LDV | VECTORLOADTYPE_LPV | VECTORLOADTYPE_LUV | VECTORLOADTYPE_LHV | VECTORLOADTYPE_LFV | VECTORLOADTYPE_LTV =>
                     null;
                  when VECTORLOADTYPE_LQV =>
                     vectorEnableBEMux := vectorEnableRightshift;
                  when VECTORLOADTYPE_LRV =>
                     vectorEnableBEMux := not vectorEnableRightshift;
               end case;
               executeVectorBE <= std_logic_vector(vectorEnableBEMux sll to_integer(decodeVectorBEShift));
               
               -- load rotation: for scalar loads decodeVectorMfcE is zero
               if (decodeVectorTranspose = '1') then
                  executeReadRotate <= decodeVectorMfcE;
               else
                  executeReadRotate <= calcMemAddr(3 downto 0) - decodeVectorMfcE;
               end if;
               
               executeVectorSource <= "00";
               if (decodeVectorMTC2 = '1') then
                  executeVectorSource <= "11";
               elsif (decodeVectorLoadType = VECTORLOADTYPE_LPV or decodeVectorLoadType = VECTORLOADTYPE_LUV) then
                  executeVectorSource <= "01";
               elsif (decodeVectorLoadType = VECTORLOADTYPE_LFV) then
                  executeVectorSource <= "10";
               end if;
            
               if (decodeNew = '1') then     
               
                  executeNew           <= '1';
               
-- synthesis translate_off
                  pcOld2                  <= pcOld1;  
                  opcode2                 <= opcode1;
                  opcodeB2                <= opcodeB1;
                  pair2                   <= pair1;
-- synthesis translate_on  
                        
                  resultData              <= resultDataMuxed;    
                  resultTarget            <= decodeTarget;  
                        
                  -- from calculation
                  if (decodeTarget = 0) then
                     resultWriteEnable    <= '0';
                  else
                     resultWriteEnable    <= decodeWriteEnable;
                  end if;
                        
                  executeLoadType         <= decodeLoadType;   
                  executeMemReadEnable    <= decodeReadEnable; 
                     
                  executeReadRSPReg       <= decodeReadRSPReg;
                  executeReadRDPReg       <= decodeReadRDPReg;
                  
                  -- vector unit forward
                  executeVectorReadEnable <= decodeVectorReadEnable;     
                  executeVectorReadTarget <= decodeSource2;
                  
                  -- stalling
                  if (decodeReadEnable = '1' or decodeReadRSPReg = '1' or decodeReadRDPReg = '1') then
                     stall3              <= '1';
                     executeStallFromMEM <= '1';
                  end if;
                  
                  executeVectorMTC2     <= decodeVectorMTC2;
                  if (decodeVectorMTC2 = '1') then
                     executeVectorReadTarget <= decodeRD;
                  end if;
                  
               end if;
               
               if (decodeVectorNew = '1') then
                  executeVectorNew      <= '1';
                  executeVectorTarget   <= decodeVD;
               end if;
                
            end if; -- stall

         end if; -- ce
         
         -- savestate loading uses the same path as MTC2, the RSP is halted
         if (ss_vreg_we = '1') then
            executeVectorMTC2       <= '1';
            executeVectorSource     <= "11";
            executeVectorShiftDown  <= '0';
            executeVectorMTC2Data   <= ss_regs_data(15 downto 0);
            executeVectorReadTarget <= ss_regs_addr;
            executeVectorTranspose  <= '0';
         end if;
         
      end if; -- clock
   end process;
   
   
--##############################################################
--############################### stage 4
--##############################################################

   -- rotation in 2 steps of 4:1 multiplexers, used for scalar and vector loads
   process (all)
      variable readRotated : tDMEMarray;
   begin
      for i in 0 to 15 loop
         readRotated(i) := dmem_dataRead(to_integer(to_unsigned(i, 4) + (executeReadRotate(3 downto 2) & "00")));
      end loop;
      for i in 0 to 15 loop
         dmem_dataRotated(i) <= readRotated(to_integer(to_unsigned(i, 4) + executeReadRotate(1 downto 0)));
      end loop;
   end process;

   dmem_dataRead32 <= dmem_dataRotated(3) & dmem_dataRotated(2) & dmem_dataRotated(1) & dmem_dataRotated(0);
   
   process (clk1x)
      variable loadByte : std_logic_vector(7 downto 0);
   begin
      if (rising_edge(clk1x)) then
      
         writebackWriteEnable <= '0';
         vecSU_writeEna       <= (others => '0');
         vecVU_writeEna       <= (others => '0');
         
         -- address and data are only used together with the write enable
         vecVU_addr <= std_logic_vector(executeVectorTarget);
         for i in 0 to 7 loop
            if (executeDivSqrtWritebackEna = '1') then
               vecVU_data((i * 2) + 0) <= executeDivSqrtWritebackData(7 downto 0);
               vecVU_data((i * 2) + 1) <= executeDivSqrtWritebackData(15 downto 8);
            else
               vecVU_data((i * 2) + 0) <= executeVectorWritebackData(i)( 7 downto 0);
               vecVU_data((i * 2) + 1) <= executeVectorWritebackData(i)(15 downto 8);
            end if;
         end loop;
         
         for i in 0 to 7 loop
            if (executeVectorTranspose = '1') then
               vecSU_addr(i) <= std_logic_vector(executeVectorReadTarget(4 downto 3)) & std_logic_vector(to_unsigned(i, 3) + executeVectorMfcE(3 downto 1));
            else
               vecSU_addr(i) <= std_logic_vector(executeVectorReadTarget);
            end if;
            
            case (executeVectorSource) is
               when "00"   => loadByte := dmem_dataRotated(i * 2);
               when "01"   => loadByte := dmem_dataRotated(i);                                    -- LPV, LUV
               when "10"   => loadByte := dmem_dataRotated(((i * 4) + (i / 4) * 8) mod 16);       -- LFV: 0,4,8,12,8,12,0,4
               when others => loadByte := executeVectorMTC2Data(15 downto 8);
            end case;
            
            vecSU_data((i * 2) + 1) <= loadByte;
            vecSU_data((i * 2) + 0) <= dmem_dataRotated((i * 2) + 1);
            if (executeVectorMTC2 = '1') then
               vecSU_data((i * 2) + 0) <= executeVectorMTC2Data(7 downto 0);
            elsif (executeVectorShiftDown = '1') then
               vecSU_data((i * 2) + 0) <= loadByte(0) & 7x"0";
            elsif (executeVectorClearLower = '1') then
               vecSU_data((i * 2) + 0) <= (others => '0');
            end if;
            if (executeVectorShiftDown = '1') then
               vecSU_data((i * 2) + 1) <= '0' & loadByte(7 downto 1);
            end if;
         end loop;
      
         if (ce_1x = '0') then
         
            writebackNew                     <= '0';
            writebackStallFromMEM            <= '0';                  
            
         else
            
            writebackNew   <= '0';
            
            if (executeNew = '1') then
            
               writebackNew                 <= '1';
            
               writebackStallFromMEM        <= executeStallFromMEM;
            
            -- synthesis translate_off
            pcOld3                       <= pcOld2;
            opcode3                      <= opcode2;
            opcodeB3                     <= opcodeB2;
            pair3                        <= pair2;
            -- synthesis translate_on
               
               writebackTarget              <= resultTarget;
               writebackData                <= resultData;
               writebackWriteEnable         <= resultWriteEnable;
               
               if (executeMemReadEnable = '1') then
               
                  if (resultTarget > 0) then
                     writebackWriteEnable <= '1';
                  end if;
                  
                  case (executeLoadType) is
                     
                     when LOADTYPE_SBYTE => null; writebackData <= unsigned(resize(signed(dmem_dataRead32(7 downto 0)), 32));
                     when LOADTYPE_SWORD => null; writebackData <= unsigned(resize(signed(byteswap16(dmem_dataRead32(15 downto 0))), 32));     
                     when LOADTYPE_DWORD => null; writebackData <= unsigned(resize(signed(byteswap32(dmem_dataRead32(31 downto 0))), 32));
                     when LOADTYPE_BYTE  => null; writebackData <= x"000000" & unsigned(dmem_dataRead32(7 downto 0));
                     when LOADTYPE_WORD  => null; writebackData <= x"0000" & unsigned(byteswap16(dmem_dataRead32(15 downto 0)));
                        
                  end case; 

               end if;
               
               if (executeReadRSPReg = '1') then
                  if (resultTarget > 0) then
                     writebackWriteEnable <= '1';
                  end if;
                  writebackData <= reg_RSP_dataRead;
               end if;
               
               if (executeReadRDPReg = '1') then
                  if (resultTarget > 0) then
                     writebackWriteEnable <= '1';
                  end if;
                  writebackData <= reg_RDP_dataRead;
               end if;
               
               -- vector writeback
               if (executeVectorReadEnable = '1') then
                  for i in 0 to 7 loop
                     vecSU_writeEna((i * 2) + 1) <= executeVectorBE((i * 2) + 0);
                     vecSU_writeEna((i * 2) + 0) <= executeVectorBE((i * 2) + 1);
                  end loop;
               end if;
               
               if (executeVectorMTC2 = '1') then
                  
                  if (executeVectorMfcE(0) = '1') then
                     vecSU_writeEna(to_integer(executeVectorMfcE) - 1) <= '1';
                     if (executeVectorMfcE < 15) then 
                        vecSU_writeEna(to_integer(executeVectorMfcE) + 2) <= '1';
                     end if;
                  else
                     vecSU_writeEna(to_integer(executeVectorMfcE))     <= '1';
                     vecSU_writeEna(to_integer(executeVectorMfcE) + 1) <= '1';
                  end if;
               end if;

            end if; -- executeNew
            
            if (executeVectorNew = '1') then
               vecVU_writeEna <= executeVectorWritebackEna;
            end if;

         end if; -- ce
         
         if (ss_reg_we = '1') then
            writebackWriteEnable <= '1';
            writebackTarget      <= ss_regs_addr;
            writebackData        <= unsigned(ss_regs_data);
         end if;
         
         -- address and data are in the MTC2 registers
         ss_vreg_we_1    <= ss_vreg_we;
         ss_vregs_addr_1 <= ss_vregs_addr;
         if (ss_vreg_we_1 = '1') then
            vecSU_writeEna((to_integer(ss_vregs_addr_1) * 2) + 0) <= '1';
            vecSU_writeEna((to_integer(ss_vregs_addr_1) * 2) + 1) <= '1';
         end if;

      end if;
   end process;
   
   
--##############################################################
--############################### stage 5
--##############################################################
   process (clk1x)
   begin
      if (rising_edge(clk1x)) then
       
-- synthesis translate_off       
         writeDoneNew <= '0';
         ce_1x_1      <= ce_1x;
         
         if (ce_1x = '1' or ce_1x_1 = '1') then
            
            if (writebackNew = '1') then

               writeDoneNew         <= '1';

               pcOld4               <= pcOld3;
               opcode4              <= opcode3;
               opcodeB4             <= opcodeB3;
               pair4                <= pair3;
               
            end if;
             
         end if;
         
         if (writebackWriteEnable = '1') then 
            regs(to_integer(writebackTarget)) <= writebackData;
         end if;
         
         for i in 0 to 7 loop
            if (vecSU_writeEna((i * 2) + 0) = '1') then Vregs(to_integer(unsigned(vecSU_addr(i))), i)( 7 downto 0) <= unsigned(vecSU_data((i * 2) + 0)); end if;
            if (vecSU_writeEna((i * 2) + 1) = '1') then Vregs(to_integer(unsigned(vecSU_addr(i))), i)(15 downto 8) <= unsigned(vecSU_data((i * 2) + 1)); end if;
            if (vecVU_writeEna(i) = '1') then Vregs(to_integer(unsigned(vecVU_addr)), i) <= unsigned(vecVU_data((i * 2) + 1)) & unsigned(vecVU_data((i * 2) + 0)); end if;
         end loop;
         
-- synthesis translate_on
         
      end if;
   end process;

--##############################################################
--############################### submodules
--##############################################################
   
   -- when RSP is halted, instructions in decode are dropped and executed again later, so they must not modify accumulator and flags
   exeVectorStartCalc <= decodeVectorNew when (stall3 = '0' and ce_1x = '1') else '0';
   
   gVectorUnits : for i in 0 to 7 generate
   begin
   
      iRSP_vector : entity work.RSP_vector
      generic map
      (
         V_INDEX => i
      )
      port map
      (
         clk1x                 => clk1x,
         
         CalcNew               => exeVectorStartCalc,
         CalcSign1             => decodeVectorSign1,
         CalcSign2             => decodeVectorSign2,
         VectorValue1          => decodeVectorValue1((i * 2) + 1) & decodeVectorValue1(i * 2),
         VectorValue2          => decodeVectorValue2((i * 2) + 1) & decodeVectorValue2(i * 2),
         destElement           => decodeVectorDestEle,
         
         MulValue1             => decodeVectorMul1(i),
         MulValue2             => decodeVectorMul2(i),
         MulHigh               => decodeVectorMulHigh,
         MulLow                => decodeVectorMulLow,
         MulAcc                => decodeVectorMulAcc,
         MulRound              => decodeVectorMulRound,
         MulVMULQ              => decodeVectorMulVMULQ,
         MulVMACQ              => decodeVectorMulVMACQ,
         MulVRND               => decodeVectorMulVRND,
         MulVRNDN              => decodeVectorMulVRNDN,
         rdBit0                => decodeVS(0),
         storeMACHigh          => decodeVectorStoreMACHigh,
         
         AddMode               => decodeVectorAddMode,
         AddCarry              => decodeVectorAddCarry,
         AddFlags              => decodeVectorAddFlags,
         CalcSub               => decodeVectorCalcSub,
         CalcCompare           => decodeVectorCalcCompare,
         CompareEqual          => decodeVectorCompareEqual,
         CompareInvert         => decodeVectorCompareInvert,
         CalcClip              => decodeVectorCalcClip,
         CalcVCL               => decodeVectorCalcVCL,
         CalcVCH               => decodeVectorCalcVCH,
         CalcVMRG              => decodeVectorCalcVMRG,
         CalcVABS              => decodeVectorCalcVABS,
         CalcSingle            => decodeVectorCalcSingle,
         AccLowWrite           => decodeVectorAccLowWrite,
         WriteVCO              => decodeVectorWriteVCO,
         LogicTable            => decodeVectorLogicTable,
         AccLowSelect          => decodeVectorAccLowSelect,
         
         OutSelect             => executeVectorOutSelect,
         OutZero               => executeVectorOutZero,
         OutSigned             => executeVectorOutSigned,
         OutClampMac           => executeVectorOutClampMac,
         OutClampAdd           => executeVectorOutClampAdd,
         OutClampVMACU         => executeVectorOutClampVMACU,
         OutClampMPEG          => executeVectorOutClampMPEG,
         
         set_vco               => decode_set_vco,
         set_vcc               => decode_set_vcc,
         set_vce               => decode_set_vce,
         vco_in_lo             => value2(i),
         vco_in_hi             => value2(i + 8),
         vcc_in_lo             => value2(i),
         vcc_in_hi             => value2(i + 8),
         vce_in                => value2(i),
         
         -- synthesis translate_off
         export_accu           => accu(i),
         export_vco_lo         => export_vco(i),
         export_vco_hi         => export_vco(i + 8),
         export_vcc_lo         => export_vcc(i),
         export_vcc_hi         => export_vcc(i + 8),
         export_vce            => export_vce(i),
         -- synthesis translate_on
         
         writebackEna          => executeVectorWritebackEna(i),
         writebackData         => executeVectorWritebackData(i),
         
         flag_vco_lo           => vco(i),
         flag_vco_hi           => vco(i + 8),
         flag_vcc_lo           => vcc(i),
         flag_vcc_hi           => vcc(i + 8),
         flag_vce              => vce(i)
      );
   
   end generate;
   
   iRSP_divsqrt : entity work.RSP_divsqrt
   port map
   (
      clk1x           => clk1x,
                     
      CalcNew         => exeVectorStartCalc,
      CalcValid       => decodeVectorDivCalc,
      CalcHigh        => decodeVectorDivHigh,
      CalcSqrt        => decodeVectorDivSqrt,
      CalcSingle      => decodeVectorDivSingle,
      CalcValue       => decodeVectorValueDiv,
                     
      writebackEna    => executeDivSqrtWritebackEna,
      writebackData   => executeDivSqrtWritebackData
   );
 
--##############################################################
--############################### debug
--##############################################################

   process (clk1x)
   begin
      if (rising_edge(clk1x)) then
      
         error_stall <= '0';
      
         if (ce_1x = '0') then
         
            debugStallcounter <= (others => '0');
      
         else
         
            if (stall = 0) then
               debugStallcounter <= (others => '0');
            else
               debugStallcounter <= debugStallcounter + 1;
            end if;         
            
            if (debugStallcounter(12) = '1') then
               error_stall       <= '1';
            end if;
            
         end if;
         
      end if;
   end process;
   
--##############################################################
--############################### export
--##############################################################
   
   -- synthesis translate_off
   goutput : if 1 = 1 generate
      signal out_count        : unsigned(31 downto 0) := (others => '0');
      signal regs_last        : tRegs := (others => (others => '0'));
      signal Vregs_last       : tVRegs := (others => (others => (others => '0')));
      signal accu_last        : tAccu := (others => (others => '0'));
      signal export_vco_last  : unsigned(15 downto 0) := (others => '0');
      signal export_vcc_last  : unsigned(15 downto 0) := (others => '0');
      signal export_vce_last  : unsigned(7 downto 0) := (others => '0');
      signal firstExport      : std_logic := '0';
   begin
   
      process
         file outfile          : text;
         variable f_status     : FILE_OPEN_STATUS;
         variable line_out     : line;
         variable stringbuffer : string(1 to 31);
      begin
   
         file_open(f_status, outfile, "R:\\rsp_n64_sim.txt", write_mode);
         file_close(outfile);
         file_open(f_status, outfile, "R:\\rsp_n64_sim.txt", append_mode);
         
         while (true) loop
            
            wait until rising_edge(clk1x);
             
            if (reset_1x = '1') then
               file_close(outfile);
               file_open(f_status, outfile, "R:\\rsp_n64_sim.txt", write_mode);
               file_close(outfile);
               file_open(f_status, outfile, "R:\\rsp_n64_sim.txt", append_mode);
               out_count <= (others => '0');
            end if;
            
            if (ce_1x_1 = '0' and ce_1x = '1') then
               write(line_out, string'("Reset")); 
               writeline(outfile, line_out);
               out_count <= out_count + 1;
               firstExport <= '1';
            end if;
            
            dmem_addr_1        <= dmem_addr;       
            dmem_addr_2        <= dmem_addr_1;           
            dmem_addr_3        <= dmem_addr_2;           
            dmem_dataWrite_1   <= dmem_dataWrite;  
            dmem_dataWrite_2   <= dmem_dataWrite_1;  
            dmem_dataWrite_3   <= dmem_dataWrite_2;  
            dmem_WriteEnable_1 <= dmem_WriteEnable;
            dmem_WriteEnable_2 <= dmem_WriteEnable_1;
            dmem_WriteEnable_3 <= dmem_WriteEnable_2;
            
            if (writeDoneNew = '1') then
               -- count
               --write(line_out, string'("# ")); 
               --write(line_out, to_hstring(out_count));
               --write(line_out, string'(" ")); 
               -- PC
               write(line_out, string'("PC ")); 
               write(line_out, to_hstring(pcOld4));
               -- OP
               write(line_out, string'(" OP ")); 
               write(line_out, to_hstring(opcode4));
               write(line_out, string'(" "));
               if (pair4 = '1') then -- register changes of both instructions are in the same line
                  write(line_out, string'("OP2 ")); 
                  write(line_out, to_hstring(opcodeB4));
                  write(line_out, string'(" "));
               end if;
               -- regs
               for i in 0 to 31 loop
                  if (regs(i) /= regs_last(i) or firstExport = '1') then
                     write(line_out, string'("R"));
                     if (i < 10) then 
                        write(line_out, string'("0"));
                     end if;
                     write(line_out, to_string(i));
                     write(line_out, string'(" "));
                     write(line_out, to_hstring(regs(i)) & " ");
                  end if;
                  for j in 0 to 7 loop
                     if (vregs(i,j) /= vregs_last(i,j) or firstExport = '1') then
                        write(line_out, string'("V"));
                        if (i < 10) then 
                           write(line_out, string'("0"));
                        end if;
                        write(line_out, to_string(i));
                        write(line_out, string'("|"));
                        write(line_out, to_string(j));
                        write(line_out, string'(" "));
                        write(line_out, to_hstring(Vregs(i,j)) & " ");
                     end if;
                  end loop;
               end loop; 
               regs_last   <= regs;
               Vregs_last  <= Vregs;
               firstExport <= '0';
               
               for j in 0 to 7 loop
                  if (accu(j) /= accu_last(j) or firstExport = '1') then
                     write(line_out, string'("A"));
                     write(line_out, to_string(j));
                     write(line_out, string'(" "));
                     write(line_out, to_hstring(accu(j)) & " ");
                  end if;
               end loop;
               accu_last <= accu;
               
               if (export_vcc /= export_vcc_last or firstExport = '1') then
                  write(line_out, string'("VCC "));
                  write(line_out, to_hstring(export_vcc) & " ");
               end if;
               
               if (export_vco /= export_vco_last or firstExport = '1') then
                  write(line_out, string'("VCO "));
                  write(line_out, to_hstring(export_vco) & " ");
               end if;
               
               if (export_vce /= export_vce_last or firstExport = '1') then
                  write(line_out, string'("VCE "));
                  write(line_out, to_hstring(export_vce) & " ");
               end if;
               
               export_vcc_last <= export_vcc;
               export_vco_last <= export_vco;
               export_vce_last <= export_vce;
               
               for i in 0 to 15 loop
                  if (dmem_WriteEnable_3(i) = '1') then
                     write(line_out, string'("DM "));
                     write(line_out, to_hstring(dmem_addr_3(i)));
                     write(line_out, to_hstring(to_unsigned(i, 4)));
                     write(line_out, string'("  "));
                     write(line_out, to_hstring(dmem_dataWrite_3(i)));
                     write(line_out, string'(" "));
                  end if;
               end loop;
               
               writeline(outfile, line_out);
               out_count <= out_count + 1;
               
               if (ce_1x_1 = '0') then
                  -- count
                  --write(line_out, string'("# ")); 
                  --write(line_out, to_hstring(out_count + 1));
                  --write(line_out, string'(" "));
                  -- PC
                  write(line_out, string'("PC ")); 
                  write(line_out, to_hstring(pcOld2));
                  -- OP
                  write(line_out, string'(" OP ")); 
                  write(line_out, to_hstring(opcode2));
                  write(line_out, string'(" "));
               
                  writeline(outfile, line_out);
                  out_count <= out_count + 2;
               end if;
               
            end if;
            
         end loop;
         
      end process;
   
   end generate goutput;

   -- synthesis translate_on  
   

end architecture;





