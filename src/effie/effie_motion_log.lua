-- Effie motion trace writer (decision log mode 3, log only). Not part of the reference copy.
-- One fixed format M line per game frame while a match runs, written to saved/effie_motion_trace.txt with its own
-- ring buffer, flush, cap and counters. The values come from host.observe_motion (direct memory reads), they are raw
-- reads and not the reference recorder's fitted output. Lua 5.1 only, no goto, plain ASCII.
--
-- Line states and counters (every accepted line ends in exactly one terminal state):
--   accepted    every line that entered the buffer: header lines, M lines, summary lines and the final marker
--   written     the batch holding the line was written AND its file was closed successfully
--   unconfirmed the write returned success but the close failed (persisted bytes unknown)
--   write_lost  the open or the write failed, or the line was never attempted after a failure
--   dropped     removed from the ring because it was full
--   cap_lost    could not be appended because of the cap or its reserve
--   pending     still in the buffer (non-zero only while running, zero after close)
-- accepted = written + unconfirmed + write_lost + dropped + cap_lost + pending
-- A summary line (kind sum, or final for the last batch and for a cap marker) is accepted when it is built. It counts
-- itself: its own accepted and pending are included (marker_counts_itself=1), its batch is still pending. When the
-- record is a cap marker, the lines that cannot be appended are classified cap_lost BEFORE it is built, so it states
-- the true cap_lost, and f1 / f2 / lost_frames already include the effect of its own batch. f1 and f2 are the first
-- and the last game frame of the data lines written, in chronological WRITE order (not min and max, a backward
-- reset must not change them). lost_frames counts the data lines that were discarded (dropped, cap_lost, write_lost).

local M = {}
M.__index = M

local DEFAULTS = {
   ring_lines = 1200,
   ring_bytes = 262144,
   flush_frames = 120,
   flush_lines = 400,       -- lines per flush, the summary line included
   flush_bytes = 131072,    -- bytes per flush, the summary line included
   cap = 4194304,
   reserve = 512,           -- kept free below the cap for the final marker
}

local TEXT_FULL = "Motion trace full, delete saved/effie_motion_trace.txt"
local TEXT_FAIL = "Motion trace write failed"

local KEYS = { "px", "py", "vx", "vy", "ax", "ay", "fl", "st" }

-- one function for every number: integers as integers, others %.4f, abs above 1e6 is the text big, nil is unknown
function M.num(v)
   if type(v) ~= "number" or v ~= v then return "unknown" end
   if v > 1e6 then return "big" end
   if v < -1e6 then return "-big" end
   if v == math.floor(v) then return string.format("%d", v) end
   return string.format("%.4f", v)
end

function M.txt(v)
   if type(v) ~= "string" or v == "" then return "unknown" end
   v = v:gsub("[^%w_%.%-]", "?")
   return v:sub(1, 16)
end

local num, txt = M.num, M.txt

-- opts: io_open, path, cfg (overrides), show(text), run
function M.new(opts)
   local self = setmetatable({}, M)
   local cfg = {}
   for k, v in pairs(DEFAULTS) do cfg[k] = v end
   for k, v in pairs(opts.cfg or {}) do cfg[k] = v end
   self.cfg = cfg
   self.io_open = opts.io_open or io.open
   self.path = opts.path or "saved/effie_motion_trace.txt"
   self.show_fn = opts.show
   self.run = opts.run or 1
   self.buf = { items = {}, frames = {}, head = 1, count = 0, bytes = 0 }
   self.accepted, self.written, self.unconfirmed, self.write_lost, self.dropped, self.cap_lost = 0, 0, 0, 0, 0, 0
   self.nonfresh, self.gaps, self.resets, self.skipped_uninit = 0, 0, 0, 0
   self.f1, self.f2 = nil, nil
   self.lost_frames = 0
   self.batch_no = 0
   self.frames = 0
   self.last_flush = 0
   self.prev = nil
   self.off = false
   self.dead = false
   self.sum_len = #self:summary_text("sum", 0, 0, nil, nil, 0)
   return self
end

function M:say(text)
   if self.show_fn then pcall(self.show_fn, text) end
end

function M:stats()
   return {
      accepted = self.accepted, written = self.written, unconfirmed = self.unconfirmed, write_lost = self.write_lost,
      dropped = self.dropped, cap_lost = self.cap_lost, pending = self.buf.count, nonfresh = self.nonfresh,
      gaps = self.gaps, resets = self.resets, skipped_uninit = self.skipped_uninit, f1 = self.f1, f2 = self.f2, lost_frames = self.lost_frames,
      off = self.off, dead = self.dead, batches = self.batch_no,
   }
end

-- accepted = written + unconfirmed + write_lost + dropped + cap_lost + pending
function M:identity_ok()
   local s = self:stats()
   return s.accepted == s.written + s.unconfirmed + s.write_lost + s.dropped + s.cap_lost + s.pending
end

---------------------------------------------------------------- buffer

