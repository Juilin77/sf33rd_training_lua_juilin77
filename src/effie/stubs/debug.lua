-- Part of the effie3rd defense port. Parts ported from effie3rd's 3rd_training_lua (GPLv3).
-- No-op stub of the reference `src.debug` module. The core requires it lazily only inside debug hitbox
-- drawing branches (data/prediction.lua:1035, 1046, 1546, 1613, 1624, 1743) that are disabled by default.

local M = {}

local function noop() end
M.queue_hitbox_draw = noop
M.add_debug_variable = noop

return M
