-- Auto Combat: which server this is, for the pet attack order. Pure: it reads the client's hs.server() and nothing
-- else. Project Triune (the NMS server) sends the pet order as a chat command to its quest code, "#petcmd attack all";
-- every other server keeps the client's /pet attack. The server read is cached, since the answer cannot change without a
-- logout; the cache is in this module, so an add-on reload starts fresh.
local M = {}

M.CACHE_MS = 5000 -- how long a server read is trusted, in milliseconds (the loop runs every 100 ms)

local TRIUNE_ORDER = "/say #petcmd attack all"
local PET_ATTACK = "/pet attack"

-- The saved profile folder is project-triune; the server's display name is Project Triune.
local IDENTITIES = { ["project triune"] = true, ["project-triune"] = true }

local cache = { at = 0, hs = nil, triune = false }

local function is_triune(server)
  if type(server) ~= "table" then return false end
  for _, key in ipairs({ "world", "name" }) do
    local value = server[key]
    if type(value) == "string" then
      local id = value:match("^%s*(.-)%s*$"):lower()
      if IDENTITIES[id] then return true end
    end
  end
  return false
end

-- True on Project Triune. `now` is a millisecond clock (init passes mq.gettime()); without one, the wall clock in
-- milliseconds. A missing or failing hs.server() is false, never an error, and so is a returned table whose fields raise.
function M.triune(hs, now)
  now = tonumber(now) or os.time() * 1000
  if cache.hs == hs and now >= cache.at and now - cache.at < M.CACHE_MS then return cache.triune end
  local triune = false
  if type(hs) == "table" and type(hs.server) == "function" then
    local ok, server = pcall(hs.server)
    if ok then
      local read_ok, answer = pcall(is_triune, server)
      triune = read_ok and answer or false
    end
  end
  cache.hs, cache.at, cache.triune = hs, now, triune
  return triune
end

-- The line to send when the pet should attack: Triune's own order on Triune, the client's /pet attack elsewhere.
function M.pet_order(hs, now)
  if M.triune(hs, now) then return TRIUNE_ORDER end
  return PET_ATTACK
end

return M
