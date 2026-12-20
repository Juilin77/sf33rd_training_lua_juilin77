-- src/i18n.lua
-- Display language. Everything inside the script (settings, saved files, list
-- values, slot names, comparisons) stays in English; the strings are only
-- translated at the moment they are drawn:
--   tr(en, ctx)          English display string -> current language
--   trf(en_fmt, ...)     same for a format string, then string.format
--   tr_lines(id, lines)  multi-line help block
--   ui_text(...)         gui.text replacement that can draw non-ASCII text
--   ui_text_width(str)   width of what ui_text draws (get_text_width uses it)
-- Strings that come from the user or from files (file names, profile names,
-- match slot contents) must never go through tr(): they are drawn as they are.
--
-- Non-ASCII text is drawn from the bitmap glyphs in src/zh_font_data.lua
-- (subset of BoutiqueBitmap7x7 v1.71, SIL Open Font License 1.1, see
-- licenses/BoutiqueBitmap7x7_OFL.txt). Pure ASCII text always goes to
-- gui.text unchanged, so English output is exactly what it was before.

require("src/i18n_zh_tw")
require("src/zh_font_data")

language_names = { "English", "繁體中文" }
LANGUAGE_ENGLISH = 1
LANGUAGE_ZH_TW = 2

-- English strings tr() was asked for but has no translation of (offline checks read this)
i18n_untranslated = {}

function i18n_is_zh()
  return training_settings ~= nil and training_settings.language == LANGUAGE_ZH_TW
end

function tr(_en, _ctx)
  if _en == nil or not i18n_is_zh() then
    return _en
  end
  if _ctx ~= nil then
    local _v = i18n_zh_tw[_ctx .. "|" .. _en]
    if _v ~= nil then return _v end
  end
  local _v = i18n_zh_tw[_en]
  if _v ~= nil then return _v end
  i18n_untranslated[_en] = true
  return _en
end

function trf(_fmt, ...)
  return string.format(tr(_fmt), ...)
end

function tr_lines(_block_id, _en_lines)
  if i18n_is_zh() and i18n_zh_tw_blocks[_block_id] ~= nil then
    return i18n_zh_tw_blocks[_block_id]
  end
  return _en_lines
end

-- # Bitmap text

-- gui.text's own colours when a call passes none (white text, black outline)
local I18N_DEFAULT_FG = 0xFFFFFFFF
local I18N_DEFAULT_BORDER = 0x000000FF
local I18N_MISSING_COLOR = 0xFF00FFFF
local I18N_LINE_HEIGHT = 10
local I18N_CACHE_MAX = 512

local function is_ascii(_s)
  return not string.find(_s, "[\128-\255]")
end

