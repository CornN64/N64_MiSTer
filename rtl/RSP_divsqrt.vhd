library IEEE;
use IEEE.std_logic_1164.all;  
use IEEE.numeric_std.all;   

library mem;
use work.pFunctions.all;
use work.pRSP.all;

entity RSP_divsqrt is
   port 
   (
      clk1x                 : in  std_logic;
      
      CalcNew               : in  std_logic;
      CalcValid             : in  std_logic; -- VRCP, VRCPL, VSRQ, VSRQL
      CalcHigh              : in  std_logic; -- VRCPH, VRSQH
      CalcSqrt              : in  std_logic;
      CalcSingle            : in  std_logic; -- VRCP, VSRQ
      CalcValue             : in  std_logic_vector(15 downto 0);
      
      writebackEna          : out std_logic := '0';
      writebackData         : out std_logic_vector(15 downto 0) := (others => '0')
   );
end entity;

architecture arch of RSP_divsqrt is
         
   -- stage 3   
   signal useHigh       : std_logic;
   signal inputSign     : std_logic;
   signal inputXOR      : unsigned(31 downto 0);
   signal increment     : std_logic;
   signal inputAdjust   : unsigned(31 downto 0);
   signal clz_result    : unsigned(4 downto 0);
   signal shiftedCoarse : unsigned(31 downto 0);
   signal shifted       : unsigned(31 downto 0);
   signal index_rom     : unsigned(9 downto 0);

   -- regs
   signal DivDP         : std_logic := '0';
   signal DivIn         : signed(15 downto 0) := (others => '0');
   signal DivOut        : signed(15 downto 0) := (others => '0');
   signal mask          : std_logic := '0';
   
   signal outshift      : integer range 0 to 31 := 0;
   
   type toutputSelect is
   (
      OUTPUT_DIVZERO,
      OUTPUT_DIVMIN,
      OUTPUT_CALC,
      OUTPUT_HI
   );
   signal outputSelect : toutputSelect;
   
   -- stage 4 
   signal div_romdata   : signed(15 downto 0);
   signal div_expand    : signed(31 downto 0); 
   signal div_shifted   : signed(31 downto 0); 
   signal div_masked    : signed(31 downto 0); 
   
   
  
begin 

 
--##############################################################
--############################### stage 3
--##############################################################
   
   useHigh   <= DivDP and (not CalcSingle);
   inputSign <= DivIn(15) when (useHigh = '1') else CalcValue(15);
   
   inputXOR(31 downto 16) <= (unsigned(DivIn) xor (0 to 15 => inputSign)) when (useHigh = '1') else (others => '0');
   inputXOR(15 downto  0) <= unsigned(CalcValue) xor (0 to 15 => inputSign);
   
   -- two's complement only for values from -32768 to -1, so the carry never leaves the lower half. Result for -32768 is unused
   increment <= '1' when (inputSign = '1' and inputXOR(31 downto 15) = 0) else '0';
   
   inputAdjust(31 downto 16) <= inputXOR(31 downto 16);
   inputAdjust(15 downto  0) <= inputXOR(15 downto 0) + ("" & increment);
   
   -- normalize: first shift by multiples of 4, then by 0..3
   process (all)
      variable coarse : unsigned(2 downto 0);
      variable fine   : unsigned(1 downto 0);
   begin
   
      coarse := (others => '0');
      for i in 0 to 7 loop
         if (inputAdjust(i * 4 + 3 downto i * 4) /= 0) then
            coarse := to_unsigned(7 - i, 3);
         end if;
      end loop;
      
      shiftedCoarse <= inputAdjust sll (to_integer(coarse) * 4);
      
      fine := "11";
      if    (shiftedCoarse(31) = '1') then fine := "00";
      elsif (shiftedCoarse(30) = '1') then fine := "01";
      elsif (shiftedCoarse(29) = '1') then fine := "10";
      end if;
      
      shifted    <= shiftedCoarse sll to_integer(fine);
      clz_result <= coarse & fine;
      
   end process;
   
   index_rom <= '1' & (not clz_result(0)) & shifted(30 downto 23) when (CalcSqrt = '1') else
                '0' & shifted(30 downto 22);
   
   process (clk1x)
   begin
      if (rising_edge(clk1x)) then
      
         writebackEna   <= '0';
         mask           <= inputSign;
         
         if (CalcSqrt = '0') then
            outshift    <= 31 - to_integer(clz_result);
         else
            outshift    <= (31 - to_integer(clz_result)) / 2;
         end if;
      
         if (CalcNew = '1') then
         
            if (CalcValid = '1') then
               writebackEna     <= '1';
               DivDP            <= '0';
               if (inputSign = '0' and inputXOR = 0) then
                  outputSelect <= OUTPUT_DIVZERO;
               elsif (increment = '1' and inputAdjust(15) = '1') then -- -32768
                  outputSelect <= OUTPUT_DIVMIN;
               else
                  outputSelect <= OUTPUT_CALC;
               end if;
            end if;

            if (CalcHigh = '1') then
               writebackEna     <= '1';
               DivDP            <= '1';
               DivIn            <= signed(CalcValue);
               outputSelect     <= OUTPUT_HI;
            end if;
         
         end if;
         
      end if; -- clock
   end process;
   
   iRSP_divtable : entity work.RSP_divtable
   port map
   (
      clk1x     => clk1x,
      address   => index_rom,
      data      => div_romdata
   );

--##############################################################
--############################### stage 4
--##############################################################
   
   div_expand  <= "01" & div_romdata & 14x"0";
   div_shifted <= shift_right(div_expand, outshift);
   div_masked  <= div_shifted xor (0 to 31 => mask);
   
   process (all)
   begin
      
      case (outputSelect) is
      
         when OUTPUT_DIVZERO => 
            writebackData <= x"FFFF";
         
         when OUTPUT_DIVMIN  => writebackData <= (others => '0');
            writebackData <= x"0000";
         
         when OUTPUT_CALC =>
            writebackData <= std_logic_vector(div_masked(15 downto 0));
            
         when OUTPUT_HI =>
            writebackData <= std_logic_vector(DivOut);
            
      end case; 
      
   end process;
   
   process (clk1x)
   begin
      if (rising_edge(clk1x)) then
      
         if (writebackEna = '1') then
      
            case (outputSelect) is
            
               when OUTPUT_DIVZERO => 
                  DivOut        <= x"7FFF";
               
               when OUTPUT_DIVMIN  =>
                  DivOut        <= x"FFFF";
               
               when OUTPUT_CALC =>
                  DivOut <= div_masked(31 downto 16);
   
               when others => null;
   
            end case; 
            
         end if;
         
      end if; -- clock
   end process;
   
   
   

end architecture;





