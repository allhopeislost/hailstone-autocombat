local evidence = require('lib.reach_evidence')

local ME = 21
local OTHER = 33
local MOB = 7
local DAMAGE_TYPE = 1
local SPELL_NONE = 0
local DAMAGE = 12
local TAIL = string.rep("\0", 30 - 13) -- pad to the 30-byte RoF2 OP_Damage
local OTHER_MESSAGE = 125
local MESSAGE_COLOR = 15

local function damage(target, source)
  return string.pack("<I2I2I1I4i4", target, source, DAMAGE_TYPE, SPELL_NONE, DAMAGE) .. TAIL
end

local function message(string_id)
  return string.pack("<I4I4I4", string_id, MESSAGE_COLOR, 0)
end

local function count(t)
  local n = 0
  for _ in pairs(t) do n = n + 1 end
  return n
end

case("reach_evidence: new table shape and opcodes", function()
  local ev = evidence.new()
  eq(count(ev.swing), 0, "no swings")
  eq(count(ev.told_far), 0, "no too far messages")
  eq(ev.known, false, "handlers not known yet")
  eq(evidence.DAMAGE_OPCODE, 0x6f15, "RoF2 OP_Damage")
  eq(evidence.MESSAGE_OPCODE, 0x213f, "RoF2 OP_SimpleMessage")
  eq(evidence.TOO_FAR_ID, 124, "too far string id")
  eq(#damage(MOB, ME), 30, "test packet has the wire size")
end)

case("reach_evidence: only my own damage packets set the swing time", function()
  local ev = evidence.new()
  check(evidence.record_damage(ev, damage(MOB, OTHER), ME, 1000) ~= true, "other source passes through")
  eq(ev.swing[MOB], nil, "other source ignored")
  check(evidence.record_damage(ev, damage(MOB, ME), ME, 2000) ~= true, "own swing passes through")
  eq(ev.swing[MOB], 2000, "own swing recorded")
  evidence.record_damage(ev, damage(MOB, ME), ME, 2500)
  eq(ev.swing[MOB], 2500, "later swing updates")
  evidence.record_damage(ev, damage(0, ME), ME, 2600)
  eq(ev.swing[0], nil, "zero target ignored")
end)

case("reach_evidence: short, nil and bad packets are ignored", function()
  local ev = evidence.new()
  check(evidence.record_damage(ev, nil, ME, 1000) ~= true, "nil damage")
  check(evidence.record_damage(ev, string.pack("<I2I2", MOB, ME), ME, 1000) ~= true, "short damage")
  check(evidence.record_damage(ev, damage(MOB, ME), nil, 1000) ~= true, "unknown own id")
  eq(count(ev.swing), 0, "nothing recorded")
  check(evidence.record_message(ev, nil, MOB, 1000) ~= true, "nil message")
  check(evidence.record_message(ev, "ab", MOB, 1000) ~= true, "short message")
  eq(count(ev.told_far), 0, "nothing recorded")
end)

case("reach_evidence: too far message marks the current target", function()
  local ev = evidence.new()
  check(evidence.record_message(ev, message(OTHER_MESSAGE), MOB, 1000) ~= true, "other message passes")
  eq(ev.told_far[MOB], nil, "other message ignored")
  check(evidence.record_message(ev, message(evidence.TOO_FAR_ID), MOB, 2000) ~= true, "too far passes")
  eq(ev.told_far[MOB], 2000, "too far recorded")
  evidence.record_message(ev, message(evidence.TOO_FAR_ID), 0, 3000)
  eq(ev.told_far[0], nil, "no target ignored")
  evidence.record_message(ev, message(evidence.TOO_FAR_ID), nil, 3000)
  eq(count(ev.told_far), 1, "nil target ignored")
end)

case("reach_evidence: forget drops ids that are not alive", function()
  local ev = evidence.new()
  evidence.record_damage(ev, damage(MOB, ME), ME, 1000)
  evidence.record_damage(ev, damage(OTHER, ME), ME, 1000)
  evidence.record_message(ev, message(evidence.TOO_FAR_ID), MOB, 1000)
  evidence.record_message(ev, message(evidence.TOO_FAR_ID), OTHER, 1000)
  evidence.forget(ev, { [MOB] = true })
  eq(ev.swing[MOB], 1000, "alive swing kept")
  eq(ev.told_far[MOB], 1000, "alive too far kept")
  eq(ev.swing[OTHER], nil, "dead swing dropped")
  eq(ev.told_far[OTHER], nil, "dead too far dropped")
  evidence.forget(ev, {})
  eq(count(ev.swing) + count(ev.told_far), 0, "empty alive set clears all")
end)

case("reach_evidence: tables stay bounded and evict the oldest", function()
  local ev = evidence.new()
  local total = evidence.MAX_ENTRIES + 5
  for id = 1, total do
    evidence.record_damage(ev, damage(id, ME), ME, 1000 + id)
    evidence.record_message(ev, message(evidence.TOO_FAR_ID), id, 1000 + id)
  end
  eq(count(ev.swing), evidence.MAX_ENTRIES, "swing bounded")
  eq(count(ev.told_far), evidence.MAX_ENTRIES, "too far bounded")
  eq(ev.swing[1], nil, "oldest swing evicted")
  eq(ev.told_far[1], nil, "oldest too far evicted")
  eq(ev.swing[total], 1000 + total, "newest swing kept")
  eq(ev.told_far[total], 1000 + total, "newest too far kept")
end)

case("reach_evidence: live_ids holds the haters and the target", function()
  local alive = evidence.live_ids({ haters = { { id = MOB }, { id = 0 } }, target_id = OTHER })
  eq(alive[MOB], true, "hater kept")
  eq(alive[OTHER], true, "target kept")
  eq(alive[0], nil, "no spawn is not an ID")
  eq(count(alive), 2, "only live IDs")
  eq(count(evidence.live_ids({ haters = {}, target_id = 0 })), 0, "nothing live")
  eq(count(evidence.live_ids(nil)), 0, "no snapshot")
  local ev = evidence.new()
  evidence.record_damage(ev, damage(MOB, ME), ME, 1000)
  evidence.record_damage(ev, damage(OTHER + 1, ME), ME, 1000)
  evidence.forget(ev, evidence.live_ids({ haters = { { id = MOB } }, target_id = 0 }))
  eq(ev.swing[MOB], 1000, "hater swing kept")
  eq(ev.swing[OTHER + 1], nil, "gone spawn forgotten")
end)
