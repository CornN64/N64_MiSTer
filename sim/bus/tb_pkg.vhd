library IEEE; use IEEE.std_logic_1164.all; use IEEE.numeric_std.all;
package tb_pkg is
   subtype u32 is unsigned(31 downto 0);
   function hash(a, b : integer; c : integer := 0; d : u32 := (others => '0')) return u32;
   function rnd(a, b, c : integer; n : positive) return natural; -- 0 .. n-1
   function mix(h : u32; v : std_logic_vector) return u32;
   function h64(a, b : u32) return std_logic_vector;
   type t_u32 is array(natural range <>) of u32;
   type t_int is array(natural range <>) of integer;
end package;
package body tb_pkg is
   function m(x : u32) return u32 is variable v : u32 := x; begin
      v := resize((v xor shift_right(v, 16)) * u32'(x"45D9F3B7"), 32);
      v := resize((v xor shift_right(v, 15)) * u32'(x"2C1B3C6D"), 32);
      return v xor shift_right(v, 16);
   end function;
   function hash(a, b : integer; c : integer := 0; d : u32 := (others => '0')) return u32 is begin
      return m(m(m(unsigned(to_signed(a, 32)) + x"9E3779B9") + unsigned(to_signed(b, 32)) + d) + unsigned(to_signed(c, 32)) + x"7F4A7C15");
   end function;
   function rnd(a, b, c : integer; n : positive) return natural is begin
      return to_integer(hash(a, b, c) and x"3FFFFFFF") mod n;
   end function;
   function h64(a, b : u32) return std_logic_vector is begin return std_logic_vector(a) & std_logic_vector(b); end function;
   function mix(h : u32; v : std_logic_vector) return u32 is
      variable r : u32 := h; variable t : std_logic_vector(95 downto 0) := (others => '0');
   begin
      t(v'length - 1 downto 0) := v; t := to_01(t); -- mem_dataRead is undefined before the first read
      for i in 0 to 2 loop r := m((r rol 5) + unsigned(t(i*32+31 downto i*32)) + 1); end loop;
      return r;
   end function;
end package body;
