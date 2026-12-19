local profiles = require('lib.character_copy')
local settings = require('lib.settings')

local function keys_of(parts)
  local out = {}
  for _, p in ipairs(parts) do out[#out + 1] = p.key end
  return out
end

local function default_keys()
  local out = {}
  for _, p in ipairs(profiles.PARTS) do
    if p.default then out[#out + 1] = p.key end
  end
  return out
end

-- Settings unlike the defaults in every part, as another character would have them.
local function other_settings()
  return settings.repair({
    mode = "hunter", style = "partial",
    targeting = { radius = 900, min_level = 30, ignore = { "a rat" }, whitelist = { qeynos = { "a beetle" } } },
    hunter = { style = "camp", leash = 250, camp = { x = 1, y = 2, z = 3, zone = "qeynos" } },
    assist = { who = "name", name = "Tank", engage_pct = 80 },
    rest = { sit_hp = 40, stop_hp = 20 },
    general = { attack = false, action_gap = 1.5 },
    spells = { { name = "Flame Lick", kind = "spell",
      conditions = { { who = "target", what = "hp", op = "<", value = 90 } } } },
    abilities = { { name = "Kick", kind = "skill" } },
    items = { { name = "Fire Staff", kind = "item" } },
  })
end

case('profiles: a settings file names its server and character', function()
  local function both(f) local a, b = profiles.parse(f) return tostring(a) .. "|" .. tostring(b) end
  eq(both("Project_Triune_Enhor.lua"), "Project_Triune|Enhor", "the name follows the last underscore")
  eq(both("Other_Bob-Two.lua"), "Other|Bob-Two", "a dash is allowed")
  eq(both("Project_Triune_.lua"), "nil|nil", "no name")
  eq(both("_Enhor.lua"), "nil|nil", "no server")
  eq(both("Enhor.lua"), "nil|nil", "no underscore")
  eq(both("Project_Triune_Enhor.lua.bak"), "nil|nil", "not a .lua file")
  eq(both("Project_Triune_Enhor.txt"), "nil|nil", "another extension")
  eq(both("Project_Triune_En hor.lua"), "nil|nil", "a space")
  eq(both("Project_Triune_../x.lua"), "nil|nil", "a path")
  eq(both("../Srv_x.lua"), "nil|nil", "a path in front")
  eq(both(nil), "nil|nil", "no file name")
end)

case('profiles: the list has every server, leaves out this character and bad names, and is sorted', function()
  local files = { "Project_Triune_Tripet.lua", "Project_Triune_Enhor.lua", "Project_Triune_Tharic.lua",
    "Other_Server_Enhor.lua", "Project_Alpha.lua", "Project_Triune_bad name.lua", "Project_Triune_Notes.txt",
    "Project_Triune_aaron.lua", ".", "..", 42 }
  local list = profiles.characters(files, "Project_Triune_Tripet.lua")
  local labels = {}
  for _, c in ipairs(list) do labels[#labels + 1] = c.label end
  eq(table.concat(labels, ","), "aaron (Project Triune),Alpha (Project),Enhor (Other Server),"
    .. "Enhor (Project Triune),Tharic (Project Triune)", "sorted by name, then server")
  eq(list[3].file, "Other_Server_Enhor.lua", "its file")
  eq(list[3].server, "Other_Server", "its server")
  eq(list[3].name, "Enhor", "its name")
  eq(#profiles.characters(files, "PROJECT_TRIUNE_TRIPET.LUA"), 6, "names are compared exactly")
  eq(#profiles.characters({ "Srv_Enhor.lua", "Srv_Enhor.lua" }, "Srv_Me.lua"), 1, "a file listed once")
  eq(#profiles.characters({ "Srv_Enhor.lua", "Srv_ENHOR.lua" }, "Srv_Me.lua"), 2, "two files that differ in case")
  eq(#profiles.characters(nil, "Srv_Me.lua"), 0, "no files")
end)

case('profiles: the list is capped', function()
  local files = {}
  for i = 1, profiles.MAX_CHARACTERS + 50 do files[i] = string.format("Srv_Name%04d.lua", i) end
  local list = profiles.characters(files, "Srv_Me.lua")
  eq(#list, profiles.MAX_CHARACTERS, "at most MAX_CHARACTERS")
  eq(list[1].name, "Name0001", "the first by name kept")
  eq(list[#list].name, string.format("Name%04d", profiles.MAX_CHARACTERS), "the last kept")
end)

case('profiles: only a file on the list is found; a part key only when chosen', function()
  local list = profiles.characters({ "Srv_Enhor.lua", "Other_Tharic.lua" }, "Srv_Me.lua")
  eq(profiles.entry(list, "Other_Tharic.lua").name, "Tharic", "on the list")
  eq(profiles.entry(list, "other_tharic.lua"), nil, "exactly as listed")
  eq(profiles.entry(list, "../Srv_Enhor.lua"), nil, "a path")
  eq(profiles.entry(list, nil), nil, "nothing")
  eq(profiles.entry(nil, "Srv_Enhor.lua"), nil, "no list")
  check(profiles.listed({ "rest", "general" }, "rest"), "a chosen part")
  check(not profiles.listed({ "rest" }, "hunter"), "not chosen")
end)

case('profiles: the default parts are the settings pages, not the rows', function()
  local keys = default_keys()
  eq(table.concat(keys, ","), "targeting,hunter,assist,rest,general", "ticked at first")
  for _, p in ipairs(profiles.PARTS) do
    eq(p.class == true, p.key == "rows", "only the rows belong to a class: " .. p.key)
  end
end)

case('profiles: the default copy takes the settings pages and leaves mode, style and rows', function()
  local mine = settings.repair({ mode = "assist", style = "full",
    spells = { { name = "Minor Healing", kind = "spell" } }, abilities = { { name = "Bash", kind = "skill" } } })
  local theirs = other_settings()
  local copied = profiles.copy(mine, theirs, default_keys())
  eq(table.concat(copied, ", "), "Targeting, Hunter, Assist, Rest, General", "labels of the parts copied")
  eq(mine.mode, "assist", "mode untouched")
  eq(mine.style, "full", "style untouched")
  eq(mine.targeting.radius, 900, "targeting copied")
  eq(mine.targeting.ignore[1], "a rat", "ignore list copied")
  eq(mine.targeting.whitelist.qeynos[1], "a beetle", "whitelist copied")
  eq(mine.hunter.style, "camp", "hunter copied")
  eq(mine.hunter.camp.zone, "qeynos", "camp copied")
  eq(mine.assist.name, "Tank", "assist copied")
  eq(mine.rest.stop_hp, 20, "rest copied")
  eq(mine.general.attack, false, "general copied")
  eq(#mine.spells, 1, "spells untouched")
  eq(mine.spells[1].name, "Minor Healing", "own spell kept")
  eq(mine.abilities[1].name, "Bash", "own ability kept")
  eq(#mine.items, 0, "items untouched")
end)

case('profiles: only the chosen parts change', function()
  local mine = settings.repair(nil)
  local copied = profiles.copy(mine, other_settings(), { "hunter", "unknown", 7 })
  eq(table.concat(copied, ","), "Hunter", "only the hunter part")
  eq(mine.hunter.leash, 250, "hunter copied")
  eq(mine.targeting.radius, settings.defaults().targeting.radius, "targeting untouched")
  eq(mine.assist.who, "group", "assist untouched")
  eq(mine.rest.sit_hp, settings.defaults().rest.sit_hp, "rest untouched")
  eq(mine.general.attack, true, "general untouched")
  eq(#profiles.copy(mine, other_settings(), {}), 0, "nothing chosen copies nothing")
  eq(#profiles.copy(mine, other_settings(), nil), 0, "no choice copies nothing")
  eq(#profiles.copy(mine, nil, default_keys()), 0, "no source copies nothing")
end)

case('profiles: the rows are copied only when chosen, all three lists together', function()
  local mine = settings.repair({ spells = { { name = "Minor Healing", kind = "spell" } } })
  local copied = profiles.copy(mine, other_settings(), { "rows" })
  eq(table.concat(copied, ","), "Spells, abilities and items", "the rows part")
  eq(#mine.spells, 1, "one spell")
  eq(mine.spells[1].name, "Flame Lick", "their spell")
  eq(mine.spells[1].conditions[1].value, 90, "with its condition")
  eq(mine.abilities[1].name, "Kick", "their ability")
  eq(mine.items[1].name, "Fire Staff", "their item")
  eq(mine.targeting.radius, settings.defaults().targeting.radius, "targeting untouched")
end)

case('profiles: a copy shares no table with the source', function()
  local mine, theirs = settings.repair(nil), other_settings()
  local keys = default_keys()
  keys[#keys + 1] = "rows"
  profiles.copy(mine, theirs, keys)
  check(mine.targeting ~= theirs.targeting, "targeting is its own table")
  check(mine.hunter.camp ~= theirs.hunter.camp, "camp is its own table")
  check(mine.spells[1].conditions ~= theirs.spells[1].conditions, "conditions are their own table")
  theirs.targeting.radius = 1
  theirs.targeting.ignore[1] = "changed"
  theirs.targeting.whitelist.qeynos[1] = "changed"
  theirs.hunter.camp.zone = "changed"
  theirs.spells[1].conditions[1].value = 1
  theirs.items[1].name = "changed"
  eq(mine.targeting.radius, 900, "radius kept")
  eq(mine.targeting.ignore[1], "a rat", "ignore kept")
  eq(mine.targeting.whitelist.qeynos[1], "a beetle", "whitelist kept")
  eq(mine.hunter.camp.zone, "qeynos", "camp kept")
  eq(mine.spells[1].conditions[1].value, 90, "condition kept")
  eq(mine.items[1].name, "Fire Staff", "item kept")
  local again = settings.repair(mine)
  eq(again.targeting.radius, 900, "the copy survives a repair")
  eq(#again.spells, 1, "the rows survive a repair")
end)

case('profiles: the parts cover every settings key except the version, the mode and the style', function()
  local covered = {}
  for _, p in ipairs(profiles.PARTS) do
    for _, k in ipairs(p.keys) do covered[k] = true end
  end
  for k in pairs(settings.defaults()) do
    eq(covered[k] == true, k ~= "version" and k ~= "mode" and k ~= "style", "covered: " .. k)
  end
  eq(#keys_of(profiles.PARTS), 6, "six parts")
end)

case('profiles: a copied table deeper than MAX_DEPTH is cut off there', function()
  local deep, at = {}, nil
  at = deep
  for _ = 1, profiles.MAX_DEPTH + 4 do
    at.next = {}
    at = at.next
  end
  local into = {}
  profiles.copy(into, { rest = deep }, { "rest" })
  local n, t = 0, into.rest
  while type(t) == "table" do
    n = n + 1
    t = t.next
  end
  eq(n, profiles.MAX_DEPTH, "copied down to MAX_DEPTH, no deeper")
  check(into.rest ~= deep, "a copy, not the same table")
end)
