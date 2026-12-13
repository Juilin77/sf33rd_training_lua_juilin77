-- src/ui/special_training/juggle_training.lua

-- Juggle hit marks: the gauge value at each air hit, kept until the next juggle starts.
-- A hit is a juggle_count increase (the game writes it together with juggle_time).
-- The first hit stores the value the gauge jumped to, later hits store the value left
-- just before the hit.
local juggle_hits = { values = {}, prev_jc = 0, prev_raw = 0xFF, prev_airborne = false, dummy_id = nil, resync = true }
local juggle_hits_max = 6

-- juggle_time byte -> frames shown on the gauge, nil when expired (0xFF)
local function juggle_value(_raw)
  if _raw == 0xFF then return nil end
  return math.floor((_raw + 1) / 2)
end

local function juggle_disp_clear()
  juggle_disp.jc = 0
  juggle_disp.air_time = 0
  juggle_disp.expired = false
  juggle_disp.was_airborne = false
end

-- on_load_state(): clear and skip the first comparison after the load
function juggle_log_on_load_state()
  juggle_hits.values = {}
  juggle_hits.resync = true
  juggle_disp_clear()
end

-- called once per frame from before_frame(), after player/dummy are assigned
function juggle_log_update()
  local _h = juggle_hits
  if not is_in_match or not dummy then -- character select, menus between matches
    _h.values = {}
    _h.resync = true
    juggle_disp_clear() -- the live gauge also starts empty in the next match
    return
  end

  -- the dummy changed sides (swap characters, Play Side): start over from the new dummy
  if dummy.id ~= _h.dummy_id then
    _h.dummy_id = dummy.id
    _h.values = {}
    _h.resync = true
    juggle_disp_clear()
  end

  local _jc = dummy.juggle_count or 0
  local _raw = dummy.juggle_time or 0xFF
  local _airborne = (dummy.pos_y or 0) ~= 0

  if not _h.resync and _jc > _h.prev_jc then
    if _h.prev_jc == 0 or _h.prev_raw == 0xFF or not _h.prev_airborne then
      _h.values = {} -- launched from the ground or a fresh gauge: a new juggle
      table.insert(_h.values, juggle_value(_raw))
    else
      table.insert(_h.values, juggle_value(_h.prev_raw))
    end
    if #_h.values > juggle_hits_max then table.remove(_h.values, 2) end -- keep the first hit
  end

  _h.resync = false
  _h.prev_jc = _jc
  _h.prev_raw = _raw
  _h.prev_airborne = _airborne
end

function special_training_juggle_draw()
  if is_in_match and not training_settings.recording_mission_mode and training_settings.display_juggle then
    -- right after a savestate load dummy still holds pre-load values until the next
    -- before_frame(), so the live gauge is only sampled once juggle_log_update() has run
    if not juggle_hits.resync then
      local _target = dummy
      local _airborne = (_target.pos_y ~= 0)

      if _airborne and not juggle_disp.was_airborne then
        juggle_disp.jc = 0
        juggle_disp.air_time = 0
        juggle_disp.expired = false
      end

      if _airborne then
        local _jt = _target.juggle_time
        juggle_disp.jc = _target.juggle_count
        juggle_disp.expired = (_jt == 0xFF)
        juggle_disp.air_time = juggle_disp.expired and 0 or math.floor((_jt + 1) / 2)
      end

      juggle_disp.was_airborne = _airborne
    end

    local _x = screen_width - 138 - get_text_width("Juggle: ")
    local _y = 82
    local _gauge_w = 121
    local _gauge_h = 4

    gui.text(_x + 1, _y, "Juggle", text_default_color, text_default_border_color)
    gui.text(_x + _gauge_w - 6, _y, "121", text_disabled_color, text_default_border_color)
    gui.box(_x, _y + 10, _x + _gauge_w, _y + 10 + _gauge_h, 0x00000000, 0x000000FF)
    if not juggle_disp.expired and juggle_disp.air_time > 0 then
      local _fill = math.min(juggle_disp.air_time, _gauge_w)
      gui.box(_x, _y + 10, _x + _fill, _y + 10 + _gauge_h, 0x00C080FF, 0x000000FF)
    end
    gui.text(_x + _gauge_w + 4, _y + 10, string.format("%dF", juggle_disp.air_time), text_default_color, text_default_border_color)
    for _, _tx in ipairs({1, 2, 5, 11, 21, 41, 61, 81, 101}) do
      gui.line(_x + _tx, _y + 10, _x + _tx, _y + 10 + _gauge_h, 0x000000FF)
    end
    for _, _tx in ipairs({21, 41, 61, 81, 101}) do
      gui.text(_x + _tx - 4, _y + 10 + _gauge_h + 2, tostring(_tx), text_disabled_color, text_default_border_color)
    end

    -- hit marks: a line on the gauge and the values under the live number, newest on top
    local _row_y = _y + 19
    for _i = #juggle_hits.values, 1, -1 do
      local _v = juggle_hits.values[_i]
      local _mx = _x + math.min(_v, _gauge_w)
      gui.line(_mx, _y + 8, _mx, _y + 10 + _gauge_h + 1, 0xFFFFFFFF)
      gui.text(_x + _gauge_w + 4, _row_y, string.format("%dF", _v), text_default_color, text_default_border_color)
      _row_y = _row_y + 9
    end

  end
end
