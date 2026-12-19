-- Exercise the script's actual command handlers and loop, one tick per resume.
local settings = require('lib.settings')
local profiles = require('lib.profiles')
local fake = require('fake')
local root = arg[0]:match("^(.*)/tests/run%.lua$") or "."
local function value(x) return function() return x end end
local function noop() end

local function session(store, w)
  local command
  local io = fake.io()
  local hs = { chat = noop, menu = noop, player = value({}), server_rule = noop, ui_function = noop,
    hold_autoskill = noop }
  local me = { Name = value("Test") }
  local mq = { TLO = { Me = me, EverQuest = { Server = value("Test"), GameState = value("INGAME") } },
    gettime = value(1000), cmd = io.cmd, bind = function(_, fn) command = fn end, delay = coroutine.yield }
  local modules = { mq = mq, hailstone = hs,
    ["lib.world"] = { read = value(w), hater_count = value(0), alive = noop } }
  local env = setmetatable({
    require = function(name) return modules[name] or require(name) end,
    loadfile = value(value(profiles.save(store))),
  }, { __index = _G })
  local tick = coroutine.wrap(assert(loadfile(root .. "/autocombat/init.lua", "t", env)))
  tick()
  command("on")
  return tick, command, io
end

case("session: switching from assist to manual ends follow", function()
  local store = profiles.load({ mode = "assist", assist = { follow = true } }, settings.repair)
  profiles.create(store, "Manual", nil, {}, settings.defaults, settings.repair)
  store.active = "Default"
  local tick, command, io = session(store, fake.world({ assist = { id = 33, name = "Other", distance = 200 } }))
  tick()
  check(io.has("/nav id 33 distance=20"), "following")
  io.clear()
  command("profile", "Manual")
  tick()
  check(io.has("/nav stop"), "old navigation stopped")
  check(not io.has("/nav id 33 distance=20"), "no new follow")
end)
