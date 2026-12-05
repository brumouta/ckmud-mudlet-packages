-- Gumshoe for Mudlet and the CKMud client, part 3 of 3: what the Mudlet package did with an XML
-- trigger and alias, repeat (fully auto), and in the CKMud client the Plugins dashboard card and
-- plugin control. Everything here works in both, except where it checks CLIENT.
local G = gum
local CLIENT = G.client
local ID = 'gumshoe'   -- the same id as in mud.plugin.register below
local P

-- Mudlet runs scripts again when they are saved: drop what the last run created first.
for _, t in ipairs(G.temp or {}) do
  if t[1] == 'trigger' then killTrigger(t[2]) elseif t[1] == 'alias' then killAlias(t[2]) else killTimer(t[2]) end
end
if G.rep then for _, k in ipairs{ 'timer', 'watchdog', 'park', 'hold' } do if G.rep[k] then killTimer(G.rep[k]) end end end
G.temp = {}
local function keep(kind, id) G.temp[#G.temp + 1] = { kind, id }; return id end

-- The XML trigger "gum Every line" (^.*$): every line goes to gum.line.
-- Hosts hand the line over differently: Mudlet sets matches and line, others pass it to the
-- function (as text or as the match table). Take whichever is there; skip the line if none is.
local function lineText(a)
  if type(matches) == 'table' and type(matches[1]) == 'string' then return matches[1] end
  if type(a) == 'string' then return a end
  if type(a) == 'table' and type(a[1]) == 'string' then return a[1] end
  if type(line) == 'string' then return line end
end
keep('trigger', tempRegexTrigger('^.*$', function(a)
  local text = lineText(a)
  if text then gum.line(text) end
end))

-- The XML alias ^gum(?:\s+(\w+)(?:\s+(.+))?)?$ : gum [command [argument]]
if CLIENT then
  mud.alias('gum', function(rest)
    local c, arg = rest:match('^([%w_]+)%s*(.-)%s*$')
    if rest ~= '' and not c then c = rest end
    G.command(c, arg ~= '' and arg or nil)
  end)
else
  keep('alias', tempAlias([[^gum(?:\s+(\w+)(?:\s+(.+))?)?$]], function()
    local function arg(s) if s and s ~= '' then return s end end
    G.command(arg(matches[2]), arg(matches[3]))
  end))
end

-- Repeat survives the script running again (an update, a save in the editor): it was on, it
-- comes back on once everything below is set up. Quitting Mudlet still turns it off.
local repeatWasOn = not CLIENT and G.rep and G.rep.on
G.rep = { on = false }   -- repeat (fully auto), see below
local rep = G.rep
local setRepeat, setWait -- defined with the repeat section

-- `gum auto on|off` also moves the dashboard switch; `gum repeat [on|off]` is added here.
local command = G.command
G.command = function(c, arg)
  if c == 'repeat' then
    local where = arg and arg:match('^wait%s*(.-)$')
    if where then return setWait(where) end
    if arg == 'on' then setRepeat(true, 'command') elseif arg == 'off' then setRepeat(false, 'command')
    elseif arg == nil then setRepeat(not rep.on, 'command')
    else G.info('yellow', 'gum set repeat on or off') end
    return
  end
  -- gum update: in Mudlet, the latest gumshoe.xml from the release (it replaces an old
  -- Gumshoe.mpackage too); the client updates its plugins itself
  if c == 'update' then
    if CLIENT or type(CKMudUpdate) ~= 'function' then return G.info('yellow', 'The client updates its plugins itself: see Plugins') end
    return CKMudUpdate('Gumshoe', 'gumshoe.xml', function() return gum.VERSION end)
  end
  command(c, arg)
  if c == 'auto' then
    if P then P.configure('auto', G.auto == true) end
    if not G.auto and rep.on then setRepeat(false, 'command') end
  end
end
-- the client updates plugins itself: no gum update there
if CLIENT then for i = #G.HELP, 1, -1 do if G.HELP[i][1]:find('^gum update') then table.remove(G.HELP, i) end end end
-- gum set repeat / gum set wait, listed after level and before the "more" commands
local at = #G.HELP + 1
for i, h in ipairs(G.HELP) do if h[3] == 'more' then at = i; break end end
table.insert(G.HELP, at, { 'gum set wait jaco|<commands>', 'Between cases repeat waits at Jaco, then sends these (; between them)', 'set' })
table.insert(G.HELP, at, { 'gum set repeat on|off', 'Fully auto: open the next case by itself when Jaco has it (20 minutes)', 'set' })
G.SETTINGS[#G.SETTINGS + 1] = { 'repeat', 'on|off', function() return rep.on and 'on' or 'off' end, 'open the next case by itself' }
G.SETTINGS[#G.SETTINGS + 1] = { 'wait', 'jaco|<commands>', function() return rep.wait or 'jaco' end, 'what repeat does between cases' }

-- Plugin control (CKMud client): Gumshoe asks for movement before it walks, so another plugin
-- can't steer the character at the same time, and hands it back once it stops. Every walk starts
-- in G.run, G.go or G.toJaco (also when gum auto starts the run by itself), so those wait for the
-- grant. Mudlet has no plugin control, so there Gumshoe walks straight away.
local control = { owned = false, pending = nil, timer = nil, idle = 0 }
local shown   -- the last status sent to the dashboard (see the tick at the end)
local function release()
  if control.timer then killTimer(control.timer); control.timer = nil end
  control.pending = nil; control.idle = 0
  if control.owned and P then P.release() end
  control.owned = false
end
local stop = G.stop
if CLIENT then
  local function needsMovement(name)
    local walk = G[name]
    G[name] = function(...)
      if control.owned then control.idle = 0; return walk(...) end
      local args = { ... }
      control.pending = function() return walk(unpack(args)) end
      if control.timer then killTimer(control.timer) end
      control.timer = tempTimer(10, function()
        control.timer = nil
        if control.pending then control.pending = nil; G.info('yellow', 'Plugin control did not give Gumshoe movement. Try again when other plugins stop.') end
      end)
      if P then P.status{ state = 'Waiting', detail = 'Waiting for movement control' }; shown = nil end
      P.claim{ 'movement' }
    end
  end
  needsMovement('run'); needsMovement('go'); needsMovement('toJaco')
  G.stop = function(...) local r = stop(...); release(); return r end

  registerAnonymousEventHandler('ck.plugin.' .. ID .. '.control', function(_, result, owner)
    if result == 'granted' then
      if control.timer then killTimer(control.timer); control.timer = nil end
      local go = control.pending
      control.pending = nil
      if go then control.owned = true; control.idle = 0; go()
      elseif not control.owned and P then P.release() end
    elseif result == 'denied' or result == 'revoked' then
      local was = control.owned or control.pending
      control.owned = false; control.pending = nil
      if control.timer then killTimer(control.timer); control.timer = nil end
      if G.running then stop() end
      if was then
        if rep.on then
          G.info('yellow', 'Movement is with ' .. tostring(owner or 'another activity') .. ': repeat tries again in 2 minutes.')
          rep.retry(120)
        else
          G.info('yellow', 'Movement went to ' .. tostring(owner or 'another activity') .. ': Gumshoe stopped. Run it again when ready.')
        end
      end
    end
  end)
end

-- Repeat (fully auto): after each case, open the next one by itself as soon as Jaco has it.
-- Jaco has a new case 20 minutes after the last one is finished; Gumshoe already tracks that in
-- G.nextCase (G.caseOver). Repeat turns Auto on, so every case is also run and accused by itself.
-- If no case finishes within 30 minutes of opening one (no case from Jaco, a walk that stopped),
-- it tries again. gum stop or gum set repeat off ends it. In the client the dashboard setting keeps it
-- on across logins; in Mudlet it lasts until Mudlet closes.
local WATCHDOG = 30 * 60
local function cancel(name) if rep[name] then killTimer(rep[name]); rep[name] = nil end end

-- Other Mudlet packages (Autolearn) can step aside for a repeat case. Mudlet events:
--   gumshoe.repeat.starting  a case is about to start: call gum.hold(name) to make it wait until
--                            gum.release(name) (finish a fight, wake up; at most 3 minutes), or
--                            gum.hold(name, seconds) for longer (IcerTrain: a training session)
--   gumshoe.repeat.done      back at Jaco after a case (or repeat turned off): set
--                            gum.rep.claimed = name to carry on instead of the repeat wait commands
local HOLD_MAX = 180
local function raise(ev) if type(raiseEvent) == 'function' then pcall(raiseEvent, ev) end end
rep.holds = rep.holds or {}
function G.hold(who, secs)
  rep.holds[who or '?'] = true
  if tonumber(secs) then rep.holdFor = math.max(rep.holdFor or HOLD_MAX, tonumber(secs)) end
end
function G.release(who)
  rep.holds[who or '?'] = nil
  if rep.go and not next(rep.holds) then local go = rep.go; rep.go = nil; cancel('hold'); go() end
end
local startCase
local function schedule(delay)
  cancel('timer')
  rep.at = getEpoch() + delay
  rep.timer = tempTimer(delay, startCase)
end
startCase = function()
  rep.timer, rep.at = nil, nil
  if not rep.on then return end
  if G.running or control.pending then return schedule(60) end   -- busy: look again in a minute
  cancel('watchdog')
  local function watch()
    rep.watchdog = nil
    if not rep.on then return end
    if G.running then rep.watchdog = tempTimer(300, watch); return end   -- still on it: check again later
    G.info('yellow', 'Repeat: no case finished in 30 minutes, trying again'); startCase()
  end
  rep.watchdog = tempTimer(WATCHDOG, watch)
  rep.holds, rep.go, rep.holdFor = {}, nil, nil
  raise('gumshoe.repeat.starting')
  local function go()
    if not rep.on then return end
    G.info('green', 'Repeat: off to Jaco for the next case (gum set repeat off to stop)')
    G.toJaco()
  end
  if not next(rep.holds) then return go() end
  local who = {}
  for k in pairs(rep.holds) do who[#who + 1] = k end
  G.info('white', 'Repeat: waiting for ' .. table.concat(who, ', ') .. ' before the next case')
  rep.go = go
  cancel('hold')
  rep.hold = tempTimer(rep.holdFor or HOLD_MAX, function()
    rep.hold = nil
    if rep.go then rep.holds = {}; local g = rep.go; rep.go = nil; g() end
  end)
end
local function untilJaco(extra) return math.max(0, (G.cooldownLeft and G.cooldownLeft()) or 0) + extra end
rep.retry = function(delay) if rep.on then schedule(delay) end end

setRepeat = function(on, from)
  if on == rep.on then
    if from == 'command' then
      local left = rep.at and math.floor(math.max(0, rep.at - getEpoch()))
      G.info('white', 'Repeat is already ' .. (on and 'on' or 'off') .. (on and left
        and (': next case in ' .. ('%d:%02d'):format(math.floor(left / 60), left % 60)) or ''))
    end
    return
  end
  rep.on = on
  if from == 'command' and P then P.configure('repeat', on) end
  if on then
    if not G.auto then G.auto = true; if P then P.configure('auto', true) end end
    -- at login, give the session a moment before walking anywhere
    if not G.running then schedule(untilJaco(from == 'saved' and 15 or 5)) end
    local left = math.floor(math.max(0, (rep.at or getEpoch()) - getEpoch()))
    G.info('green', 'Repeat on: ' .. (G.running and 'the next case opens by itself when this one is done'
      or ('next case in ' .. ('%d:%02d'):format(math.floor(left / 60), left % 60))) .. '. gum set repeat off to stop.')
  else
    cancel('timer'); cancel('watchdog'); cancel('park'); cancel('hold'); rep.at, rep.go = nil, nil
    G.info('white', 'Repeat off')
    raise('gumshoe.repeat.done')
  end
end

-- Where to wait between cases: always first to Jaco on the Front Steps, then, if set, your own
-- commands from there (; between them, your aliases work too). Kept in a file.
local function waitFile() return getMudletHomeDir and (getMudletHomeDir() .. '/gumshoe_repeat.lua') end
do
  local f, saved = waitFile(), {}
  if f and table.load and ((io.exists and io.exists(f)) or (io.open and io.open(f))) then pcall(table.load, f, saved) end
  if type(saved.wait) == 'string' and saved.wait ~= '' then rep.wait = saved.wait end
end
local function describeWait()
  if not rep.wait then return 'at Jaco on the Front Steps' end
  return 'at Jaco on the Front Steps, then: ' .. rep.wait
end
setWait = function(where)
  if where ~= '' then
    if where == 'jaco' or where == 'default' then rep.wait = nil else rep.wait = where end
    local f = waitFile()
    if f and table.save then pcall(table.save, f, { wait = rep.wait or '' }) end
  end
  G.info('green', 'Repeat waits for the next case ' .. describeWait())
end
if repeatWasOn then setRepeat(true, 'reload') end

-- After a case: once the culprit is dead (the fight is over), head back to Jaco and wait there.
-- If no death is seen within a minute of Case closed, go anyway.
local function park(delay)
  cancel('park')
  rep.park = tempTimer(delay, function()
    rep.park = nil
    if not rep.on or G.running then return end
    G.toJaco(nil, function()
      rep.claimed = nil
      raise('gumshoe.repeat.done')
      if rep.claimed then return G.info('green', 'Repeat: ' .. rep.claimed .. ' carries on until the next case') end
      if not rep.wait then return G.info('green', 'Repeat: waiting with Jaco for the next case') end
      G.info('green', 'Repeat: at Jaco, now: ' .. rep.wait)
      for raw in rep.wait:gmatch('[^;]+') do
        local part = raw:match('^%s*(.-)%s*$')
        if part ~= '' then
          if type(expandAlias) == 'function' then expandAlias(part, false) else send(part, false) end
        end
      end
    end)
  end)
end

-- A case that stops on a problem (a walk that lost its way): try again in a minute instead of
-- waiting out the 30-minute watchdog. At most 3 times a case, then the watchdog takes over.
G.onHalt = function()
  -- (a next case already planned, e.g. waiting out Jaco's 20 minutes: leave that be)
  if not rep.on or rep.timer then return end
  rep.halts = (rep.halts or 0) + 1
  if rep.halts > 3 then return end
  cancel('watchdog')
  G.info('yellow', 'Repeat: the case stopped, trying again in a minute')
  schedule(60)
end
local caseOver = G.caseOver
G.caseOver = function(...)
  local r = caseOver(...)
  rep.halts = 0
  if rep.on then cancel('watchdog'); schedule(untilJaco(5)); park(60) end
  return r
end
G.onCulpritDead = function() if rep.on then park(2) end end
local stopWalking = G.stop
G.stop = function(...)
  local r = stopWalking(...)
  if rep.on then setRepeat(false, 'command') end
  return r
end

-- The version, also written out in mud.plugin.register below (test.lua checks they match)
G.VERSION = '1.18.1'

if not CLIENT then
  -- Mudlet: show it in Package Manager. An .xml package has no config.lua, so its name, version,
  -- author and description are set here, on the installed copy (named after the file: gumshoe).
  -- From a timer as well: while Mudlet installs the file, the package isn't listed yet.
  local function packageInfo()
    if type(setPackageInfo) ~= 'function' or type(getPackages) ~= 'function' then return end
    for _, name in ipairs(getPackages()) do
      if name:lower():match('^gumshoe') then
        for key, value in pairs{ title = 'Gumshoe: Briefs mansion cases', version = G.VERSION, author = 'Vorrac',
            description = "Jaco's party mysteries at the Briefs house (help mansion). Type gum help for commands." } do
          pcall(setPackageInfo, name, key, value)
        end
      end
    end
  end
  packageInfo()
  keep('timer', tempTimer(1, packageInfo))
  return
end
-- ---------------------------------------------------------------- CKMud client only from here

local function configure(values, from)
  if type(values) ~= 'table' then return end
  if values.auto ~= nil then
    G.auto = values.auto == true
    if not G.auto and rep.on then setRepeat(false, 'command') end
  end
  if type(values.difficulty) == 'string' then G.difficulty = values.difficulty:lower() end
  if values['repeat'] ~= nil then setRepeat(values['repeat'] == true, from) end
end
local function decode(value)
  local ok, v = pcall(yajl.to_value, value)
  if ok then return v end
end

registerAnonymousEventHandler('ck.plugin.' .. ID .. '.ready', function(_, encoded) configure(decode(encoded), 'saved') end)
registerAnonymousEventHandler('ck.plugin.' .. ID .. '.setting', function(_, key, encoded)
  local value = decode(encoded)
  if value ~= nil then configure({ [key] = value }, 'setting') end
end)
registerAnonymousEventHandler('ck.plugin.' .. ID .. '.action', function(_, key) G.command(key) end)

G.onLevel = function(level) if P then P.configure('difficulty', level:sub(1, 1):upper() .. level:sub(2)) end end
local help = {}
for _, h in ipairs(G.HELP) do help[#help + 1] = { command = h[1], description = h[2] } end

P = mud.plugin.register{
  -- Written out (not variables) so the catalog tools can read them. Raise the version on every
  -- change, so the client offers the update (1.15.5: a normal case when hard is above your rank).
  api = 1, id = 'gumshoe', name = 'Gumshoe', version = '1.18.1',
  description = "Jaco's party mysteries at the Briefs house (help mansion): walks the house, searches every room, questions every guest, opens the sealed rooms, confronts the secrets and works out who did it.",
  settings = {
    { key = 'auto', label = 'After Open case: run it and accuse when sure', type = 'boolean', default = true },
    { key = 'difficulty', label = 'Case difficulty', type = 'choice', options = { 'Easy', 'Normal', 'Hard' }, default = 'Hard' },
    { key = 'repeat', label = 'Repeat: open the next case by itself every 20 minutes (fully auto)', type = 'boolean', default = false },
  },
  actions = {
    { key = 'case', label = 'Open case' }, { key = 'run', label = 'Run' }, { key = 'stop', label = 'Stop' },
    { key = 'solve', label = 'Solve' }, { key = 'status', label = 'Status' }, { key = 'cd', label = 'Next case' },
  },
  help = { summary = 'gum opens a case with Jaco (needs the return capsule, or instant transmission to Bulma), '
    .. 'then does the legwork and solves it. gum set shows the settings. Everything is also on the buttons.', commands = help },
}

-- Dashboard status: what the case is doing, or how long until Jaco has the next one.
mud.tick(1, function()
  -- Hand movement back after 3 idle seconds (gum auto starts its run about 1 s after the case).
  if control.owned and not G.running and not control.pending then
    control.idle = control.idle + 1
    if control.idle >= 3 then release() end
  end
  if control.pending then return end
  local s
  if G.running then
    local c = G.case or {}
    s = { state = 'Running', detail = (c.title or 'Case') .. ' · evidence ' .. (G.evFound or 0) .. ' of '
      .. (G.evTotal or '?') .. (G.room and (' · ' .. G.room) or '') }
  else
    local left = G.cooldownLeft and G.cooldownLeft()
    if rep.on and rep.at then
      s = { state = 'Waiting', detail = 'Repeat on: next case opens by itself', deadline = math.floor(rep.at * 1000) }
    elseif left and left > 0 then
      s = { state = 'Waiting', detail = 'Next case from Jaco', deadline = G.nextCase * 1000 }
    else
      s = { state = 'Stopped', detail = 'Ready: Open case, or gum' }
    end
  end
  local key = s.state .. '|' .. s.detail .. '|' .. tostring(s.deadline)
  if key ~= shown then shown = key; P.status(s) end
end)
