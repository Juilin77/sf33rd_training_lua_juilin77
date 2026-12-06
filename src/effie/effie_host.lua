-- Part of the effie3rd defense port. Parts ported from effie3rd's 3rd_training_lua (GPLv3).
-- Per-frame driver for the private copy of the reference defense core (src/effie/ref/). It builds the private
-- sandbox (effie_env.lua), loads the effie frame data incrementally (effie_framedata.lua + verbatim patch), and
-- exposes reset / update_before / update_after that mirror the reference frame sequence in 3rd_training.lua
-- (before_frame lines 211-373, on_load_state lines 160-214). It is not wired into the running mod yet.
--
-- This module never calls joypad.set, never registers emulator callbacks, never edits reference files, and writes
-- no file except an optional append-only log saved/effie_core_log.txt when opts.log is true. Memory writes can
-- only come from the reference code itself (write_memory / dummy_control), exactly as in the reference.
-- Lua 5.1 only. The host expects `require` to resolve "src.effie.effie_framedata" (package.path includes the
-- repo root), which is how the Checkpoint A loader is already used.

local effie_env = require("src.effie.effie_env")

local host = {}

local S = nil -- private state, nil until host.init

local function log(msg)
   if S and S.log_path then
      local f = io.open(S.log_path, "a")
      if f then
         f:write(msg, "\n")
         f:close()
      end
   end
end

local function need_init()
   if not S then error("effie_host: call host.init first", 2) end
end

-- opts.root          repository root (default "" = current directory)
-- opts.json          dkjson-compatible module (decode); default: the private reference dkjson
-- opts.framedata_dir directory with @<char>_framedata.json (default <root>/data/sfiii3nr1/effie_framedata)
-- opts.globals       host global table for the whitelist (default _G)
-- opts.log           true to append to saved/effie_core_log.txt
function host.init(opts)
   opts = opts or {}
   local root = opts.root or ""
   if root ~= "" and not root:match("[/\\]$") then root = root .. "/" end

   local sandbox = effie_env.new({ root = root, globals = opts.globals })
   local req = sandbox.require

   S = {
      sandbox = sandbox,
      globals = opts.globals or _G,
      root = root,
      framedata_dir = opts.framedata_dir or (root .. "data/sfiii3nr1/effie_framedata"),
      log_path = opts.log and (root .. "saved/effie_core_log.txt") or nil,
      dummy_id = 2,
      clear_requested = false,
      blocking_options = nil,
      load = nil,
   }

   -- Load order follows the reference dependency order. Everything resolves through the private require.
   S.tools = req("src.tools")
   S.fd = req("src.data.framedata")
   S.gamestate = req("src.gamestate")
   S.inputs = req("src.control.inputs")
   S.prediction = req("src.data.prediction")
   S.write_memory = req("src.control.write_memory")
   S.dummy_control = req("src.control.dummy_control")
   S.recording = req("src.control.recording")

   S.json = opts.json or req("src.libs.dkjson")
   S.loader = require("src.effie.effie_framedata")
   S.patch = require("src.effie.effie_patch_framedata")
   S.loader.set_json(S.json)

   S.blocking_options = host.map_settings({ blocking_style = 1, blocking_mode = 1, red_parry_hit_count = 1 })
   log("effie_host: init done, modules loaded: " .. table.concat(sandbox.load_order, ", "))
   return host
end

function host.sandbox()
   need_init()
   return S.sandbox
end

-- Expose the private modules for tests and for the Checkpoint C adapters.
function host.modules()
   need_init()
   return {
      tools = S.tools, fd = S.fd, gamestate = S.gamestate, inputs = S.inputs, prediction = S.prediction,
      write_memory = S.write_memory, dummy_control = S.dummy_control, recording = S.recording,
   }
end

---------------------------------------------------------------- frame data loading

-- keys: optional list of dataset keys to load (default: all characters plus "projectiles"). Keys already merged into
-- the published dataset are skipped. Data comes from the reference framedata.msgpack through the offline index, so
-- only the requested keys are read and decoded. An unfinished earlier load is closed and replaced.
-- Closes an unfinished load (file handle) and drops its request. Safe to call at any time, never throws.
function host.cancel_load()
   if S and S.load then
      if S.load.stream then pcall(S.load.stream.close, S.load.stream) end
      S.load.stream = nil
      S.load.done = true
   end
