-- Part of the effie3rd defense port. Parts ported from effie3rd's 3rd_training_lua (GPLv3).
-- Stub of the reference `src.control.recording` module for the private sandbox. This is NOT a copy.
-- The defense core (control/dummy_control.lua) reads only RECORDING_STATE and current_recording_state on the
-- blocking path (dummy_control.lua:51-52, 300-301, 779-780, 887-888, 1084-1085) and calls the recording
-- functions below only on the counter attack RECORDING path (dummy_control.lua:1035-1049, 1327-1336), which the
-- host never invokes. State constants mirror the reference src/control/recording.lua:8-18.
-- The host can mirror our own recording state with M.set_state().

local M = {}

M.RECORDING_STATE = {
   STOPPED = 1,
   WAIT_FOR_RECORDING = 2,
   RECORDING = 3,
   QUEUE_REPLAY = 4,
   POSITIONING = 5,
   REPLAYING = 6,
}

M.current_recording_state = M.RECORDING_STATE.STOPPED

-- Index returns an empty slot table so `recording_slots[n].delay` style reads cannot error.
M.recording_slots = setmetatable({}, { __index = function() return {} end })

function M.set_state(state)
   M.current_recording_state = state
end

local function noop() end
M.load_recordings = noop
M.find_random_recording_slot = function() return 1 end
M.go_to_next_ordered_slot = function() return 1 end
M.set_replay_options = noop
M.clear_replay_options = noop
M.play_recording_without_positioning = noop

return M
