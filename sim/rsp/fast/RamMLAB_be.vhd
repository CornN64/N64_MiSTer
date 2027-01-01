library ieee; use ieee.std_logic_1164.all; use ieee.numeric_std.all;
entity RamMLAB_be is generic(width:natural; width_byteena:natural; widthad:natural); port(inclock:in std_logic; byteena:in std_logic_vector(width_byteena-1 downto 0); data:in std_logic_vector(width-1 downto 0); wraddress,rdaddress:in std_logic_vector(widthad-1 downto 0); q:out std_logic_vector(width-1 downto 0)); end;
-- one RamMLAB model for each byte
architecture f of RamMLAB_be is constant b:natural:=width/width_byteena;
begin g:for i in 0 to width_byteena-1 generate
r:entity work.RamMLAB generic map(width=>b, widthad=>widthad) port map(inclock=>inclock, wren=>byteena(i), data=>data((i+1)*b-1 downto i*b), wraddress=>wraddress, rdaddress=>rdaddress, q=>q((i+1)*b-1 downto i*b)); end generate; end;
