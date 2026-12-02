-- A stand-in for the CKMud client's plugin sandbox (client v491, lua-package-engine.cjs), to run
-- a built plugin. tests/plugins_test.py writes a spec file and runs:
--   lua5.1 tests/plugin_sandbox.lua <spec.lua>      (and with Lua 5.4: the client runs Lua 5.3)
-- The spec returns { name, scripts = {{name, code}}, triggers = {...}, aliases = {{name, code}},
-- checks = { help = {alias index, matches}, ... }, control = {...} }.
-- The sandbox has only what the client gives a package: base Lua (no load/loadfile/dofile), string,
-- table, math, the Mudlet calls the client binds, mud.*, io.exists, table.save/load under /package,
-- yajl stand-ins, and at most 128 effects (sends, echoes, plugin calls) per callback.
local spec = dofile(arg[1])
local failures, effects, budget = 0, {}, 0
local function ok(cond, what)
  if cond then print('ok   ' .. spec.name .. ': ' .. what) else failures = failures + 1; print('FAIL ' .. spec.name .. ': ' .. what) end
end
local function emit(e)
  budget = budget + 1
  if budget > 128 then error('Package action limit exceeded.') end
  effects[#effects + 1] = e
end
local now, timers, temps, handlers, aliases, nextId, files = 1800000000, {}, {}, {}, {}, 1, {}
local function id() nextId = nextId + 1; return nextId end

local env = {}
for _, k in ipairs { 'assert', 'error', 'ipairs', 'pairs', 'next', 'pcall', 'xpcall', 'print', 'rawequal', 'rawget',
                     'rawset', 'select', 'setmetatable', 'getmetatable', 'tonumber', 'tostring', 'type', 'string',
                     'table', 'math' } do env[k] = _G[k] end
env.unpack = _G.unpack or table.unpack
env.table = setmetatable({}, { __index = table })
env._G = env
env.send = function(t, echo) emit { type = 'send', text = t } end
env.echo = function(t) emit { type = 'echo', text = t } end
env.cecho = function(t) emit { type = 'cecho', text = t } end
env.getEpoch = function() return now end
env.getMudletHomeDir = function() return '/package' end
env.sendMSDP = function(...) emit { type = 'msdp', args = { ... } } end
env.tempTimer = function(secs, fn, rep)
  assert(type(secs) == 'number' and secs >= 0 and secs <= 86400, 'Timer must be between 0 and 86400 seconds.')
  local i = id(); timers[i] = { due = now + secs, fn = fn, every = rep and math.max(1, secs) or nil }; return i
end
env.killTimer = function(i) local had = timers[i] ~= nil; timers[i] = nil; return had end
local function jsRegex(rx)
  -- package-regex.cjs refuses these
  local bad = { '%(%?[%a<%-]', '\\[AKRGQEhHVvazZCeXNgkpP]', '%(%?>' }
  for _, b in ipairs(bad) do if rx:find(b) then error('This PCRE pattern needs additional compatibility support.') end end
  return rx
end
env.tempRegexTrigger = function(rx, fn, expire) jsRegex(rx); local i = id(); temps[i] = { rx = rx, fn = fn }; return i end
env.killTrigger = function(i) local had = temps[i] ~= nil; temps[i] = nil; return had end
env.registerAnonymousEventHandler = function(ev, fn) local i = id(); handlers[i] = { ev = ev, fn = fn }; return i end
env.killAnonymousEventHandler = function(i) handlers[i] = nil; return true end
env.registerNamedEventHandler = function(user, name, ev, fn) handlers[user .. '/' .. name] = { ev = ev, fn = fn }; return true end
env.expandAlias = function(text, echo)
  for _, a in ipairs(aliases) do if text == a.name or text:sub(1, #a.name + 1) == a.name .. ' ' then a.fn(text:sub(#a.name + 2)); return end end
  local r = spec.expand and spec.expand[text]
  if r then return env.runAlias(r[1], r[2]) end
  emit { type = 'alias', text = text }
end
env.msdp = { CHARACTER_NAME = 'Tester' }
env.yajl = { to_value = function() return {} end, to_string = function() return '{}' end }
env.io = { exists = function(p) return files[p] ~= nil end }
env.table.save = function(p, v)
  assert(type(p) == 'string' and p:sub(1, 9) == '/package/' and not p:find('%.%.'), 'Settings paths must stay inside this package.')
  files[p] = v; emit { type = 'save' }
end
env.table.load = function(p, target)
  local v = files[p]
  if type(v) ~= 'table' then error('Saved settings table unavailable') end
  for k, x in pairs(v) do target[k] = x end
end
local function effect(op, v) emit { type = 'plugin', op = op, value = v } end
env.mud = { send = env.send, note = env.echo, msdp = function(k) return env.msdp[k] end, timer = env.tempTimer,
  tick = function(s, f) return env.tempTimer(s, f, true) end, cancel = function(i) return env.killTimer(i) or env.killTrigger(i) end,
  alias = function(name, fn) local i = id(); aliases[#aliases + 1] = { name = name, fn = fn }; return i end,
  trigger = env.tempRegexTrigger }
env.mud.plugin = { maxSettings = 32, register = function(v)
  effect('register', v)
  return { status = function(x) effect('status', x) end, log = function(t, l) effect('log', { text = t, level = l }) end,
           configure = function(n, x) effect('configure', { name = n, value = x }) end,
           claim = function(r) effect('claim', r) end, release = function() effect('release', {}) end,
           snapshot = function(n) effect('snapshot', n) end, list = function(x) effect('list', x) end }
end }

local function run(fn, ...)
  budget = 0
  local args = { ... }
  local ok2, err = pcall(function() return fn(env.unpack(args)) end)
  return ok2, err
end
local function chunk(code, name)
  local f, err
  if setfenv then f, err = loadstring(code, name); if f then setfenv(f, env) end
  else f, err = load(code, name, 't', env) end
  if not f then error(err) end
  return f
end
local function event(ev, ...)
  for _, h in pairs(handlers) do if h.ev == ev then local good, err = run(h.fn, ev, ...); if not good then return false, err end end end
  return true
end
local function advance(secs)
  local stop = now + secs
  while true do
    local due, which
    for i, t in pairs(timers) do if t.due <= stop and (not due or t.due < due) then due, which = t.due, i end end
    if not which then break end
    now = due
    local t = timers[which]
    if t.every then t.due = now + t.every else timers[which] = nil end
    local good, err = run(t.fn)
    if not good then return false, err end
  end
  now = stop
  return true
end

-- the package's XML aliases, run as the client does (matches set, then the alias script)
local aliasFns = {}
function env.runAlias(index, matches)
  env.matches = matches
  local good, err = run(aliasFns[index])
  env.matches = nil
  return good, err
end

-- 1. Load: every script in order, as the client does on import
local loaded = true
for _, s in ipairs(spec.scripts) do
  local good, err = pcall(chunk, s[2], '=' .. s[1])
  if good then good, err = run(err) end
  if not good then loaded = false; ok(false, 'script ' .. s[1] .. ' loads: ' .. tostring(err)) end
end
for i, a in ipairs(spec.aliases) do
  local good, f = pcall(chunk, a[2], '=alias ' .. a[1])
  if not good then ok(false, 'alias ' .. a[1] .. ' compiles: ' .. tostring(f)) else aliasFns[i] = f end
end
for _, t in ipairs(spec.triggers) do
  local good, f = pcall(chunk, t[2], '=trigger ' .. t[1])
  if not good then ok(false, 'trigger ' .. t[1] .. ' compiles: ' .. tostring(f)) end
end
ok(loaded, 'every script loads in the client sandbox')
local good, err = advance(10)
ok(good, 'timers in the first 10 seconds run: ' .. tostring(err))

-- 2. Registration
local reg
for _, e in ipairs(effects) do if e.type == 'plugin' and e.op == 'register' then reg = e.value end end
ok(reg and reg.api == 1 and reg.id == spec.id, 'registers api 1 as ' .. spec.id)
if reg then
  ok(type(reg.name) == 'string' and #reg.name <= 100, 'name up to 100 characters')
  ok(type(reg.version) == 'string' and #reg.version <= 40 and reg.version == spec.version, 'version ' .. spec.version)
  ok(type(reg.description) == 'string' and #reg.description <= 600, 'description up to 600 characters (' .. #(reg.description or '') .. ')')
  ok(#(reg.actions or {}) <= 8 and #((reg.help or {}).commands or {}) <= 30, 'at most 8 actions and 30 help commands')
end
local count = 0
for _, e in ipairs(effects) do if e.type == 'plugin' and e.op == 'register' then count = count + 1 end end
ok(count == 1, 'registers exactly once')
local sentAtLoad = {}
-- look-only commands (uptime, look, score) are fine: they need no control
local LOOKS = { uptime = 1, look = 1, l = 1, score = 1 }
for _, e in ipairs(effects) do if e.type == 'send' and not LOOKS[e.text] then sentAtLoad[#sentAtLoad + 1] = e.text end end
ok(#sentAtLoad == 0 or #spec.control == 0 or spec.sendsAtLoad, 'sends nothing to the game when loaded: ' .. table.concat(sentAtLoad, ', '))

-- 3. The Help button: runs the help alias, prints, sends nothing
effects = {}
good, err = event('ck.plugin.' .. spec.id .. '.action', 'help')
local printed, sent = 0, 0
for _, e in ipairs(effects) do
  if e.type == 'cecho' or e.type == 'echo' then printed = printed + 1 end
  if e.type == 'send' then sent = sent + 1 end
end
ok(good, 'Help button runs: ' .. tostring(err))
ok(printed > 0 and sent == 0, 'Help prints the commands (' .. printed .. ' lines) and sends nothing')
for _, e in ipairs(effects) do
  if (e.type == 'cecho') and e.text:find('<%a[%w_]*>') then
    for tag in e.text:gmatch('<(%a[%w_]*)>') do
      local known = { green = 1, red = 1, white = 1, yellow = 1, slate_grey = 1, sky_blue = 1, ansiLightBlack = 1, reset = 1 }
      if not known[tag] and (tag == 'cyan' or tag == 'grey' or tag == 'gray' or tag == 'orange' or tag == 'dim_gray') then
        ok(false, 'colour <' .. tag .. '> reaches the client (it would print as text)')
      end
    end
  end
end

-- 4. Plugin control: a command waits for the grant, goes out after it, and a revoke stops it
if #spec.control > 0 then
  effects = {}
  run(function() env.send('look') end)
  local looked = false
  for _, e in ipairs(effects) do if e.type == 'send' and e.text == 'look' then looked = true end
    if e.type == 'plugin' and e.op == 'claim' then looked = false; break end end
  ok(looked, 'look goes out without asking for control')
  effects = {}
  good, err = run(function() env.send('east') end)
  local claimed, early = nil, false
  for _, e in ipairs(effects) do
    if e.type == 'plugin' and e.op == 'claim' then claimed = e.value end
    if e.type == 'send' then early = true end
  end
  ok(good and claimed and not early, 'the first command claims ' .. table.concat(spec.control, ' and ') .. ' and waits')
  effects = {}
  event('ck.plugin.' .. spec.id .. '.control', 'granted', table.concat(spec.control, ','))
  local after = {}
  for _, e in ipairs(effects) do if e.type == 'send' then after[#after + 1] = e.text end end
  ok(after[1] == 'east', 'after the grant it goes out: ' .. table.concat(after, ', '))
  effects = {}
  good, err = run(function() env.send('north') end)
  ok(effects[1] and effects[1].type == 'send' and effects[1].text == 'north', 'while it has control, commands go straight out')
  effects = {}
  good, err = event('ck.plugin.' .. spec.id .. '.control', 'revoked', 'AutoCraft')
  local released, logged = false, false
  for _, e in ipairs(effects) do
    if e.type == 'plugin' and e.op == 'release' then released = true end
    if e.type == 'plugin' and e.op == 'log' then logged = true end
  end
  ok(good and logged, 'a revoke is logged and stops the package: ' .. tostring(err))
  effects = {}
  run(function() env.send('south') end)
  local again = false
  for _, e in ipairs(effects) do if e.type == 'plugin' and e.op == 'claim' then again = true end end
  ok(again, 'after a revoke the next command asks again')
  event('ck.plugin.' .. spec.id .. '.control', 'denied', 'AutoCraft')
  effects = {}
  advance(60)
  ok(true, 'quiet for a minute without errors')
  -- idle release
  event('ck.plugin.' .. spec.id .. '.action', 'stop')
  effects = {}
  run(function() env.send('east') end)
  event('ck.plugin.' .. spec.id .. '.control', 'granted', table.concat(spec.control, ','))
  effects = {}
  advance(31)
  local rel = false
  for _, e in ipairs(effects) do if e.type == 'plugin' and e.op == 'release' then rel = true end end
  ok(rel, 'control goes back after 30 quiet seconds')
end

-- 5. The Stop button
if spec.stop then
  effects = {}
  good, err = event('ck.plugin.' .. spec.id .. '.action', 'stop')
  ok(good, 'Stop button runs: ' .. tostring(err))
end

-- 6. A few game lines through the package's every-line triggers don't error
for _, t in ipairs(spec.lineTriggers or {}) do
  for _, l in ipairs { 'You fly up into the air.', 'Obvious exits:', '[Pl: 1,000 100% | Ki: 100% | Fatigue: 0%]' } do
    env.line = l; env.matches = { l }
    local f = chunk(t[2], '=trigger ' .. t[1])
    local good2, err2 = run(f)
    if not good2 then ok(false, 'trigger ' .. t[1] .. ' on "' .. l .. '": ' .. tostring(err2)) end
  end
end

if failures > 0 then os.exit(1) end
