-- Auto Combat: memorizing the Spells rows into the spell gems, in the rows' order. Pure: the script (init.lua) hands
-- in what the client knows (the gem count, what each gem holds, what the spell book holds) and sends the commands.
--
-- The plan: the Spells rows that are on, of kind spell, each spell once, take gems 1, 2, 3, ... in order. A spell that
-- cannot go into a gem yet keeps its place: its gem is left as it is. That is one not in the spell book, or one above
-- the player's level (some servers let a spell be scribed before its level; the client will not memorize it). Spells
-- past the last gem get none (the window warns). Gems past the last spell are left as they are.
--
-- The client memorizes one gem at a time (/memspell <gem> "<spell>", Hailstone 0.7.4-beta; a second one would cancel
-- the first), so a step sends one and waits until that gem holds the spell, at most TIMEOUT_MS. A gem that does not
-- fill in that time stops the whole pass until the settings change or the player asks again: what stops one gem
-- (an item on the cursor, the book that will not open) stops them all, and the tick waits while it memorizes.
local M = {}

M.TIMEOUT_MS = 30000 -- the longest a gem is waited for

function M.new()
  return {
    active = nil,  -- { gem, name, since }: the gem being memorized
    stalled = false, -- a gem did not fill in time: no more until reset
    book = false,    -- Auto Combat opened the spell book for this pass (and closes it after)
    asked = false, -- the player asked (Memorize now): it goes on, also while Auto Combat is paused, until done
  }
end

-- The plan for these rows: { want = { [gem] = name }, extra = { names }, missing = { names }, too_high = { names } }.
-- gems: how many gems the player has; usable(name): "ok", "book" (not in the spell book) or "level" (above the
-- player's level).
function M.plan(rows, gems, usable)
  local out = { want = {}, extra = {}, missing = {}, too_high = {} }
  local seen, gem = {}, 0
  for _, r in ipairs(rows or {}) do
    local name = r.kind == "spell" and r.enabled ~= false and r.name or nil
    local key = name and name:lower()
    if key and key ~= "" and not seen[key] then
      seen[key] = true
      gem = gem + 1
      if gem > (gems or 0) then
        out.extra[#out.extra + 1] = name
      else
        local why = usable(name)
        if why == "ok" then out.want[gem] = name
        elseif why == "level" then out.too_high[#out.too_high + 1] = name
        else out.missing[#out.missing + 1] = name end
      end
    end
  end
  return out
end

-- The first gem that does not hold what the plan wants, and its spell; nil when all do (or the pass stalled).
-- holds(gem): the name of the spell in that gem, or nil.
function M.next_gem(st, plan, gems, holds)
  if st.stalled then return nil end
  for gem = 1, gems or 0 do
    local name = plan.want[gem]
    if name and (holds(gem) or ""):lower() ~= name:lower() then return gem, name end
  end
  return nil
end

-- The settings changed, or the player asked: a stalled pass may go again.
function M.reset(st)
  st.stalled = false
end

-- The spell book: the client's /memspell opens it and closes it again for each gem, unless it was open already. So a
-- pass opens it first (io.open_book, /book) and keeps it open (the player stays seated), and closes it when done; a
-- book the player opened is left open. io.book_open() nil: the client does not say, and the book is left to /memspell.
-- (/book opens it on the client's next frame: a book asked for but not open yet is closed one step later.)
local function close_book(st, io)
  if st.book and io and io.book_open then
    if io.book_open() then io.close_book() else st.close_due = true end
  end
  st.book = false
end

local function close_due(st, io)
  if not st.close_due then return end
  st.close_due = false
  if io and io.book_open and io.book_open() then io.close_book() end
end

-- Memorizing is not wanted now (paused, turned off): a gem it was waiting for is forgotten, so a later pass does not
-- count the pause against it, and a book it opened is closed.
function M.drop(st, io)
  close_due(st, io)
  st.active = nil
  close_book(st, io)
end

-- One step. free(): whether nothing stops it now (no fight, not casting, not moving), and if something does, what;
-- asked only when there is something to do. Returns what it is doing (for the window and the status; the tick waits
-- while it is not nil), or nil; a line for the log (a gem done, the pass stalled, or Memorize now with nothing to
-- do); and what it waits for, when a gem is to be done but something is in the way. io.cmd(line) sends the command.
-- (A gem done goes straight on to the next, so nothing else comes in between.)
function M.step(st, plan, gems, holds, free, now, io)
  close_due(st, io)
  local a, line = st.active, nil
  if a then
    if (holds(a.gem) or ""):lower() == a.name:lower() then
      st.active, line = nil, "Memorized " .. a.name .. " in gem " .. a.gem
    elseif now - a.since > M.TIMEOUT_MS then
      st.active, st.stalled = nil, true
      line = "Could not memorize " .. a.name .. " in gem " .. a.gem .. "; stopped memorizing"
      close_book(st, io)
    else
      local ok, why = free()
      if not ok then
        st.active = nil -- a fight (or a cast) broke it off: it starts again once free
        close_book(st, io)
        return nil, nil, "Memorizing waits: " .. (why or "busy")
      end
      return "Memorizing " .. a.name .. " (gem " .. a.gem .. ")"
    end
  end
  local gem, name = M.next_gem(st, plan, gems, holds)
  if not gem then
    if st.asked and not line then
      local skipped = #(plan.too_high or {}) + #(plan.missing or {})
      line = st.stalled and "Memorizing stopped (a gem did not fill in time)"
        or skipped > 0 and string.format("Nothing to memorize: %d %s cannot go into a gem (see the Spells page)",
          skipped, skipped == 1 and "spell" or "spells")
        or next(plan.want) == nil and "Nothing to memorize: no spell rows are on, or no gems are known yet"
        or "Nothing to memorize: the gems already hold the Spells rows"
    end
    st.asked = false
    close_book(st, io)
    return nil, line
  end
  local ok, why = free()
  if not ok then
    close_book(st, io)
    return nil, line, "Memorizing waits: " .. (why or "busy")
  end
  -- The book first (it opens on the client's next frame); the gem on the next step.
  if not st.book and io.book_open and io.book_open() == false then
    st.book = true
    io.open_book()
    return "Opening the spell book", line
  end
  io.cmd(string.format('/memspell %d "%s"', gem, name))
  st.active = { gem = gem, name = name, since = now }
  return "Memorizing " .. name .. " (gem " .. gem .. ")", line
end

return M
