-- Ported from effie3rd's 3rd_training_lua (GPLv3), src/loading.lua lines 106-113 (load_framedata_human_readable),
-- src/tools.lua lines 279-295 (read_object_from_json_file) and src/data/record_framedata.lua lines 5771-5775
-- (process_framedata_and_save: load human readable JSON, then patch_frame_data, then serialize).
-- Changes: the loader is a standalone module with an injected JSON module and an explicit directory, it returns
-- (data, errors) instead of printing, and the serialize step is not part of it. It never reads or writes any
-- global frame_data table.

local patch = require("src.effie.effie_patch_framedata")

local M = {}

local json = nil

-- Supply a dkjson-compatible module (decode(str) -> obj, pos, err). Required before loading.
function M.set_json(json_module)
   json = json_module
end

-- Same key order as the reference frame_data_keys: the 21 characters, then "projectiles".
function M.default_keys()
   local keys = {}
   for i, c in ipairs(patch.characters) do keys[i] = c end
   keys[#keys + 1] = "projectiles"
   return keys
end

local function read_file(path)
   local f, err = io.open(path, "rb")
   if not f then return nil, tostring(err) end
   local s = f:read("*a")
   f:close()
   return s
end

-- Loads <dir>/@<char>_framedata.json. Returns decoded table, or nil plus an error message.
function M.load_character(dir, char)
   if not json then return nil, "json module not set (call set_json first)" end
   local path = dir .. "/@" .. char .. "_framedata.json"
   local text, rerr = read_file(path)
   if not text then return nil, "cannot read " .. path .. ": " .. rerr end
   local ok, obj, _, derr = pcall(json.decode, text)
   if not ok then return nil, "json decode raised: " .. tostring(obj) end
   if derr then return nil, "json decode error: " .. tostring(derr) end
   if type(obj) ~= "table" then return nil, "json root is not an object" end
   return obj
end

-- Loads every key in `chars` (default: M.default_keys()) in order, then applies the verbatim reference patch once
-- over the whole dataset. Returns frame_data[char][anim] and a list of {char=, message=} load errors.
-- A character that fails to load is left out of the dataset (the reference would leave it nil as well).
function M.load_all(dir, chars)
   chars = chars or M.default_keys()
   local frame_data, errors = {}, {}
   for _, char in ipairs(chars) do
      local obj, err = M.load_character(dir, char)
      if obj then
         frame_data[char] = obj
      else
         errors[#errors + 1] = {char = char, message = err}
      end
   end
   local ok, perr = pcall(patch.patch, frame_data)
   if not ok then
      errors[#errors + 1] = {char = "(patch)", message = tostring(perr)}
   end
   return frame_data, errors
end

---------------------------------------------------------------- streaming msgpack loader
-- The reference ships data/sfiii3nr1/framedata/framedata.msgpack: a header record, then records
-- [4-byte little-endian length][msgpack {char=, id=, data=}], grouped into one contiguous run per key. We copy that
-- file verbatim and keep an offline index (tools/effie_msgpack_index.lua) key -> {offset, count, first_id}, so a
-- load seeks straight to the keys it needs. Records are decoded under a per-call time budget (the reference does the
-- same in src/loading.lua load_frame_data_async). Every record is validated, any mismatch is a load error and the
-- caller publishes nothing partial. data is a table, or a string for alias entries (e.g. gill parry_low -> "cf10").

local Stream = {}
Stream.__index = Stream

-- mp: message pack module (unpack). index: table from framedata_index.lua. keys: list of keys to read.
function M.new_stream(path, index, keys, mp)
   return setmetatable({
      path = path, index = index, keys = keys, mp = mp,
      ki = 1, remaining = 0, first = true, file = nil,
      data = {}, error = nil, done = false,
   }, Stream)
end

function Stream:close()
   if self.file then
      pcall(self.file.close, self.file)
      self.file = nil
   end
end

local function stream_fail(self, msg)
   self.error = msg
   self.done = true
   self:close()
   return true
end

local function read_record(self, key)
   local f = self.file
   local hdr = f:read(4)
   if not hdr or #hdr < 4 then return nil, "unexpected end of file" end
   local b1, b2, b3, b4 = hdr:byte(1, 4)
   local len = b1 + b2 * 256 + b3 * 65536 + b4 * 16777216
   if len <= 0 or len > 16777216 then return nil, "bad record length " .. tostring(len) end
   local packed = f:read(len)
   if not packed or #packed < len then return nil, "truncated record" end
   local ok, obj = pcall(self.mp.unpack, packed)
   if not ok then return nil, "msgpack decode failed: " .. tostring(obj) end
   if type(obj) ~= "table" or obj.char ~= key or type(obj.id) ~= "string"
      or (type(obj.data) ~= "table" and type(obj.data) ~= "string") then
      return nil, "record does not belong to '" .. key .. "' or has a bad shape (" .. type(obj) .. ", char="
         .. tostring(type(obj) == "table" and obj.char) .. ", id=" .. type(type(obj) == "table" and obj.id and obj.id)
         .. ", data=" .. type(type(obj) == "table" and obj.data and obj.data) .. ")"
   end
   return obj
end

-- Reads records until budget_seconds of os.clock time is spent (at least one record per call). Returns true when
-- finished (success, or failure with self.error set), false when more steps are needed.
function Stream:step(budget_seconds)
   if self.done then return true end
   local clock = os.clock
   local t0 = clock()
   if not self.file then
      local f, err = io.open(self.path, "rb")
      if not f then return stream_fail(self, "cannot open " .. tostring(self.path) .. ": " .. tostring(err)) end
      self.file = f
   end
   repeat
      if self.remaining == 0 then
         local key = self.keys[self.ki]
         if key == nil then
            self.done = true
            self:close()
            return true
         end
         local entry = self.index.chars[key]
         if not entry then return stream_fail(self, "key '" .. key .. "' is not in the index") end
         local pos, serr = self.file:seek("set", entry.offset)
         if pos ~= entry.offset then return stream_fail(self, "seek failed for '" .. key .. "': " .. tostring(serr)) end
         self.remaining = entry.count
         self.first = true
         self.data[key] = {}
      end
      local key = self.keys[self.ki]
      local entry = self.index.chars[key]
      local obj, err = read_record(self, key)
      if not obj then return stream_fail(self, key .. ": " .. tostring(err)) end
      if self.first then
         if obj.id ~= entry.first_id then
            return stream_fail(self, key .. ": first id " .. obj.id .. " does not match the index (" .. tostring(entry.first_id) .. ")")
         end
         self.first = false
      end
      if self.data[key][obj.id] ~= nil then return stream_fail(self, key .. ": duplicate id " .. obj.id) end
      self.data[key][obj.id] = obj.data
      self.remaining = self.remaining - 1
      if self.remaining == 0 then
         -- the run must end exactly where the index says, otherwise count (or the file) is wrong
         local at = self.file:seek("cur")
         if at ~= entry.end_offset then
            return stream_fail(self, key .. ": run ends at " .. tostring(at) .. ", index says " .. tostring(entry.end_offset))
         end
         self.ki = self.ki + 1
      end
   until clock() - t0 >= budget_seconds
   return false
end


return M
