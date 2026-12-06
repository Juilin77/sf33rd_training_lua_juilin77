-- Part of the effie3rd defense port. Parts ported from effie3rd's 3rd_training_lua (GPLv3).
-- Private module loader for the copied reference core under src/effie/ref/. It gives the copied modules:
--   * their own `require` with its own `loaded` cache (package.loaded and _G are never touched),
--   * a private global environment (setfenv). Reads fall back to an explicit whitelist of host globals only;
--     assignments to undeclared globals stay in the private environment and are recorded in global_writes.
-- Reads of names that are neither private nor whitelisted return nil and are recorded in unknown_reads.
-- Lua 5.1 only.

local M = {}

-- Host globals a private module may see. `memory`, `emu`, `input`, `joypad`, `copytable` are supplied by the
-- emulator (or by the offline test) and are re-read from the host table on every sandbox.sync().
local WHITELIST = {
   "memory", "bit", "emu", "input", "joypad", "copytable", "print", "string", "table", "math", "os", "io",
   "debug", "pairs", "ipairs", "type", "tostring", "tonumber", "select", "next", "pcall", "xpcall", "error",
   "assert", "unpack", "collectgarbage", "setmetatable", "getmetatable", "rawget", "rawset", "rawequal",
   "loadstring",
}

-- Reference module name -> stub file name (relative to the stubs directory).
local STUBS = {
   ["src.settings"] = "settings.lua",
   ["src.control.recording"] = "recording.lua",
   ["src.debug"] = "debug.lua",
}

local function join(root, rel)
   if root == nil or root == "" then return rel end
   local last = root:sub(-1)
   if last == "/" or last == "\\" then return root .. rel end
   return root .. "/" .. rel
end

-- opts.root: repository root, with or without trailing slash. Default "" = relative to the current directory.
-- opts.globals: table the whitelist is read from (default: the global table of the caller of M.new).
-- opts.on_log: optional function(string) for loader messages.
function M.new(opts)
   opts = opts or {}
   local host = opts.globals or _G
   local root = opts.root or ""
   local ref_dir = join(root, "src/effie/ref/")
   local stubs_dir = join(root, "src/effie/stubs/")

   local sandbox = {
      loaded = {},        -- private module cache
      load_order = {},    -- names in load order, for reports
      global_writes = {}, -- name -> count of assignments to undeclared globals inside private modules
      unknown_reads = {}, -- name -> count of reads of non-whitelisted, non-private globals that resolved to nil
      ref_dir = ref_dir,
      stubs_dir = stubs_dir,
   }

   local whitelisted = {}
   for _, name in ipairs(WHITELIST) do whitelisted[name] = true end

   -- Fast path table: copies of the whitelisted host values (kept fresh by sync()).
   local visible = {}
   setmetatable(visible, {
      __index = function(_, k)
         if whitelisted[k] then return host[k] end -- whitelisted but currently nil on the host
         if type(k) == "string" then
            sandbox.unknown_reads[k] = (sandbox.unknown_reads[k] or 0) + 1
         end
         return nil
      end,
   })

   local env = {}
   setmetatable(env, {
      __index = visible,
      __newindex = function(t, k, v)
         if type(k) == "string" then
            sandbox.global_writes[k] = (sandbox.global_writes[k] or 0) + 1
         end
         rawset(t, k, v) -- private env only, never _G
      end,
   })
   sandbox.env = env

   local function sync()
      for name in pairs(whitelisted) do
         visible[name] = host[name]
      end
      visible.require = sandbox.require
      visible.debug = host.debug
   end
   sandbox.sync = sync

   local function load_file(path, name)
      local chunk, err = loadfile(path)
      if not chunk then
         error("effie_env: cannot load module '" .. tostring(name) .. "' from " .. path .. ": " .. tostring(err), 0)
      end
      setfenv(chunk, env)
      return chunk
   end

   function sandbox.require(name)
      local cached = sandbox.loaded[name]
      if cached == false then error("effie_env: require cycle while loading '" .. tostring(name) .. "'", 0) end
      if cached ~= nil then return cached end
      if name == "debug" then
         -- dkjson uses require"debug" for the standard library table
         return host.debug
      end
      if name == "string" or name == "math" or name == "table" then
         -- the reference MessagePack module requires the standard libraries by name
         return host[name]
      end
      if name == "jit" then
         -- optional, MessagePack probes it with pcall(require, "jit")
         local ok, j = pcall(require, "jit")
         if ok then return j end
         error("effie_env: module 'jit' is not available", 0)
      end
      local path
      if STUBS[name] then
         path = stubs_dir .. STUBS[name]
      elseif type(name) == "string" and name:sub(1, 4) == "src." then
         path = ref_dir .. name:gsub("%.", "/") .. ".lua"
      else
         error("effie_env: module '" .. tostring(name) .. "' is not available in the private sandbox", 0)
      end
      local chunk = load_file(path, name)
      -- Mark as loading to turn accidental cycles into a visible error instead of a stack overflow.
      sandbox.loaded[name] = false
      local ok, result = pcall(chunk, name)
      if not ok then
         sandbox.loaded[name] = nil
         error(result, 0)
      end
      if result == nil then result = true end
      sandbox.loaded[name] = result
      sandbox.load_order[#sandbox.load_order + 1] = name
      if opts.on_log then opts.on_log("loaded " .. name .. " from " .. path) end
      return result
   end

   sync()
   return sandbox
end

return M
