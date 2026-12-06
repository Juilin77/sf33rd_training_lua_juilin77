-- Part of the effie3rd defense port. Parts ported from effie3rd's 3rd_training_lua (GPLv3).
-- Stub of the reference `src.settings` module for the private sandbox. This is NOT a copy: the real reference
-- settings module holds the whole training UI configuration. The defense core only reads the fields below.
-- Every field the core could read is listed with the reference file:line that reads it (paths relative to
-- the reference root src/ directory). All values are inert defaults; the host never changes them.

local settings = {}

-- control/inputs.lua:1913-1914 (lazy require, path of a recorded input json, only in queue_input_from_json)
settings.recordings_path = "saved/"

settings.training = {
   -- control/dummy_control.lua:1036 (counter attack, RECORDING type only; unused: host never calls update_counter_attack)
   current_recording_slot = 1,
   -- control/dummy_control.lua:1037, 1039, 1322-1325 (counter attack replay mode, same path)
   replay_mode = 1,
   -- control/dummy_control.lua:1052, 1139, 1192, 1216, 1230, 1245 (counter attack delay, same path)
   counter_attack_delay = 0,
   -- data/prediction.lua:1034, 1541, 1609, 1741 (only inside debug_settings.debug_hitboxes branches, off by default)
   display_hitboxes_ab = false,
}

return settings