end

function host.begin_load(keys)
   need_init()
   host.cancel_load()
   S.loaded_data = S.loaded_data or {}
   local wanted = keys or S.loader.default_keys()
   local todo = {}
   for _, key in ipairs(wanted) do
      if not S.loaded_data[key] then todo[#todo + 1] = key end
   end
   S.load = { keys = todo, errors = {}, done = false, patched = false, stream = nil, data = nil }
   S.fd.is_loaded = (#todo == 0)
   if #todo == 0 then
      S.load.done = true
      S.fd.frame_data = S.loaded_data
      return
   end
   local L = S.load
   if not S.index then
      local chunk, err = loadfile(S.framedata_dir .. "/framedata_index.lua")
      local ok, idx
      if chunk then ok, idx = pcall(chunk) end
      if not chunk or not ok or type(idx) ~= "table" or type(idx.chars) ~= "table" then
         L.errors[1] = { char = "(index)", message = "cannot load framedata_index.lua: " .. tostring(err or idx) }
         L.done = true
         return
      end
      S.index = idx
   end
   local f = io.open(S.framedata_dir .. "/framedata.msgpack", "rb")
   local size = f and f:seek("end")
   if f then f:close() end
   if size ~= S.index.file_size then
      L.errors[1] = { char = "(index)", message = "framedata.msgpack size " .. tostring(size) .. " does not match the index " .. tostring(S.index.file_size) }
      L.done = true
      return
   end
   S.mp = S.mp or S.sandbox.require("src.libs.message_pack")
   L.stream = S.loader.new_stream(S.framedata_dir .. "/framedata.msgpack", S.index, todo, S.mp)
end

-- Characters (and "projectiles") that must be loaded for the given player characters. Unknown names are ignored.
function host.keys_for_chars(chars)
   need_init()
   local valid = {}
   for _, c in ipairs(S.patch.characters) do valid[c] = true end
   local keys, seen = {}, {}
   for _, c in ipairs(chars or {}) do
      if c and valid[c] and not seen[c] then
         seen[c] = true
         keys[#keys + 1] = c
      end
   end
   keys[#keys + 1] = "projectiles"
   return keys
end

-- One loading step: decodes records for up to budget_seconds (default 0.004). When the stream is finished the next
-- call applies the verbatim patch to the newly loaded keys only and publishes them (fd.frame_data, fd.is_loaded), so
-- the patch cost lands in its own frame. Returns true when loading is finished (successfully or with errors, see
-- host.load_errors()). Nothing partial is ever published.
function host.step_load(budget_seconds)
   need_init()
   if not S.load then error("effie_host: call host.begin_load first", 2) end
   local L = S.load
   if L.done then return true end
   if L.stream then
      S.sandbox.sync()
      local finished = L.stream:step(budget_seconds or 0.004)
      if L.stream.error then
         L.errors[#L.errors + 1] = { char = "(msgpack)", message = L.stream.error }
         L.stream = nil
         L.done = true
      elseif finished then
         L.data = L.stream.data
         L.stream = nil
      end
      if not L.done then return false end
   end
   if L.data and #L.errors == 0 then
      local ok, perr = pcall(S.patch.patch, L.data)
      if ok then
         for k, v in pairs(L.data) do S.loaded_data[k] = v end
         S.fd.frame_data = S.loaded_data
         S.fd.is_loaded = true
         L.patched = true
      else
         L.errors[#L.errors + 1] = { char = "(patch)", message = tostring(perr) }
      end
   end
   L.done = true
   for _, e in ipairs(L.errors) do log("effie_host: load error " .. e.char .. ": " .. tostring(e.message)) end
   return true
end

function host.is_loaded()
   return S ~= nil and S.fd.is_loaded == true
end

function host.load_errors()
   return S and S.load and S.load.errors or {}
end

---------------------------------------------------------------- settings mapping

-- Our menu values (sf33rd_training.lua:237-262, 402-408):
--   blocking_style: 1 Off, 2 Block, 3 Parry, 4 Red Parry
--   blocking_mode: 1 Always, 2 Combo Only, 3 Random, 4 Frame Trap
--   blocking_guard_type: 1 All, 2 Stand Only, 3 Crouch Only
-- Returns (blocking_options, unsupported_list). The reference only parries "every n hits after the first parry"
-- (dummy_control.lua:362-367). Our Red Parry rule is "block the first N hits, then parry every hit after N", which the
-- reference reproduces with parry_every_n_count = 0 (proved in tools/effie_core_smoke.lua, section 7).
function host.map_settings(ours)
   local unsupported = {}
   local dc = S and S.dummy_control
   local BM = dc and dc.Blocking_Mode or { OFF = 1, ON = 2, FIRST_HIT = 3, AFTER_FIRST_HIT = 4, RANDOM = 5 }
   local BS = dc and dc.Blocking_Style or { BLOCK = 1, PARRY = 2, RED_PARRY = 3 }
   local FD = dc and dc.Force_Blocking_Direction or { OFF = 1, ALWAYS_LOW = 2, ALWAYS_HIGH = 3 }

   local style = ours.blocking_style or 1
   local mode = ours.blocking_mode or 1
   local opt = {
      mode = BM.OFF,
      style = BS.BLOCK,
      red_parry_hit_count = ours.red_parry_hit_count or 1,
      parry_every_n_count = 0,
      prefer_parry_low = false,
      prefer_block_low = false,
      force_blocking_direction = FD.OFF,
   }

   if style == 1 then
      opt.mode = BM.OFF
   elseif style == 2 or style == 3 or style == 4 then
      opt.mode = BM.ON
      opt.style = (style == 2 and BS.BLOCK) or (style == 3 and BS.PARRY) or BS.RED_PARRY
      if mode == 3 then
         opt.mode = BM.RANDOM
      elseif mode == 2 then
         unsupported[#unsupported + 1] = "blocking_mode Combo Only (behaves as Always under effie)"
      elseif mode == 4 then
         unsupported[#unsupported + 1] = "blocking_mode Frame Trap (behaves as Always under effie)"
      elseif mode ~= 1 then
         unsupported[#unsupported + 1] = "blocking_mode " .. tostring(mode) .. " unknown (behaves as Always under effie)"
      end
   else
      -- unknown style: defense Off and the mode is not looked at at all
      unsupported[#unsupported + 1] = "blocking_style " .. tostring(style) .. " unknown, treated as Off"
   end

   local guard = ours.blocking_guard_type or 1
   if guard ~= 1 then
      unsupported[#unsupported + 1] = "blocking_guard_type " .. tostring(guard) .. " (Stand Only / Crouch Only not mapped)"
   end
   return opt, unsupported
end

-- Store the options update_before passes to the reference update_blocking.
function host.set_blocking_options(opt)
   need_init()
   S.blocking_options = opt
end

---------------------------------------------------------------- player access

function host.set_dummy_id(id)
   need_init()
   S.dummy_id = id
end

-- The private gamestate player object for our dummy id (1 or 2). Valid until the next reset_player_objects.
function host.get_dummy(id)
   need_init()
   return S.gamestate.player_objects[id or S.dummy_id]
end

-- Mirror our counter-attack state onto the private dummy. The reference early exit in update_blocking
-- (dummy_control.lua:298) reads dummy.counter.is_counterattacking, which only the reference counter-attack code sets
-- and the host never runs it. The caller passes true while our counter attack is armed or playing.
function host.set_counterattacking(flag)
   need_init()
   local d = S.gamestate.player_objects[S.dummy_id]
   if d then
      d.counter = d.counter or {}
      d.counter.is_counterattacking = flag and true or false
   end
end

-- Mirror our recording state (reference numbering, see stubs/recording.lua).
function host.set_recording_state(state)
   need_init()
   S.recording.set_state(state)
end

---------------------------------------------------------------- frame driver

-- Savestate load / match change. Mirrors the parts of reference on_load_state (3rd_training.lua:160-214) the defense
-- needs: reset_player_objects + gamestate_read (:160-162), inputs.clear_input_history (:187), dummy_control.reset (:195).
-- Attack data / frame advantage / training state / hud are not part of the closure. prediction's private
-- next_animation cache is not reset by the reference either.
function host.reset()
   need_init()
   S.sandbox.sync()
   S.gamestate.reset_player_objects()
   S.gamestate.gamestate_read()
   S.inputs.clear_input_history()
   S.dummy_control.reset()
   S.inputs.previous_input = nil
   S.tools.Pools.small:free_all()
   S.tools.Pools.big:free_all()
   S.clear_requested = false
end

-- Pre-parry neutral detection. In the reference (dummy_control.lua:612-624) the same block calls
-- inputs.clear_input_sequence(dummy) and sets dummy.blocking.is_pre_parrying = true and
-- dummy.blocking.pre_parry_frame = gamestate.frame_number. update_blocking resets is_pre_parrying to false on every
-- call (:258), and nothing else writes these two fields, so "both set for the current frame" means the clear happened
-- this frame. The counter-attack clears (:1190, :1226) set neither field and are not detected.
-- Sets the request flag; it is cleared by consume_clear_request, reset and the start of update_before.
function host.check_clear_request()
   need_init()
   local dummy = S.gamestate.player_objects[S.dummy_id]
   local b = dummy and dummy.blocking
   if b and b.is_pre_parrying == true and b.pre_parry_frame == S.gamestate.frame_number then
      S.clear_requested = true
   end
   return S.clear_requested
end

-- Returns true exactly once after an update_before in which the private dummy took the pre-parry neutral step, then
-- resets to false. The caller decides whether to clear OUR pending input sequence (the reference clear only touches
-- the private player object).
function host.consume_clear_request()
   need_init()
   local r = S.clear_requested
   S.clear_requested = false
   return r
end

-- Per-frame, before our own input processing finishes. Mirrors reference before_frame up to update_blocking:
-- gamestate_read, inputs.update_input, prediction.update_before, dummy_control.update_blocking.
-- input_table is mutated only by the reference code. previous_final_input is last frame's final input (may be nil).
function host.update_before(input_table, dummy_id, previous_final_input)
   need_init()
   S.sandbox.sync()
   S.clear_requested = false
   S.dummy_id = dummy_id or S.dummy_id
   S.inputs.input = input_table
   S.inputs.previous_input = previous_final_input

   S.gamestate.gamestate_read()
   S.inputs.update_input(input_table, S.gamestate.player_objects)

   if S.fd.is_loaded and S.gamestate.is_in_match then
      local dummy = S.gamestate.player_objects[S.dummy_id]
      -- Every boundary (match start, load state, character change) leaves the previous input nil, so on that first
      -- frame prediction indexed nil when a character was blocking or in a parry animation (tools.lua:796). An
      -- empty table means no key was held. S.inputs.previous_input stays nil on purpose, inputs.lua treats nil as
      -- "no history".
      S.prediction.update_before(previous_final_input or {}, dummy)
      S.dummy_control.update_blocking(input_table, dummy, S.blocking_options)
      host.check_clear_request()
   end
end

-- Per-frame, after our final input is decided (reference :353-373): input_info, prediction.update_after, Pools free.
function host.update_after(final_input)
   need_init()
   S.sandbox.sync()
   if S.fd.is_loaded and S.gamestate.is_in_match then
      S.inputs.update_input_info(final_input, S.gamestate.player_objects)
      S.prediction.update_after(final_input, S.gamestate.player_objects[S.dummy_id])
   end
   S.inputs.previous_input = final_input
   S.tools.Pools.small:free_all()
   S.tools.Pools.big:free_all()
end

---------------------------------------------------------------- motion observer (decision log mode 3)

-- Reads the values of the motion trace DIRECTLY from game memory, in the frame it is called, with the offsets the
-- reference gamestate uses (gamestate.lua read_game_object / read_player_vars). It calls no function of the private
-- gamestate and changes nothing in it, it only reads the constant bases of the two player objects. Every field is a
-- fresh read or nil. sample.fresh is true only when EVERY field was read in this call. Returns nil when the host is
-- not initialised (no state, no player bases, no modules).
-- Attacker = the player that is not dummy_id.
function host.observe_motion(dummy_id)
   if not S then return nil end
   local ok, ma, gd = pcall(function()
      return S.sandbox.require("src.control.memory_addresses"), S.sandbox.require("src.data.game_data")
   end)
   if not ok or type(ma) ~= "table" or type(gd) ~= "table" then return nil end
   local objs = S.gamestate and S.gamestate.player_objects
   if type(objs) ~= "table" or type(objs[1]) ~= "table" or type(objs[2]) ~= "table" then return nil end
   local b1, b2 = objs[1].base, objs[2].base
   if type(b1) ~= "number" or type(b2) ~= "number" then return nil end
   local mem = (S.globals or _G).memory
   if type(mem) ~= "table" then return nil end
   local did = (dummy_id == 1 or dummy_id == 2) and dummy_id or S.dummy_id
   if did ~= 1 and did ~= 2 then did = 2 end
   local aid = 3 - did
   local bases = { [1] = b1, [2] = b2 }
   local off = ma.offsets or {}

   local function rd(fname, addr)
      if type(addr) ~= "number" then return nil end
      local fn = mem[fname]
      local okr, v = pcall(fn, addr)
      if okr and type(v) == "number" then return v end
      return nil
   end
   local function at(base, name)
      local o = off[name]
      if type(o) ~= "number" then return nil end
      return base + o
   end
   local function comp(base, c, m)
      local cv = rd("readwordsigned", at(base, c))
      local mv = rd("readbyte", at(base, m))
      if cv and mv then return cv + mv / 256 end
      return nil
   end
   local function addr_of(id, name)
      local p = ma.players and ma.players[id]
      return p and p[name] or nil
   end

   local s = {}
   s.f = rd("readdword", ma.global and ma.global.frame_number)
   local function chars(id)
      local cid = rd("readword", at(bases[id], "char_id"))
      return cid and gd.characters and gd.characters[cid + 1] or nil
   end
   s.atk, s.def = chars(aid), chars(did)
   local ab = bases[aid]
   local anim = rd("readword", ab + 0x202)
   s.anim = anim and string.format("%04x", anim) or nil
   local fid = rd("readword", at(ab, "frame_id"))
   local cd = rd("readbyte", at(ab, "frame_countdown"))
   local b205 = rd("readbyte", ab + 0x205)
   local atype = rd("readbyte", addr_of(aid, "action_type"))
   local acount = "00"
   if atype == 3 or atype == 4 or atype == 5 then
      local c = rd("readbyte", addr_of(aid, "action_count"))
      acount = c and string.format("%02x", c) or nil
   end
   if fid and cd and b205 and atype and acount then
      s.afh = string.format("%04x%02x%02x%s", fid, cd, b205, acount)
   end
   s.fz_a = rd("readbyte", addr_of(aid, "remaining_freeze_frames"))
   s.fz_d = rd("readbyte", addr_of(did, "remaining_freeze_frames"))
   for _, who in ipairs({ { "a", aid }, { "d", did } }) do
      local k, id = who[1], who[2]
      local base = bases[id]
      s[k .. "_px"] = comp(base, "pos_x_char", "pos_x_mantissa")
      s[k .. "_py"] = comp(base, "pos_y_char", "pos_y_mantissa")
      s[k .. "_vx"] = comp(base, "velocity_x_char", "velocity_x_mantissa")
      s[k .. "_vy"] = comp(base, "velocity_y_char", "velocity_y_mantissa")
      s[k .. "_ax"] = comp(base, "acceleration_x_char", "acceleration_x_mantissa")
      s[k .. "_ay"] = comp(base, "acceleration_y_char", "acceleration_y_mantissa")
      s[k .. "_fl"] = rd("readbytesigned", at(base, "flip_x"))
      s[k .. "_st"] = rd("readbyte", addr_of(id, "standing_state"))
   end
   local fresh = true
   for _, key in ipairs({ "f", "atk", "def", "anim", "afh", "fz_a", "fz_d" }) do
      if s[key] == nil then fresh = false end
   end
   for _, k in ipairs({ "a", "d" }) do
      for _, m in ipairs({ "px", "py", "vx", "vy", "ax", "ay", "fl", "st" }) do
         if s[k .. "_" .. m] == nil then fresh = false end
      end
   end
   s.fresh = fresh
   return s
end

---------------------------------------------------------------- read-only observer (decision log)

-- Copies plain scalars out of the private gamestate for the decision log (src/effie/effie_log.lua). Never keeps or
-- changes a live object. Only meaningful in a frame in which update_before completed, the caller tracks that. Returns
-- nil when the dummy or its opponent object is missing.
function host.observe()
   need_init()
   local gs = S.gamestate
   local d = gs.player_objects[S.dummy_id]
   local a = d and d.other
   if not d or not a then return nil end
   local fdd = S.fd.frame_data
   local function has_fd(char, anim)
      local c = fdd and fdd[char]
      return (c ~= nil and c[anim] ~= nil) and true or false
   end
   local function scalar(v)
      local t = type(v)
      if t == "number" or t == "string" or t == "boolean" then return v end
      return nil
   end
   local function parry(p)
      if type(p) ~= "table" then return nil, nil end
      return scalar(p.validity_time), scalar(p.cooldown_time)
   end
   local b = d.blocking
   local o = {
      frame = scalar(gs.frame_number),
      in_match = gs.is_in_match and true or false,
      a_char = scalar(a.char_str), a_anim = scalar(a.animation), a_af = scalar(a.animation_frame),
      a_afh = scalar(a.animation_frame_hash), a_atk = a.is_attacking and true or false,
      a_ext = a.is_attacking_ext and true or false,
      a_fd = has_fd(a.char_str, a.animation),
      d_char = scalar(d.char_str),
      a_frz = scalar(a.remaining_freeze_frames), d_frz = scalar(d.remaining_freeze_frames),
      pre = type(b) == "table" and b.is_pre_parrying and true or false,
      bhc = type(b) == "table" and scalar(b.blocked_hit_count) or nil,
      lpi = type(b) == "table" and scalar(b.last_parry_index) or nil,
      e_block = d.has_just_blocked and true or false,
      e_hit = d.has_just_been_hit and true or false,
      e_parry = d.has_just_parried and true or false,
      prj = {},
   }
   local ax, dx, ay, dy = scalar(a.pos_x), scalar(d.pos_x), scalar(a.pos_y), scalar(d.pos_y)
   if ax and dx then o.dx = math.abs(ax - dx) end
   if ay and dy then o.dy = math.abs(ay - dy) end
   o.pf_v, o.pf_c = parry(d.parry_forward)
   o.pd_v, o.pd_c = parry(d.parry_down)
   o.pa_v, o.pa_c = parry(d.parry_air)
   o.pn_v, o.pn_c = parry(d.parry_antiair)
   -- Projectiles: all keys are collected and sorted BEFORE the sample is cut, so the sample is stable. Keys of
   -- projectiles that exist but are not in the sample are listed in prj_keys (up to 256) so the log can tell
   -- "omitted" from "gone". Owner and position are the literal string unknown when the object does not have them.
   local pfd = fdd and fdd["projectiles"]
   local all = {}
   for key, proj in pairs(gs.projectiles or {}) do
      if type(proj) == "table" then
         local px, py = scalar(proj.pos_x), scalar(proj.pos_y)
         all[#all + 1] = {
            key = tostring(key), id = scalar(proj.id), ptype = scalar(proj.projectile_type),
            pstart = scalar(proj.projectile_start_type), owner = scalar(proj.emitter_id) or "unknown",
            x = px ~= nil and px or "unknown", y = py ~= nil and py or "unknown",
            fd = (pfd ~= nil and pfd[proj.projectile_type] ~= nil) and true or false,
         }
      end
   end
   table.sort(all, function(x, y) return x.key < y.key end)
   o.prj_keys = {}
   for i, e in ipairs(all) do
      if i > 256 then o.prj_keys_truncated = true; break end
      o.prj_keys[i] = e.key
   end
   for i, e in ipairs(all) do
      if i > 16 then break end
      o.prj[i] = e
   end
   if #all > 16 then o.prj_omitted = #all - 16 end
   return o
end

return host
