library IEEE;
use IEEE.std_logic_1164.all;  
use IEEE.numeric_std.all; 

use work.pRDP.all;
use work.pFunctions.all;

entity RDP_BlendColor is
   port 
   (
      clk1x                   : in  std_logic;
      trigger                 : in  std_logic;
      mode2                   : in  std_logic;
      step2                   : in  std_logic;

      settings_otherModes     : in  tsettings_otherModes;
      settings_blendcolor     : in  tsettings_blendcolor;
      settings_fogcolor       : in  tsettings_fogcolor;
     
      blend_ena               : in  std_logic;
      zOverflow               : in  std_logic;
      pipeInColor             : in  tcolor4_u9;
      combine_color           : in  tcolor3_u8;
      combine_alpha           : in  unsigned(7 downto 0);
      combine_alpha2          : in  unsigned(7 downto 0);
      FB_color                : in  tcolor4_u8;
      blend_shift_a           : in  unsigned(2 downto 0);
      blend_shift_b           : in  unsigned(2 downto 0);
      random8                 : in  unsigned(7 downto 0);
      ditherAlpha             : in  unsigned(2 downto 0);
      
      blend_alphaIgnore       : out std_logic := '0';
      blend_divEna            : out std_logic := '0';
      blend_divVal            : out unsigned(3 downto 0) := (others => '0');
      blender_color           : out tcolor3_u14
   );
end entity;

architecture arch of RDP_BlendColor is

   signal mode_1_R            : unsigned(1 downto 0);
   signal mode_1_A            : unsigned(1 downto 0);
   signal mode_2_R            : unsigned(1 downto 0);
   signal mode_2_A            : unsigned(1 downto 0);
      
   signal color_1_R           : tcolor3_u8;
   signal color_2_R           : tcolor3_u8;
   signal color_1_A           : unsigned(7 downto 0);
   signal color_2_A           : unsigned(7 downto 0);
   
   signal color_1_A_reduced   : unsigned(4 downto 0);
   signal color_2_A_reduced   : unsigned(4 downto 0);
   
   signal blend               : std_logic;
   signal zCheck              : std_logic;
         
   signal blend_mul1          : tcolor3_u13;
   signal blend_mul2          : tcolor3_u14;
   signal blend_add           : tcolor3_u14;
   
   -- operands, first cycle of 2 cycle mode is loaded in step2, the other one at the trigger
   signal op_1_R              : tcolor3_u8 := (others => (others => '0'));
   signal op_2_R              : tcolor3_u8 := (others => (others => '0'));
   signal op_1_A              : unsigned(4 downto 0) := (others => '0');
   signal op_2_A              : unsigned(5 downto 0) := (others => '0');
   signal op_div_1            : unsigned(2 downto 0) := (others => '0');
   signal op_div_2            : unsigned(2 downto 0) := (others => '0');
   signal op_blend            : std_logic := '0';
   signal op_use1             : std_logic := '0';
   
   signal blender_result      : tcolor3_u14;
   signal blender_new         : tcolor3_u8;
   
   signal divVal_new          : unsigned(3 downto 0);
   signal divEna_new          : std_logic;
   
   signal blender_hold        : tcolor3_u14 := (others => (others => '0'));
   signal divVal_hold         : unsigned(3 downto 0) := (others => '0');
   signal divEna_hold         : std_logic := '0';
   
   signal blend_alphaIgnore_op : std_logic := '0';
   
   signal blend_alphaIgnore_next : std_logic := '0';

