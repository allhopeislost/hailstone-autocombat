-- Auto Combat: profiles. A character's settings file holds several named sets of settings (each a whole settings
-- table: every page), one of them in use. Pure: init.lua reads and writes the file and hands in how settings are
-- made and repaired.
--
-- The file: { profile_format = 1, active = "<name>", order = { names }, profiles = { [name] = settings } }. A file
-- from before profiles (a plain settings table) becomes the one profile DEFAULT.
local M = {}

M.FORMAT = 1
M.DEFAULT = "Default"
M.MAX = 20       -- profiles per character
M.NAME_MAX = 32  -- characters in a name
M.LISTS = { "spells", "abilities", "items" }
M.PARTS = { "settings", "spells", "abilities", "items" } -- what a new profile can copy; settings = all but the lists

local function copy(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = copy(x) end
  return out
end
M.copy = copy

local function is_list(k)
  for _, l in ipairs(M.LISTS) do if l == k then return true end end
  return false
end

-- The store from what the file held (nil, a plain settings table, or the profile format). repair(t): a whole
-- settings table from t (lib/settings repair).
function M.load(t, repair)
  local store = { active = nil, order = {}, profiles = {} }
  if type(t) == "table" and type(t.profiles) == "table" then
    local seen = {}
    local function add(name)
      if type(name) ~= "string" or seen[name:lower()] or #store.order >= M.MAX then return end
      if M.valid_name({ order = {} }, name) ~= name then return end -- a name the window could not show or keep
      if type(t.profiles[name]) ~= "table" then return end
      seen[name:lower()] = true
      store.order[#store.order + 1] = name
      store.profiles[name] = repair(t.profiles[name])
    end
    for _, name in ipairs(type(t.order) == "table" and t.order or {}) do add(name) end
    local rest = {}
    for name in pairs(t.profiles) do if type(name) == "string" then rest[#rest + 1] = name end end
    table.sort(rest)
    for _, name in ipairs(rest) do add(name) end
    if store.profiles[t.active] then store.active = t.active end
  end
  if #store.order == 0 then
    store.order[1] = M.DEFAULT
    store.profiles[M.DEFAULT] = repair(type(t) == "table" and t.profiles == nil and t or nil)
  end
  store.active = store.active or store.order[1]
  return store
end

-- What goes in the file.
function M.save(store)
  return { profile_format = M.FORMAT, active = store.active, order = store.order, profiles = store.profiles }
end

-- The settings in use.
function M.current(store) return store.profiles[store.active] end

-- A name a profile can take: trimmed, not empty, not too long, not taken (except by `except`, a rename of itself).
-- Returns the name, or nil and why not.
function M.valid_name(store, name, except)
  name = type(name) == "string" and name:gsub("^%s+", ""):gsub("%s+$", "") or ""
  if name == "" then return nil, "Give it a name." end
  if #name > M.NAME_MAX then return nil, "At most " .. M.NAME_MAX .. " characters." end
  if name:find("[%c]") then return nil, "No control characters." end
  if name:find("##", 1, true) then return nil, "No ## in a name." end
  for _, n in ipairs(store.order) do
    if n:lower() == name:lower() and n ~= except then return nil, "There is a profile with that name." end
  end
  return name
end

-- Copy the parts (names from PARTS; a set) of settings `from` into settings `to`, in place.
function M.copy_parts(to, from, parts)
  for k, v in pairs(from) do
    if is_list(k) then
      if parts[k] then to[k] = copy(v) end
    elseif parts.settings and k ~= "version" then
      to[k] = copy(v)
    end
  end
  return to
end

-- A new profile `name` and switch to it: the defaults, or with `from` (a profile's name) its parts copied. defaults():
-- a fresh settings table. Returns true, or nil and why not.
function M.create(store, name, from, parts, defaults, repair)
  if #store.order >= M.MAX then return nil, "At most " .. M.MAX .. " profiles." end
  local ok, why = M.valid_name(store, name)
  if not ok then return nil, why end
  local s = defaults()
  if from ~= nil then
    local src = store.profiles[from]
    if not src then return nil, "There is no profile " .. tostring(from) .. "." end
    M.copy_parts(s, src, parts or {})
  end
  store.profiles[ok] = repair(s)
  store.order[#store.order + 1] = ok
  store.active = ok
  return true
end

function M.select(store, name)
  if not store.profiles[name] then return nil, "There is no profile " .. tostring(name) .. "." end
  store.active = name
  return true
end

function M.rename(store, old, new)
  if not store.profiles[old] then return nil, "There is no profile " .. tostring(old) .. "." end
  local ok, why = M.valid_name(store, new, old)
  if not ok then return nil, why end
  if ok == old then return true end
  store.profiles[ok], store.profiles[old] = store.profiles[old], nil
  for i, n in ipairs(store.order) do if n == old then store.order[i] = ok end end
  if store.active == old then store.active = ok end
  return true
end

-- Delete a profile; not the last one. When it was in use, the one before it (or after, for the first) takes over.
function M.delete(store, name)
  if not store.profiles[name] then return nil, "There is no profile " .. tostring(name) .. "." end
  if #store.order <= 1 then return nil, "The last profile cannot be deleted." end
  local at
  for i, n in ipairs(store.order) do if n == name then at = i end end
  table.remove(store.order, at)
  store.profiles[name] = nil
  if store.active == name then store.active = store.order[math.max(1, at - 1)] end
  return true
end

return M
