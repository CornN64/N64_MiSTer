library IEEE;
use IEEE.std_logic_1164.all;  
use IEEE.numeric_std.all; 

library mem;
use work.pRDP.all;

entity RDP_command is
   port 
   (
      clk1x                   : in  std_logic;
      reset                   : in  std_logic;
         
      error                   : out std_logic := '0';
      
      cmdfifo_Din             : in  std_logic_vector(63 downto 0);
      cmdfifo_wr              : in  std_logic := '0';
      cmdfifo_nearfull        : out std_logic := '0';
               
      commandReqData          : out std_logic;
               
      poly_done               : in  std_logic;
      writePixelsDone         : in  std_logic;
      settings_poly           : out tsettings_poly := SETTINGSPOLYINIT;
      polyInit                : out tpolyInit;
      poly_start              : out std_logic := '0';
      poly_loading_mode       : out std_logic := '0';
      sync_full               : out std_logic := '0';  
      
      -- synthesis translate_off
      export_command_done     : out std_logic := '0'; 
      export_command_data     : out unsigned(63 downto 0); 
      commandIsIdle           : out std_logic;
      -- synthesis translate_on
      
      tile_Command            : out std_logic_vector(2 downto 0) := (others => '0');
      tile_usePipe            : out std_logic := '0';
      tileSettings_WrAddr     : out std_logic_vector(2 downto 0) := (others => '0');
      tileSettings_WrData     : out std_logic_vector(46 downto 0) := (others => '0');
      tileSettings_we         : out std_logic := '0';
      tileSize_WrAddr         : out std_logic_vector(2 downto 0) := (others => '0');
      tileSize_WrData         : out std_logic_vector(47 downto 0) := (others => '0');
      tileSize_we             : out std_logic := '0';
      
      settings_KEYRGB         : out tsettings_KEYRGB := (others => (others => '0'));
      settings_Convert        : out tsettings_Convert := (others => (others => '0'));
      settings_scissor        : out tsettings_scissor := SETTINGSSCISSORINIT;
      settings_Z              : out tsettings_Z := (others => (others => '0'));
      settings_otherModes     : out tsettings_otherModes := SETTINGSOTHERMODESINIT;
      settings_fillcolor      : out tsettings_fillcolor := (others => (others => '0'));
      settings_fogcolor       : out tsettings_fogcolor := (others => (others => '0'));
      settings_blendcolor     : out tsettings_blendcolor := (others => (others => '0'));
      settings_primcolor      : out tsettings_primcolor := (others => (others => '0'));
      settings_envcolor       : out tsettings_envcolor := (others => (others => '0'));
      settings_combineMode    : out tsettings_combineMode := (others => (others => '0'));
      settings_textureImage   : out tsettings_textureImage := (others => (others => '0'));
      settings_Z_base         : out unsigned(24 downto 0) := (others => '0');
      settings_colorImage     : out tsettings_colorImage := (others => (others => '0'));
      settings_loadtype       : out tsettings_loadtype
   );
end entity;

architecture arch of RDP_command is

   type tState is 
   (  
      IDLE, 
      EVALCOMMAND,
      EVALTEXRECTANGLE,
      EVALTEXRECTANGLEFLIP,
      EVALTRIANGLE,
      EVALSHADE,
      EVALTEXTURE,
      EVALZBUFFER,
      WAITRASTER,
      WAITPIXELWRITE
   ); 
   signal state  : tState := IDLE;
   
   signal cmdFifo_count    : unsigned(5 downto 0) := (others => '0');
   signal cmdfifo_Dout     : std_logic_vector(63 downto 0);
   signal cmdfifo_Rd       : std_logic := '0';
   signal cmdfifo_Empty    : std_logic := '1';
   
   -- no bypass logic needed: Empty is only 0 if the word was written before the last read
   type t_fifo is array(0 to 63) of std_logic_vector(63 downto 0);
   signal fifo_memory      : t_fifo := (others => (others => '0'));
   attribute ramstyle      : string;
   attribute ramstyle of fifo_memory : signal is "M10K, no_rw_check";
   
   signal fifo_wrcnt       : unsigned(5 downto 0) := (others => '0');
   signal fifo_rdcnt       : unsigned(5 downto 0) := (others => '0');
   signal fifo_rdcnt_next  : unsigned(5 downto 0);
   signal fifo_cnt         : unsigned(5 downto 0) := (others => '0');
   signal fifo_we          : std_logic;
   
   signal CommandData      : unsigned(63 downto 0) := (others => '0');
   
   -- write enables for the settings, registered while the command is waiting at the FIFO output
   signal cmd_we           : std_logic_vector(0 to 63) := (others => '0');
   signal cmd_rect         : std_logic := '0'; -- texture or fill rectangle
   signal cmd_loadtile     : std_logic := '0'; -- load tlut or load tile
   signal cmd_load         : std_logic := '0'; -- any load
   
   -- settings_poly: cleared before each command, then only written with data
   signal poly_clear       : std_logic;
   signal poly_we_edge     : std_logic_vector(0 to 2);
   signal poly_we_shade    : std_logic_vector(0 to 7);
   signal poly_we_tex      : std_logic_vector(0 to 7);
   signal poly_we_z        : std_logic_vector(0 to 1);
   
   -- EVALTRIANGLE
   signal triCnt  : unsigned(2 downto 0);
   signal shade   : std_logic;             
   signal texture : std_logic;             
   signal zbuffer : std_logic;     

