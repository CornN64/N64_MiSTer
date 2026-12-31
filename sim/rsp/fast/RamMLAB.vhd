library ieee; use ieee.std_logic_1164.all; use ieee.numeric_std.all;
entity RamMLAB is generic(width:natural; width_byteena:natural:=1; widthad:natural); port(inclock,wren:in std_logic; data:in std_logic_vector(width-1 downto 0); wraddress,rdaddress:in std_logic_vector(widthad-1 downto 0); q:out std_logic_vector(width-1 downto 0)); end;
architecture f of RamMLAB is type t is array(0 to 2**widthad-1) of std_logic_vector(width-1 downto 0); signal m:t:=(others=>(others=>'0')); signal w:std_logic:='0'; signal d:std_logic_vector(width-1 downto 0); signal a:std_logic_vector(widthad-1 downto 0);
begin process(inclock) begin if rising_edge(inclock) then w<=wren; d<=data; a<=wraddress; elsif falling_edge(inclock) then if w='1' then m(to_integer(unsigned(a)))<=d; end if; end if; end process;
q<=m(to_integer(unsigned(rdaddress))) when not is_x(rdaddress) else (others=>'X'); end;