begin 

   process (all)
   begin

      -- todo: also disable for step 2?
      blend <= blend_ena;
      if (mode_1_A = 0 and mode_2_A = 0 and combine_alpha = 255) then
         blend <= '0';
      end if;
      
      if (mode2 = '1' and step2 = '1') then
         blend <= '1';
      end if;

      for i in 0 to 2 loop
         
         color_1_R(i) <= (others => '0');
         case (to_integer(mode_1_R)) is
            when 0 => 
               if (mode2 = '1' and step2 = '0') then
                  color_1_R <= blender_new;
               else
                  color_1_R <= combine_color;
               end if;
            when 1 =>
               color_1_R(0) <= FB_color(0);
               color_1_R(1) <= FB_color(1);
               color_1_R(2) <= FB_color(2);
            when 2 => 
               color_1_R(0) <= settings_blendcolor.blend_R;
               color_1_R(1) <= settings_blendcolor.blend_G;
               color_1_R(2) <= settings_blendcolor.blend_B;
            when 3 => 
               color_1_R(0) <= settings_fogcolor.fog_R;
               color_1_R(1) <= settings_fogcolor.fog_G;
               color_1_R(2) <= settings_fogcolor.fog_B;
            when others => null;
         end case;
         
         color_2_R(i) <= (others => '0');
         case (to_integer(mode_2_R)) is
            when 0 => 
               if (mode2 = '1' and step2 = '0') then
                  color_2_R <= blender_new;
               else
                  color_2_R <= combine_color;
               end if;
            when 1 =>
               -- todo: use fb_1 color for step 2...but should be same as it's the same pixel?
               color_2_R(0) <= FB_color(0);
               color_2_R(1) <= FB_color(1);
               color_2_R(2) <= FB_color(2);
            when 2 => 
               color_2_R(0) <= settings_blendcolor.blend_R;
               color_2_R(1) <= settings_blendcolor.blend_G;
               color_2_R(2) <= settings_blendcolor.blend_B;
            when 3 => 
               color_2_R(0) <= settings_fogcolor.fog_R;
               color_2_R(1) <= settings_fogcolor.fog_G;
               color_2_R(2) <= settings_fogcolor.fog_B;
            when others => null;
         end case;
   
      end loop;
      
      
      case (to_integer(mode_1_A)) is
         when 0 => 
            color_1_A <= combine_alpha;
         when 1 =>
            color_1_A <= settings_fogcolor.fog_A;
         when 2 => 
            if (pipeInColor(3) + ditherAlpha >= 16#100#) then
               color_1_A <= (others => '1');
            else
               color_1_A <= unsigned(pipeInColor(3)(7 downto 0) + to_integer(ditherAlpha));
            end if;
         when 3 => color_1_A <= (others => '0'); -- zero
         when others => null;
      end case;
      
      color_2_A <= (others => '0');
      case (to_integer(mode_2_A)) is
         when 0 => 
            color_2_A <= to_unsigned(16#FF#, 8) - color_1_A;
         when 1 =>
            -- todo: use fb_1 color for step 2...but should be same as it's the same pixel?
            color_2_A <= FB_color(3);
         when 2 => 
            color_2_A <= (others => '1');
         when 3 => 
            color_2_A <= (others => '0');
         when others => null;
      end case;

   end process;
   
   color_1_A_reduced <= shift_right(color_1_A(7 downto 5), to_integer(blend_shift_a)) & "00" when (mode_2_A = 1) else color_1_A(7 downto 3);
   color_2_A_reduced <= shift_right(color_2_A(7 downto 5), to_integer(blend_shift_b)) & "11" when (mode_2_A = 1) else color_2_A(7 downto 3);
   
   gcalc: for i in 0 to 2 generate
   begin
   
      blend_mul1(i)   <= op_1_R(i) * op_1_A;
      blend_mul2(i)   <= op_2_R(i) * op_2_A;
      blend_add(i)    <= resize(blend_mul1(i), 14) + blend_mul2(i);
      
      blender_result(i) <= "0" & op_2_R(i) & "00000" when (op_use1 = '0') else
                           blend_add(i)              when (op_blend = '1') else
                           "0" & op_1_R(i) & "00000";
      
      blender_new(i)  <= blender_result(i)(12 downto 5);
      
   end generate;
   
   divVal_new <= ('0' & op_div_1) + ('0' & op_div_2) + 1;
   divEna_new <= op_use1 and op_blend and (not settings_otherModes.forceBlend);
   
   zCheck <= zOverflow when (mode2 = '0' or (mode2 = '1' and step2 = '0')) else '1';
   
   process (clk1x)
   begin
      if rising_edge(clk1x) then
      
         -- mode for the next clock, which is step2 when 2 cycle mode is triggered
         if (trigger = '0' and mode2 = '1') then
            mode_1_R <= settings_otherModes.blend_m1a1;
            mode_1_A <= settings_otherModes.blend_m1b1;
            mode_2_R <= settings_otherModes.blend_m2a1;
            mode_2_A <= settings_otherModes.blend_m2b1;
         else
            mode_1_R <= settings_otherModes.blend_m1a0;
            mode_1_A <= settings_otherModes.blend_m1b0;
            mode_2_R <= settings_otherModes.blend_m2a0;
            mode_2_A <= settings_otherModes.blend_m2b0;
         end if;
      
         -- STAGE_BLENDER, blender_result is the result of the operands loaded before
         if (trigger = '1' or step2 = '1') then
            op_1_R   <= color_1_R;
            op_2_R   <= color_2_R;
            op_1_A   <= color_1_A_reduced;
            op_2_A   <= resize(color_2_A_reduced, 6) + 1;
            op_div_1 <= color_1_A_reduced(4 downto 2);
            op_div_2 <= color_2_A_reduced(4 downto 2);
            op_blend <= blend;
            op_use1  <= (not settings_otherModes.colorOnCvg) or zCheck;
         end if;
         
         -- in 2 cycle mode the result is ready the clock after the trigger and must be kept until the next trigger
         if (step2 = '1') then
            blender_hold <= blender_result;
            divVal_hold  <= divVal_new;
            divEna_hold  <= divEna_new;
         end if;
         
         -- STAGE_BLENDCUT
         if (trigger = '1') then
            if (mode2 = '1') then
               blender_color <= blender_hold;
               blend_divVal  <= divVal_hold;
               blend_divEna  <= divEna_hold;
            else
               blender_color <= blender_result;
               blend_divVal  <= divVal_new;
               blend_divEna  <= divEna_new;
            end if;
         end if;
            
         -- alpha ignore
         if (trigger = '1') then
            blend_alphaIgnore <= blend_alphaIgnore_op;
         
            if (mode2 = '1') then
               blend_alphaIgnore_op <= blend_alphaIgnore_next;
            else
               blend_alphaIgnore_op <= '0';
               if (settings_otherModes.alphaCompare = '1') then
                  if (settings_otherModes.ditherAlpha = '0') then
                     if (combine_alpha < settings_blendcolor.blend_A) then
                        blend_alphaIgnore_op <= '1';
                     end if;
                  else
                     if (combine_alpha < random8) then
                        blend_alphaIgnore_op <= '1';
                     end if;
                  end if;
               end if;
            end if;
         end if;
         
         if (step2 = '1') then
            blend_alphaIgnore_next <= '0';
            if (settings_otherModes.alphaCompare = '1') then
               if (settings_otherModes.ditherAlpha = '0') then
                  if (combine_alpha2 < settings_blendcolor.blend_A) then
                     blend_alphaIgnore_next <= '1';
                  end if;
               else
                  if (combine_alpha2 < random8) then
                     blend_alphaIgnore_next <= '1';
                  end if;
               end if;
            end if;
         end if;
         
      end if;
   end process;

end architecture;
