library IEEE;
use IEEE.std_logic_1164.all;  
use IEEE.numeric_std.all; 

-- shows the fps counter (2 digits) and below of it the error code (E and 8 digits), both use the same character generator

entity VI_overlay is
   generic 
   (
      OFFSETX                : integer range 0 to 1023; 
      OFFSETY_FPS            : integer range 0 to 511;
      OFFSETY_ERROR          : integer range 0 to 511; -- must be at least 32, fps text must be above of line 32
      RGB_FRONT              : std_logic_vector(23 DOWNTO 0)
   );
   port 
   (
      clk                    : in  std_logic;
      ce                     : in  std_logic;
      
      fps_ena                : in  std_logic;
      fps_digits             : in  unsigned(7 downto 0);
      error_ena              : in  std_logic;
      error_digits           : in  unsigned(31 downto 0);
  
      i_pixel_out_x          : in  integer range 0 to 1023;
      i_pixel_out_y          : in  integer range 0 to 511;

      o_pixel_out_data       : out std_logic_vector(RGB_FRONT'range) := (others => '0');  
      o_pixel_out_ena        : out std_logic := '0'
   );
end entity;

--##############################################################################

architecture arch of VI_overlay is

   constant RGB_BACK               : std_logic_vector(23 DOWNTO 0) := x"FFFFFF";
   constant COLS_FPS               : integer := 2;
   constant COLS_ERROR             : integer := 9;

   -- characters 0x30..0x3F and 0x41..0x46, 16 lines each from bottom to top
   type t_chars is array (0 to 511) of unsigned(7 downto 0);
   signal chars : t_chars :=(
      x"00", x"00", x"00", x"00", x"00", x"3c", x"66", x"c3", x"e3", x"f3", x"db", x"cf", x"c7", x"c3", x"66", x"3c", -- 0
      x"00", x"00", x"00", x"00", x"00", x"7e", x"18", x"18", x"18", x"18", x"18", x"18", x"18", x"78", x"38", x"18", -- 1
      x"00", x"00", x"00", x"00", x"00", x"ff", x"c0", x"c0", x"60", x"30", x"18", x"0c", x"06", x"03", x"e7", x"7e", -- 2
      x"00", x"00", x"00", x"00", x"00", x"7e", x"e7", x"03", x"03", x"07", x"7e", x"07", x"03", x"03", x"e7", x"7e", -- 3
      x"00", x"00", x"00", x"00", x"00", x"0c", x"0c", x"0c", x"0c", x"0c", x"ff", x"cc", x"6c", x"3c", x"1c", x"0c", -- 4
      x"00", x"00", x"00", x"00", x"00", x"7e", x"e7", x"03", x"03", x"07", x"fe", x"c0", x"c0", x"c0", x"c0", x"ff", -- 5
      x"00", x"00", x"00", x"00", x"00", x"7e", x"e7", x"c3", x"c3", x"c7", x"fe", x"c0", x"c0", x"c0", x"e7", x"7e", -- 6
      x"00", x"00", x"00", x"00", x"00", x"30", x"30", x"30", x"30", x"18", x"0c", x"06", x"03", x"03", x"03", x"ff", -- 7
      x"00", x"00", x"00", x"00", x"00", x"7e", x"e7", x"c3", x"c3", x"e7", x"7e", x"e7", x"c3", x"c3", x"e7", x"7e", -- 8
      x"00", x"00", x"00", x"00", x"00", x"7e", x"e7", x"03", x"03", x"03", x"7f", x"e7", x"c3", x"c3", x"e7", x"7e", -- 9
      x"00", x"00", x"00", x"00", x"00", x"00", x"38", x"38", x"00", x"00", x"38", x"38", x"00", x"00", x"00", x"00", -- :
      x"00", x"00", x"00", x"00", x"00", x"30", x"18", x"1c", x"1c", x"00", x"00", x"1c", x"1c", x"00", x"00", x"00", -- ;
      x"00", x"00", x"00", x"00", x"00", x"06", x"0c", x"18", x"30", x"60", x"c0", x"60", x"30", x"18", x"0c", x"06", -- <
      x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"ff", x"ff", x"00", x"ff", x"ff", x"00", x"00", x"00", x"00", -- =
      x"00", x"00", x"00", x"00", x"00", x"60", x"30", x"18", x"0c", x"06", x"03", x"06", x"0c", x"18", x"30", x"60", -- >
      x"00", x"00", x"00", x"00", x"00", x"18", x"00", x"00", x"18", x"18", x"0c", x"06", x"03", x"c3", x"c3", x"7e", -- ?
      x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", -- not used
      x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", -- not used
      x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", -- not used
      x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", -- not used
      x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", -- not used
      x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", -- not used
      x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", -- not used
      x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", -- not used
      x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", -- not used
      x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", x"00", -- not used
      x"00", x"00", x"00", x"00", x"00", x"c3", x"c3", x"c3", x"c3", x"ff", x"c3", x"c3", x"c3", x"66", x"3c", x"18", -- A
      x"00", x"00", x"00", x"00", x"00", x"fe", x"c7", x"c3", x"c3", x"c7", x"fe", x"c7", x"c3", x"c3", x"c7", x"fe", -- B
      x"00", x"00", x"00", x"00", x"00", x"7e", x"e7", x"c0", x"c0", x"c0", x"c0", x"c0", x"c0", x"c0", x"e7", x"7e", -- C
      x"00", x"00", x"00", x"00", x"00", x"fc", x"ce", x"c7", x"c3", x"c3", x"c3", x"c3", x"c3", x"c7", x"ce", x"fc", -- D
      x"00", x"00", x"00", x"00", x"00", x"ff", x"c0", x"c0", x"c0", x"c0", x"fc", x"c0", x"c0", x"c0", x"c0", x"ff", -- E
      x"00", x"00", x"00", x"00", x"00", x"c0", x"c0", x"c0", x"c0", x"c0", x"c0", x"fc", x"c0", x"c0", x"c0", x"ff" -- F
   );
   
   attribute ramstyle : string;
   attribute ramstyle of chars : signal is "M10K";
  
   signal col        : unsigned(0 to 7);
   signal drawchar   : std_logic := '0';
   signal drawbg     : std_logic := '0';

   signal xchar      : integer range 0 to COLS_ERROR;
   signal xpos       : integer range 0 to 7;
   signal xpos_1     : integer range 0 to 7;
   signal xwait      : integer range 0 to 2;
   
   signal is_error   : std_logic;
   signal ena        : std_logic;
   signal x_active   : std_logic;
   signal y_char     : std_logic;
   signal y_bg       : std_logic;
   signal row        : unsigned(3 downto 0);
   signal digit      : unsigned(3 downto 0);
   signal hexletter  : std_logic;
   
BEGIN

   is_error  <= '1' when (i_pixel_out_y >= 32) else '0';
   ena       <= error_ena when (is_error = '1') else fps_ena;
   
   x_active  <= '1' when (xchar < COLS_FPS or (is_error = '1' and xchar < COLS_ERROR)) else '0';
   
   process (all)
      variable line_fps   : integer range -512 to 511;
      variable line_error : integer range -512 to 511;
   begin
      line_fps   := i_pixel_out_y - OFFSETY_FPS;
      line_error := i_pixel_out_y - OFFSETY_ERROR;
      
      y_char <= '0';
      y_bg   <= '0';
      if (line_fps   >=  0 and line_fps   < 16) then y_char <= '1'; end if;
      if (line_error >=  0 and line_error < 16) then y_char <= '1'; end if;
      if (line_fps   >= -1 and line_fps   < 14) then y_bg   <= '1'; end if;
      if (line_error >= -1 and line_error < 14) then y_bg   <= '1'; end if;
      
      if (is_error = '1') then
         row <= not to_unsigned(line_error mod 16, 4);
      else
         row <= not to_unsigned(line_fps mod 16, 4);
      end if;
   end process;
   
   -- digit selection
   process (all)
   begin
      digit <= x"E";
      if (is_error = '1') then
         for i in 1 to COLS_ERROR - 1 loop
            if (xchar = i) then
               digit <= error_digits(35 - i * 4 downto 32 - i * 4);
            end if;
         end loop;
      elsif (xchar = 0) then
         digit <= fps_digits(7 downto 4);
      else
         digit <= fps_digits(3 downto 0);
      end if;
   end process;
   
   hexletter <= '1' when (is_error = '1' and digit >= 10) else '0';

   process (clk) is
   begin
      if rising_edge(clk) then

         if (ce = '1') then

            xpos_1 <= xpos;
            
            ----------------------------------
            -- Pick characters
            drawchar <= '0';
            drawbg   <= '0';
            
            if (i_pixel_out_x <= OFFSETX) then
               xchar <= 0;
               xpos  <= 0;
               xwait <= 0;
            else   
               if (xpos < 7) then
                  xpos <= xpos + 1;
               elsif (xwait < 2) then
                  xwait <= xwait + 1;
               elsif (xchar < COLS_ERROR) then
                  xchar <= xchar + 1;
                  xpos  <= 0;
                  xwait <= 0;
               end if;
            end if;
            
            col <= chars(to_integer(hexletter & digit & row));
            if (x_active = '1' and xwait = 0 and i_pixel_out_x > OFFSETX and y_char = '1') then
               drawchar <= '1';
            end if;
            
            if (x_active = '1' and i_pixel_out_x >= OFFSETX and y_bg = '1') then
               drawbg <= '1';
            end if;
            
            ----------------------------------
            -- Insert Overlay
            o_pixel_out_data <= RGB_BACK;
            o_pixel_out_ena  <= '0';
            
            if (ena = '1') then
               if (drawchar = '1' and col(xpos_1)='1') then
                  o_pixel_out_data <= RGB_FRONT;
                  o_pixel_out_ena  <= '1';
               elsif (drawbg = '1') then
                  o_pixel_out_ena  <= '1';
               end if;
            end if;
            
         end if;
            
      end if;
   end process;
  
end architecture arch;
