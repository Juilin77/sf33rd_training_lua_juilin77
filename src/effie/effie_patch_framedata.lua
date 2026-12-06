-- Ported from effie3rd's 3rd_training_lua (GPLv3), src/data/framedata.lua lines 269-291 (find_frame_data_by_name)
-- and lines 293-544 (patch_frame_data), plus the character list from src/data/game_data.lua lines 14-18.
-- Changes: the function bodies are verbatim; they are wrapped in M.patch(frame_data) so the dataset is a parameter
-- instead of a module-level upvalue, and game_data.characters is inlined below (only that field is read).
-- Nothing in this file touches globals or other modules.

local M = {}

-- Verbatim copy of the character list from the reference src/data/game_data.lua (the only game_data field used).
local game_data = {
   characters = {
      "gill", "alex", "ryu", "yun", "dudley", "necro", "hugo", "ibuki", "elena", "oro", "yang", "ken", "sean", "urien",
      "gouki", "shingouki", "chunli", "makoto", "q", "twelve", "remy"
   }
}
M.characters = game_data.characters

-- Mutates and returns the loaded frame data table (frame_data[char][anim]).
-- Errors (for example a missing animation) propagate to the caller, exactly like the reference function.
function M.patch(frame_data)
local function find_frame_data_by_name(char_str, name, button)
   local fdata = frame_data[char_str]
   local search_name = name
   if button then
      search_name = search_name .. "_" .. button
   end
   if fdata then
      for k, data in pairs(fdata) do
         if type(data) == "table" and data.name == search_name then
            return k, data
         end
      end
      if not button then
         return nil
      end
      for k, data in pairs(fdata) do
         if type(data) == "table" and data.name == name then
            return k, data
         end
      end
   end
   return nil
end

