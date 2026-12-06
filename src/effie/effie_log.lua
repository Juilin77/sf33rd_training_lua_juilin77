-- Effie defense decision log (Issue #60, log only). Not part of the reference copy.
-- Observes the dummy defense and writes saved/effie_decision_log.txt (mode 1) or saved/effie_input_trace.txt (mode 2).
-- It never changes an input, never calls effie_ctl.fail and never raises into the defense: every entry point runs in its
-- own pcall and an error only switches the logger off and shows a short on-screen text. Lua 5.1 only, no goto.
-- Everything it needs from the outside is injected through opts (see M.new), so it can be tested offline.
-- Mode 0 is cheap, not free: each hook does a mode lookup and returns, no collection and no file I/O.
--
-- Counting rule (main log only): `accepted` counts every line that entered the buffer, headers and the summary lines
-- that were written included, plus lines refused for being larger than the byte bound (those are accepted AND dropped).
-- `dropped` counts lines removed by overflow or refused, `written` counts lines whose write returned success (summary
-- lines included), `pending_lost` counts lines still buffered when the logger stopped (cap, failure). With an empty
-- buffer: accepted = dropped + written + pending_lost. After a failed write or close the persisted bytes are unknown.
-- Trace lines have their own counters (trace_lost).

local Motion = require("src/effie/effie_motion_log")

local M = {}
M.__index = M

local DEFAULTS = {
   ring_lines = 600,          -- buffered lines
   ring_bytes = 262144,       -- buffered text
   line_max = 512,            -- one line, longer lines are cut with a marker
   flush_min_ticks = 120,     -- minimum log ticks (frames with effie_ctl.after) between two flushes, all triggers
   flush_lines = 200,         -- lines per flush, the summary line included
   flush_bytes = 32768,       -- bytes per flush, the summary line included
   cap = 2097152,             -- file size cap, an existing file counts
   reserve = 256,             -- always kept free below the cap
   pre_roll = 8,
   win_before = 15,
   win_after = 5,
   quiet = 6,                 -- frames without attack before a sequence ends
   change_limit = 30,         -- animation change lines per change_window GAME frames
   change_window = 60,
   max_pending = 4,           -- pending event windows
   max_seqs = 16,
   max_proj = 16,
   trace_ring = 600,
   trace_export_at = 500,
   log_name = "effie_decision_log.txt",
   trace_name = "effie_input_trace.txt",
   motion_name = "effie_motion_trace.txt",
   motion = nil,              -- overrides for the motion trace writer (tests)
}

local CUT_MARK = " <cut>"
local WATCH = { ["gouki:a8b8"] = true }

local function V(v)
   if v == nil then return "-" end
   if v == true then return "1" end
   if v == false then return "0" end
   return tostring(v)
end

local function sorted_keys(s)
   local t = {}
   for k in pairs(s) do t[#t + 1] = k end
   table.sort(t)
   return t
end

-- copies the dummy keys (prefix stripped) of an input table, values as booleans
local function snap_input(input, prefix)
   local s = {}
   local plen = #prefix
   for k, v in pairs(input) do
      if type(k) == "string" and k:sub(1, plen) == prefix then
         s[k:sub(plen + 1)] = v and true or false
      end
   end
   return s
end

-- the same string is hashed in mode 1 and mode 2: sorted keys, key=1 or key=0, joined with ;
local function hash_text(s)
   local keys = sorted_keys(s)
   local p = {}
   for i, k in ipairs(keys) do p[i] = k .. "=" .. (s[k] and "1" or "0") end
   return table.concat(p, ";")
end

local function pressed_list(s)
   local keys = sorted_keys(s)
   local p = {}
   for _, k in ipairs(keys) do if s[k] then p[#p + 1] = k end end
   if #p == 0 then return "-" end
   return table.concat(p, "+")
end

local function diff_text(a, b)
   if not a or not b then return "-" end
   local seen, p = {}, {}
   local keys = {}
   for k in pairs(a) do seen[k] = true; keys[#keys + 1] = k end
   for k in pairs(b) do if not seen[k] then keys[#keys + 1] = k end end
   table.sort(keys)
   for _, k in ipairs(keys) do
      local x, y = a[k] and true or false, b[k] and true or false
      if x ~= y then p[#p + 1] = k .. (y and "+" or "-") end
   end
   if #p == 0 then return "none" end
   return table.concat(p, ",")
end

-- opts:
--   io_open(path, mode)  default io.open
--   saved_path           directory prefix of the output files, default "saved/"
--   hash(str)            default global string_hash (src/tools.lua)
--   frame_number()       game frame for frames without observation
--   in_match()           true while a match is running
--   dummy_prefix()       input key prefix of the dummy, e.g. "P2 "
--   observe()            host.observe, returns a table of scalars or nil
--   observe_motion()     host.observe_motion (mode 3), direct memory reads, returns a table or nil
--   settings()           returns blocking_style, blocking_mode, red_parry_hit_count
--   show(text)           short on-screen text
--   cfg                  overrides of DEFAULTS (tests)
function M.new(opts)
   local self = setmetatable({}, M)
   local cfg = {}
   for k, v in pairs(DEFAULTS) do cfg[k] = v end
   for k, v in pairs(opts.cfg or {}) do cfg[k] = v end
   self.cfg = cfg
   self.io_open = opts.io_open or io.open
   local dir = opts.saved_path or "saved/"
   self.log_path = dir .. cfg.log_name
   self.trace_path = dir .. cfg.trace_name
   self.hash = opts.hash or string_hash
   self.frame_fn = opts.frame_number or function() return 0 end
   self.in_match_fn = opts.in_match or function() return true end
   self.prefix_fn = opts.dummy_prefix or function() return "P2 " end
   self.observe_fn = opts.observe
   self.motion_observe_fn = opts.observe_motion
   self.motion_path = dir .. cfg.motion_name
   self.settings_fn = opts.settings or function() return nil, nil, nil end
   self.show_fn = opts.show
   self.mode = 0
   self.dead_mode = nil
   self.run = 0
   self.tick = 0
   self.cur = nil
   -- every summary line has the same length (fixed width numbers, fixed cap field)
   self.sum_len = #self:summary_line("flush", 0, 0, 0, 0, 0, 0, 0, 0, 0)
   self.trace_marker_len = #string.format("T trace_truncated=%09d why=cap", 0) + 1
   self:reset_run()
   return self
end

function M:reset_run()
   self.buf = { items = {}, owners = {}, head = 1, count = 0, bytes = 0 }
   self.accepted, self.dropped, self.written, self.lost = 0, 0, 0, 0
   self.suppressed = 0
   self.win_lost = 0
   self.partial_unknown = false
   self.recs = {}
   self.seqs = {}
   self.seq_n = 0
   self.win_n = 0
   self.pending = {}
   self.prev_anim = nil
   self.need_baseline = true
   self.last_state = "sent"
   self.last_atk_char, self.last_atk_anim = nil, nil
   self.change_window_start = nil
   self.change_count = 0
   self.last_flush_tick = self.tick
   self.last_trace_tick = self.tick
   self.trace = {}
   self.trace_dropped = 0
   self.trace_lost = 0
   self.trace_full = false
   self.trace_header = true
   self.out_of_match = false
   self.motion = nil
end

function M:say(text)
   if self.show_fn then pcall(self.show_fn, text) end
end

function M:stats()
   return {
      mode = self.mode, dead_mode = self.dead_mode, accepted = self.accepted, dropped = self.dropped,
      written = self.written, pending_lost = self.lost, suppressed = self.suppressed, buffered = self.buf.count,
      buffered_bytes = self.buf.bytes, partial_unknown = self.partial_unknown, persisted_unknown = self.partial_unknown,
      run = self.run, trace_pending = #self.trace, trace_dropped = self.trace_dropped, trace_lost = self.trace_lost,
      trace_full = self.trace_full, win_lost = self.win_lost, motion = self.motion and self.motion:stats() or nil,
   }
end

---------------------------------------------------------------- buffer

function M:cut(line)
   local max = self.cfg.line_max
   if #line > max then
      return line:sub(1, max - #CUT_MARK) .. CUT_MARK
   end
   return line
end

-- Owners tie a buffered line to the frame record and/or the event window it belongs to, so that losing the line can be
-- reported: owner.rec (frame line), owner.win (a line of that window), owner.ewin (the E line of that window).
function M:win_hit(w)
   if w.e_gone or w.patched then return end
   local buf = self.buf
   local line = w.e_key and buf.items[w.e_key]
   if line then
      local new = line:gsub("truncated=0", "truncated=1 why=overflow", 1)
      buf.bytes = buf.bytes + (#new - #line)
      buf.items[w.e_key] = new
      w.patched = true
   end
end

function M:on_drop(owner)
   if not owner then return end
   local rec = owner.rec
   if rec then
      rec.lost = true
      for _, w in ipairs(rec.wins or {}) do self:win_hit(w) end
   end
   if owner.win then self:win_hit(owner.win) end
   if owner.ewin and not owner.ewin.e_gone then
      owner.ewin.e_gone = true
      self.win_lost = self.win_lost + 1
   end
end

-- removes the oldest buffered line (caller counts it)
function M:pop_oldest()
   local buf = self.buf
   local k = buf.head
   local old = buf.items[k]
   local owner = buf.owners[k]
   buf.items[k] = nil
   buf.owners[k] = nil
   buf.head = k + 1
   buf.count = buf.count - 1
   buf.bytes = buf.bytes - (#old + 1)
   return owner
end

function M:make_room(n_lines, n_bytes)
   local cfg, buf = self.cfg, self.buf
   while buf.count > 0 and (buf.count + n_lines > cfg.ring_lines or buf.bytes + n_bytes > cfg.ring_bytes) do
      local owner = self:pop_oldest()
      self.dropped = self.dropped + 1
      self:on_drop(owner)
   end
end

function M:push(line, owner)
   local cfg, buf = self.cfg, self.buf
   line = self:cut(line)
   local need = #line + 1
   self.accepted = self.accepted + 1
   if need > cfg.ring_bytes then
      self.dropped = self.dropped + 1
      self:on_drop(owner)
      return false
   end
   self:make_room(1, need)
   local k = buf.head + buf.count
   buf.items[k] = line
   buf.owners[k] = owner
   buf.count = buf.count + 1
   buf.bytes = buf.bytes + need
   return true
end

function M:clear_buffer()
   self.lost = self.lost + self.buf.count
   self.buf = { items = {}, owners = {}, head = 1, count = 0, bytes = 0 }
end

---------------------------------------------------------------- file output

function M:with_file(path, build)
   local f = self.io_open(path, "ab")
   if not f then return false, "open" end
   local size = f:seek("end")
   if type(size) ~= "number" then
      pcall(f.close, f)
      return false, "seek"
   end
   local okb, text = pcall(build, size)
   if not okb then
      pcall(f.close, f)
      error(text, 0)
   end
   local wok = true
   if text then wok = f:write(text) end
   local cok = f:close()
   if not wok then
      self.partial_unknown = true
      return false, "write"
   end
   if not cok then
      self.partial_unknown = true
      return false, "close"
   end
   return true
end

function M:summary_line(kind, tick, acc, drop, wr, pend, lost, supp, wlost, capflag)
   return string.format("# %s run=%03d tick=%010d accepted=%09d dropped_until_summary=%09d written=%09d pending=%09d pending_lost=%09d suppressed=%09d win_lost=%09d cap=%d",
      kind, self.run or 0, tick, acc, drop, wr, pend, lost, supp, wlost, capflag)
end

-- Switches the logger off without writing (failure and cap paths). The mode that was requested stays dead until the
-- setting changes. Pending event windows that were never completed are counted in win_lost.
function M:go_dead()
   if self.motion then self.motion:abort() end
   self.win_lost = self.win_lost + #self.pending
   self:clear_buffer()
   self.dead_mode = self.requested_mode or self.mode
   self.mode = 0
   self.recs, self.seqs, self.pending = {}, {}, {}
end

-- Writes a batch of at most flush_lines lines and flush_bytes bytes, the summary line included in both, and never past
-- cap - reserve. final=true writes the final summary when the buffer is empty afterwards. Returns true when the buffer
-- still holds lines.
function M:flush(final)
   local cfg, buf = self.cfg, self.buf
   self.last_flush_tick = self.tick
   local sum_cost = self.sum_len + 1
   local taken, capped, full = 0, false, false
   local wrote = false
   local ok, why = self:with_file(self.log_path, function(size)
      local room = cfg.cap - cfg.reserve - size
      if room < sum_cost then
         full = true
         return nil
      end
      local parts, nbytes = {}, 0
      local maxlines = cfg.flush_lines - 1
      while taken < buf.count and taken < maxlines do
         local line = buf.items[buf.head + taken]
         local need = #line + 1
         if nbytes + need + sum_cost > cfg.flush_bytes then break end
         if nbytes + need + sum_cost > room then
            capped = true
            break
         end
         parts[#parts + 1] = line
         nbytes = nbytes + need
         taken = taken + 1
      end
      local remaining = buf.count - taken
      if taken == 0 and not final and not capped then return nil end
      local kind = ((final and remaining == 0) or capped) and "final" or "flush"
      local lost_after = self.lost + (capped and remaining or 0)
      local wl = self.win_lost + (capped and #self.pending or 0)
      local sum = self:summary_line(kind, self.tick, self.accepted + 1, self.dropped, self.written + taken + 1, remaining,
                                    lost_after, self.suppressed, wl, capped and 1 or 0)
      wrote = true
      local text = table.concat(parts, "\n")
      if #parts > 0 then text = text .. "\n" end
      return text .. sum .. "\n"
   end)
   if not ok then error("decision log " .. tostring(why) .. " failed", 0) end
   if full then
      self:say("Defense log full, delete saved/" .. cfg.log_name)
      self:go_dead()
      return false
   end
   for _ = 1, taken do self:pop_oldest() end
   if wrote then
      self.accepted = self.accepted + 1
      self.written = self.written + taken + 1
   end
   if capped then
      self:say("Defense log cap reached, log off")
      self:go_dead()
      return false
   end
   return buf.count > 0
end

-- Writes everything that is buffered, then the final summary.
function M:drain()
   for _ = 1, 100000 do
      local more = self:flush(true)
      if not more then return end
      if self.mode == 0 then return end
   end
end

-- Trace export. Bounded by the file cap on its own: when the trace file is full only the trace stops, the main log
-- keeps its own state. Entries that do not fit are counted in trace_lost and a marker line says how many.
function M:export_trace()
   local cfg = self.cfg
   self.last_trace_tick = self.tick
   if self.trace_full then
      self.trace = {}
      self.trace_dropped = 0
      return
   end
   local n = #self.trace
   if n == 0 and self.trace_dropped == 0 and not self.trace_header then return end
   local unwritten, header_done = 0, false
   local full_now = false
   local ok, why = self:with_file(self.trace_path, function(size)
      local room = (cfg.trace_cap or cfg.cap) - cfg.reserve - size
      local marker = self.trace_marker_len
      if room < marker then
         full_now = true
         unwritten = n
         return nil
      end
      local p, bytes = {}, 0
      local cands = {}
      if self.trace_header then
         cands[#cands + 1] = { text = string.format("T# run=%d mode=%d hash=djb2 of sorted dummy keys key=1|0 joined by semicolon, fl=ok|skipped|not_sent|failed", self.run, self.mode), header = true }
      end
      if self.trace_dropped > 0 then
         cands[#cands + 1] = { text = "T trace_truncated=" .. self.trace_dropped }
      end
      for i = 1, n do
         local e = self.trace[i]
         cands[#cands + 1] = { text = string.format("T run=%d f=%s h=%.0f fl=%s", e.run, V(e.frame), e.hash, e.fl), entry = true }
      end
      local stopped_at
      for i, c in ipairs(cands) do
         local need = #c.text + 1
         local last = (i == #cands)
         if bytes + need + (last and 0 or marker) > room then
            stopped_at = i
            break
         end
         p[#p + 1] = c.text
         bytes = bytes + need
         if c.header then header_done = true end
      end
      if stopped_at then
         full_now = true
         for i = stopped_at, #cands do
            if cands[i].entry then unwritten = unwritten + 1 end
         end
         p[#p + 1] = string.format("T trace_truncated=%09d why=cap", unwritten)
      end
      if #p == 0 then return nil end
      return table.concat(p, "\n") .. "\n"
   end)
   if not ok then error("input trace " .. tostring(why) .. " failed", 0) end
   if header_done then self.trace_header = false end
   self.trace = {}
   self.trace_dropped = 0
   if full_now then
      self.trace_full = true
      self.trace_lost = self.trace_lost + unwritten
      self:say("Input trace full, trace stopped")
   end
end

---------------------------------------------------------------- lifecycle

function M:start(mode)
   self.run = self.run + 1
   self:reset_run()
   self.mode = mode
   if mode == 3 then
      self.motion = Motion.new({ io_open = self.io_open, path = self.motion_path, cfg = self.cfg.motion, show = self.show_fn, run = self.run })
      self.motion:start(self.frame_fn())
      if self.motion.dead then self:motion_dead() end
      return
   end
   if mode == 1 then
      local f = self.frame_fn()
      local h = {
         string.format("# effie decision log v1 run=%d mode=1 frame=%s", self.run, V(f)),
         "# lines: S frame in a sequence or window, W reference to a frame line written earlier, A animation change, E result event (written after its window lines), Q sequence open or close, K defense state change. n is the log tick, f the game frame",
         "# This is a record of what could be observed. Not recorded because it cannot be observed: predicted delta, predicted hit type, chosen block or parry type, decision reasons.",
         "# fd=0 only says there is no fd.frame_data entry for that character and animation id. It does not prove why the dummy did not defend. An empty net diff does not prove Effie did nothing, a write of an unchanged value leaves no diff.",
         "# net = dummy input keys changed across update_before, fin = dummy keys held at the joypad.set boundary, fh = hash of the full final dummy input (same hash as effie_input_trace.txt).",
         "# seq_candidate is a temporal association with an open sequence, not a cause. atkf = is_attacking, ext = is_attacking_ext (can stay set during target combos). gs=stale means update_before did not complete for this frame.",
         "# Animation change lines are limited to 30 per 60 game frames, except ids without frame data and a small watch list. E truncated=1 why=... means the window is incomplete, lines=N is the number of S and W lines of the window. omitted=N on a frame line means N projectiles were left out of the sample.",
         "# counts: accepted = lines that entered the buffer (summaries when written), dropped_until_summary = removed by overflow or oversize, written = write returned success, pending_lost = still buffered when the logger stopped, win_lost = windows lost whole. Persisted bytes are unknown after a failed write.",
      }
      for _, line in ipairs(h) do self:push(line) end
      self:flush(false)
   end
end

-- Normal stop (mode change or script close). Completes pending windows as truncated and writes the rest.
function M:stop()
   if self.mode == 0 then return end
   for _, w in ipairs(self.pending) do self:complete_window(w, "stop") end
   self.pending = {}
   self.seqs = {}
   if self.mode == 1 then self:drain() end
   if self.mode == 3 then
      if self.motion then self.motion:close() end
      self.mode = 0
   end
   if self.mode ~= 0 then
      self:export_trace()
      self.mode = 0
   end
end

-- the motion trace writer stopped itself (write failure or cap): the logger goes off, the text was shown by the writer
function M:motion_dead()
   self.dead_mode = self.requested_mode or 3
   self.mode = 0
end

function M:fail(err)
   self.last_error = tostring(err)
   self:go_dead()
   self:say("Defense log error, log off")
end

-- Matches the requested mode (0, 1, 2). Returns the active mode.
function M:sync(mode)
   if mode ~= 1 and mode ~= 2 and mode ~= 3 then mode = 0 end
   self.requested_mode = mode
   if self.dead_mode ~= nil then
      if self.dead_mode == mode then return 0 end
      self.dead_mode = nil
   end
   if mode == self.mode then return mode end
   if self.mode ~= 0 then self:stop() end
   if mode ~= 0 then self:start(mode) end
   return self.mode
end

function M:guard(fn, a, b, c)
   local ok, err = pcall(fn, self, a, b, c)
   if not ok then pcall(self.fail, self, err) end
   return ok
end

---------------------------------------------------------------- per-frame hooks

-- start of effie_ctl.run: forget the previous invocation (freshness flag)
function M:begin_frame(mode)
   if mode == 0 and self.mode == 0 then self.dead_mode = nil; return end
   self.cur = nil
end

-- just before host.update_before
function M:before_update(input, mode)
   if mode == 0 and self.mode == 0 then self.dead_mode = nil; return end
   self:guard(function(s)
      if s:sync(mode) == 0 then return end
      s.cur = { before = snap_input(input, s.prefix_fn()) }
   end)
end

-- right after host.update_before returned: the private gamestate is valid for this frame
function M:after_update(input, mode)
   if mode == 0 and self.mode == 0 then self.dead_mode = nil; return end
   self:guard(function(s)
      if s.mode ~= 1 or not s.cur then return end
      s.cur.after = snap_input(input, s.prefix_fn())
      local o = s.observe_fn and s.observe_fn() or nil
      s.cur.obs = o
      s.cur.fresh = o ~= nil
   end)
end

-- effie_ctl.after, before its early returns. state is "sent", "not_sent", "skipped" or "failed".
function M:final(input, state, mode)
   if mode == 0 and self.mode == 0 then self.dead_mode = nil; return end
   self:guard(function(s)
      if s:sync(mode) == 0 then return end
      s:do_final(input, state)
   end)
end

function M:do_final(input, state)
   local cfg = self.cfg
   self.tick = self.tick + 1
   local cur = self.cur
   self.cur = nil
   if self.mode == 3 then
      -- motion trace: every frame, also when Effie skipped, failed or the call site was skipped. No input is touched.
      local inm = self.in_match_fn() and true or false
      local sample = nil
      if inm and self.motion_observe_fn then sample = self.motion_observe_fn() end
      self.motion:frame(inm, sample)
      if self.motion.dead then self:motion_dead() end
      return
   end
   if not self.in_match_fn() then
      if not self.out_of_match then self:leave_match() end
      return
   end
   if self.out_of_match then
      self.out_of_match = false
      self.need_baseline = true
   end
   local prefix = self.prefix_fn()
   local fin = input and snap_input(input, prefix) or {}
   local fh = self.hash(hash_text(fin))
   -- input trace (modes 1 and 2)
   local fl = (state == "sent") and "ok" or state
   local frame = (cur and cur.obs and cur.obs.frame) or self.frame_fn()
   if self.trace_full then
      self.trace_lost = self.trace_lost + 1
   else
      if #self.trace >= cfg.trace_ring then
         table.remove(self.trace, 1)
         self.trace_dropped = self.trace_dropped + 1
      end
      self.trace[#self.trace + 1] = { run = self.run, frame = frame, hash = fh, fl = fl }
   end
   if self.mode == 1 then self:process(cur, state, fin, fh, frame) end
   if self.mode ~= 0 then
      if self.mode == 1 and self.buf.count > 0 and self.tick - self.last_flush_tick >= cfg.flush_min_ticks then
         self:flush(false)
      end
      if self.mode ~= 0 and (#self.trace >= cfg.trace_export_at or (#self.trace > 0 and self.tick - self.last_trace_tick >= cfg.flush_min_ticks)) then
         self:export_trace()
      end
   end
end

function M:leave_match()
   self.out_of_match = true
   for _, w in ipairs(self.pending) do self:complete_window(w, "match_end") end
   self.pending = {}
   for i = #self.seqs, 1, -1 do self:seq_close(self.seqs[i], nil, "match_end") end
   self.recs = {}
   self.prev_anim = nil
end

---------------------------------------------------------------- line formats

function M:atk_text(r)
   local o = r and r.fresh and r.o
   if o then return "atk=" .. V(o.a_char) .. " anim=" .. V(o.a_anim) end
   return "atk=" .. V(self.last_atk_char) .. " anim=" .. V(self.last_atk_anim)
end

function M:frame_line(r, tag, extra)
   local p = { tag, "f=" .. V(r.frame), "n=" .. r.n, "run=" .. self.run, "st=" .. r.state, "gs=" .. (r.fresh and "ok" or "stale") }
   if extra then p[#p + 1] = extra end
   local o = r.o
   if r.fresh and o then
      p[#p + 1] = "atk=" .. V(o.a_char)
      p[#p + 1] = "anim=" .. V(o.a_anim)
      p[#p + 1] = "af=" .. V(o.a_af)
      p[#p + 1] = "afh=" .. V(o.a_afh)
      p[#p + 1] = "fd=" .. V(o.a_fd)
      p[#p + 1] = "atkf=" .. V(o.a_atk)
      p[#p + 1] = "ext=" .. V(o.a_ext)
      p[#p + 1] = "dmy=" .. V(o.d_char)
      p[#p + 1] = "dx=" .. V(o.dx)
      p[#p + 1] = "dy=" .. V(o.dy)
      p[#p + 1] = "frz=" .. V(o.a_frz) .. "/" .. V(o.d_frz)
      p[#p + 1] = "pf=" .. V(o.pf_v) .. "/" .. V(o.pf_c)
      p[#p + 1] = "pd=" .. V(o.pd_v) .. "/" .. V(o.pd_c)
      p[#p + 1] = "pa=" .. V(o.pa_v) .. "/" .. V(o.pa_c)
      p[#p + 1] = "pn=" .. V(o.pn_v) .. "/" .. V(o.pn_c)
      p[#p + 1] = "pre=" .. V(o.pre)
      p[#p + 1] = "bhc=" .. V(o.bhc)
      p[#p + 1] = "lpi=" .. V(o.lpi)
      if o.prj and #o.prj > 0 then
         local q = {}
         for i, pr in ipairs(o.prj) do
            if i > 4 then break end
            q[#q + 1] = V(pr.key) .. ":" .. V(pr.ptype) .. ":" .. V(pr.fd) .. ":o" .. V(pr.owner) .. ":x" .. V(pr.x) .. ":y" .. V(pr.y)
         end
         p[#p + 1] = "prj=" .. table.concat(q, ",")
      end
      if o.prj_omitted and o.prj_omitted > 0 then p[#p + 1] = "omitted=" .. o.prj_omitted end
   else
      p[#p + 1] = self:atk_text(r)
   end
   p[#p + 1] = "sty=" .. V(r.sty) .. " mode=" .. V(r.smode) .. " rp=" .. V(r.rp)
   p[#p + 1] = "net=" .. r.net
   p[#p + 1] = "fin=" .. r.fin
   p[#p + 1] = string.format("fh=%.0f", r.fh)
   return table.concat(p, " ")
end

-- writes the frame line of a record once. A record whose line was lost by overflow is only re-written by a window.
function M:emit(r, tag, extra)
   if r.written then return end
   r.written = true
   r.lost = false
   r.kind = tag
   self:push(self:frame_line(r, tag, extra), { rec = r })
end

function M:seq_ids()
   if #self.seqs == 0 then return nil end
   local q = {}
   for i, s in ipairs(self.seqs) do q[i] = tostring(s.id) end
   return "seq=" .. table.concat(q, ",")
end

function M:seq_open(r, src, info)
   if #self.seqs >= self.cfg.max_seqs then return nil end
   self.seq_n = self.seq_n + 1
   local s = { id = self.seq_n, src = src, last_active = r.n, info = info }
   self.seqs[#self.seqs + 1] = s
   self:push(string.format("Q f=%s n=%d run=%d seq=%d src=%s ev=open %s%s", V(r.frame), r.n, self.run, s.id, src, self:atk_text(r), info and (" " .. info) or ""))
   -- pre-roll: earlier frames that were not written yet
   local first = #self.recs - self.cfg.pre_roll
   for i = math.max(1, first), #self.recs - 1 do
      self:emit(self.recs[i], "S", "seq=" .. s.id .. " pre=1")
   end
   return s
end

function M:seq_close(s, r, why)
   for i, x in ipairs(self.seqs) do
      if x == s then table.remove(self.seqs, i); break end
   end
   self:push(string.format("Q f=%s n=%s run=%d seq=%d src=%s ev=close why=%s %s", V(r and r.frame or self.frame_fn()), V(r and r.n or self.tick), self.run, s.id, s.src, why or "end", self:atk_text(r)))
end

---------------------------------------------------------------- event windows

-- Writes ONE complete block: a line for every frame of the window (full line, or a W reference when the frame line
-- was written earlier and is still there, or a full line again with dup=1 when the earlier line was lost), then the E
-- line. The E line is decided here: truncated=1 why=<reason> when the window could not be completed. A loss after this
-- point patches the E line while it is still buffered (win_hit), or counts the window in win_lost.
function M:complete_window(w, reason)
   if w.done then return end
   w.done = true
   local cands, bytes = {}, 0
   for _, r in ipairs(w.rec_list) do
      local c
      if r.written and not r.lost then
         c = { line = self:cut(string.format("W f=%s n=%d run=%d win=%d ref=%s", V(r.frame), r.n, self.run, w.id, V(r.kind))),
               owner = { win = w }, ref = r }
      else
         local extra = "win=" .. w.id .. (r.lost and " dup=1" or "")
         c = { line = self:cut(self:frame_line(r, "S", extra)), owner = { rec = r, win = w }, rec = r }
      end
      cands[#cands + 1] = c
      bytes = bytes + #c.line + 1
   end
   local k = #cands
   local truncated, why = (reason ~= nil), reason
   local E = self:cut(string.format("E f=%s n=%d run=%d win=%d ev=%s %s truncated=%d%s lines=%d %s", V(w.frame), w.n, self.run,
                      w.id, w.ev, w.assoc, truncated and 1 or 0, why and (" why=" .. why) or "", k, w.atk))
   local cfg = self.cfg
   if k + 1 > cfg.ring_lines or bytes + #E + 1 > cfg.ring_bytes then
      -- the whole block cannot be held: only the E line, explicitly truncated
      cands, k, bytes = {}, 0, 0
      E = self:cut(string.format("E f=%s n=%d run=%d win=%d ev=%s %s truncated=1 why=buffer lines=0 omitted=%d %s", V(w.frame), w.n, self.run,
                   w.id, w.ev, w.assoc, #w.rec_list, w.atk))
   end
   -- Making room can evict a frame line that a W line of this window points to. Recheck after every eviction round and
   -- turn such W lines into full lines again (dup=1), so no W line ever points to a frame that is no longer buffered.
   local again = true
   while again do
      again = false
      self:make_room(k + 1, bytes + #E + 1)
      for _, c in ipairs(cands) do
         if c.ref and c.ref.lost then
            local r = c.ref
            bytes = bytes - (#c.line + 1)
            c.line = self:cut(self:frame_line(r, "S", "win=" .. w.id .. " dup=1"))
            c.owner = { rec = r, win = w }
            c.rec, c.ref = r, nil
            bytes = bytes + #c.line + 1
            again = true
         end
      end
   end
   if bytes + #E + 1 > cfg.ring_bytes then
      -- the converted block no longer fits: only the E line, explicitly truncated
      cands, k, bytes = {}, 0, 0
      E = self:cut(string.format("E f=%s n=%d run=%d win=%d ev=%s %s truncated=1 why=buffer lines=0 omitted=%d %s", V(w.frame), w.n, self.run,
                   w.id, w.ev, w.assoc, #w.rec_list, w.atk))
   end
   for _, c in ipairs(cands) do
      if c.rec then
         c.rec.written = true
         c.rec.lost = false
         c.rec.kind = "S"
      else
         c.ref.wins = c.ref.wins or {}
         c.ref.wins[#c.ref.wins + 1] = w
      end
      self:push(c.line, c.owner)
   end
   w.e_key = self.buf.head + self.buf.count
   self:push(E, { ewin = w })
   w.rec_list = {}
end

function M:process(cur, state, fin, fh, frame)
   local cfg = self.cfg
   cur = cur or {}
   local sty, smode, rp = self.settings_fn()
   local r = {
      n = self.tick, frame = frame, state = state, fresh = cur.fresh and true or false, o = cur.obs,
      net = diff_text(cur.before, cur.after), fin = pressed_list(fin), fh = fh, sty = sty, smode = smode, rp = rp,
   }
   local o = r.fresh and r.o or nil
   -- state changes
   if state ~= self.last_state then
      self:push(string.format("K f=%s n=%d run=%d st=%s prev=%s %s", V(frame), r.n, self.run, state, self.last_state, self:atk_text(r)))
      self.last_state = state
      if state ~= "sent" then self.need_baseline = true end
   end
   if not r.fresh then self.need_baseline = true end
   self.recs[#self.recs + 1] = r
   while #self.recs > cfg.win_before + 1 do table.remove(self.recs, 1) end
   -- pending windows: a frame without a completed update truncates them
   for i = #self.pending, 1, -1 do
      local w = self.pending[i]
      w.rec_list[#w.rec_list + 1] = r
      if not r.fresh or state ~= "sent" then
         table.remove(self.pending, i)
         self:complete_window(w, "update_skipped")
      else
         w.remaining = w.remaining - 1
         if w.remaining <= 0 then
            table.remove(self.pending, i)
            self:complete_window(w, nil)
         end
      end
   end
   if not o then
      if #self.seqs > 0 then self:emit(r, "S", self:seq_ids()) end
      return
   end
   self.last_atk_char, self.last_atk_anim = o.a_char, o.a_anim
   -- animation change
   local key = V(o.a_char) .. ":" .. V(o.a_anim)
   local changed = false
   if self.need_baseline then
      self.need_baseline = false
      self.prev_anim = key
      self:emit(r, "A", "base=1")
   elseif key ~= self.prev_anim then
      changed = true
      local exempt = (not o.a_fd) or WATCH[key]
      local allow = exempt
      if not allow then
         -- rate limit on GAME frame numbers: change_limit lines per change_window game frames
         local fr = type(r.frame) == "number" and r.frame or r.n
         local st = self.change_window_start
         if not st or fr < st or fr - st >= cfg.change_window then
            self.change_window_start = fr
            self.change_count = 0
         end
         if self.change_count < cfg.change_limit then
            self.change_count = self.change_count + 1
            allow = true
         end
      end
      if allow then
         local first = #self.recs - cfg.pre_roll
         for i = math.max(1, first), #self.recs - 1 do
            self:emit(self.recs[i], "A", "pre=1")
         end
         self:emit(r, "A", "chg=" .. V(self.prev_anim) .. ">" .. key)
      else
         self.suppressed = self.suppressed + 1
      end
      self.prev_anim = key
   end
   -- attacker sequence
   local active = o.a_atk or o.a_ext or (changed and o.a_fd)
   local aseq
   for _, s in ipairs(self.seqs) do if s.src == "A" then aseq = s end end
   if active then
      if not aseq then aseq = self:seq_open(r, "A", nil) end
      if aseq then aseq.last_active = r.n end
   elseif aseq and r.n - aseq.last_active >= cfg.quiet then
      self:seq_close(aseq, r, "quiet")
   end
   -- projectile sequences (lifetime by table key). A projectile that exists but is not in the sample is not gone.
   local present = {}
   if o.prj_keys then
      for _, k in ipairs(o.prj_keys) do present["P" .. V(k)] = true end
   end
   if o.prj then
      for i, pr in ipairs(o.prj) do
         if i > cfg.max_proj then break end
         local src = "P" .. V(pr.key)
         present[src] = true
         local ps
         for _, s in ipairs(self.seqs) do if s.src == src then ps = s end end
         if ps and (ps.pid ~= pr.id or ps.pstart ~= pr.pstart) then
            self:seq_close(ps, r, "reuse")
            ps = nil
         end
         if not ps then
            ps = self:seq_open(r, src, "ptype=" .. V(pr.ptype) .. " pid=" .. V(pr.id) .. " pstart=" .. V(pr.pstart) .. " fd=" .. V(pr.fd)
                               .. " owner=" .. V(pr.owner) .. " x=" .. V(pr.x) .. " y=" .. V(pr.y))
            if ps then ps.pid, ps.pstart, ps.ptype = pr.id, pr.pstart, pr.ptype end
         elseif ps.ptype ~= pr.ptype then
            self:push(string.format("Q f=%s n=%d run=%d seq=%d src=%s ev=type_change from=%s to=%s", V(r.frame), r.n, self.run, ps.id, src, V(ps.ptype), V(pr.ptype)))
            ps.ptype = pr.ptype
         end
      end
   end
   if not o.prj_keys_truncated then
      for i = #self.seqs, 1, -1 do
         local s = self.seqs[i]
         if s.src ~= "A" and not present[s.src] then self:seq_close(s, r, "gone") end
      end
   end
   if #self.seqs > 0 then self:emit(r, "S", self:seq_ids()) end
   -- result events
   local evs = {}
   if o.e_block then evs[#evs + 1] = "blocked" end
   if o.e_hit then evs[#evs + 1] = "hit" end
   if o.e_parry then evs[#evs + 1] = "parried" end
   if #evs > 0 then
      local assoc = "seq=unknown"
      if #self.seqs == 1 then assoc = "seq_candidate=" .. self.seqs[1].id end
      self.win_n = self.win_n + 1
      local w = { id = self.win_n, n = r.n, frame = r.frame, ev = table.concat(evs, "+"), assoc = assoc,
                  atk = self:atk_text(r), remaining = cfg.win_after, rec_list = {} }
      local first = #self.recs - cfg.win_before
      for i = math.max(1, first), #self.recs do w.rec_list[#w.rec_list + 1] = self.recs[i] end
      if #self.pending >= cfg.max_pending then
         self:complete_window(w, "too_many_windows")
      else
         self.pending[#self.pending + 1] = w
      end
   end
end

return M
