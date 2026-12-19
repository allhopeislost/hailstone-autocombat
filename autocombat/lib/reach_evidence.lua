-- Reach evidence from packets, not chat text: when did I last swing or cast at
-- a mob (OP_Damage), and when did the client last say my target is too far
-- away (OP_SimpleMessage). Pure module; init.lua registers the handlers.
local M = {}

M.DAMAGE_OPCODE = 0x6f15  -- RoF2 OP_Damage (Hailstone src/net/opcodes_rof2.inc)
M.MESSAGE_OPCODE = 0x213f -- RoF2 OP_SimpleMessage
M.TOO_FAR_ID = 124        -- "Your target is too far away, get closer!"
M.MAX_ENTRIES = 64

-- RoF2 OP_Damage is 30 bytes: u16 target, u16 source, u8 type, u32 spell_id,
-- i32 damage, ... (little endian). OP_SimpleMessage starts with u32 string_id.
local DAMAGE_SIZE = 30
local DAMAGE_HEADER = "<I2I2"
local MESSAGE_MIN_SIZE = 4
local MESSAGE_HEADER = "<I4"

function M.new() return { swing = {}, told_far = {}, known = false } end

local function valid_id(id) return type(id) == "number" and id > 0 end

-- Store a time per spawn ID. When a new ID would exceed MAX_ENTRIES, drop the
-- oldest entry so a raid cannot grow the table without limit.
local function store(times, id, now)
  if times[id] == nil then
    local count, oldest_id, oldest_at = 0, nil, math.huge
    for key, at in pairs(times) do
      count = count + 1
      if at < oldest_at then oldest_id, oldest_at = key, at end
    end
    if count >= M.MAX_ENTRIES then times[oldest_id] = nil end
  end
  times[id] = now
end

-- Called for every OP_Damage. Hits and misses both count as a swing. Always
-- returns false: true would drop the packet in the client.
function M.record_damage(ev, data, my_id, now)
  if type(data) ~= "string" or #data < DAMAGE_SIZE or not valid_id(my_id) then return false end
  local target, source = string.unpack(DAMAGE_HEADER, data)
  if source == my_id and valid_id(target) then store(ev.swing, target, now) end
  return false
end

-- Called for every OP_SimpleMessage with my current target ID. Always returns
-- false so the client still shows the message.
function M.record_message(ev, data, target_id, now)
  if type(data) ~= "string" or #data < MESSAGE_MIN_SIZE or not valid_id(target_id) then return false end
  local string_id = string.unpack(MESSAGE_HEADER, data)
  if string_id == M.TOO_FAR_ID then store(ev.told_far, target_id, now) end
  return false
end

local function keep_only(times, alive)
  for id in pairs(times) do
    if not alive[id] then times[id] = nil end
  end
end

-- alive is a set {[id] = true}; every other ID is dropped.
function M.forget(ev, alive)
  alive = alive or {}
  keep_only(ev.swing, alive)
  keep_only(ev.told_far, alive)
end

-- The IDs a snapshot already holds as live: the mobs on me (w.haters) and my target. Evidence on any other spawn
-- cannot matter for the fight target, so forget(ev, M.live_ids(w)) keeps only these.
function M.live_ids(w)
  local alive = {}
  for _, s in ipairs(w and w.haters or {}) do
    if valid_id(s.id) then alive[s.id] = true end
  end
  if w and valid_id(w.target_id) then alive[w.target_id] = true end
  return alive
end

return M
