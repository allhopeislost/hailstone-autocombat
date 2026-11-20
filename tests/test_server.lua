local server = require('lib.server')

local function hs_returning(value)
  return { server = function() return value end }
end

case('server: Project Triune is recognized by its world or name', function()
  local now = 1000
  for _, value in ipairs({
    { world = 'Project Triune' },
    { world = 'project-triune' },
    { world = '  PROJECT TRIUNE  ' },
    { name = 'Project Triune' },
    { name = 'Project-Triune' },
    { world = 'Some Other Server', name = 'project triune' },
  }) do
    local hs = hs_returning(value)
    check(server.triune(hs, now), 'triune: ' .. tostring(value.world or value.name))
    eq(server.pet_order(hs, now + 1), '/say #petcmd attack all', 'the petcmd line')
    now = now + 10000
  end
end)

case('server: another server keeps /pet attack', function()
  for _, value in ipairs({
    { world = 'Project Triune Two' },
    { name = 'Project Triune Extra' },
    { world = 'Some Other Server', name = 'Project Triune Extra', host = 'project triune' },
    { world = '', name = ' ' },
  }) do
    local hs = hs_returning(value)
    check(not server.triune(hs, 1000), 'not triune: ' .. tostring(value.world or value.name))
    eq(server.pet_order(hs, 1001), '/pet attack', 'the client order')
  end
end)

case('server: no usable server answer means /pet attack, without an error', function()
  local cases = {
    { nil, 'no hs' },
    { {}, 'no server function' },
    { { server = 'not a function' }, 'server is not a function' },
    { { server = function() return nil end }, 'nil answer' },
    { { server = function() return 'Project Triune' end }, 'answer is not a table' },
    { { server = function() error('server read denied') end }, 'raising server' },
  }
  for i, c in ipairs(cases) do
    local ok, order = pcall(server.pet_order, c[1], 100 + i)
    check(ok, c[2] .. ': no error')
    eq(order, '/pet attack', c[2] .. ': the client order')
    local read, triune = pcall(server.triune, c[1], 200 + i)
    check(read and triune == false, c[2] .. ': not triune')
  end
end)

case('server: the server is read once in the window and again after it', function()
  local reads, value = 0, { world = 'Project Triune' }
  local hs = { server = function() reads = reads + 1 return value end }
  local t = 100000
  check(server.triune(hs, t), 'the first read')
  eq(reads, 1, 'read once')
  check(server.triune(hs, t + server.CACHE_MS - 1), 'still cached')
  eq(reads, 1, 'not read inside the window')
  eq(server.pet_order(hs, t + server.CACHE_MS - 1), '/say #petcmd attack all', 'pet_order uses the cache')
  eq(reads, 1, 'still one read')
  value = { world = 'Some Other Server' }
  check(not server.triune(hs, t + server.CACHE_MS), 'read again after the window')
  eq(reads, 2, 'the answer is read again')
  eq(server.pet_order(hs, t + server.CACHE_MS), '/pet attack', 'and the new answer is used')
end)