begin 

   fifo_we         <= '1' when (cmdfifo_wr = '1' and fifo_cnt /= 63) else '0';
   fifo_rdcnt_next <= fifo_rdcnt + 1 when (cmdfifo_Rd = '1') else fifo_rdcnt;
   
   process (clk1x)
   begin
      if rising_edge(clk1x) then
      
         if (fifo_we = '1') then
            fifo_memory(to_integer(fifo_wrcnt)) <= cmdfifo_Din;
         end if;
         cmdfifo_Dout <= fifo_memory(to_integer(fifo_rdcnt_next));
      
         if (reset = '1') then
            fifo_wrcnt    <= (others => '0');
            fifo_rdcnt    <= (others => '0');
            fifo_cnt      <= (others => '0');
            cmdfifo_Empty <= '1';
         else
            fifo_rdcnt       <= fifo_rdcnt_next;
            cmdfifo_nearfull <= fifo_cnt(5);
            
            if (fifo_we = '1') then
               fifo_wrcnt <= fifo_wrcnt + 1;
            end if;
            
            if (fifo_we = '1' and cmdfifo_Rd = '0') then
               fifo_cnt <= fifo_cnt + 1;
            elsif (fifo_we = '0' and cmdfifo_Rd = '1') then
               fifo_cnt <= fifo_cnt - 1;
            end if;
            
            cmdfifo_Empty <= '0';
            if (fifo_cnt = 0 or (fifo_cnt = 1 and cmdfifo_Rd = '1')) then
               cmdfifo_Empty <= '1';
            end if;
         end if;
      end if;
   end process;

   cmdfifo_Rd <= not cmdfifo_Empty when (state = EVALCOMMAND) else
                 not cmdfifo_Empty when (state = EVALTEXRECTANGLE) else
                 not cmdfifo_Empty when (state = EVALTEXRECTANGLEFLIP) else
                 not cmdfifo_Empty when (state = EVALTRIANGLE) else
                 not cmdfifo_Empty when (state = EVALSHADE) else
                 not cmdfifo_Empty when (state = EVALTEXTURE) else
                 not cmdfifo_Empty when (state = EVALZBUFFER) else
                 '0';
   
   commandReqData <= cmdfifo_Empty when (state = IDLE) else 
                     cmdfifo_Empty when (state = EVALCOMMAND) else 
                     cmdfifo_Empty when (state = EVALTEXRECTANGLE) else 
                     cmdfifo_Empty when (state = EVALTEXRECTANGLEFLIP) else 
                     cmdfifo_Empty when (state = EVALTRIANGLE) else 
                     cmdfifo_Empty when (state = EVALSHADE) else 
                     cmdfifo_Empty when (state = EVALTEXTURE) else 
                     cmdfifo_Empty when (state = EVALZBUFFER) else 
                     '0';
   
   CommandData <= unsigned(cmdfifo_Dout);

   -- synthesis translate_off
   export_command_done <=  '1' when (state = EVALCOMMAND) else '0';                 
   export_command_data <= CommandData;
   commandIsIdle       <= '1' when (state = IDLE) else '0';
   -- synthesis translate_on
   
   -- start values, unused ones must be zero
   process (all)
   begin
   
      polyInit.clear    <= '0';
      polyInit.weRGBA_H <= '0';
      polyInit.weRGBA_L <= '0';
      polyInit.weST_H   <= '0';
      polyInit.weW_H    <= '0';
      polyInit.weSTW_L  <= '0';
      polyInit.weZ      <= '0';
      polyInit.data     <= CommandData;
      
      case (state) is
      
         when EVALCOMMAND =>
            polyInit.clear <= '1';
            polyInit.data(63 downto 48) <= '0' & CommandData(55 downto 44) & "000";
            polyInit.data(47 downto 32) <= '0' & CommandData(43 downto 32) & "000";
            if (CommandData(61 downto 56) = 6x"30" or CommandData(61 downto 56) = 6x"33" or CommandData(61 downto 56) = 6x"34") then -- loads
               polyInit.weST_H <= '1';
            end if;
            
         when EVALTEXRECTANGLE | EVALTEXRECTANGLEFLIP =>
            polyInit.weST_H <= '1';
      
         when EVALSHADE =>
            if (triCnt = 0) then polyInit.weRGBA_H <= '1'; end if;
            if (triCnt = 2) then polyInit.weRGBA_L <= '1'; end if;
            
         when EVALTEXTURE =>
            if (triCnt = 0) then polyInit.weST_H   <= '1'; end if;
            if (triCnt = 0) then polyInit.weW_H    <= '1'; end if;
            if (triCnt = 2) then polyInit.weSTW_L  <= '1'; end if;
            
         when EVALZBUFFER =>
            if (triCnt = 0) then polyInit.weZ      <= '1'; end if;
      
         when others => null;
         
      end case;
      
   end process;
   
   process (clk1x)
   begin
      if rising_edge(clk1x) then
      
         error           <= '0';
         poly_start      <= '0';
         sync_full       <= '0';
         tileSettings_we <= '0';
         tileSize_we     <= '0';
         
         -- only used together with tileSettings_we/tileSize_we
         tileSettings_WrAddr <= std_logic_vector(CommandData(26 downto 24));
         tileSettings_WrData <= std_logic_vector(CommandData(55 downto 51)) & std_logic_vector(CommandData(49 downto 32)) & std_logic_vector(CommandData(23 downto 0));
         tileSize_WrAddr     <= std_logic_vector(CommandData(26 downto 24));
         tileSize_WrData     <= std_logic_vector(CommandData(55 downto 32)) & std_logic_vector(CommandData(23 downto 0));
         
         if (reset = '1') then
            
            state         <= IDLE;
            cmdFifo_count <= (others => '0');
            
         else
         
            if (cmdfifo_wr = '1' and cmdfifo_Rd = '0') then
               cmdFifo_count <= cmdFifo_count + 1;
            elsif (cmdfifo_wr = '0' and cmdfifo_Rd = '1') then
               cmdFifo_count <= cmdFifo_count - 1;
            end if;
               
            case (state) is
            
               when IDLE =>
                  if (cmdfifo_Empty = '0') then
                     state         <= EVALCOMMAND;
                  end if;                  
               
               when EVALCOMMAND =>
                  state             <= IDLE;
                  poly_loading_mode <= '0';

                  case (CommandData(61 downto 56)) is
                  
                     when 6x"00" => -- NOP
                        null;                        
                        
                     -- triangle commands
                     when 6x"08" | 6x"09" | 6x"0A" | 6x"0B" | 6x"0C" | 6x"0D" | 6x"0E" | 6x"0F" =>
                        shade                     <= CommandData(58); 
                        texture                   <= CommandData(57); 
                        zbuffer                   <= CommandData(56); 
                        tile_Command              <= std_logic_vector(CommandData(50 downto 48));
                        tile_usePipe              <= '1';
                        state                     <= EVALTRIANGLE;
                        triCnt                    <= (others => '0');
                        
                     when 6x"24" | 6x"25" => -- texture rectangle
                        state           <= EVALTEXRECTANGLE;  
                        if (CommandData(56) = '1') then
                           state        <= EVALTEXRECTANGLEFLIP; 
                        end if;
                     
                        tile_Command           <= std_logic_vector(CommandData(26 downto 24));
                        tile_usePipe           <= '1';
                        
                     when 6x"26" => -- sync load
                        null; -- todo   
                        
                     when 6x"27" => -- sync pipe
                        null; -- todo                       
                        
                     when 6x"28" => -- sync tile
                        null; -- todo                     
                        
                     when 6x"29" => -- sync full
                        sync_full       <= '1'; -- todo
                        
                     when 6x"2A" | 6x"2B" | 6x"2C" | 6x"2D" | 6x"2E" | 6x"2F" => -- settings, see below
                        null;
                     
                     when 6x"30" | 6x"34" => -- load tlut and load tile 
                        poly_start             <= '1';
                        poly_loading_mode      <= '1';
                        state                  <= WAITRASTER;                          
                        tile_Command           <= std_logic_vector(CommandData(26 downto 24));
                        tile_usePipe           <= '0';
                        tileSize_we            <= '1'; 
                        if (CommandData(61 downto 56) = 6x"30") then
                           settings_loadtype   <= LOADTYPE_TLUT;
                        else                   
                           settings_loadtype   <= LOADTYPE_TILE;
                        end if;
                        
                     when 6x"32" => -- set tile size      
                        tileSize_we            <= '1'; 
                     
                     when 6x"33" => -- load block  
                        poly_start             <= '1';
                        poly_loading_mode      <= '1';
                        state                  <= WAITRASTER;                         
                        tile_Command           <= std_logic_vector(CommandData(26 downto 24));
                        tile_usePipe           <= '0';
                        tileSize_we            <= '1'; 
                        settings_loadtype      <= LOADTYPE_BLOCK;
                     
                     when 6x"35" => -- set tile      
                        tileSettings_we        <= '1';                          
                        
                     when 6x"36" => -- fill rectangle
                        poly_start                 <= '1';
                        state                      <= WAITRASTER;
                        tile_Command               <= (others => '0');
                        tile_usePipe               <= '0';
                        
                     when 6x"37" | 6x"38" | 6x"39" | 6x"3A" | 6x"3B" | 6x"3C" | 6x"3D" | 6x"3E" | 6x"3F" => -- settings, see below
                        null;
                     
                     when others => 
                        error <= '1';
                        -- synthesis translate_off
                        report to_hstring(CommandData(61 downto 56));
                        -- synthesis translate_on
                        report "Unknown RDP command" severity warning; 
                  
                  end case; -- command
                  
               when EVALTEXRECTANGLE | EVALTEXRECTANGLEFLIP =>
                  if (cmdfifo_Empty = '0') then
                     state                  <= WAITRASTER;
                     poly_start             <= '1';
                  end if;
            
               when EVALTRIANGLE =>
                  if (cmdfifo_Empty = '0') then
                     triCnt <= triCnt + 1;
                  end if;
                     
                  case (to_integer(triCnt)) is
                     when 2 =>
                        if (cmdfifo_Empty = '0') then
                           if (shade = '1') then 
                              state  <= EVALSHADE;
                              triCnt <= (others => '0');
                           elsif (texture = '1') then
                              state  <= EVALTEXTURE;
                              triCnt <= (others => '0');
                           elsif (zbuffer = '1') then
                              state  <= EVALZBUFFER;
                              triCnt <= (others => '0');
                           else
                              state                  <= WAITRASTER;
                              poly_start             <= '1';
                           end if;
                        end if;
                        
                     when others => null;
                  end case;
                  
               when EVALSHADE =>
                  if (cmdfifo_Empty = '0') then
                     triCnt <= triCnt + 1;
                  end if;
                  
                  case (to_integer(triCnt)) is
                     when 7 =>
                        if (cmdfifo_Empty = '0') then
                           if (texture = '1') then
                              state  <= EVALTEXTURE;
                              triCnt <= (others => '0');
                           elsif (zbuffer = '1') then
                              state  <= EVALZBUFFER;
                              triCnt <= (others => '0');
                           else
                              state                  <= WAITRASTER;
                              poly_start             <= '1';
                           end if;
                        end if;
                        
                     when others => null;
                  end case;
               
               when EVALTEXTURE =>
                  if (cmdfifo_Empty = '0') then
                     triCnt <= triCnt + 1;
                  end if;
                  
                  case (to_integer(triCnt)) is
                     when 7 =>
                        if (cmdfifo_Empty = '0') then
                           if (zbuffer = '1') then
                              state  <= EVALZBUFFER;
                              triCnt <= (others => '0');
                           else
                              state                  <= WAITRASTER;
                              poly_start             <= '1';
                           end if;
                        end if;
                        
                     when others => null;
                  end case;

               when EVALZBUFFER =>
                  if (cmdfifo_Empty = '0') then
                     triCnt <= triCnt + 1;
                  end if;
                  
                  case (to_integer(triCnt)) is
                     when 1 =>
                        if (cmdfifo_Empty = '0') then                        
                           state                  <= WAITRASTER;
                           poly_start             <= '1';
                        end if;
                        
                     when others => null;
                  end case;
                  
               when WAITRASTER =>
                  if (poly_done = '1') then
                     state <= WAITPIXELWRITE;
                  end if;
                  
               when WAITPIXELWRITE =>
                  if (writePixelsDone = '1') then
                     state <= IDLE;
                  end if;
            
            end case; -- state
            
         end if;
      end if;
   end process;

   -- command decoding, active in the same clock cycle as state EVALCOMMAND
   process (clk1x)
   begin
      if rising_edge(clk1x) then
      
         cmd_we       <= (others => '0');
         cmd_rect     <= '0';
         cmd_loadtile <= '0';
         cmd_load     <= '0';
         
         if (poly_clear = '1') then
            cmd_we(to_integer(CommandData(61 downto 56))) <= '1';
            case (CommandData(61 downto 56)) is
               when 6x"24" | 6x"25" | 6x"36" => cmd_rect <= '1';
               when 6x"30" | 6x"34"          => cmd_load <= '1'; cmd_loadtile <= '1';
               when 6x"33"                   => cmd_load <= '1';
               when others => null;
            end case;
         end if;
         
      end if;
   end process;
   
   process (clk1x)
   begin
      if rising_edge(clk1x) then
      
         if (cmd_we(16#2A#) = '1') then -- set key GB
            settings_KEYRGB.scale_B  <= CommandData( 7 downto  0);
            settings_KEYRGB.center_B <= CommandData(15 downto  8);
            settings_KEYRGB.scale_G  <= CommandData(23 downto 16);
            settings_KEYRGB.center_G <= CommandData(31 downto 24);
            settings_KEYRGB.width_B  <= CommandData(43 downto 32);
            settings_KEYRGB.width_G  <= CommandData(55 downto 44);
         end if;

         if (cmd_we(16#2B#) = '1') then -- set key R
            settings_KEYRGB.scale_R  <= CommandData( 7 downto  0);
            settings_KEYRGB.center_R <= CommandData(15 downto  8);
            settings_KEYRGB.width_R  <= CommandData(27 downto 16);
         end if;

         if (cmd_we(16#2C#) = '1') then -- set convert
            settings_Convert.K5 <= signed(CommandData( 8 downto  0));
            settings_Convert.K4 <= signed(CommandData(17 downto  9));
            settings_Convert.K3 <= signed(CommandData(26 downto 18));
            settings_Convert.K2 <= signed(CommandData(35 downto 27));
            settings_Convert.K1 <= signed(CommandData(44 downto 36));
            settings_Convert.K0 <= signed(CommandData(53 downto 45));
         end if;

         if (cmd_we(16#2D#) = '1') then -- set scissor
            settings_scissor.ScissorXL    <= CommandData(23 downto 12);
            settings_scissor.ScissorXH    <= CommandData(55 downto 44);
            settings_scissor.ScissorYL    <= CommandData(11 downto  0);
            settings_scissor.ScissorYH    <= CommandData(43 downto 32);
            settings_scissor.ScissorField <= CommandData(25);
            settings_scissor.ScissorOdd   <= CommandData(24);
         end if;

         if (cmd_we(16#2E#) = '1') then -- set primitive depth
            settings_Z.Delta_Z        <= CommandData(15 downto 0);
            settings_Z.Primitive_Z    <= CommandData(30 downto 16);
         end if;

         if (cmd_we(16#2F#) = '1') then -- set other modes
            settings_otherModes.alphaCompare    <= CommandData(0);
            settings_otherModes.ditherAlpha     <= CommandData(1);
            settings_otherModes.zSourceSel      <= CommandData(2);
            settings_otherModes.AntiAlias       <= CommandData(3);
            settings_otherModes.zCompare        <= CommandData(4);
            settings_otherModes.zUpdate         <= CommandData(5);
            settings_otherModes.imageRead       <= CommandData(6);
            settings_otherModes.colorOnCvg      <= CommandData(7);
            settings_otherModes.cvgDest         <= CommandData(9 downto 8);
            settings_otherModes.zMode           <= CommandData(11 downto 10);
            settings_otherModes.cvgTimesAlpha   <= CommandData(12);
            settings_otherModes.alphaCvgSelect  <= CommandData(13);
            settings_otherModes.forceBlend      <= CommandData(14);
            settings_otherModes.blend_m2b1      <= CommandData(17 downto 16);
            settings_otherModes.blend_m2b0      <= CommandData(19 downto 18);
            settings_otherModes.blend_m2a1      <= CommandData(21 downto 20);
            settings_otherModes.blend_m2a0      <= CommandData(23 downto 22);
            settings_otherModes.blend_m1b1      <= CommandData(25 downto 24);
            settings_otherModes.blend_m1b0      <= CommandData(27 downto 26);
            settings_otherModes.blend_m1a1      <= CommandData(29 downto 28);
            settings_otherModes.blend_m1a0      <= CommandData(31 downto 30);
            settings_otherModes.alphaDitherSel  <= CommandData(37 downto 36);
            settings_otherModes.rgbDitherSel    <= CommandData(39 downto 38);
            settings_otherModes.key             <= CommandData(40);
            settings_otherModes.convertOne      <= CommandData(41);
            settings_otherModes.biLerp1         <= CommandData(42);
            settings_otherModes.biLerp0         <= CommandData(43);
            settings_otherModes.midTexel        <= CommandData(44);
            settings_otherModes.sampleType      <= CommandData(45);
            settings_otherModes.tlutType        <= CommandData(46);
            settings_otherModes.enTlut          <= CommandData(47);
            settings_otherModes.texLod          <= CommandData(48);
            settings_otherModes.sharpenTex      <= CommandData(49);
            settings_otherModes.detailTex       <= CommandData(50);
            settings_otherModes.perspTex        <= CommandData(51);
            settings_otherModes.cycleType       <= CommandData(53 downto 52);
            settings_otherModes.atomicPrim      <= CommandData(55);
         end if;

         if (cmd_we(16#37#) = '1') then -- set fill color
            settings_fillcolor.color    <= CommandData(31 downto 0);
         end if;

         if (cmd_we(16#38#) = '1') then -- set fog color
            settings_fogcolor.fog_A  <= CommandData( 7 downto  0);
            settings_fogcolor.fog_B  <= CommandData(15 downto  8);
            settings_fogcolor.fog_G  <= CommandData(23 downto 16);
            settings_fogcolor.fog_R  <= CommandData(31 downto 24);
         end if;

         if (cmd_we(16#39#) = '1') then -- set blend color
            settings_blendcolor.blend_A  <= CommandData( 7 downto  0);
            settings_blendcolor.blend_B  <= CommandData(15 downto  8);
            settings_blendcolor.blend_G  <= CommandData(23 downto 16);
            settings_blendcolor.blend_R  <= CommandData(31 downto 24);
         end if;

         if (cmd_we(16#3A#) = '1') then -- set prim color
            settings_primcolor.prim_A          <= CommandData( 7 downto  0);
            settings_primcolor.prim_B          <= CommandData(15 downto  8);
            settings_primcolor.prim_G          <= CommandData(23 downto 16);
            settings_primcolor.prim_R          <= CommandData(31 downto 24);
            settings_primcolor.prim_levelFrac  <= CommandData(39 downto 32);
            settings_primcolor.prim_minLevel   <= CommandData(44 downto 40);
         end if;

         if (cmd_we(16#3B#) = '1') then -- set environment color
            settings_envcolor.env_A  <= CommandData( 7 downto  0);
            settings_envcolor.env_B  <= CommandData(15 downto  8);
            settings_envcolor.env_G  <= CommandData(23 downto 16);
            settings_envcolor.env_R  <= CommandData(31 downto 24);
         end if;

         if (cmd_we(16#3C#) = '1') then -- set combine mode
            settings_combineMode.combine_add_A_1      <= CommandData( 2 downto  0);
            settings_combineMode.combine_sub_b_A_1    <= CommandData( 5 downto  3);
            settings_combineMode.combine_add_R_1      <= CommandData( 8 downto  6);
            settings_combineMode.combine_add_A_0      <= CommandData(11 downto  9);
            settings_combineMode.combine_sub_b_A_0    <= CommandData(14 downto 12);
            settings_combineMode.combine_add_R_0      <= CommandData(17 downto 15);
            settings_combineMode.combine_mul_A_1      <= CommandData(20 downto 18);
            settings_combineMode.combine_sub_a_A_1    <= CommandData(23 downto 21);
            settings_combineMode.combine_sub_b_R_1    <= CommandData(27 downto 24);
            settings_combineMode.combine_sub_b_R_0    <= CommandData(31 downto 28);
            settings_combineMode.combine_mul_R_1      <= CommandData(36 downto 32);
            settings_combineMode.combine_sub_a_R_1    <= CommandData(40 downto 37);
            settings_combineMode.combine_mul_A_0      <= CommandData(43 downto 41);
            settings_combineMode.combine_sub_a_A_0    <= CommandData(46 downto 44);
            settings_combineMode.combine_mul_R_0      <= CommandData(51 downto 47);
            settings_combineMode.combine_sub_a_R_0    <= CommandData(55 downto 52);
         end if;

         if (cmd_we(16#3D#) = '1') then -- set texture image
            settings_textureImage.tex_base      <= CommandData(24 downto 0);
            settings_textureImage.tex_width_m1  <= CommandData(41 downto 32);
            settings_textureImage.tex_size      <= CommandData(52 downto 51);
            settings_textureImage.tex_format    <= CommandData(55 downto 53);
         end if;

         if (cmd_we(16#3E#) = '1') then -- set Z image
            settings_Z_base <= CommandData(24 downto 0);
         end if;

         if (cmd_we(16#3F#) = '1') then -- set color image
            settings_colorImage.FB_base      <= CommandData(24 downto 0);
            settings_colorImage.FB_width_m1  <= CommandData(41 downto 32);
            settings_colorImage.FB_size      <= CommandData(52 downto 51);
            settings_colorImage.FB_format    <= CommandData(55 downto 53);
         end if;
      end if;
   end process;
   
   -- primitive settings
   -- data is also written while the FIFO is empty, the last write of each word has the correct data
   poly_clear <= '1' when (state = IDLE and cmdfifo_Empty = '0' and reset = '0') else '0';
   
   process (all)
   begin
      poly_we_edge  <= (others => '0');
      poly_we_shade <= (others => '0');
      poly_we_tex   <= (others => '0');
      poly_we_z     <= (others => '0');
      for i in 0 to 7 loop
         if (triCnt = i) then
            if (i < 3 and state = EVALTRIANGLE) then poly_we_edge(i)  <= '1'; end if;
            if (          state = EVALSHADE)    then poly_we_shade(i) <= '1'; end if;
            if (          state = EVALTEXTURE)  then poly_we_tex(i)   <= '1'; end if;
            if (i < 2 and state = EVALZBUFFER)  then poly_we_z(i)     <= '1'; end if;
         end if;
      end loop;
   end process;
   
   process (clk1x)
      variable rect_Dx : signed(31 downto 0);
      variable rect_Dy : signed(31 downto 0);
   begin
      if rising_edge(clk1x) then
      
         rect_Dx := resize(signed(CommandData(31 downto 16)), 21) & 11x"0";
         rect_Dy := resize(signed(CommandData(15 downto  0)), 21) & 11x"0";
      
         if (poly_clear = '1') then
         
            settings_poly <= SETTINGSPOLYINIT;
            
         else
         
            -- Y, tile and flags
            if (state = EVALCOMMAND) then
               if (cmd_rect = '1') then
                  settings_poly.lft         <= '1';
                  settings_poly.YL          <= "00" & signed(CommandData(43 downto 32));
                  settings_poly.YM          <= "00" & signed(CommandData(43 downto 32));
                  settings_poly.YH          <= "00" & signed(CommandData(11 downto  0));
                  if (settings_otherModes.cycleType >= 2) then
                     settings_poly.YL(1 downto 0) <= "11";
                     settings_poly.YM(1 downto 0) <= "11";
                  end if;
                  if (CommandData(60) = '0') then -- texture rectangle
                     settings_poly.tile     <= CommandData(26 downto 24);
                  end if;
               elsif (cmd_loadtile = '1') then
                  settings_poly.lft         <= '1';
                  settings_poly.YL          <= "00" & signed(CommandData(11 downto 2)) & "11";
                  settings_poly.YM          <= "00" & signed(CommandData(11 downto 2)) & "11";
                  settings_poly.YH          <= "00" & signed(CommandData(43 downto 32));
               elsif (cmd_load = '1') then -- load block
                  settings_poly.lft         <= '1';
                  settings_poly.YL          <= "00" & signed(CommandData(41 downto 32)) & "11";
                  settings_poly.YM          <= "00" & signed(CommandData(41 downto 32)) & "11";
                  settings_poly.YH          <= "00" & signed(CommandData(41 downto 32)) & "00";
               elsif (CommandData(61 downto 59) = "001") then -- triangle
                  settings_poly.lft         <= CommandData(55);
                  settings_poly.maxLODlevel <= CommandData(53 downto 51);
                  settings_poly.tile        <= CommandData(50 downto 48);
                  settings_poly.YL          <= signed(CommandData(45 downto 32));
                  settings_poly.YM          <= signed(CommandData(29 downto 16));
                  settings_poly.YH          <= signed(CommandData(13 downto  0));
               end if;
            end if;
            
            -- X
            if (cmd_rect = '1') then
               settings_poly.XL <= 6x"0" & signed(CommandData(23 downto 12)) & 14x"0";
               settings_poly.XH <= 6x"0" & signed(CommandData(23 downto 12)) & 14x"0";
               settings_poly.XM <= 6x"0" & signed(CommandData(55 downto 44)) & 14x"0";
            end if;
            if (cmd_loadtile = '1') then
               settings_poly.XL <= 6x"0" & signed(CommandData(23 downto 14)) & 16x"0";
               settings_poly.XH <= 6x"0" & signed(CommandData(55 downto 46)) & 16x"0";
               settings_poly.XM <= 6x"0" & signed(CommandData(23 downto 14)) & 16x"0";
            elsif (cmd_load = '1') then
               settings_poly.XL <= 4x"0" & signed(CommandData(23 downto 12)) & 16x"0";
               settings_poly.XH <= 4x"0" & signed(CommandData(55 downto 44)) & 16x"0";
               settings_poly.XM <= 4x"0" & signed(CommandData(23 downto 12)) & 16x"0";
            end if;
            
            if (poly_we_edge(0) = '1') then
               settings_poly.XL    <= signed(CommandData(63 downto 32));
               settings_poly.DXLDy <= signed(CommandData(29 downto  0));
            end if;
            if (poly_we_edge(1) = '1') then
               settings_poly.XH    <= signed(CommandData(63 downto 32));
               settings_poly.DXHDy <= signed(CommandData(29 downto  0));
            end if;
            if (poly_we_edge(2) = '1') then
               settings_poly.XM    <= signed(CommandData(63 downto 32));
               settings_poly.DXMDy <= signed(CommandData(29 downto  0));
            end if;
            
            -- color
            if (poly_we_shade(1) = '1') then
               settings_poly.shade_DrDx(31 downto 16) <= signed(CommandData(63 downto 48));
               settings_poly.shade_DgDx(31 downto 16) <= signed(CommandData(47 downto 32));
               settings_poly.shade_DbDx(31 downto 16) <= signed(CommandData(31 downto 16));
               settings_poly.shade_DaDx(31 downto 16) <= signed(CommandData(15 downto  0));
            end if;
            if (poly_we_shade(3) = '1') then
               settings_poly.shade_DrDx(15 downto 0) <= signed(CommandData(63 downto 48));
               settings_poly.shade_DgDx(15 downto 0) <= signed(CommandData(47 downto 32));
               settings_poly.shade_DbDx(15 downto 0) <= signed(CommandData(31 downto 16));
               settings_poly.shade_DaDx(15 downto 0) <= signed(CommandData(15 downto  0));
            end if;
            if (poly_we_shade(4) = '1') then
               settings_poly.shade_DrDe(31 downto 16) <= signed(CommandData(63 downto 48));
               settings_poly.shade_DgDe(31 downto 16) <= signed(CommandData(47 downto 32));
               settings_poly.shade_DbDe(31 downto 16) <= signed(CommandData(31 downto 16));
               settings_poly.shade_DaDe(31 downto 16) <= signed(CommandData(15 downto  0));
            end if;
            if (poly_we_shade(5) = '1') then
               settings_poly.shade_DrDy(31 downto 16) <= signed(CommandData(63 downto 48));
               settings_poly.shade_DgDy(31 downto 16) <= signed(CommandData(47 downto 32));
               settings_poly.shade_DbDy(31 downto 16) <= signed(CommandData(31 downto 16));
               settings_poly.shade_DaDy(31 downto 16) <= signed(CommandData(15 downto  0));
            end if;
            if (poly_we_shade(6) = '1') then
               settings_poly.shade_DrDe(15 downto 0) <= signed(CommandData(63 downto 48));
               settings_poly.shade_DgDe(15 downto 0) <= signed(CommandData(47 downto 32));
               settings_poly.shade_DbDe(15 downto 0) <= signed(CommandData(31 downto 16));
               settings_poly.shade_DaDe(15 downto 0) <= signed(CommandData(15 downto  0));
            end if;
            if (poly_we_shade(7) = '1') then
               settings_poly.shade_DrDy(15 downto 0) <= signed(CommandData(63 downto 48));
               settings_poly.shade_DgDy(15 downto 0) <= signed(CommandData(47 downto 32));
               settings_poly.shade_DbDy(15 downto 0) <= signed(CommandData(31 downto 16));
               settings_poly.shade_DaDy(15 downto 0) <= signed(CommandData(15 downto  0));
            end if;

            -- texture
            if (cmd_load = '1') then
               if (cmd_loadtile = '1') then
                  case (settings_textureImage.tex_size) is
                     when SIZE_4BIT  => settings_poly.tex_DsDx <= x"02000000";
                     when SIZE_8BIT  => settings_poly.tex_DsDx <= x"01000000";
                     when SIZE_16BIT => settings_poly.tex_DsDx <= x"00800000";
                     when SIZE_32BIT => settings_poly.tex_DsDx <= x"00400000";
                     when others => null;
                  end case;
               else -- load block
                  case (settings_textureImage.tex_size) is
                     when SIZE_4BIT  => settings_poly.tex_DsDx <= x"0080000" & signed(CommandData(11 downto 8));
                     when SIZE_8BIT  => settings_poly.tex_DsDx <= x"0040000" & signed(CommandData(11 downto 8));
                     when SIZE_16BIT => settings_poly.tex_DsDx <= x"0020000" & signed(CommandData(11 downto 8));
                     when SIZE_32BIT => settings_poly.tex_DsDx <= x"0010000" & signed(CommandData(11 downto 8));
                     when others => null;
                  end case;
                  settings_poly.tex_DtDx <= x"000" & signed(CommandData(11 downto 0)) & x"00";
               end if;
               settings_poly.tex_DtDe <= x"00200000";
               settings_poly.tex_DtDy <= x"00200000";
            end if;
            if (state = EVALTEXRECTANGLE) then
               settings_poly.tex_DsDx <= rect_Dx;
               settings_poly.tex_DtDe <= rect_Dy;
               settings_poly.tex_DtDy <= rect_Dy;
            end if;
            if (state = EVALTEXRECTANGLEFLIP) then
               settings_poly.tex_DtDx <= rect_Dy;
               settings_poly.tex_DsDe <= rect_Dx;
               settings_poly.tex_DsDy <= rect_Dx;
            end if;
            if (poly_we_tex(1) = '1') then
               settings_poly.tex_DsDx(31 downto 16) <= signed(CommandData(63 downto 48));
               settings_poly.tex_DtDx(31 downto 16) <= signed(CommandData(47 downto 32));
               settings_poly.tex_DwDx(31 downto 16) <= signed(CommandData(31 downto 16));
            end if;
            if (poly_we_tex(3) = '1') then
               settings_poly.tex_DsDx(15 downto 0) <= signed(CommandData(63 downto 48));
               settings_poly.tex_DtDx(15 downto 0) <= signed(CommandData(47 downto 32));
               settings_poly.tex_DwDx(15 downto 0) <= signed(CommandData(31 downto 16));
            end if;
            if (poly_we_tex(4) = '1') then
               settings_poly.tex_DsDe(31 downto 16) <= signed(CommandData(63 downto 48));
               settings_poly.tex_DtDe(31 downto 16) <= signed(CommandData(47 downto 32));
               settings_poly.tex_DwDe(31 downto 16) <= signed(CommandData(31 downto 16));
            end if;
            if (poly_we_tex(5) = '1') then
               settings_poly.tex_DsDy(31 downto 16) <= signed(CommandData(63 downto 48));
               settings_poly.tex_DtDy(31 downto 16) <= signed(CommandData(47 downto 32));
               settings_poly.tex_DwDy(31 downto 16) <= signed(CommandData(31 downto 16));
            end if;
            if (poly_we_tex(6) = '1') then
               settings_poly.tex_DsDe(15 downto 0) <= signed(CommandData(63 downto 48));
               settings_poly.tex_DtDe(15 downto 0) <= signed(CommandData(47 downto 32));
               settings_poly.tex_DwDe(15 downto 0) <= signed(CommandData(31 downto 16));
            end if;
            if (poly_we_tex(7) = '1') then
               settings_poly.tex_DsDy(15 downto 0) <= signed(CommandData(63 downto 48));
               settings_poly.tex_DtDy(15 downto 0) <= signed(CommandData(47 downto 32));
               settings_poly.tex_DwDy(15 downto 0) <= signed(CommandData(31 downto 16));
            end if;

            -- Z
            if (poly_we_z(0) = '1') then
               settings_poly.zBuffer_DzDx <= signed(CommandData(31 downto  0));
            end if;
            if (poly_we_z(1) = '1') then
               settings_poly.zBuffer_DzDe <= signed(CommandData(63 downto 32));
               settings_poly.zBuffer_DzDy <= signed(CommandData(31 downto  0));
            end if;

         end if;
      end if;
   end process;

end architecture;
