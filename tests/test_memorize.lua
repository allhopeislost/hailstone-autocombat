local memorize = require('lib.memorize')
local settings = require('lib.settings')

local function rows(list) return settings.repair({ spells = list }).spells end

local function book(names, high)
  local set, above = {}, {}
  for _, n in ipairs(names) do set[n:lower()] = true end
  for _, n in ipairs(high or {}) do above[n:lower()] = true end
  return function(name)
    if not set[name:lower()] then return "book" end
    return above[name:lower()] and "level" or "ok"
  end
end

case("memorize: the rows that are on take the gems in order, each spell once", function()
  local r = rows({ { name = "Complete Heal" }, { name = "Remedy" }, { name = "remedy" },
    { name = "Pacify", enabled = false }, { name = "Yaulp" } })
  local p = memorize.plan(r, 8, book({ "Complete Heal", "Remedy", "Pacify", "Yaulp" }))
  eq(p.want[1], "Complete Heal", "gem 1")
  eq(p.want[2], "Remedy", "gem 2")
  eq(p.want[3], "Yaulp", "the same spell once; a row that is off takes no gem")
  eq(p.want[4], nil, "nothing after the last spell")
  eq(#p.extra, 0, "all fit")
end)

case("memorize: a spell not in the book keeps its gem; spells past the last gem get none", function()
  local r = rows({ { name = "A" }, { name = "B" }, { name = "C" }, { name = "D" } })
  local p = memorize.plan(r, 3, book({ "A", "C", "D" }))
  eq(p.want[1], "A", "gem 1")
  eq(p.want[2], nil, "B is not in the book: gem 2 is left as it is")
  eq(p.want[3], "C", "C keeps its place")
  eq(table.concat(p.missing, ","), "B", "B missing")
  eq(table.concat(p.extra, ","), "D", "D past the last gem")
end)

case("memorize: only rows of kind spell count", function()
  local r = settings.repair({ spells = { { name = "Fire Staff", kind = "item" }, { name = "A" } } }).spells
  local p = memorize.plan(r, 4, book({ "A", "Fire Staff" }))
  eq(p.want[1], "A", "the item row takes no gem")
end)

local function yes() return true end
local function no() return false end

-- A client: gems that a /memspell fills when told to.
local function client(gems)
  local c = { gems = gems, lines = {} }
  c.holds = function(g) return c.gems[g] end
  c.io = { cmd = function(line) c.lines[#c.lines + 1] = line end }
  return c
end

case("memorize: one gem at a time, skipping those already right, until all hold the plan", function()
  local p = memorize.plan(rows({ { name = "A" }, { name = "B" }, { name = "C" } }), 4, book({ "A", "B", "C" }))
  local c = client({ "A", "X", nil, "Z" })
  local st = memorize.new()
  local status = memorize.step(st, p, 4, c.holds, yes, 0, c.io)
  eq(c.lines[1], '/memspell 2 "B"', "gem 1 is right: gem 2 first")
  eq(status, "Memorizing B (gem 2)", "says so")
  status = memorize.step(st, p, 4, c.holds, yes, 1000, c.io)
  eq(#c.lines, 1, "waits for that gem: no second command")
  c.gems[2] = "B"
  local line
  status, line = memorize.step(st, p, 4, c.holds, yes, 2000, c.io)
  eq(line, "Memorized B in gem 2", "done")
  eq(c.lines[2], '/memspell 3 "C"', "straight on to the next")
  c.gems[3] = "C"
  status, line = memorize.step(st, p, 4, c.holds, yes, 3000, c.io)
  eq(status, nil, "all done")
  eq(line, "Memorized C in gem 3", "the last one")
  eq(c.gems[4], "Z", "a gem past the last spell is left as it is")
end)

case("memorize: a gem that never fills stops the pass until reset; a fight or a pause breaks it off", function()
  local p = memorize.plan(rows({ { name = "A" }, { name = "B" } }), 2, book({ "A", "B" }))
  local c = client({})
  local st = memorize.new()
  memorize.step(st, p, 2, c.holds, yes, 0, c.io)
  local status, line = memorize.step(st, p, 2, c.holds, yes, memorize.TIMEOUT_MS + 1, c.io)
  eq(line, "Could not memorize A in gem 1; stopped memorizing", "said so")
  eq(status, nil, "and stopped")
  eq(#c.lines, 1, "B is not tried: what stopped A stops B too")
  memorize.step(st, p, 2, c.holds, yes, memorize.TIMEOUT_MS + 2, c.io)
  eq(#c.lines, 1, "still stopped")
  memorize.reset(st)
  memorize.step(st, p, 2, c.holds, yes, memorize.TIMEOUT_MS + 3, c.io)
  eq(c.lines[2], '/memspell 1 "A"', "after a reset it goes again")
  -- A fight: broken off, started again once free.
  status = memorize.step(st, p, 2, c.holds, no, memorize.TIMEOUT_MS + 4, c.io)
  eq(status, nil, "not while fighting")
  eq(st.active, nil, "broken off")
  memorize.step(st, p, 2, c.holds, yes, memorize.TIMEOUT_MS + 5, c.io)
  eq(c.lines[3], '/memspell 1 "A"', "again once free")
  -- Paused or turned off: the gem it waited for is forgotten, so the pause does not count against it.
  memorize.drop(st)
  eq(st.active, nil, "dropped")
  memorize.step(st, p, 2, c.holds, yes, 10 * memorize.TIMEOUT_MS, c.io)
  eq(c.lines[4], '/memspell 1 "A"', "a fresh try, not a time-out")
end)

case("memorize: free() is asked only when there is something to do", function()
  local p = memorize.plan(rows({ { name = "A" } }), 2, book({ "A" }))
  local c = client({ "A" })
  local asked = 0
  memorize.step(memorize.new(), p, 2, c.holds, function() asked = asked + 1 return true end, 0, c.io)
  eq(asked, 0, "all gems right: not asked")
end)

case("memorize: Memorize now ends once all gems hold the plan", function()
  local p = memorize.plan(rows({ { name = "A" } }), 2, book({ "A" }))
  local c = client({ "A" })
  local st = memorize.new()
  st.asked = true
  eq(memorize.step(st, p, 2, c.holds, yes, 0, c.io), nil, "nothing to do")
  eq(st.asked, false, "the request is done")
  eq(#c.lines, 0, "no command")
end)

case("memorize: a scribed spell above the player's level keeps its place and is named", function()
  local r = rows({ { name = "A" }, { name = "Big Heal" }, { name = "C" } })
  local p = memorize.plan(r, 4, book({ "A", "Big Heal", "C" }, { "Big Heal" }))
  eq(p.want[1], "A", "gem 1")
  eq(p.want[2], nil, "above the level: gem 2 is left as it is")
  eq(p.want[3], "C", "C keeps its place")
  eq(table.concat(p.too_high, ","), "Big Heal", "named")
  eq(#p.missing, 0, "it is in the book")
end)

case("memorize: a scribed spell with no level for the class counts as above the level", function()
  -- usable() answers "level" when the book's record has no level for this class (the client refuses it too).
  local p = memorize.plan(rows({ { name = "Odd" } }), 2, function() return "level" end)
  eq(p.want[1], nil, "not memorized")
  eq(table.concat(p.too_high, ","), "Odd", "named")
end)

case("memorize: Memorize now says why when the spells cannot go into a gem", function()
  local p = memorize.plan(rows({ { name = "A" }, { name = "B" } }), 2, function() return "level" end)
  local st = memorize.new()
  st.asked = true
  local _, line = memorize.step(st, p, 2, function() return nil end, function() return true end, 0, { cmd = function() end })
  eq(line, "Nothing to memorize: 2 spells cannot go into a gem (see the Spells page)", "not 'already hold'")
end)

case("memorize: a gem due while something is in the way waits and says why", function()
  local p = memorize.plan(rows({ { name = "A" } }), 2, book({ "A" }))
  local c = client({})
  local st = memorize.new()
  local status, line, waits = memorize.step(st, p, 2, c.holds, function() return false, "casting" end, 0, c.io)
  eq(status, nil, "not memorizing")
  eq(waits, "Memorizing waits: casting", "the reason")
  eq(#c.lines, 0, "no /memspell")
  memorize.step(st, p, 2, c.holds, yes, 1, c.io)
  _, _, waits = memorize.step(st, p, 2, c.holds, function() return false, "moving" end, 2, c.io)
  eq(waits, "Memorizing waits: moving", "broken off, with the reason")
end)

case("memorize: Memorize now with no spell rows says so", function()
  local st = memorize.new()
  st.asked = true
  local _, line = memorize.step(st, memorize.plan({}, 2, book({})), 2, function() end, yes, 0, { cmd = function() end })
  eq(line, "Nothing to memorize: no spell rows are on, or no gems are known yet", "not 'already hold'")
end)

case("memorize: a pass opens the spell book first, keeps it open and closes it when done", function()
  local p = memorize.plan(rows({ { name = "A" }, { name = "B" } }), 2, book({ "A", "B" }))
  local c = client({})
  c.open = false
  c.io.book_open = function() return c.open end
  c.io.open_book = function() c.lines[#c.lines + 1] = "/book 1" c.open = true end
  c.io.close_book = function() c.lines[#c.lines + 1] = "close" c.open = false end
  local st = memorize.new()
  eq(memorize.step(st, p, 2, c.holds, yes, 0, c.io), "Opening the spell book", "the book first")
  memorize.step(st, p, 2, c.holds, yes, 100, c.io)
  eq(c.lines[2], '/memspell 1 "A"', "then the gem")
  c.gems[1] = "A"
  memorize.step(st, p, 2, c.holds, yes, 200, c.io)
  eq(c.lines[3], '/memspell 2 "B"', "the book stays open: no second /book")
  c.gems[2] = "B"
  memorize.step(st, p, 2, c.holds, yes, 300, c.io)
  eq(c.lines[4], "close", "closed when done")
  eq(#c.lines, 4, "nothing more")
end)

case("memorize: a book the player opened stays open; a break-off closes the one it opened", function()
  local p = memorize.plan(rows({ { name = "A" } }), 1, book({ "A" }))
  local c = client({})
  c.open = true
  c.io.book_open = function() return c.open end
  c.io.open_book = function() c.lines[#c.lines + 1] = "/book 1" c.open = true end
  c.io.close_book = function() c.lines[#c.lines + 1] = "close" c.open = false end
  local st = memorize.new()
  memorize.step(st, p, 1, c.holds, yes, 0, c.io)
  c.gems[1] = "A"
  memorize.step(st, p, 1, c.holds, yes, 100, c.io)
  eq(table.concat(c.lines, "|"), '/memspell 1 "A"', "not opened, not closed")
  -- Opened by Auto Combat, then a fight.
  c.gems[1], c.open, c.lines = nil, false, {}
  memorize.step(st, p, 1, c.holds, yes, 200, c.io)
  memorize.step(st, p, 1, c.holds, function() return false, "a mob is on you" end, 300, c.io)
  eq(table.concat(c.lines, "|"), "/book 1|close", "closed on the break-off")
  c.open, c.lines = true, {}
  st.book = true
  memorize.drop(st, c.io)
  eq(c.lines[1], "close", "a pause closes it too")
end)

case("memorize: the book is closed on a stall, also when it opens a frame late; no book state is the old way", function()
  local p = memorize.plan(rows({ { name = "A" } }), 1, book({ "A" }))
  local c = client({})
  c.open = false
  c.io.book_open = function() return c.open end
  c.io.open_book = function() c.lines[#c.lines + 1] = "/book 1" end -- opens a frame later
  c.io.close_book = function() c.lines[#c.lines + 1] = "close" c.open = false end
  local st = memorize.new()
  eq(memorize.step(st, p, 1, c.holds, yes, 0, c.io), "Opening the spell book", "status")
  -- A pause before the client opened it: closed once it is open.
  memorize.drop(st, c.io)
  eq(#c.lines, 1, "not open yet: nothing to close")
  c.open = true
  memorize.drop(st, c.io)
  eq(c.lines[2], "close", "closed a step later")
  -- A stall closes the book it opened.
  c.lines, c.open = {}, false
  memorize.step(st, p, 1, c.holds, yes, 1000, c.io)
  c.open = true
  memorize.step(st, p, 1, c.holds, yes, 1100, c.io)
  memorize.step(st, p, 1, c.holds, yes, 1100 + memorize.TIMEOUT_MS + 1, c.io)
  eq(table.concat(c.lines, "|"), '/book 1|/memspell 1 "A"|close', "closed on the stall")
  -- A client that does not say: no /book, /memspell straight away.
  local d = client({})
  d.io.book_open = function() return nil end
  memorize.step(memorize.new(), p, 1, d.holds, yes, 0, d.io)
  eq(d.lines[1], '/memspell 1 "A"', "the old way")
end)