local function patch_frame_data()
   local movement_items = {
      "walk_forward",
      "walk_back",
      "jump_forward",
      "jump_neutral",
      "jump_back",
      "sjump_forward",
      "sjump_neutral",
      "sjump_back",
   }
   for i, char_name in ipairs(game_data.characters) do
      for j, move_name in ipairs(movement_items) do
         local anim, fdata = find_frame_data_by_name(char_name, move_name)
         if anim then
            frame_data[char_name][anim].frames[1].clear_motion = true
            if frame_data[char_name][anim].frames[1].velocity then
               frame_data[char_name][anim].frames[1].set_velocity = frame_data[char_name][anim].frames[1].velocity
               frame_data[char_name][anim].frames[1].velocity = nil
            end
            if frame_data[char_name][anim].frames[1].acceleration then
               frame_data[char_name][anim].frames[1].set_acceleration =
                  frame_data[char_name][anim].frames[1].acceleration
               frame_data[char_name][anim].frames[1].acceleration = nil
            end
         end
      end
   end
   if frame_data["alex"] then
      frame_data["alex"]["80d4"].max_hits = 0 -- PA
   end
   if frame_data["chunli"] then
      frame_data["chunli"]["d5ac"].landing_height = -8 -- u_HK
   end
   if frame_data["dudley"] then
      frame_data["dudley"]["51d4"].landing_height = -12 -- u_LK
      frame_data["dudley"]["5314"].landing_height = -12 -- u_MK
      frame_data["dudley"]["5884"].landing_height = -20 -- uf_LK
      frame_data["dudley"]["59c4"].landing_height = -20 -- uf_MK
      frame_data["dudley"]["50b4"].landing_height = -30 -- u_HP
      frame_data["dudley"]["5454"].landing_height = -30 -- u_HK
      frame_data["dudley"]["5764"].landing_height = -30 -- uf_HP
      frame_data["dudley"]["5b04"].landing_height = -30 -- uf_HK
      frame_data["dudley"]["6064"].exceptions = { ["1953011000"] = 0, ["1953010c00"] = 0 } -- d_LK MK tc
   end
   if frame_data["gouki"] then
      frame_data["gouki"]["2aa0"].landing_height = -14 -- d_MK_air
      frame_data["gouki"]["2aa0"].frames[2].set_velocity = { 5, -5 }
      frame_data["gouki"]["2aa0"].frames[2].velocity = nil
      frame_data["gouki"]["2aa0"].frames[2].set_acceleration = { 0.25, -0.5 }
      frame_data["gouki"]["2aa0"].frames[2].acceleration = nil
      for i = 1, 6 do
         frame_data["gouki"]["2aa0"].frames[i].ignore_motion = true
         frame_data["gouki"]["2aa0"].frames[i].movement = nil
      end
      frame_data["gouki"]["93f8"].exceptions = { ["5641083c00"] = 0 } -- SA1 Air
   end
   if frame_data["hugo"] then
      frame_data["hugo"]["4c10"].landing_height = -40 -- HK
      frame_data["hugo"]["5540"].landing_height = -40 -- d_HP_air
      frame_data["hugo"]["5790"].landing_height = -10 -- u_HK
      frame_data["hugo"]["0d8c"].hit_frames[1][1] = 0 -- Gigas
   end
   if frame_data["ibuki"] then
      frame_data["ibuki"]["75f0"].frames[12].bypass_freeze = true -- HK Kazekiri
      frame_data["ibuki"]["75f0"].frames[13].bypass_freeze = true
      frame_data["ibuki"]["75f0"].frames[14].bypass_freeze = true
      frame_data["ibuki"]["75f0"].frames[15].bypass_freeze = true
      frame_data["ibuki"]["75f0"].frames[16].bypass_freeze = true
      frame_data["ibuki"]["75f0"].frames[17].bypass_freeze = true
      frame_data["ibuki"]["75f0"].frames[18].bypass_freeze = true
      frame_data["ibuki"]["75f0"].frames[19].bypass_freeze = true

      frame_data["ibuki"]["7888"].frames[8].bypass_freeze = true -- EX Kazekiri
      frame_data["ibuki"]["7888"].frames[9].bypass_freeze = true
      frame_data["ibuki"]["7888"].frames[10].bypass_freeze = true
      frame_data["ibuki"]["7888"].frames[11].bypass_freeze = true
      frame_data["ibuki"]["7888"].frames[12].bypass_freeze = true
      frame_data["ibuki"]["7888"].frames[13].bypass_freeze = true
      frame_data["ibuki"]["7888"].frames[14].bypass_freeze = true
      frame_data["ibuki"]["7888"].frames[15].bypass_freeze = true
   end
   if frame_data["makoto"] then
      frame_data["makoto"]["38e0"].landing_height = -1 -- uf HP
      frame_data["makoto"]["eb28"].frames[7].optional_anim = nil
      for i = 1, 5 do
         frame_data["makoto"]["2190"].frames[i].ignore_motion = true -- LK Tsurugi
      end
      for i = 1, 9 do
         frame_data["makoto"]["2310"].frames[i].ignore_motion = true -- MK Tsurugi
         frame_data["makoto"]["2410"].frames[i].ignore_motion = true -- EX Tsurugi
      end
      for i = 1, 10 do
         frame_data["makoto"]["2410"].frames[i].ignore_motion = true -- HK Tsurugi
      end
   end
   if frame_data["necro"] then
      frame_data["necro"]["e9e4"].max_hits = 2 -- LK Drill
      frame_data["necro"]["e9e4"].frames[2].set_velocity = { 5, -2.5 }
      frame_data["necro"]["e9e4"].frames[2].velocity = nil
      frame_data["necro"]["e9e4"].frames[2].set_acceleration = { 0, 0 }
      frame_data["necro"]["f2cc"].max_hits = 2 -- MK Drill
      frame_data["necro"]["f2cc"].frames[2].set_velocity = { 4.5, -3.5 }
      frame_data["necro"]["f2cc"].frames[2].velocity = nil
      frame_data["necro"]["f2cc"].frames[2].set_acceleration = { 0, 0 }
      frame_data["necro"]["f51c"].max_hits = 2 -- HK Drill
      frame_data["necro"]["f51c"].frames[2].set_velocity = { 2.75, -3.5 }
      frame_data["necro"]["f51c"].frames[2].velocity = nil
      frame_data["necro"]["f51c"].frames[2].set_acceleration = { 0, 0 }
      for i = 1, 4 do
         frame_data["necro"]["e9e4"].frames[i].ignore_motion = true
         frame_data["necro"]["e9e4"].frames[i].movement = nil
         frame_data["necro"]["f2cc"].frames[i].ignore_motion = true
         frame_data["necro"]["f2cc"].frames[i].movement = nil
         frame_data["necro"]["f51c"].frames[i].ignore_motion = true
         frame_data["necro"]["f51c"].frames[i].movement = nil
      end
      frame_data["necro"]["7574"].landing_height = -26 -- LP Flying Viper
      frame_data["necro"]["7674"].landing_height = -20 -- MP Flying Viper
      frame_data["necro"]["7774"].landing_height = -24 -- HP Flying Viper
      frame_data["necro"]["7874"].landing_height = -24 -- EX Flying Viper
      frame_data["necro"]["7874"].frames[33].next_anim = nil
      frame_data["necro"]["8574"].max_hits = 999 -- PA
   end
   if frame_data["projectiles"] then
      frame_data["projectiles"]["00_ndl_lp"].frames[3].boxes = nil -- ndl hits later despite having boxes
      frame_data["projectiles"]["00_ndl_mp"].frames[3].boxes = nil
      frame_data["projectiles"]["00_ndl_hp"].frames[3].boxes = nil
   end
   if frame_data["remy"] then
      frame_data["remy"]["09f8"].landing_height = -30 -- LK Cold Blue
      frame_data["remy"]["0af8"].landing_height = -12 -- MK Cold Blue
      frame_data["remy"]["0c08"].landing_height = -8 -- HK Cold Blue
      frame_data["remy"]["0d18"].landing_height = -6 -- EX Cold Blue
   end
   if frame_data["twelve"] then
      frame_data["twelve"]["b394"].set_velocity = { 0, 0 } -- Air Dash
      frame_data["twelve"]["b394"].set_acceleration = { 0, 0 } -- Air Dash

      frame_data["twelve"]["5a6c"].landing_height = -5 -- Air Dash LP
      frame_data["twelve"]["5b2c"].landing_height = -32 -- Air Dash MP
      frame_data["twelve"]["5bec"].landing_height = -18 -- Air Dash HP
      frame_data["twelve"]["5d0c"].landing_height = -40 -- Air Dash LK
      frame_data["twelve"]["5ddc"].landing_height = -35 -- Air Dash MK
      frame_data["twelve"]["b1f4"].max_hits = 2 -- EX D.R.A.
      frame_data["twelve"]["a9dc"].landing_height = -40 -- LK D.R.A.
      frame_data["twelve"]["ad34"].landing_height = -40 -- MK D.R.A.
      frame_data["twelve"]["af94"].landing_height = -40 -- HK D.R.A.
      frame_data["twelve"]["b1f4"].landing_height = -14 -- EX D.R.A.
   end
   -- position prediction of urien's headbutts in the corners are incorrect due to changing pushbox size
   -- hack to fix it for now
   if frame_data["urien"] then
      frame_data["urien"]["6254"].frames[7].boxes[1] = { 1, 48, 63, -44, 144 }
      frame_data["urien"]["6254"].frames[8].boxes[1] = { 1, 48, 63, -44, 144 }

      frame_data["urien"]["6314"].frames[9].boxes[1] = { 1, 48, 63, -44, 144 }
      frame_data["urien"]["6314"].frames[10].boxes[1] = { 1, 48, 63, -44, 144 }
      frame_data["urien"]["6314"].frames[11].boxes[1] = { 1, 48, 63, -44, 144 }
      frame_data["urien"]["6314"].frames[12].boxes[1] = { 1, 48, 63, -44, 144 }

      frame_data["urien"]["63d4"].frames[12].boxes[1] = { 1, 48, 63, -44, 144 }
      frame_data["urien"]["63d4"].frames[13].boxes[1] = { 1, 48, 63, -44, 144 }
      frame_data["urien"]["63d4"].frames[14].boxes[1] = { 1, 48, 63, -44, 144 }
      frame_data["urien"]["63d4"].frames[15].boxes[1] = { 1, 48, 63, -44, 144 }
      frame_data["urien"]["63d4"].frames[16].boxes[1] = { 1, 48, 63, -44, 144 }
      frame_data["urien"]["63d4"].frames[17].boxes[1] = { 1, 48, 63, -44, 144 }

      frame_data["urien"]["6494"].frames[9].boxes[1] = { 1, 48, 63, -44, 144 }
      frame_data["urien"]["6494"].frames[10].boxes[1] = { 1, 48, 63, -44, 144 }
      frame_data["urien"]["6494"].frames[11].boxes[1] = { 1, 48, 63, -44, 144 }
      frame_data["urien"]["6494"].frames[12].boxes[1] = { 1, 48, 63, -44, 144 }

      frame_data["urien"]["4cbc"].landing_height = -23 -- LK Knee
      frame_data["urien"]["4e4c"].landing_height = -18 -- MK Knee
      frame_data["urien"]["4fdc"].landing_height = -20 -- HK Knee
      frame_data["urien"]["516c"].landing_height = -21 -- EX Knee
   end
   if frame_data["yang"] then
      frame_data["yang"]["e08c"].landing_height = -19 -- uf MP
      frame_data["yang"]["c79c"].hit_frames = { { 7, 9 } } -- cl. MK
      frame_data["yang"]["c79c"].frames[6].boxes = nil
      frame_data["yang"]["c79c"].frames[7].boxes = nil
      frame_data["yang"]["e39c"].frames[2].set_velocity = { 1, -2.25 } -- LK Raigeki
      frame_data["yang"]["e39c"].frames[2].velocity = nil
      frame_data["yang"]["e39c"].frames[2].set_acceleration = { 0, -0.375 }
      frame_data["yang"]["e39c"].frames[2].acceleration = nil
      frame_data["yang"]["e5ac"].frames[2].set_velocity = { 6, -2.25 } -- MK Raigeki
      frame_data["yang"]["e5ac"].frames[2].velocity = nil
      frame_data["yang"]["e5ac"].frames[2].set_acceleration = { 0, -0.375 }
      frame_data["yang"]["e5ac"].frames[2].acceleration = nil
      frame_data["yang"]["e75c"].frames[2].set_velocity = { 8, -2.25 } -- HK Raigeki
      frame_data["yang"]["e75c"].frames[2].velocity = nil
      frame_data["yang"]["e75c"].frames[2].set_acceleration = { 0, -0.375 }
      frame_data["yang"]["e75c"].frames[2].acceleration = nil
      for i = 1, 4 do
         frame_data["yang"]["e39c"].frames[i].ignore_motion = true
         frame_data["yang"]["e39c"].frames[i].movement = nil
         frame_data["yang"]["e5ac"].frames[i].ignore_motion = true
         frame_data["yang"]["e5ac"].frames[i].movement = nil
         frame_data["yang"]["e75c"].frames[i].ignore_motion = true
         frame_data["yang"]["e75c"].frames[i].movement = nil
      end
   end
   if frame_data["yun"] then
      frame_data["yun"]["63d0"].max_hits = 999 -- PA
      frame_data["yun"]["630c"].frames[2].set_velocity = { 1, -2.25 } -- LK Raigeki
      frame_data["yun"]["630c"].frames[2].velocity = nil
      frame_data["yun"]["630c"].frames[2].set_acceleration = { 0, -0.375 }
      frame_data["yun"]["630c"].frames[2].acceleration = nil
      frame_data["yun"]["650c"].frames[2].set_velocity = { 6, -2.25 } -- MK Raigeki
      frame_data["yun"]["650c"].frames[2].velocity = nil
      frame_data["yun"]["650c"].frames[2].set_acceleration = { 0, -0.375 }
      frame_data["yun"]["650c"].frames[2].acceleration = nil
      frame_data["yun"]["66bc"].frames[2].set_velocity = { 8, -2.25 } -- HK Raigeki
      frame_data["yun"]["66bc"].frames[2].velocity = nil
      frame_data["yun"]["66bc"].frames[2].set_acceleration = { 0, -0.375 }
      frame_data["yun"]["66bc"].frames[2].acceleration = nil
      frame_data["yun"]["96cc"].frames[2].set_velocity = { 1, -2.25 } -- LK Raigeki Geneijin
      frame_data["yun"]["96cc"].frames[2].velocity = nil
      frame_data["yun"]["96cc"].frames[2].set_acceleration = { 0, -0.375 }
      frame_data["yun"]["96cc"].frames[2].acceleration = nil
      frame_data["yun"]["98ac"].frames[2].set_velocity = { 6, -2.25 } -- MK Raigeki Geneijin
      frame_data["yun"]["98ac"].frames[2].velocity = nil
      frame_data["yun"]["98ac"].frames[2].set_acceleration = { 0, -0.375 }
      frame_data["yun"]["98ac"].frames[2].acceleration = nil
      frame_data["yun"]["9a3c"].frames[2].set_velocity = { 8, -2.25 } -- HK Raigeki Geneijin
      frame_data["yun"]["9a3c"].frames[2].velocity = nil
      frame_data["yun"]["9a3c"].frames[2].set_acceleration = { 0, -0.375 }
      frame_data["yun"]["9a3c"].frames[2].acceleration = nil
      for i = 1, 4 do
         frame_data["yun"]["630c"].frames[i].ignore_motion = true
         frame_data["yun"]["630c"].frames[i].movement = nil
         frame_data["yun"]["650c"].frames[i].ignore_motion = true
         frame_data["yun"]["650c"].frames[i].movement = nil
         frame_data["yun"]["66bc"].frames[i].ignore_motion = true
         frame_data["yun"]["66bc"].frames[i].movement = nil
         frame_data["yun"]["96cc"].frames[i].ignore_motion = true
         frame_data["yun"]["96cc"].frames[i].movement = nil
         frame_data["yun"]["98ac"].frames[i].ignore_motion = true
         frame_data["yun"]["98ac"].frames[i].movement = nil
         frame_data["yun"]["9a3c"].frames[i].ignore_motion = true
         frame_data["yun"]["9a3c"].frames[i].movement = nil
      end
   end
   if frame_data["projectiles"] then
      -- Yagyoudama_EXP
      for _, frame in ipairs(frame_data["projectiles"]["72"].frames) do
         frame.bypass_freeze = true
      end
   end
end

   patch_frame_data()
   return frame_data
end

return M