function M:push(line, frame)
   local cfg, buf = self.cfg, self.buf
   local need = #line + 1
   self.accepted = self.accepted + 1
   if need > cfg.ring_bytes then
      self.dropped = self.dropped + 1
      if frame then self.lost_frames = self.lost_frames + 1 end
      return false
   end
   while buf.count > 0 and (buf.count >= cfg.ring_lines or buf.bytes + need > cfg.ring_bytes) do
      local k = buf.head
      buf.bytes = buf.bytes - (#buf.items[k] + 1)
      if buf.frames[k] then self.lost_frames = self.lost_frames + 1 end
      buf.items[k] = nil
      buf.frames[k] = nil
      buf.head = k + 1
      buf.count = buf.count - 1
      self.dropped = self.dropped + 1
   end
   local k = buf.head + buf.count
   buf.items[k] = line
   buf.frames[k] = frame
   buf.count = buf.count + 1
   buf.bytes = buf.bytes + need
   return true
end

function M:clear_buffer()
   self.buf = { items = {}, frames = {}, head = 1, count = 0, bytes = 0 }
end

-- classifies everything still buffered and empties the buffer
function M:classify_rest(kind)
   self[kind] = self[kind] + self.buf.count
   for k = self.buf.head, self.buf.head + self.buf.count - 1 do
      if self.buf.frames[k] then self.lost_frames = self.lost_frames + 1 end
   end
   self:clear_buffer()
end

---------------------------------------------------------------- output

-- every summary and marker line has the same length: fixed width numbers
function M:summary_text(kind, as_of, pending, f1, f2, lost_frames)
   return string.format("# %-5s run=%03d as_of=%06d f1=%010d f2=%010d lost_frames=%09d accepted=%09d written=%09d unconfirmed=%09d write_lost=%09d dropped=%09d cap_lost=%09d pending=%09d nonfresh=%09d gaps=%09d resets=%09d skipped_uninit=%09d marker_counts_itself=1 cap=0",
      kind, self.run, as_of, f1 or 0, f2 or 0, lost_frames or 0, self.accepted, self.written, self.unconfirmed, self.write_lost,
      self.dropped, self.cap_lost, pending, self.nonfresh, self.gaps, self.resets, self.skipped_uninit)
end

function M:die(text)
   self.dead = true
   self.off = true
   self:say(text)
end

local function try(fn, ...)
   local ok, a = pcall(fn, ...)
   if ok then return a end
   return nil
end

-- One batch: open, write, close. Returns true when lines remain in the buffer afterwards.
-- final=true writes the final marker (kind final) when the buffer is empty afterwards.
function M:flush(final)
   if self.off then return false end
   local cfg, buf = self.cfg, self.buf
   if buf.count == 0 and not final then return false end
   self.last_flush = self.frames
   local ok, f = pcall(self.io_open, self.path, "ab")
   if not ok or not f then
      self:classify_rest("write_lost")
      self:die(TEXT_FAIL)
      return false
   end
   local size = try(f.seek, f, "end")
   if type(size) ~= "number" then
      pcall(f.close, f)
      self:classify_rest("write_lost")
      self:die(TEXT_FAIL)
      return false
   end
   local room = cfg.cap - cfg.reserve - size
   if room < 0 then
      -- the file is already past cap - reserve: nothing is appended
      pcall(f.close, f)
      self:classify_rest("cap_lost")
      self:die(TEXT_FULL)
      return false
   end
   local sumcost = self.sum_len + 1
   local parts, nbytes, taken, frames_taken = {}, 0, 0, {}
   local capped = false
   while taken < buf.count and taken < cfg.flush_lines - 1 do
      local k = buf.head + taken
      local line = buf.items[k]
      local need = #line + 1
      if nbytes + need + sumcost > cfg.flush_bytes then break end
      if nbytes + need + sumcost > room then
         capped = true
         break
      end
      parts[#parts + 1] = line
      frames_taken[#frames_taken + 1] = buf.frames[k] or false
      nbytes = nbytes + need
      taken = taken + 1
   end
   if taken == 0 and buf.count > 0 and room < sumcost then capped = true end
   local remaining = buf.count - taken
   local kind = (capped or (final and remaining == 0)) and "final" or "sum"
   -- the batch lines leave the buffer now, they stay pending (counted in the record) until the write outcome is known
   for _ = 1, taken do
      local k = buf.head
      buf.bytes = buf.bytes - (#buf.items[k] + 1)
      buf.items[k] = nil
      buf.frames[k] = nil
      buf.head = k + 1
      buf.count = buf.count - 1
   end
   -- lines that cannot be appended are classified BEFORE the record is built, so it states the true cap_lost
   if capped then self:classify_rest("cap_lost") end
   -- f1 / f2 after this batch, in write order: first frame ever written, last data frame of this batch
   local nf1, nf2, batch_frames = self.f1, self.f2, 0
   for _, fr in ipairs(frames_taken) do
      if fr then
         batch_frames = batch_frames + 1
         if not nf1 then nf1 = fr end
         nf2 = fr
      end
   end
   -- the record is accepted now and counts itself (marker_counts_itself=1): its batch and itself are pending
   self.accepted = self.accepted + 1
   local sum = self:summary_text(kind, self.batch_no, taken + 1 + self.buf.count, nf1, nf2, self.lost_frames)
   if capped then sum = sum:gsub("cap=0$", "cap=1") end
   local text = table.concat(parts, "\n")
   if #parts > 0 then text = text .. "\n" end
   text = text .. sum .. "\n"
   local n = taken + 1
   local wok = try(f.write, f, text)
   if not wok then
      pcall(f.close, f)
      self.write_lost = self.write_lost + n
      self.lost_frames = self.lost_frames + batch_frames
      self:classify_rest("write_lost")
      self:die(TEXT_FAIL)
      return false
   end
   local cok = try(f.close, f)
   if not cok then
      self.unconfirmed = self.unconfirmed + n
      self:classify_rest("write_lost")
      self:die(TEXT_FAIL)
      return false
   end
   self.written = self.written + n
   self.f1, self.f2 = nf1, nf2
   self.batch_no = self.batch_no + 1
   if capped then
      self:die(TEXT_FULL)
      return false
   end
   return buf.count > 0
end

---------------------------------------------------------------- lifecycle

function M:start(game_frame)
   local h = {
      string.format("# effie motion trace v1 run=%d frame=%s", self.run, num(game_frame)),
      "# one M line per game frame while a match runs. Values are raw reads of game memory made in the same frame, not predictions and not the reference recorder's fitted output. src/effie/ref is untouched.",
      "# keys: f game frame, run, fresh (1 only when EVERY field was read in this frame, otherwise 0 and the unread fields are unknown), gap=n game frame difference after a gap, reset=1 repeated or backward frame number",
      "# atk and def character names from the character id read in this frame, anim animation id, afh frame id + countdown + byte 0x205 + action count (00 unless action type is 3, 4 or 5), frz freeze counters attacker/dummy (raw bytes)",
      "# a = attacker, d = dummy. px py position, vx vy velocity, ax ay acceleration (char word + mantissa byte / 256), fl flip_x, st standing_state. Numbers: integers as integers, others %.4f, abs above 1e6 is big, missing is unknown",
      "# a line with fresh=0, gap or reset must not be used to derive movement or landing across it. A frame with no initialised host writes no line and counts skipped_uninit in the summary.",
      "# counters: accepted = written + unconfirmed + write_lost + dropped + cap_lost + pending. written only after write AND close of the batch succeeded. The summary describes the counters as of the previous batch (as_of).",
   }
   for _, line in ipairs(h) do self:push(line, nil) end
   self:flush(false)
end

-- normal stop: drains the buffer, the last batch carries the final marker
function M:close()
   if self.off then return end
   for _ = 1, 100000 do
      if self.off then break end
      if not self:flush(true) then break end
   end
   self.off = true
end

-- the logger died for another reason: nothing is written, the buffer is accounted
function M:abort()
   if self.off then return end
   self:classify_rest("write_lost")
   self.off = true
end

-- One traced frame. in_match false: nothing is written. sample nil: no line, counted as skipped_uninit.
function M:frame(in_match, s)
   if self.off then return end
   self.frames = self.frames + 1
   local cfg = self.cfg
   if not in_match then
      self.prev = nil
   elseif s == nil then
      self.skipped_uninit = self.skipped_uninit + 1
   else
      local f = s.f
      local mark = ""
      if type(f) == "number" then
         if self.prev ~= nil then
            if f <= self.prev then
               mark = " reset=1"
               self.resets = self.resets + 1
            elseif f - self.prev > 1 then
               mark = " gap=" .. num(f - self.prev)
               self.gaps = self.gaps + 1
            end
         end
         self.prev = f
      end
      local fresh = s.fresh and true or false
      if not fresh then self.nonfresh = self.nonfresh + 1 end
      local p = {
         "M f=" .. num(f), "run=" .. self.run, "fresh=" .. (fresh and "1" or "0"),
      }
      if mark ~= "" then p[#p + 1] = mark:sub(2) end
      p[#p + 1] = "atk=" .. txt(s.atk)
      p[#p + 1] = "def=" .. txt(s.def)
      p[#p + 1] = "anim=" .. txt(s.anim)
      p[#p + 1] = "afh=" .. txt(s.afh)
      p[#p + 1] = "frz=" .. num(s.fz_a) .. "/" .. num(s.fz_d)
      for _, who in ipairs({ "a", "d" }) do
         for _, k in ipairs(KEYS) do
            p[#p + 1] = who .. k .. "=" .. num(s[who .. "_" .. k])
         end
      end
      self:push(table.concat(p, " "), type(f) == "number" and f or nil)
   end
   if self.buf.count > 0 and (self.frames - self.last_flush >= cfg.flush_frames
      or self.buf.count * 2 >= cfg.ring_lines or self.buf.bytes * 2 >= cfg.ring_bytes) then
      self:flush(false)
   end
end

return M
