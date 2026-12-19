-- Auto Combat: copying settings from another character, on this server or another. Which settings files in the
-- folder are another character's (from the file names alone), and the merge of the chosen parts of that character's
-- settings into this one's. Pure: the script (init.lua) reads the folder and loads the file.
local M = {}

M.MAX_CHARACTERS = 200 -- the most names the list offers
M.MAX_DEPTH = 16       -- how deep a copied table may go (the settings go four levels deep)

-- The parts that can be copied, in the window's order: the settings keys each covers, whether it is ticked at first,
-- and whether it belongs to a class (spells, abilities and items are worth copying only between the same class).
-- The mode and the style are never copied.
M.PARTS = {
  { key = "targeting", label = "Targeting", keys = { "targeting" }, default = true },
  { key = "hunter", label = "Hunter", keys = { "hunter" }, default = true },
  { key = "assist", label = "Assist", keys = { "assist" }, default = true },
  { key = "rest", label = "Rest", keys = { "rest" }, default = true },
  { key = "general", label = "General", keys = { "general" }, default = true },
  { key = "rows", label = "Spells, abilities and items", keys = { "spells", "abilities", "items" }, default = false,
    class = true },
}

-- A settings file's server and character: "<server>_<name>.lua", both cleaned as init.lua's clean does. A character's
-- name is letters, digits and dashes only, so it is what follows the last underscore; the server is what comes
-- before it. Anything else (another extension, a path, a space) is no settings file.
function M.parse(file)
  if type(file) ~= "string" then return nil end
  local server, name = file:match("^([%w_%-]+)_([%w%-]+)%.lua$")
  if not server or server:match("^_*$") then return nil end
  return server, name
end

local function before(a, b)
  local la, lb = a.name:lower(), b.name:lower()
  if la ~= lb then return la < lb end
  local sa, sb = a.server:lower(), b.server:lower()
  if sa ~= sb then return sa < sb end
  return a.file < b.file
end

-- The other characters with settings, on any server: { file, name, server, label } sorted by name and then server, at
-- most MAX_CHARACTERS of them. `files` are the folder's file names; `mine` is this character's own file name (left
-- out). Names are compared exactly: on a file system that tells case apart, two names that differ only in case are
-- two files.
function M.characters(files, mine)
  if type(files) ~= "table" then return {} end
  local found, seen = {}, {}
  for i = 1, #files do
    local file = files[i]
    local server, name = M.parse(file)
    if server and file ~= mine and not seen[file] then
      seen[file] = true
      found[#found + 1] = { file = file, name = name, server = server,
        label = name .. " (" .. server:gsub("_", " ") .. ")" }
    end
  end
  table.sort(found, before)
  local out = {}
  for i = 1, math.min(#found, M.MAX_CHARACTERS) do out[i] = found[i] end
  return out
end

-- The entry for the file `file` on a list from M.characters, or nil: only a listed file is ever read.
function M.entry(list, file)
  if type(list) ~= "table" or type(file) ~= "string" then return nil end
  for i = 1, #list do
    if type(list[i]) == "table" and list[i].file == file then return list[i] end
  end
  return nil
end

-- Whether the string `value` is on the list of strings `list` (a part key on the window's choice).
function M.listed(list, value)
  if type(list) ~= "table" or type(value) ~= "string" then return false end
  for i = 1, #list do
    if list[i] == value then return true end
  end
  return false
end

-- A copy of a value that shares no table with it, at most MAX_DEPTH deep (deeper tables are left out).
local function deep_copy(v, depth)
  if type(v) ~= "table" then return v end
  if depth > M.MAX_DEPTH then return nil end
  local out = {}
  for k, x in pairs(v) do out[k] = deep_copy(x, depth + 1) end
  return out
end

-- Copies the chosen parts (a list of M.PARTS keys; others are ignored) of `from` into `into`, each as its own copy;
-- everything else in `into` (the mode and the style among it) stays. Both are repaired settings (settings.repair).
-- Returns the labels of the parts copied, in M.PARTS order.
function M.copy(into, from, chosen)
  local copied = {}
  if type(into) ~= "table" or type(from) ~= "table" then return copied end
  for _, part in ipairs(M.PARTS) do
    if M.listed(chosen, part.key) then
      for _, key in ipairs(part.keys) do into[key] = deep_copy(from[key], 1) end
      copied[#copied + 1] = part.label
    end
  end
  return copied
end

return M