-- UTF-8 decoding (Lua 5.1 has no utf8 library)
local function utf8_codepoints(_s)
  local _out, _i, _n = {}, 1, #_s
  while _i <= _n do
    local _c = _s:byte(_i)
    local _cp, _len
    if _c < 0x80 then _cp, _len = _c, 1
    elseif _c >= 0xF0 then _cp, _len = _c - 0xF0, 4
    elseif _c >= 0xE0 then _cp, _len = _c - 0xE0, 3
    elseif _c >= 0xC0 then _cp, _len = _c - 0xC0, 2
    else _cp, _len = 0xFFFD, 1 end
    for _k = 1, _len - 1 do
      local _b = _s:byte(_i + _k) or 0x80
      _cp = _cp * 64 + (_b - 0x80)
    end
    _out[#_out + 1] = _cp
    _i = _i + _len
  end
  return _out
end
i18n_utf8_codepoints = utf8_codepoints

-- zh_font_data.glyphs[cp] = { advance, row1, ..., row8 }, each row a bit mask
-- with the leftmost pixel in the highest bit
local glyph_rows_cache = {}
local function glyph_rows(_cp)
  local _r = glyph_rows_cache[_cp]
  if _r ~= nil then return _r end
  local _g = zh_font_data.glyphs[_cp]
  if _g == nil then return nil end
  local _w = _g[1]
  _r = { w = _w }
  for _y = 1, zh_font_data.cell_h do
    local _bits = _g[_y + 1]
    local _row = {}
    for _x = 0, _w - 1 do
      _row[_x] = math.floor(_bits / 2 ^ (_w - 1 - _x)) % 2 == 1
    end
    _r[_y - 1] = _row
  end
  glyph_rows_cache[_cp] = _r
  return _r
end

local function glyph_advance(_cp)
  local _g = zh_font_data.glyphs[_cp]
  if _g ~= nil then return _g[1] end
  return 8
end

local function bitmap_line_width(_s)
  local _w = 0
  for _, _cp in ipairs(utf8_codepoints(_s)) do
    _w = _w + glyph_advance(_cp)
  end
  return _w
end

local function split_lines(_s)
  local _lines = {}
  for _line in string.gmatch(_s .. "\n", "(.-)\n") do
    _lines[#_lines + 1] = _line
  end
  return _lines
end

function ui_text_width(_text)
  if _text == nil or #_text == 0 then
    return 0
  end
  if is_ascii(_text) then
    return #_text * 4
  end
  local _w = 0
  for _, _line in ipairs(split_lines(_text)) do
    _w = math.max(_w, bitmap_line_width(_line))
  end
  return _w
end

-- px[y][x]: 1 ink, 2 missing glyph marker. 1px margin on every side for the
-- border, so text pixel (tx, ty) is px[ty + 1][tx + 1].
local function build_bitmap(_str)
  local _cps = utf8_codepoints(_str)
  local _tw = 0
  for _, _cp in ipairs(_cps) do _tw = _tw + glyph_advance(_cp) end
  local _h = zh_font_data.cell_h
  local _bm = { w = _tw + 2, h = _h + 2, px = {}, border = {}, missing = 0 }
  for _y = 0, _bm.h - 1 do _bm.px[_y] = {} end
  local _x0 = 1
  for _, _cp in ipairs(_cps) do
    local _rows = glyph_rows(_cp)
    local _cw = glyph_advance(_cp)
    if _rows ~= nil then
      for _y = 0, _h - 1 do
        local _row = _rows[_y]
        for _x = 0, _cw - 1 do
          if _row[_x] then _bm.px[_y + 1][_x0 + _x] = 1 end
        end
      end
    else
      _bm.missing = _bm.missing + 1
      for _y = 0, 6 do
        for _x = 0, _cw - 2 do
          if _y == 0 or _y == 6 or _x == 0 or _x == _cw - 2 then _bm.px[_y + 1][_x0 + _x] = 2 end
        end
      end
    end
    _x0 = _x0 + _cw
  end
  -- border: every empty pixel next to (8 directions) an ink pixel, like gui.text's outline
  for _y = 0, _bm.h - 1 do
    _bm.border[_y] = {}
    for _x = 0, _bm.w - 1 do
      if not _bm.px[_y][_x] then
        local _hit = false
        for _dy = -1, 1 do
          local _r = _bm.px[_y + _dy]
          if _r then
            for _dx = -1, 1 do
              if _r[_x + _dx] then _hit = true end
            end
          end
        end
        if _hit then _bm.border[_y][_x] = true end
      end
    end
  end
  return _bm
end

-- gui colours are 0xRRGGBBAA
local function gd_pixel(_c)
  local _r = math.floor(_c / 0x1000000) % 256
  local _g = math.floor(_c / 0x10000) % 256
  local _b = math.floor(_c / 0x100) % 256
  local _a = _c % 256
  return string.char(127 - math.floor(_a / 2), _r, _g, _b)
end

local function be16(_n) return string.char(math.floor(_n / 256) % 256, _n % 256) end

-- Truecolor GD 2.x string: FF FE, w, h (BE16), truecolor flag 1, transparent
-- index (BE32, FFFFFFFF = none), then w*h pixels of A R G B, A being the GD
-- alpha 0 (opaque) .. 127 (fully transparent)
local function bitmap_to_gd(_bm, _fg, _border)
  local _ink, _miss, _brd = gd_pixel(_fg), gd_pixel(I18N_MISSING_COLOR), gd_pixel(_border)
  local _clear = string.char(127, 0, 0, 0)
  local _parts = { "\255\254", be16(_bm.w), be16(_bm.h), "\1", "\255\255\255\255" }
  for _y = 0, _bm.h - 1 do
    local _row, _brow, _line = _bm.px[_y], _bm.border[_y], {}
    for _x = 0, _bm.w - 1 do
      local _v = _row[_x]
      if _v == 1 then _line[#_line + 1] = _ink
      elseif _v == 2 then _line[#_line + 1] = _miss
      elseif _brow[_x] then _line[#_line + 1] = _brd
      else _line[#_line + 1] = _clear end
    end
    _parts[#_parts + 1] = table.concat(_line)
  end
  return table.concat(_parts)
end

-- horizontal runs { y, x1, x2, kind } for the gui.box fallback (kind 0
-- border, 1 ink, 2 missing marker), border first so ink is drawn over it
local function bitmap_to_runs(_bm)
  local _runs = {}
  local function scan(_get, _kind)
    for _y = 0, _bm.h - 1 do
      local _x = 0
      while _x < _bm.w do
        if _get(_x, _y) then
          local _x1 = _x
          while _x + 1 < _bm.w and _get(_x + 1, _y) do _x = _x + 1 end
          _runs[#_runs + 1] = { _y, _x1, _x, _kind }
        end
        _x = _x + 1
      end
    end
  end
  scan(function(_x, _y) return _bm.border[_y][_x] end, 0)
  scan(function(_x, _y) return _bm.px[_y][_x] == 1 end, 1)
  scan(function(_x, _y) return _bm.px[_y][_x] == 2 end, 2)
  return _runs
end

-- cache of rendered strings, keyed by colour, border and text; emptied when
-- it grows past I18N_CACHE_MAX so changing values cannot grow it forever
i18n_cache = {}
i18n_cache_count = 0
i18n_cache_flushes = 0
i18n_missing_warned = {}

local function get_cached(_str, _fg, _border)
  local _key = string.format("%08X%08X", _fg, _border) .. _str
  local _e = i18n_cache[_key]
  if _e == nil then
    if i18n_cache_count >= I18N_CACHE_MAX then
      i18n_cache = {}
      i18n_cache_count = 0
      i18n_cache_flushes = i18n_cache_flushes + 1
    end
    local _bm = build_bitmap(_str)
    _e = { gd = bitmap_to_gd(_bm, _fg, _border), w = _bm.w, h = _bm.h, runs = bitmap_to_runs(_bm), missing = _bm.missing }
    i18n_cache[_key] = _e
    i18n_cache_count = i18n_cache_count + 1
    if _e.missing > 0 and not i18n_missing_warned[_str] then
      i18n_missing_warned[_str] = true
      print("i18n: missing glyph in \"" .. _str .. "\"")
    end
  end
  return _e
end

-- "image" while gui.image works, "box" after it failed once
i18n_render_mode = "image"
i18n_image_error = nil

local function draw_runs(_x, _y, _e, _fg, _border)
  for _, _r in ipairs(_e.runs) do
    local _c = (_r[4] == 0 and _border) or (_r[4] == 2 and I18N_MISSING_COLOR) or _fg
    gui.box(_x + _r[2], _y + _r[1], _x + _r[3], _y + _r[1], _c, _c)
  end
end

local function draw_bitmap_line(_x, _y, _str, _fg, _border)
  local _e = get_cached(_str, _fg, _border)
  if i18n_render_mode == "image" then
    local _ok, _err
    if type(gui.image) ~= "function" then
      _ok, _err = false, "gui.image is not available"
    else
      _ok, _err = pcall(gui.image, _x - 1, _y - 1, _e.gd)
    end
    if _ok then return end
    i18n_image_error = tostring(_err)
    i18n_render_mode = "box"
    print("i18n: gui.image failed, drawing text with gui.box instead: " .. i18n_image_error)
  end
  draw_runs(_x - 1, _y - 1, _e, _fg, _border)
end

-- Same call shape as gui.text(x, y, text, colour, border). Ink starts at
-- (x, y) and the 1px border at (x - 1, y - 1), like gui.text.
function ui_text(_x, _y, _text, _fg, _border)
  if _text == nil then return end
  _text = tostring(_text)
  if is_ascii(_text) then
    if _border ~= nil then
      gui.text(_x, _y, _text, _fg, _border)
    elseif _fg ~= nil then
      gui.text(_x, _y, _text, _fg)
    else
      gui.text(_x, _y, _text)
    end
    return
  end
  _fg = _fg or I18N_DEFAULT_FG
  _border = _border or I18N_DEFAULT_BORDER
  local _lines = split_lines(_text)
  for _i, _line in ipairs(_lines) do
    if #_line > 0 then
      draw_bitmap_line(_x, _y + (_i - 1) * I18N_LINE_HEIGHT, _line, _fg, _border)
    end
  end
end
