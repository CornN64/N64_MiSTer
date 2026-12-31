-- simulation model for cpu_mul, ModelSim ASE has no altera_mult_add
library IEEE; use IEEE.std_logic_1164.all; use IEEE.numeric_std.all;
entity cpu_mul is port(clk : in std_logic; sign : in std_logic; value1_in : in std_logic_vector(63 downto 0); value2_in : in std_logic_vector(63 downto 0); result : out std_logic_vector(127 downto 0)); end;
architecture sim of cpu_mul is begin
   process(clk) variable p : signed(129 downto 0); begin
      if rising_edge(clk) then
         p := signed((sign and value1_in(63)) & value1_in) * signed((sign and value2_in(63)) & value2_in);
         result <= std_logic_vector(p(127 downto 0));
      end if;
   end process;
end;
