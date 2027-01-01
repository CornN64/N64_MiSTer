library IEEE;
use IEEE.std_logic_1164.all;  
use IEEE.numeric_std.all;    
use STD.textio.all;

-- Division and square root, one bit of the result per clock cycle. Both use the same remainder and adder.
-- Non-restoring: if the remainder gets negative, the next step adds instead of restoring the old value.
entity cpu_FPU_sqrt is
   port 
   (
      clk               : in  std_logic;
     
      calc              : in  std_logic; -- 1 from the clock cycle after start until done, operands are loaded in every clock cycle while 0
      sqrt              : in  std_logic; -- 1 = square root of mant, 0 = mant / mantDiv, only used while loading
      bit64             : in  std_logic;
      exp0              : in  std_logic; -- lowest bit of exponent, only used for square root
      mant              : in  unsigned(51 downto 0);
      mantDiv           : in  unsigned(51 downto 0);
      result            : out unsigned(55 downto 0) := (others => '0'); -- square root has 1 bit less
      lostBits          : out std_logic := '0';
      done              : out std_logic := '0'  -- result and lostBits are only valid in the first clock cycle with done
   );
end entity;

architecture arch of cpu_FPU_sqrt is
   
   -- 1.0 is bit 55 for 64 bit and bit 26 for 32 bit
   signal remain     : unsigned(57 downto 0) := (others => '0');
   signal divisor    : unsigned(56 downto 0) := (others => '0'); -- square root: 2 * result so far, followed by 01 (subtract) or 11 (add)
   signal position   : unsigned(55 downto 0) := (others => '0'); -- square root: one-hot position of the current result bit, always zero for division
   signal subtract   : std_logic := '0';
   signal exact      : std_logic := '0';
   signal remainLoad : unsigned(57 downto 0);
   signal remainZero : std_logic;
   
   signal sum        : unsigned(58 downto 0);
   signal invert     : unsigned(57 downto 0);
   signal negative   : std_logic;
   
   signal step       : unsigned(5 downto 0) := (others => '0');
   
begin 

   invert   <= (others => subtract);
   sum      <= (remain & '1') + ((('0' & divisor) xor invert) & subtract);
   negative <= sum(58);
   
   remainZero <= '1' when (remain = 0) else '0';
   lostBits   <= not (exact or remainZero);
   
   remainLoad <= "00" & bit64 & mant(51 downto 24) & (mant(23) or (not bit64)) & mant(22 downto 0) & "000";

   process (clk)
   begin
      if (rising_edge(clk)) then
         if (calc = '0') then
            remain <= remainLoad;
         else
            remain <= sum(57 downto 1) & '0';
         end if;
      end if;
   end process;

   process (clk)
   begin
      if (rising_edge(clk)) then

         if (calc = '0') then
         
            done     <= '0';
            exact    <= '0';
            subtract <= '1';
            result   <= (others => '0');
            
            divisor  <= (others => '0');
            position <= (others => '0');
            if (sqrt = '1') then
               -- value is 2 * mant for exp0 = 0: starting one position lower is the same as doubling the remainder
               divisor(55)  <= bit64 and exp0;
               divisor(54)  <= bit64 and (not exp0);
               divisor(26)  <= (not bit64) and exp0;
               divisor(25)  <= (not bit64) and (not exp0);
               position(55) <= bit64 and exp0;
               position(54) <= bit64 and (not exp0);
               position(26) <= (not bit64) and exp0;
               position(25) <= (not bit64) and (not exp0);
            else
               divisor(54 downto 3) <= mantDiv;
               divisor(55)          <= bit64;
               if (bit64 = '0') then divisor(26) <= '1'; end if;
            end if;
            
            if (bit64 = '1') then
               step <= "11011" & (not sqrt);
            else
               step <= "0110" & (not sqrt) & sqrt;
            end if;
            
         else
         
            subtract <= not negative;
            result   <= result(54 downto 0) & (not negative);
            
            if (remainZero = '1') then -- all following bits are zero
               exact <= '1';
            end if;
            
            position <= '0' & position(55 downto 1);
            for i in 0 to 55 loop
               if (position(i) = '1') then
                  divisor(i + 1) <= not negative;
                  divisor(i)     <= negative;
                  if (i > 0) then divisor(i - 1) <= '1'; end if;
               end if;
            end loop;
            
            step <= step - 1;
            if (step = 0 or done = '1') then
               done <= '1';
            end if;
            
         end if;

      end if;
   end process;

end architecture;
