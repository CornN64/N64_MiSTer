library IEEE;
use IEEE.std_logic_1164.all;  
use IEEE.numeric_std.all;    

entity VI_sqrt is
   port 
   (
      clk               : in  std_logic;
      start             : in  std_logic;
      val_in            : in  unsigned(13 downto 0);
      val_out           : out unsigned(7 downto 0) := (others => '0')
   );
end entity;

architecture arch of VI_sqrt is
   
   -- integer square root of all 14 bit values, needs 14 block rams
   type trom is array(0 to 16383) of std_logic_vector(6 downto 0);
   
   function init_rom return trom is
      variable result : trom;
      variable root   : integer := 0;
   begin
      for i in 0 to 16383 loop
         if ((root + 1) * (root + 1) <= i) then
            root := root + 1;
         end if;
         result(i) := std_logic_vector(to_unsigned(root, 7));
      end loop;
      return result;
   end function;
   
   signal rom     : trom := init_rom;
   signal rom_out : std_logic_vector(6 downto 0) := (others => '0');
   
   attribute ramstyle : string;
   attribute ramstyle of rom : signal is "M10K";
   
begin 

   val_out <= unsigned(rom_out) & '0';
   
   process (clk)
   begin
      if rising_edge(clk) then
         rom_out <= rom(to_integer(val_in));
      end if;
   end process;

end architecture;
