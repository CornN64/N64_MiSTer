-- fast replacement for the two memories of VI_videoout (altsyncram is very slow in simulation): port a only writes,
-- port b only reads, registered address, unregistered output. Reading an address in the clock it is written returns X.
library ieee; use ieee.std_logic_1164.all; use ieee.numeric_std.all;
entity dpram_dif is
   generic (addr_width_a, data_width_a, addr_width_b, data_width_b : integer := 8);
   port (
      clock_a : in std_logic; address_a : in std_logic_vector(addr_width_a-1 downto 0); data_a : in std_logic_vector(data_width_a-1 downto 0) := (others => '0');
      wren_a : in std_logic := '0'; q_a : out std_logic_vector(data_width_a-1 downto 0);
      clock_b : in std_logic; address_b : in std_logic_vector(addr_width_b-1 downto 0) := (others => '0'); data_b : in std_logic_vector(data_width_b-1 downto 0) := (others => '0');
      wren_b : in std_logic := '0'; q_b : out std_logic_vector(data_width_b-1 downto 0));
end entity;
architecture sim of dpram_dif is
   constant R : integer := data_width_a / data_width_b;
   type tm is array(0 to 2**addr_width_b - 1) of std_logic_vector(data_width_b-1 downto 0);
begin
   assert 2**addr_width_a * R = 2**addr_width_b severity failure;
   process (clock_a, clock_b)
      variable m : tm := (others => (others => '0'));
      variable a, b : integer;
   begin
      if rising_edge(clock_b) then
         b := to_integer(unsigned(address_b)); q_b <= m(b);
      end if;
      if rising_edge(clock_a) and wren_a = '1' then
         a := to_integer(unsigned(address_a));
         for i in 0 to R - 1 loop m(a * R + i) := data_a((i + 1) * data_width_b - 1 downto i * data_width_b); end loop;
         if (rising_edge(clock_b) and b / R = a) then q_b <= (others => 'X'); end if;
      end if;
   end process;
end architecture;

library ieee; use ieee.std_logic_1164.all;
entity dpram is
   generic (addr_width, data_width : integer := 8);
   port (
      clock_a : in std_logic; address_a : in std_logic_vector(addr_width-1 downto 0); data_a : in std_logic_vector(data_width-1 downto 0);
      wren_a : in std_logic := '0'; q_a : out std_logic_vector(data_width-1 downto 0);
      clock_b : in std_logic; address_b : in std_logic_vector(addr_width-1 downto 0); data_b : in std_logic_vector(data_width-1 downto 0) := (others => '0');
      wren_b : in std_logic := '0'; q_b : out std_logic_vector(data_width-1 downto 0));
end entity;
architecture sim of dpram is
begin
   i : entity work.dpram_dif generic map (addr_width, data_width, addr_width, data_width)
      port map (clock_a => clock_a, address_a => address_a, data_a => data_a, wren_a => wren_a, clock_b => clock_b, address_b => address_b, q_b => q_b);
end architecture;
