-- Autolearn: Mudlet environment simulator + package test. Run from the repo root:
--   lua tests/Autolearn_test.lua
-- Runs the real package sources (packages/Autolearn/package.json order) with stubbed Mudlet APIs
-- and feeds real game lines through AL.line, the package's every-line trigger.

local ROOT = "packages/Autolearn"
local function readfile(path)
  local f = io.open(path, "r")
  if not f then return nil end
  local s = f:read("*a"); f:close(); return s
end

---------------------------------------------------------------------------
-- Test bookkeeping
---------------------------------------------------------------------------
local failures = {}
local passes = 0
local function check(cond, msg)
  if cond then
    passes = passes + 1
    print("PASS: " .. msg)
  else
    table.insert(failures, msg)
    print("FAIL: " .. msg)
  end
end

---------------------------------------------------------------------------
-- Lua 5.1 compat + Mudlet utility globals
---------------------------------------------------------------------------
unpack = table.unpack

-- Mudlet runs Lua 5.1, where string.format("%s", nil) is an ERROR; fengari is
-- 5.3 and quietly prints "nil". Enforce the 5.1 behaviour so the simulation
-- catches format bugs that would abort a real render.
local _format = string.format
function string.format(fmt, ...)
  local args = { ... }
  local n = select("#", ...)
  local i = 0
  for spec in fmt:gmatch("%%[-+ #0-9.]*([diouxXeEfgGqsc])") do
    i = i + 1
    if i <= n or args[i] == nil then
      local v = args[i]
      if v == nil then
        error(("bad argument #%d to 'format' (no value)"):format(i + 1), 2)
      end
      if spec == "d" or spec == "i" or spec == "f" then
        if tonumber(v) == nil then
          error(("bad argument #%d to 'format' (number expected, got %s)"):format(i + 1, type(v)), 2)
        end
      end
    end
  end
  return _format(fmt, ...)
end

loadstring = function(s) return load(s) end

local smt = getmetatable("").__index

function smt.split(s, sep)
  sep = sep or " "
  local out, pos = {}, 1
  while true do
    local a, b = string.find(s, sep, pos, true)
    if not a then
      table.insert(out, string.sub(s, pos))
      break
    end
    table.insert(out, string.sub(s, pos, a - 1))
    pos = b + 1
  end
  return out
end
function smt.starts(s, p) return string.sub(s, 1, #p) == p end
function smt.ends(s, p) return p == "" or string.sub(s, -#p) == p end
function smt.trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
function smt.title(s) return s:sub(1, 1):upper() .. s:sub(2):lower() end

function table.contains(t, v)
  for _, x in pairs(t) do if x == v then return true end end
  return false
end
function table.keys(t)
  local out = {}
  for k in pairs(t) do table.insert(out, k) end
  return out
end
function table.n_union(a, b)
  local out, seen = {}, {}
  for _, v in ipairs(a) do if not seen[v] then seen[v] = true; table.insert(out, v) end end
  for _, v in ipairs(b) do if not seen[v] then seen[v] = true; table.insert(out, v) end end
  return out
end
function table.n_filter(t, fn)
  local out = {}
  for _, v in ipairs(t) do if fn(v) then table.insert(out, v) end end
  return out
end

-- Mudlet's f-string interpolation
function f(s)
  local env = setmetatable({}, { __index = _G })
  local i = 1
  while true do
    local n, v = debug.getlocal(2, i)
    if not n then break end
    if n:sub(1, 1) ~= "(" then env[n] = v end
    i = i + 1
  end
  -- Mudlet's f-strings see the caller's LOCALS and globals, but NOT upvalues
  -- (file-level locals). Resolving them here would hide real "nil" bugs.
  return (s:gsub("%b{}", function(block)
    local expr = block:sub(2, -2)
    local fn, err = load("return " .. expr, "f-expr", "t", env)
    if not fn then error("f parse error in [" .. expr .. "]: " .. tostring(err), 0) end
    local ok, res = pcall(fn)
    if not ok then error("f eval error in [" .. expr .. "]: " .. tostring(res), 0) end
    return tostring(res)
  end))
end

---------------------------------------------------------------------------
-- Mudlet API stubs
---------------------------------------------------------------------------
SENT = {}
MSDP_SENT = {}
LOG = {}
TIMERS = {}
HANDLERS = {}
TRIGGER_STATE = {}
SPEEDWALKS = {}
fake_epoch = 1000000
connected = true

local function log(...)
  local parts = {}
  for _, v in ipairs({ ... }) do table.insert(parts, tostring(v)) end
  table.insert(LOG, table.concat(parts, " "))
end

function cecho(s) log("[cecho]", s) end
function echo(s) log("[echo]", s) end
function display(v) log("[display]", tostring(v)) end
local realprint = print
function print(...) log("[print]", ...) end

function send(cmd, _echo) table.insert(SENT, cmd); log("SEND >", cmd) end
function sendMSDP(...) table.insert(MSDP_SENT, { ... }); log("MSDP >", ...) end

function raiseEvent(event, ...)
  local hs = HANDLERS[event]
  if not hs then return end
  for key, h in pairs(hs) do
    if h.once then hs[key] = nil end
    local ok, err = pcall(h.func, event, ...)
    if not ok then
      check(false, "handler '" .. tostring(key) .. "' for event '" .. event .. "' errored: " .. tostring(err))
    end
  end
end

function registerNamedEventHandler(user, name, event, func)
  HANDLERS[event] = HANDLERS[event] or {}
  HANDLERS[event][user .. "/" .. name] = { func = func }
  return true
end
local anon_id = 0
function registerAnonymousEventHandler(event, func, once)
  anon_id = anon_id + 1
  HANDLERS[event] = HANDLERS[event] or {}
  HANDLERS[event]["anon" .. anon_id] = { func = func, once = once }
  return anon_id
end

function registerNamedTimer(user, name, secs, func, repeating)
  TIMERS[name] = { user = user, secs = secs, func = func, repeating = repeating }
  return true
end
function deleteNamedTimer(user, name) TIMERS[name] = nil; return true end
function tempTimer(secs, func) local ok, e = pcall(func); if not ok then check(false, "tempTimer errored: " .. tostring(e)) end end

function enableTrigger(name) TRIGGER_STATE[name] = true end
function disableTrigger(name) TRIGGER_STATE[name] = false end
function killTrigger(id) end
function setTriggerStayOpen(name, n) end

function speedwalk(path, reverse, delay) table.insert(SPEEDWALKS, { path = path, reverse = reverse }) end

TEMP_TRIGGERS = TEMP_TRIGGERS or {}
function tempRegexTrigger(pattern, func, count)
  table.insert(TEMP_TRIGGERS, { pattern = pattern, func = func, count = count })
  return #TEMP_TRIGGERS
end

function getConnectionInfo() return "ckmud.example", 4000, connected end
function getConfig()
  return { enableGMCP = false, enableMNES = true, enableMSDP = true, enableMSP = false, enableMSSP = false, enableMTTS = true }
end
function setConfig(k, v) log("setConfig", k, tostring(v)) end
function reconnect() log("RECONNECT CALLED") end
function getEpoch() return fake_epoch end
function getMudletHomeDir() return "/fakeprofile" end
function installPackage(u) log("installPackage", u) end
function uninstallPackage(n) log("uninstallPackage", n) end
function createStopWatch(name, start) return name end
WATCH_TIMES = {}
local watch_times = WATCH_TIMES
function getStopWatchTime(name) return watch_times[name] or 0 end
function resetStopWatch(name) watch_times[name] = 0 end
function alert() end
function playSoundFile() end
function disconnect() end

msdp = {}

rex = {
  split = function(s, pattern)
    -- Only pattern used by the package is "(?<=]) " - split on "] " keeping the
    -- "]". Real rex.split returns an iterator, mirror that.
    assert(pattern == "(?<=]) ", "unexpected rex.split pattern: " .. tostring(pattern))
    local out = {}
    local pos = 1
    while true do
      local a = string.find(s, "] ", pos, true)
      if not a then
        if pos <= #s then table.insert(out, string.sub(s, pos)) end
        break
      end
      table.insert(out, string.sub(s, pos, a))
      pos = a + 2
    end
    local i = 0
    return function()
      i = i + 1
      return out[i]
    end
  end
}

-- Minimal Mudlet db API
db = {}
function db:create(dbname, schema)
  local out = {}
  for sheetname, fields in pairs(schema) do
    local sheet = { __rows = {} }
    for fname in pairs(fields) do
      if fname:sub(1, 1) ~= "_" then
        sheet[fname] = { sheet = sheet, field = fname }
      end
    end
    out[sheetname] = sheet
  end
  return out
end
function db:add(sheet, row)
  for i, r in ipairs(sheet.__rows) do
    if r.name == row.name then sheet.__rows[i] = row; return end
  end
  table.insert(sheet.__rows, row)
end
function db:eq(fieldref, value) return { op = "eq", field = fieldref.field, value = value } end
function db:not_in(fieldref, list) return { op = "not_in", field = fieldref.field, list = list } end
function db:fetch(sheet, crit)
  local res = {}
  for _, r in ipairs(sheet.__rows) do
    if crit == nil or (crit.op == "eq" and r[crit.field] == crit.value) then table.insert(res, r) end
  end
  return res
end
function db:delete(sheet, crit)
  local keep = {}
  for _, r in ipairs(sheet.__rows) do
    local del
    if crit == nil then del = true
    elseif crit.op == "eq" then del = r[crit.field] == crit.value
    elseif crit.op == "not_in" then del = not table.contains(crit.list, r[crit.field])
    end
    if not del then table.insert(keep, r) end
  end
  sheet.__rows = keep
end

-- yajl: package only round-trips values through it, identity works
yajl = {
  to_string = function(v) return v end,
  to_value = function(v) return v end,
}

---------------------------------------------------------------------------
-- Package loader: the scripts in package.json order
---------------------------------------------------------------------------
local PKG = "Autolearn"

local function load_pkg_file(relpath)
  local src = readfile(ROOT .. "/" .. relpath)
  assert(src, "cannot read " .. relpath)
  local fn, err = load(src, "@" .. relpath)
  if not fn then error("SYNTAX " .. relpath .. ": " .. tostring(err)) end
  return fn
end

local function run_script(relpath)
  local ok, err = pcall(load_pkg_file(relpath))
  check(ok, "load script " .. relpath .. (ok and "" or (" -- " .. tostring(err))))
end

---------------------------------------------------------------------------
-- 1. Load all scripts in package.json order
---------------------------------------------------------------------------
realprint("=== PHASE: script load ===")
-- The shared MSDP package is installed alongside this one (packages/MSDP); load it first
do
  local src = readfile("packages/MSDP/src/MSDP.lua")
  assert(src, "cannot read packages/MSDP/src/MSDP.lua")
  local fn, err = load(src, "@MSDP.lua")
  local ok = fn and pcall(fn)
  check(ok == true, "load the shared MSDP package" .. (fn and "" or (" -- " .. tostring(err))))
end
dofile("tools/shared/CKMudUpdate.lua")   -- build.py adds it to every package

-- Autolearn 3.x was installed before: uninstalling it left its AL tables in Mudlet's Lua state,
-- e.g. API.Times already marked as set up but without the _marks 4.x keeps its times in
AL = { ck = {}, API = { Times = { __al_defaults_WAS_SET = true } } }
local PACKAGE_JSON = readfile(ROOT .. "/package.json")
for file in PACKAGE_JSON:gmatch('"file": "([^"]+)"') do run_script(file) end

check(AL ~= nil, "AL global namespace exists")

-- Type a line into the real `al` alias (regex and script from aliases.json)
local AL_ALIAS = (function()
  local src = PACKAGE_JSON:match('"aliases": %[(.-)%]%s*,%s*"triggers"')
  local script = src:match('"script": "(.-)"%s*}')
  script = script:gsub('\\n', "\n"):gsub('\\"', '"')
  return load(script)
end)()
local function al(text)
  local word0, rest0 = text:match("^(%S+)%s*(.-)%s*$")
  assert(word0 == "AL" or word0 == "Al" or word0 == "al" or word0 == "autolearn", "not an al line: " .. text)
  local w, r = rest0:match("^(%S+)%s*(.-)$")
  matches = { text, word0, w or "", (r ~= "" and r) or "" }
  local ok, err = pcall(AL_ALIAS)
  check(ok, "alias: " .. text .. (ok and "" or (" -- " .. tostring(err))))
end
check(AL and AL.API and AL.API.Learning and AL.API.Learning.toggle ~= nil, "AL.API.Learning:toggle exists")

---------------------------------------------------------------------------
-- 2. Connect: MSDP subscription
---------------------------------------------------------------------------
realprint("=== PHASE: connection ===")
raiseEvent("sysConnectionEvent")
check(#MSDP_SENT > 0 and MSDP_SENT[#MSDP_SENT][1] == "REPORT", "MSDP REPORT sent on sysConnectionEvent")
check(#LOG > 0, "log has entries")

-- 3. MSDP data arrives
realprint("=== PHASE: msdp feed ===")
local feed = {
  KI = "800", KI_MAX = "1000", GODKI = "500", GODKI_MAX = "500",
  FATIGUE = "900", FATIGUE_MAX = "1000", POWERLEVEL = "90000", POWERLEVEL_MAX = "100000",
  BASE_PL = "2000000", UBS = "50", LBS = "50", MAX_GRAVITY = "10", ROOM_GRAVITY = "1",
  CMD_STACK = "0", OPPONENT_NAME = "", OPPONENT_LEVEL = "0", OPPONENT_HEALTH = "0",
  OPPONENT_HEALTH_MAX = "0", UPDATE_EPOCH = tostring(fake_epoch),
  STR = "50", INT = "60", WIS = "70", SPD = "40", CON = "30",
  STR_BASE = "45", INT_BASE = "55", WIS_BASE = "65", SPD_BASE = "35", CON_BASE = "25",
  DAMROLL = "10", HITROLL = "10", ZENNI = "1000",
}
for k, v in pairs(feed) do
  msdp[k] = v
  raiseEvent("msdp." .. k)
end
check(AL.Player.Ki == 800, "AL.Player.Ki populated from MSDP (got " .. tostring(AL.Player.Ki) .. ")")
check(AL.Player.MaxGravity == 10, "AL.Player.MaxGravity populated")
check(AL.API:cmd_stack() == 0 and AL.API:cmd_stack_empty(), "cmd_stack read from the MSDP package")
check(AL.Target.name == "", "AL.Target.name populated")
check(AL.Player.Stats.INT == 60, "AL.Player.Stats.INT populated")

---------------------------------------------------------------------------
-- 4. Score output: name + race
---------------------------------------------------------------------------
realprint("=== PHASE: score parse ===")
local function line(l)
  local ok, err = pcall(AL.line, l)
  check(ok, "line: " .. l .. (ok and "" or (" -- " .. tostring(err))))
end
line("Score Information for: Vorrac  ")
line("Level: 10")
line("Race: Human   ")
line("See 'Status', 'Train', and 'Traits' for more information.")
line("Race: Saiyan")
check(AL.API:getRace() == "Human", "a Race: line after the score sheet isn't read")
check(AL.API:getRace() == "Human", "race parsed as Human")
check(AL.API:getName() == "Vorrac", "name parsed")

---------------------------------------------------------------------------
-- 5. learn output scraping
---------------------------------------------------------------------------
realprint("=== PHASE: skill scrape ===")
-- the learn sheet as the game prints it: border, header, then sections of two-column rows
for _, l in ipairs({
  "o---------------------------------------------------------o",
  "Technique           Req.       Technique           Req. ",
  "Physical Attacks:",
  "punch               75%        kick                Mastered",
  "roundhouse          20%",
  "Ki Attacks:",
  "kamehameha          50%        kiblast             Mastered",
  "o---------------------[ Focus Skills ]--------------------o",
  "heal                20%        meditate            Mastered",
  " Use 'slist' to show all skills available to your race",
  "punchy              10%",
}) do line(l) end
check(AL.Player.Skills.Learned["punchy"] == nil, "rows after the end of the sheet aren't read")
check(AL.Player.Skills.section == nil, "the end of the sheet closes the section")
do
  local cols = AL.Lines.columns("solar flare         Supreme    multi-form          Ultimate")
  check(#cols == 2 and cols[1][1] == "solar flare" and cols[1][2] == "Supreme" and cols[2][1] == "multi-form"
    and cols[2][2] == "Ultimate", "two columns, with spaces and dashes in skill names")
  check(#AL.Lines.columns("Technique           Req.       Technique           Req. ") == 0, "the header has no skills")
end
check(AL.Player.Skills.Learned["punch"] == true, "punch learned")
check(AL.Player.Skills.Mastered["kick"] == true, "kick mastered")
check(AL.Player.Skills.Level["punch"] == 75, "punch level 75")
check(AL.Player.Skills.Learned["kame"] == true, "kamehameha translated to kame and learned")
check(table.contains(AL.Player.Skills.Sections.Ki, "kame"), "kame in Ki section")
check(table.contains(AL.Player.Skills.Sections.Focus, "heal"), "heal in Focus section")

---------------------------------------------------------------------------
-- 6. Prompt fires
---------------------------------------------------------------------------
realprint("=== PHASE: prompt ===")
local function prompt_fn(forms) AL.line("[Pl: 90,000 | Ki: 80% | Fat: 90%]" .. (forms and (" " .. forms) or "")) end
line("[Pl: 90,000 | Ki: 80% | Fat: 90%] [FLY]")
check(AL.Toggles.firstprompt == true, "firstprompt set after prompt")
check(AL.Player.Status["FLY"] == true, "FLY status parsed")
check(AL.API:is_connected() == true, "API:is_connected() true after prompt")

---------------------------------------------------------------------------
-- 7. Toggle autolearn on
---------------------------------------------------------------------------
realprint("=== PHASE: autolearn toggle ===")
SENT = {}
matches = { "autolearn troll n;n;e", "troll", "n;n;e" }
local alias_fn = load("AL.API.Learning:toggle(matches[2], matches[3])")
ok, err = pcall(alias_fn); check(ok, "autolearn alias" .. (ok and "" or (" -- " .. tostring(err))))
check(AL.API.Mode:is(AL.API.Mode.Learning), "Mode is Learning after toggle")
check(table.contains(SENT, "learn"), "'learn' sent on enter")
check(TIMERS["AL:Learning"] ~= nil, "learning timer registered")
check(AL.API.Learning.watch_no_target == true, "no-target trigger enabled")

-- "Maybe you should land first!" while the bot runs: land
SENT = {}
local function land_fn() AL.line("Maybe you should land first!") end
line("Maybe you should land first!")
check(table.contains(SENT, "land"), "lands when told to while autolearn runs")
-- sleeping while flying: "Maybe you should land first." (a full stop): land, then sleep
SENT = {}
AL.API.State:set(AL.API.State.REST)
line("Maybe you should land first.")
check(table.concat(SENT, "|") == "land|sleep", "resting while flying: lands, then sleeps (sent: " .. table.concat(SENT, " | ") .. ")")
AL.API.State:set(AL.API.State.NORMAL)

---------------------------------------------------------------------------
-- 8. Bot tick: should send a skill at the target
---------------------------------------------------------------------------
realprint("=== PHASE: bot ticks ===")
SENT = {}
ok, err = pcall(TIMERS["AL:Learning"].func)
check(ok, "do_learning tick 1" .. (ok and "" or (" -- " .. tostring(err))))
local attacked = false
for _, c in ipairs(SENT) do
  if c:find("troll", 1, true) or c:find("focus", 1, true) then attacked = true end
end
check(attacked, "bot sent a skill/attack on tick (sent: " .. table.concat(SENT, " | ") .. ")")

-- another prompt between ticks (the event loop keeps running)
line("[Pl: 90,000 | Ki: 80% | Fat: 90%]")

---------------------------------------------------------------------------
-- 8b. Costs from the attack table: an expensive skill waits while cheaper ones train
---------------------------------------------------------------------------
realprint("=== PHASE: affordable skills first ===")
do
  local P = AL.Player
  P.Skills.Learned["finalk"] = true; P.Skills.Level["finalk"] = 10
  table.insert(P.Skills.Sections.Ki, 1, "finalk")          -- finalk costs 1000 ki, kame 20
  P.Ki, P.MaxKi, P.Fatigue, P.MaxFatigue = 500, 1000, 1000, 1000
  SENT = {}
  ok, err = pcall(TIMERS["AL:Learning"].func)
  check(ok, "tick with low ki" .. (ok and "" or (" -- " .. tostring(err))))
  check(table.contains(AL.API.Learning.to_learn.energy, "finalk"), "finalk is waiting to be trained")
  check(table.contains(SENT, "kame troll") and not table.contains(SENT, "finalk troll"),
    "not enough ki for finalk: kame trains instead (sent: " .. table.concat(SENT, " | ") .. ")")
  P.Ki = 1
  SENT = {}
  ok, err = pcall(TIMERS["AL:Learning"].func)
  check(ok, "tick with no ki" .. (ok and "" or (" -- " .. tostring(err))))
  check(table.contains(SENT, "roundhouse troll") or table.contains(SENT, "punch troll"), "out of ki: a fatigue skill trains (sent: " .. table.concat(SENT, " | ") .. ")")
  P.Ki = 1000
  SENT = {}
  ok, err = pcall(TIMERS["AL:Learning"].func)
  local trained = false
  for _, sk in ipairs(AL.API.Learning.to_learn.energy) do
    if table.contains(SENT, sk .. " troll") then trained = true end
  end
  check(trained, "enough ki again: an energy skill trains (sent: " .. table.concat(SENT, " | ") .. ")")
  P.Skills.Mastered["finalk"] = true; P.Skills.Level["finalk"] = 100
end

---------------------------------------------------------------------------
-- 9. Everything mastered + tired -> rest cycle
---------------------------------------------------------------------------
realprint("=== PHASE: rest cycle ===")
for _, sk in ipairs({ "punch", "kame", "heal", "roundhouse" }) do
  AL.Player.Skills.Mastered[sk] = true
  AL.Player.Skills.Level[sk] = 100
end
AL.Player.UBS = 100
AL.Player.LBS = 100
-- Nothing affordable: too tired to use even the newly learnable skills
AL.Player.Ki = 1
AL.Player.Fatigue = 1
SENT = {}
SPEEDWALKS = {}
ok, err = pcall(TIMERS["AL:Learning"].func)
check(ok, "do_learning tick 2 (rest)" .. (ok and "" or (" -- " .. tostring(err))))
check(#SPEEDWALKS == 1, "speedwalked to rest spot")
raiseEvent("sysSpeedwalkFinished")
check(table.contains(SENT, "sleep"), "sent sleep after speedwalk")
check(AL.API.State:is(AL.API.State.REST), "state is REST")

-- fully rested -> wake up and walk back
AL.Player.Ki = 1000; AL.Player.Pl = 100000; AL.Player.Fatigue = 1000; AL.Player.GK = 500
AL.Player.MaxKi = 1000; AL.Player.MaxPl = 100000; AL.Player.MaxFatigue = 1000; AL.Player.MaxGK = 500
SENT = {}
ok, err = pcall(TIMERS["AL:Learning"].func)
check(ok, "do_learning tick 3 (wake)" .. (ok and "" or (" -- " .. tostring(err))))
check(table.contains(SENT, "wake"), "sent wake when rested")
raiseEvent("sysSpeedwalkFinished")
check(AL.API.State:is(AL.API.State.NORMAL), "state back to NORMAL after return walk")

---------------------------------------------------------------------------
-- 9b. "You lack sufficient god ki to use that technique!": set that skill aside,
--     train the ones using ki/fatigue first, rest only when nothing else can be done
---------------------------------------------------------------------------
realprint("=== PHASE: out of god ki ===")
do
  local L = AL.API.Learning
  local god_ki_fn = load("AL.API.Learning:out_of_god_ki()")   -- the trigger's script
  -- Something left to train for this phase: two attacks, both affordable
  for _, sk in ipairs({ "finger", "dsphere" }) do
    AL.Player.Skills.Learned[sk] = true
    AL.Player.Skills.Mastered[sk] = nil
  end
  AL.Player.GK = 50                                  -- low god ki, everything else full

  SENT = {}
  pcall(TIMERS["AL:Learning"].func)
  local first = SENT[1]
  check(first ~= nil, "tick trains a skill (sent: " .. table.concat(SENT, " | ") .. ")")
  ok, err = pcall(god_ki_fn); check(ok, "out-of-god-ki trigger script" .. (ok and "" or (" -- " .. tostring(err))))
  local skill = first and first:match("^(%S+)")
  check(skill and L:gk_blocked_skill(skill), "the skill that hit the god ki wall is set aside: " .. tostring(skill))

  SENT, SPEEDWALKS = {}, {}
  pcall(TIMERS["AL:Learning"].func)
  check(#SPEEDWALKS == 0 and SENT[1] ~= nil and not SENT[1]:find(skill, 1, true),
        "keeps training another skill instead of resting (sent: " .. table.concat(SENT, " | ") .. ")")

  -- Nothing else affordable: now it rests (god ki isn't full, so it isn't "rested")
  AL.Player.Ki, AL.Player.Fatigue = 1, 1
  SENT, SPEEDWALKS = {}, {}
  pcall(TIMERS["AL:Learning"].func)
  check(#SPEEDWALKS == 1, "rests once nothing else can be trained")
  raiseEvent("sysSpeedwalkFinished")
  check(AL.API.State:is(AL.API.State.REST), "sleeping")
  AL.Player.Ki, AL.Player.Fatigue = AL.Player.MaxKi, AL.Player.MaxFatigue
  SENT = {}
  pcall(TIMERS["AL:Learning"].func)
  check(not table.contains(SENT, "wake"), "stays asleep while god ki isn't full")
  AL.Player.GK = AL.Player.MaxGK
  SENT = {}
  pcall(TIMERS["AL:Learning"].func)
  check(table.contains(SENT, "wake"), "wakes once god ki is full")
  raiseEvent("sysSpeedwalkFinished")

  -- Back at the target with full god ki: the set-aside skill is tried again
  SENT = {}
  pcall(TIMERS["AL:Learning"].func)
  check(not L:gk_blocked_skill(skill), "set-aside skill released once god ki is full")
  check(SENT[1] ~= nil and SENT[1]:find(skill, 1, true), "and it's trained again (sent: " .. table.concat(SENT, " | ") .. ")")
  for _, sk in ipairs({ "finger", "dsphere" }) do AL.Player.Skills.Mastered[sk] = true end
end

---------------------------------------------------------------------------
-- 10. no-target trigger + toggle off
---------------------------------------------------------------------------
realprint("=== PHASE: no-target + toggle off ===")
local set_const = AL.ck
SENT = {}
line("learn troll who?")
check(table.contains(SENT, "crecall"), "the way back (from the start path) sent (sent: " .. table.concat(SENT, " | ") .. ")")

matches = { "autolearn", nil, nil }
ok, err = pcall(alias_fn); check(ok, "autolearn toggle off" .. (ok and "" or (" -- " .. tostring(err))))
check(AL.API.Mode:is(AL.API.Mode.Interactive), "Mode back to Interactive")
check(TIMERS["AL:Learning"] == nil, "learning timer deleted")
SENT = {}
pcall(land_fn)
check(not table.contains(SENT, "land"), "doesn't land when autolearn is off (your own commands)")
pcall(load("AL.API.Learning:out_of_god_ki()"))
check(not next(AL.API.Learning.gk_blocked), "the god ki message is ignored when autolearn is off")

---------------------------------------------------------------------------
-- 11. Ultra training gate: GK >= 500 * (100 - level) / 100 + 5 (nil level -> 1)
---------------------------------------------------------------------------
realprint("=== PHASE: ultra_ok formula ===")
AL.Player.Skills.Learned["ultra instinct"] = true
AL.Player.Skills.Level["ultra instinct"] = 50
matches = { "autolearn troll n;n;e", "troll", "n;n;e" }
ok, err = pcall(alias_fn); check(ok, "autolearn toggle for ultra phase" .. (ok and "" or (" -- " .. tostring(err))))
check(AL.API.Mode:is(AL.API.Mode.Learning), "Learning mode on for ultra phase")

local function sent_ultra(name)
  for _, c in ipairs(SENT) do
    if c:find(name, 1, true) then return true end
  end
  return false
end

-- level 50: needs GK >= 500 * 50 / 100 + 5 = 255
AL.Player.GK = 254
SENT = {}
ok, err = pcall(TIMERS["AL:Learning"].func)
check(ok, "tick ultra below threshold" .. (ok and "" or (" -- " .. tostring(err))))
check(not sent_ultra("ultra instinct"), "no ultra focus at GK 254 for level 50")

AL.Player.GK = 255
SENT = {}
ok, err = pcall(TIMERS["AL:Learning"].func)
check(ok, "tick ultra at threshold" .. (ok and "" or (" -- " .. tostring(err))))
check(sent_ultra("ultra instinct"), "ultra focus sent at GK 255 for level 50 (sent: " .. table.concat(SENT, " | ") .. ")")
check(table.contains(SENT, "urevert"), "urevert sent with ultra focus")

-- level 100 (not yet Mastered): needs only GK >= 5
AL.Player.Skills.Level["ultra instinct"] = 100
AL.Player.GK = 4
SENT = {}
ok, err = pcall(TIMERS["AL:Learning"].func)
check(ok, "tick ultra level 100 below" .. (ok and "" or (" -- " .. tostring(err))))
check(not sent_ultra("ultra instinct"), "no ultra focus at GK 4 for level 100")

AL.Player.GK = 5
SENT = {}
ok, err = pcall(TIMERS["AL:Learning"].func)
check(ok, "tick ultra level 100 at threshold" .. (ok and "" or (" -- " .. tostring(err))))
check(sent_ultra("ultra instinct"), "ultra focus sent at GK 5 for level 100")

-- freshly learned ultra with no scraped level yet: nil level treated as 1 -> 500
AL.Player.Skills.Mastered["ultra instinct"] = true
AL.Player.Skills.Learned["ultra ego"] = true
AL.Player.GK = 499
SENT = {}
ok, err = pcall(TIMERS["AL:Learning"].func)
check(ok, "tick ultra nil level below" .. (ok and "" or (" -- " .. tostring(err))))
check(not sent_ultra("ultra ego"), "no ultra focus at GK 499 for nil level")

AL.Player.GK = 500
SENT = {}
ok, err = pcall(TIMERS["AL:Learning"].func)
check(ok, "tick ultra nil level at threshold" .. (ok and "" or (" -- " .. tostring(err))))
check(sent_ultra("ultra ego"), "ultra focus sent at GK 500 for nil level")

matches = { "autolearn", nil, nil }
ok, err = pcall(alias_fn); check(ok, "toggle off after ultra phase" .. (ok and "" or (" -- " .. tostring(err))))

---------------------------------------------------------------------------
-- 12. Instant/portal training only teleports away with a configured return
---------------------------------------------------------------------------
realprint("=== PHASE: instant transmission gating ===")
-- Quiet every earlier branch: master all remaining skills, keep body maxed
for _, sk in ipairs({ "ultra ego", "superk", "machpunch", "machkick" }) do
  AL.Player.Skills.Learned[sk] = true
  AL.Player.Skills.Mastered[sk] = true
  AL.Player.Skills.Level[sk] = 100
end
AL.Player.Skills.Learned["instant"] = true -- learned but NOT mastered
AL.Player.GK = 500
AL.Player.Ki = 1000

local ck_mod = AL.ck

local function sent_instant()
  for _, c in ipairs(SENT) do
    if c:find("instant", 1, true) then return true end
  end
  return false
end
local function warnings_logged()
  local n = 0
  for _, l in ipairs(LOG) do
    if l:find("Skipping portal/instant", 1, true) then n = n + 1 end
  end
  return n
end

-- a path that can't be walked backwards (enter vort): no way back, so no teleport training
matches = { "autolearn troll n;enter vort", "troll", "n;enter vort" }
ok, err = pcall(alias_fn); check(ok, "autolearn toggle for instant phase" .. (ok and "" or (" -- " .. tostring(err))))
check(AL.API.Learning.watch_no_target == true, "no-target trigger armed even without return path")

SENT = {}
ok, err = pcall(TIMERS["AL:Learning"].func)
check(ok, "tick instant unconfigured" .. (ok and "" or (" -- " .. tostring(err))))
check(not sent_instant(), "no instant teleport without return path (sent: " .. table.concat(SENT, " | ") .. ")")
check(warnings_logged() == 1, "skip warning printed")

SENT = {}
ok, err = pcall(TIMERS["AL:Learning"].func)
check(ok, "tick instant unconfigured again" .. (ok and "" or (" -- " .. tostring(err))))
check(not sent_instant(), "still no instant teleport without return path")
check(warnings_logged() == 1, "skip warning printed only once")

-- start again with a path that can be walked back -> training may proceed
matches = { "autolearn", nil, nil }
pcall(alias_fn)
matches = { "autolearn troll n;n;e", "troll", "n;n;e" }
ok, err = pcall(alias_fn); check(ok, "autolearn again with a reversible path" .. (ok and "" or (" -- " .. tostring(err))))
SENT = {}
ok, err = pcall(TIMERS["AL:Learning"].func)
check(ok, "tick instant configured" .. (ok and "" or (" -- " .. tostring(err))))
check(table.contains(SENT, "focus 'instant' king kai"), "instant training fires with return path set")

-- after teleporting, a broke bot must walk home BEFORE trying to rest
AL.Player.Ki = 400 -- too low for another instant cast, and not rested
SENT = {}
SPEEDWALKS = {}
ok, err = pcall(TIMERS["AL:Learning"].func)
check(ok, "tick after teleport, broke" .. (ok and "" or (" -- " .. tostring(err))))
check(table.contains(SENT, "crecall"), "returns home before resting (sent: " .. table.concat(SENT, " | ") .. ")")
check(not table.contains(SENT, "sleep") and #SPEEDWALKS == 0, "no rest attempt from king kai")
check(AL.API.State:is(AL.API.State.NORMAL), "state stays NORMAL while walking home")

-- next tick: back at the target, resting may proceed (speedwalk fallback here)
SENT = {}
ok, err = pcall(TIMERS["AL:Learning"].func)
check(ok, "tick rest after returning" .. (ok and "" or (" -- " .. tostring(err))))
check(not table.contains(SENT, "crecall"), "return path not repeated once home")
check(#SPEEDWALKS == 1, "rest speedwalk only after returning home")
raiseEvent("sysSpeedwalkFinished")
check(AL.API.State:is(AL.API.State.REST), "resting after the return trip")

-- recover for the remaining checks
AL.Player.Ki = 1000
SENT = {}
ok, err = pcall(TIMERS["AL:Learning"].func)
check(ok, "tick wake after teleport rest" .. (ok and "" or (" -- " .. tostring(err))))
raiseEvent("sysSpeedwalkFinished")
check(AL.API.State:is(AL.API.State.NORMAL), "back to NORMAL after teleport rest cycle")

-- and the stranded recovery still works: '<target> who?' walks back
SENT = {}
line("kame troll who?")
check(table.contains(SENT, "crecall"), "return path sent after failed attack (sent: " .. table.concat(SENT, " | ") .. ")")

matches = { "autolearn", nil, nil }
ok, err = pcall(alias_fn); check(ok, "toggle off after instant phase" .. (ok and "" or (" -- " .. tostring(err))))

---------------------------------------------------------------------------
-- 13. Recall-based rest: recall_isolation + return_to_target, no speedwalk
---------------------------------------------------------------------------
realprint("=== PHASE: recall rest ===")
AL.Player.Skills.Mastered["instant"] = true
AL.Player.Skills.Level["instant"] = 100
-- mastering instant makes warp learnable (via superk); mark it learned so
-- the bot has genuinely nothing left to do and must rest
AL.Player.Skills.Learned["warp"] = true
AL.Player.Skills.Mastered["warp"] = true
local ck_mod2 = AL.ck
ck_mod2:set_constant("learning.recall_isolation", "")

-- organic with no path: refused
matches = { "autolearn troll", "troll", nil }
ok, err = pcall(alias_fn); check(ok, "toggle without path, unconfigured" .. (ok and "" or (" -- " .. tostring(err))))
check(AL.API.Mode:is(AL.API.Mode.Interactive), "refused without speedwalk or recall config")

-- recall_isolation set but still no path: refused, there'd be no way back
ck_mod2:set_constant("learning.recall_isolation", "recall;s;w")
ok, err = pcall(alias_fn); check(ok, "toggle without path, recall set" .. (ok and "" or (" -- " .. tostring(err))))
check(AL.API.Mode:is(AL.API.Mode.Interactive), "still refused without a path: no way back")

-- with a path: rests through recall_isolation, walks back by the path
matches = { "autolearn troll n;n", "troll", "n;n" }
ok, err = pcall(alias_fn); check(ok, "toggle with path, recall set" .. (ok and "" or (" -- " .. tostring(err))))
check(AL.API.Mode:is(AL.API.Mode.Learning), "learning mode on")

-- nothing left to train and not rested -> recall to isolation and sleep
AL.Player.Ki = 500
SENT = {}
SPEEDWALKS = {}
ok, err = pcall(TIMERS["AL:Learning"].func)
check(ok, "tick recall rest" .. (ok and "" or (" -- " .. tostring(err))))
check(table.contains(SENT, "recall") and table.contains(SENT, "w") and table.contains(SENT, "sleep"),
  "recalled to isolation and slept (sent: " .. table.concat(SENT, " | ") .. ")")
check(#SPEEDWALKS == 0, "no speedwalk used for recall rest")
check(AL.API.State:is(AL.API.State.REST), "state is REST after recall rest")

-- rested -> wake and walk back by the path
AL.Player.Ki = 1000
SENT = {}
ok, err = pcall(TIMERS["AL:Learning"].func)
check(ok, "tick recall wake" .. (ok and "" or (" -- " .. tostring(err))))
check(table.concat(SENT, ";"):find("wake;recall;s;w;s;s", 1, true),
  "woke, recalled to the rest spot and walked back by the path (sent: " .. table.concat(SENT, " | ") .. ")")
check(AL.API.State:is(AL.API.State.NORMAL), "state NORMAL after recall wake")

matches = { "autolearn", nil, nil }
ok, err = pcall(alias_fn); check(ok, "toggle off after recall rest phase" .. (ok and "" or (" -- " .. tostring(err))))

---------------------------------------------------------------------------
-- 13b. The way back comes from the path you start with
---------------------------------------------------------------------------
realprint("=== PHASE: derived return path ===")
do
  local L = AL.API.Learning
  local function dirs(p) local d = L.parse_path(p) return d and table.concat(d, ",") or "nil" end
  check(dirs("n;;n;;n;;n;;w") == "n,n,n,n,w", "parse n;;n;;n;;n;;w")
  check(dirs("n;n;n;n;w") == "n,n,n,n,w", "parse n;n;n;n;w")
  check(dirs("4n w") == "n,n,n,n,w", "parse 4n w")
  check(dirs("north, west") == "n,w", "parse north, west")
  check(dirs("n;enter vortex") == "nil", "a step that isn't a direction can't be reversed")
  ck_mod2:set_constant("learning.recall_isolation", "crecall;w")
  -- the recall gets to the rest spot (crecall alone lands at the Galactic Federation HQ), then the
  -- path backwards
  check(L.return_from("n;;n;;n;;n;;w") == "crecall;w;e;s;s;s;s", "n;;n;;n;;n;;w with recall crecall;w -> crecall;w;e;s;s;s;s (got " ..
    tostring(L.return_from("n;;n;;n;;n;;w")) .. ")")
  check(L.return_from("2ne;u") == "crecall;w;d;sw;sw", "2ne;u -> crecall;w;d;sw;sw")
  ck_mod2:set_constant("learning.recall_isolation", "")
  check(L.return_from("n;n;n;n;w") == "crecall;e;s;s;s;s", "without al recall: plain crecall, then the path backwards")
  ck_mod2:set_constant("learning.recall_isolation", "crecall;w")

  -- started with a path: rests by recall, walks back by the path
  matches = { "autolearn troll n;n;n;n;w", "troll", "n;n;n;n;w" }
  ok, err = pcall(alias_fn); check(ok, "toggle with a path" .. (ok and "" or (" -- " .. tostring(err))))
  check(AL.API.Mode:is(AL.API.Mode.Learning), "learning on")
  check(L:return_path() == "crecall;w;e;s;s;s;s", "way back derived from the path: " .. tostring(L:return_path()))
  AL.Player.Ki = 500
  SENT = {}
  ok, err = pcall(TIMERS["AL:Learning"].func)
  check(ok and table.contains(SENT, "sleep"), "rests (sent: " .. table.concat(SENT, " | ") .. ")")
  AL.Player.Ki = 1000
  SENT = {}
  ok, err = pcall(TIMERS["AL:Learning"].func)
  check(ok and table.concat(SENT, ";"):find("wake;crecall;w;e;s;s;s;s", 1, true),
    "wakes, recalls to the rest spot and walks back crecall;w;e;s;s;s;s (sent: " .. table.concat(SENT, " | ") .. ")")

  matches = { "autolearn", nil, nil }
  ok, err = pcall(alias_fn); check(ok, "toggle off" .. (ok and "" or (" -- " .. tostring(err))))
  -- started without a path: there's no way back, so it doesn't start
  matches = { "autolearn troll", "troll", nil }
  ok, err = pcall(alias_fn)
  check(ok and AL.API.Mode:is(AL.API.Mode.Interactive) and L:return_path() == "", "no path given: refused, no way back")
  local names = table.concat(AL.ck:constant_names(), ",")
  check(not names:find("return_to_target", 1, true), "learning.return_to_target is gone from AL constants")
end

---------------------------------------------------------------------------
-- 14. Config aliases
---------------------------------------------------------------------------
---------------------------------------------------------------------------
-- Tuffle racial skills: Distortion Ray and Quantum Cannon
---------------------------------------------------------------------------
realprint("=== PHASE: new melee skills ===")
do
  local function logged(text)
    for _, l in ipairs(LOG) do if l:find(text, 1, true) then return true end end
    return false
  end
  local X, tc = AL.API.Attacks.Extras, AL.Player.Attacks["thunderclap"]
  check(tc ~= nil and tc[1] == 4 and tc[2] == 0.95 and tc[3] == true and tc[4] == 1,
        "thunderclap: 4 fatigue, 95% damage on UBS, 1 round cooldown")
  check(tc and tc[6][X.daze] and tc[6][X.piercing] and tc[6][X.piercing_major],
        "thunderclap dazes and bypasses armor 20/25/30%")
  LOG = {}
  AL.API:can_use_melee_attack("thunderclap")
  check(not logged("Unknown Melee"), "no more 'Unknown Melee thunderclap' error")

  local sdf = AL.Player.Attacks["superdragonfist"]
  check(sdf ~= nil and sdf[1] == 8 and sdf[2] == 0.80 and sdf[3] == true and sdf[4] == 2 and sdf[5] == 6,
        "superdragonfist: 8 fatigue, 80% damage on UBS, 2 rounds, up to 6 hits")
  check(sdf and sdf[6][X.piercing] and sdf[6][X.piercing_major], "superdragonfist bypasses armor 30%")
  check(AL.API.Skills:translate("super dragon fist") == "superdragonfist", "'super dragon fist' from learn is superdragonfist")
  LOG = {}
  AL.API:can_use_melee_attack(AL.API.Skills:translate("super dragon fist"))
  check(not logged("Unknown Melee"), "no more 'Unknown Melee super dragon fist' error")

  -- A skill the MUD adds later: skipped (once warned), the rest still gets trained
  LOG = {}
  local L = AL.API.Learning
  local list = L:known_attacks({ "skillfromthefuture", "thunderclap", "kick" })
  check(#list == 2 and list[1] == "thunderclap" and list[2] == "kick", "unknown attacks are left out of training")
  check(logged("Skipping skillfromthefuture"), "with a warning naming the skill")
  LOG = {}
  L:known_attacks({ "skillfromthefuture" })
  check(not logged("Skipping skillfromthefuture"), "warned only once")
end

realprint("=== PHASE: tuffle racials ===")
do
  local AT = AL.Player.Attacks
  check(AT["distort"] ~= nil and AT["distort"][6][AL.API.Attacks.Extras.daze] == true, "Distortion Ray attack exists and dazes")
  check(AT["quantum"] ~= nil and AT["quantum"][2] == 3.5, "Quantum Cannon attack exists")
  local Sk = AL.API.Skills
  check(Sk:translate("distortion ray") == "distort", "'distortion ray' translates to distort")
  check(Sk:translate("quantum cannon") == "quantum", "'quantum cannon' translates to quantum")
  check(Sk:translate("bulletstorm") == "bullet", "'bulletstorm' translates to bullet")

  -- Save what the earlier phases set, then try both races
  local race, M, L = AL.API:getRace(), AL.Player.Skills.Mastered, AL.Player.Skills.Learned
  local function offers(cmd)
    for _, c in ipairs(Sk:learnable()) do if c == cmd then return true end end
    return false
  end
  AL.Player.Skills.Mastered = { distort = true, bullet = true }
  AL.Player.Skills.Learned = { scatter = true }
  AL.API:setRace("Tuffle")
  check(offers("distort"), "a Tuffle with Distortion Ray and Bulletstorm mastered is offered Quantum Cannon")
  AL.API:setRace("Human")
  check(not offers("distort"), "other races aren't")
  AL.API:setRace("Tuffle")
  AL.Player.Skills.Learned["quantum"] = true
  check(not offers("distort"), "not once Quantum Cannon is learned")
  -- Half-Breed only: Finish Buster (Final Kamehameha + Masenko), Soaring Dragon Strike (Super Godfist + Uppercut)
  check(AT["finishbuster"] ~= nil and AT["soaring"] ~= nil, "Finish Buster and Soaring Dragon Strike attacks exist")
  check(Sk:translate("finish buster") == "finishbuster" and Sk:translate("soaring dragon") == "soaring", "slist's names translate: finish buster, soaring dragon")
  check(Sk:translate("eclipse beam") == "eclipsebeam" and Sk:translate("eclipse bomb") == "eclipse", "Eclipse Beam (eclipsebeam) and Eclipse Bomb (eclipse) are separate")
  check(AT["eclipsebeam"] ~= nil and AT["eclipsebeam"][1] == 300, "eclipsebeam: 300 Ki")
  AL.Player.Skills.Mastered = { finalk = true, masenko = true, supergodfist = true, uppercut = true }
  AL.Player.Skills.Learned = {}
  AL.API:setRace("Half-Breed")
  check(offers("finalk") and offers("supergodfist"), "a Half-Breed is offered Finish Buster (via finalk) and Soaring (via supergodfist)")
  AL.API:setRace("Human")
  check(not offers("finalk") and not offers("supergodfist"), "a Human neither")
  AL.Player.Skills.Mastered, AL.Player.Skills.Learned = M, L
  AL.API:setRace(race)
end

realprint("=== PHASE: priority + multiform ===")
do
  local L, P, ck = AL.API.Learning, AL.Player, AL.ck
  local Lr, M, Lv = P.Skills.Learned, P.Skills.Mastered, P.Skills.Level
  local saved = { P.Ki, P.MaxKi, P.Fatigue, P.MaxFatigue, P.Pl, P.MaxPl }
  P.Ki, P.MaxKi, P.Fatigue, P.MaxFatigue, P.Pl, P.MaxPl = 1000, 1000, 1000, 1000, 1000, 1000
  Lr["multiform"], Lv["multiform"] = true, 20
  Lr["iron will"], Lv["iron will"] = true, 20
  local to_learn = { energy = { "kame" }, melee = { "roundhouse" }, aoe = {}, buffs = {}, heals = {}, ultras = {}, learnable = {} }
  local function first(target)
    local out = {}
    L:train(L:candidates(target or "troll", to_learn), function(c) out[#out + 1] = c end)
    return table.concat(out, " | ")
  end
  ck:set_constant("learning.priority", "")
  check(first() == "kame troll", "no priority: the usual order, ki attacks first (got " .. first() .. ")")
  ck:set_constant("learning.priority", "multiform")
  check(first() == "focus 'multiform' | order followers dismiss", "multiform first, clone dismissed (got " .. first() .. ")")
  ck:set_constant("learning.priority", "Iron Will, multiform")
  check(first() == "focus 'iron will'", "priority order kept, names as learn shows them (got " .. first() .. ")")
  ck:set_constant("learning.priority", "roundhouse")
  check(first() == "roundhouse troll", "a melee skill ahead of ki attacks (got " .. first() .. ")")
  ck:set_constant("learning.priority", "kamehameha, roundhouse")
  check(first() == "kame troll", "long names translate (kamehameha -> kame) (got " .. first() .. ")")
  ck:set_constant("learning.priority", "multiform")
  P.Ki = 5
  check(first() == "roundhouse troll", "can't afford the priority skill: the others keep training (got " .. first() .. ")")
  P.Ki = 1000
  M["multiform"] = true
  check(first() == "kame troll", "a mastered priority skill is skipped (got " .. first() .. ")")
  Lr["moonburst"], Lv["moonburst"] = true, 20
  ck:set_constant("learning.priority", "moonburst")
  check(first() == "focus 'moonburst' | orevert", "moonburst trained, Oozaru reverted right away (got " .. first() .. ")")
  Lr["moonburst"], Lv["moonburst"] = nil, nil
  ck:set_constant("learning.priority", "multiform")
  local AT = AL.Player.Attacks
  check(AT["machpunch"] and AT["machpunch"][3] == true and AT["machkick"] and AT["machkick"][3] == false, "Mach Punch (UBS) and Mach Kick (LBS) attacks exist")
  -- the alias
  matches = { "AL priority rescue, multiform", "rescue, multiform" }
  al("AL priority rescue, multiform")
  check(ck:constant("learning.priority") == "rescue, multiform", "AL priority sets the list")
  -- names are checked against your skills
  Lr["powerup"], Lr["multiform"] = true, true
  local u = L.check_priority("power up, multifrom, kamehameha, zzzzzz")
  check(#u == 2 and u[1].name == "multifrom" and u[1].suggestion == "multiform",
        "a misspelt name is reported with a suggestion (power up = powerup, kamehameha = kame)")
  check(u[2] and u[2].name == "zzzzzz" and u[2].suggestion == nil, "no suggestion when nothing is close")
  LOG = {}
  al("AL priority multifrom"); ok = true
  local said = table.concat(LOG, "\n")
  check(ok and said:find("Not one of your skills: 'multifrom'", 1, true) and said:find("did you mean 'multiform'", 1, true),
        "AL priority warns about it (log: " .. said .. ")")
  local saved_learned = P.Skills.Learned
  P.Skills.Learned = {}
  check(L.check_priority("multiform") == nil, "can't check before learn was read")
  P.Skills.Learned = saved_learned
  Lr["powerup"] = nil
  al("al priority clear"); ok = true
  check(ok and ck:constant("learning.priority") == "", "AL priority clear empties it")
  Lr["multiform"], M["multiform"], Lv["multiform"], Lr["iron will"], Lv["iron will"] = nil, nil, nil, nil, nil
  P.Ki, P.MaxKi, P.Fatigue, P.MaxFatigue, P.Pl, P.MaxPl = table.unpack(saved)
end

realprint("=== PHASE: pause for gum repeat ===")
do
  local ck, L, Mode, State = AL.ck, AL.API.Learning, AL.API.Mode, AL.API.State
  local Toggles, PC = ck:get_table("Toggles"), ck:get_table("PromptCounters")
  local calls, queued, realTimer = {}, {}, tempTimer
  tempTimer = function(_, f) queued[#queued + 1] = f end
  local function tick() local q = queued; queued = {}; for _, f in ipairs(q) do f() end end
  gum = { rep = {}, hold = function(w) calls[#calls + 1] = "hold " .. w end,
          release = function(w) calls[#calls + 1] = "release " .. w end }
  ck:set_constant("learning.recall_isolation", "recall;s;w")
  if Mode:is(Mode.Learning) then Mode:switch(Mode.Interactive) end
  matches = { "autolearn troll n;n", "troll", "n;n" }; pcall(alias_fn)
  check(Mode:is(Mode.Learning), "learning on before the case")
  Toggles.fighting, PC.fighting = true, 3   -- mid-fight when the case comes up
  LOG = {}
  raiseEvent("gumshoe.repeat.starting")
  check(Mode:is(Mode.Interactive) and TIMERS["AL:Learning"] == nil, "case starting: learning paused, its timer gone")
  check(calls[1] == "hold Autolearn" and calls[2] == nil, "holds Gumshoe while the fight goes on")
  tick(); check(calls[2] == nil, "still fighting: still holding")
  Toggles.fighting, PC.fighting = false, nil
  tick(); check(calls[2] == "release Autolearn", "fight over: lets Gumshoe go")
  SENT = {}
  raiseEvent("gumshoe.repeat.done")
  check(Mode:is(Mode.Learning) and gum.rep.claimed == "Autolearn", "case done: learning again, instead of the wait commands")
  check(table.contains(SENT, "recall") and table.contains(SENT, "sleep") and State:is(State.REST),
        "heads back by recall and rest (sent: " .. table.concat(SENT, " | ") .. ")")
  check(not table.contains(SENT, "e"), "not on the Front Steps: no walking out first")
  -- back on Jaco's Front Steps (NoRecall): east out of the grounds, then recall
  calls, SENT = {}, {}
  raiseEvent("gumshoe.repeat.starting")
  gum.room = "Front Steps"
  SENT = {}
  raiseEvent("gumshoe.repeat.done")
  check(table.concat(SENT, "|"):find("e|e|e|e|e|e|recall", 1, true) ~= nil,
        "on the Front Steps (NoRecall): six east to the garden, then recall (sent: " .. table.concat(SENT, " | ") .. ")")
  gum.room = nil
  -- resting when the case comes up: woken before Gumshoe walks
  calls, SENT = {}, {}
  raiseEvent("gumshoe.repeat.starting")
  check(table.contains(SENT, "wake") and calls[2] == "release Autolearn", "asleep: woken, then Gumshoe goes")
  raiseEvent("gumshoe.repeat.done")
  -- turned off: nothing happens
  ck:set_feature("learning.pause_for_gumshoe", false)
  calls = {}
  raiseEvent("gumshoe.repeat.starting")
  check(Mode:is(Mode.Learning) and #calls == 0, "AL feature learning.pause_for_gumshoe off: keeps learning")
  ck:set_feature("learning.pause_for_gumshoe", true)
  -- not learning: nothing happens either
  Mode:switch(Mode.Interactive); calls = {}
  raiseEvent("gumshoe.repeat.starting"); raiseEvent("gumshoe.repeat.done")
  check(Mode:is(Mode.Interactive) and #calls == 0, "not learning: Gumshoe isn't held and learning isn't started")
  gum, tempTimer = nil, realTimer
end

realprint("=== PHASE: the al command ===")
do
  local ck, Mode = AL.ck, AL.API.Mode
  local function said() local t = table.concat(LOG, "\n"); LOG = {}; return t end
  if Mode:is(Mode.Learning) then Mode:switch(Mode.Interactive) end
  LOG = {}
  al("al"); local h = said()
  check(h:find("al start", 1, true) and h:find("al setup", 1, true) and h:find("al recall", 1, true), "al: the help")
  al("al bogus"); check(said():find("Unknown command: al bogus", 1, true), "al <unknown>: says so, shows the help")
  -- one setup, saved
  ck:set_constant("learning.target", ""); ck:set_constant("learning.path", ""); ck:set_constant("learning.recall_isolation", "")
  al("al start"); check(not Mode:is(Mode.Learning) and said():find("Nothing to train on yet", 1, true), "al start with nothing set: says what to set")
  al("al target troll"); al("al path n;n;w"); al("al recall crecall;w"); said()
  check(ck:constant("learning.target") == "troll" and ck:constant("learning.path") == "n;n;w"
        and ck:constant("learning.recall_isolation") == "crecall;w", "al target / path / recall: saved")
  al("al setup"); local st = said()
  check(st:find("troll", 1, true) and st:find("way back: crecall;w;e;s;s", 1, true) and st:find("Ready: al start", 1, true), "al setup: shows it, ready (" .. st .. ")")
  al("al start"); check(Mode:is(Mode.Learning) and AL.API.Learning.target == "troll" and AL.API.Learning:return_path() == "crecall;w;e;s;s", "al start: learns with the saved setup")
  al("al start"); check(said():find("Already learning", 1, true), "al start again: already learning")
  al("al status"); check(said():find("Learning on troll", 1, true), "al status")
  al("al stop"); check(not Mode:is(Mode.Learning), "al stop")
  al("al stop"); check(said():find("Not learning", 1, true), "al stop again: not learning")
  al("al start elder s;s"); check(Mode:is(Mode.Learning) and ck:constant("learning.target") == "elder" and ck:constant("learning.path") == "s;s", "al start <target> <path>: saves them too")
  al("AL stop")
  -- the old ways still work
  al("autolearn troll n;n"); check(Mode:is(Mode.Learning) and AL.API.Learning.target == "troll" and ck:constant("learning.path") == "n;n", "autolearn <target> <path>: starts and saves")
  al("autolearn"); check(not Mode:is(Mode.Learning), "bare autolearn: off")
  al("autolearn"); check(Mode:is(Mode.Learning), "bare autolearn: on again with the saved setup")
  al("autolearn stop"); check(not Mode:is(Mode.Learning), "autolearn stop")
  -- switches, features and constants
  al("al gumshoe off"); check(ck:feature("learning.pause_for_gumshoe") == false, "al gumshoe off")
  al("al gumshoe on"); check(ck:feature("learning.pause_for_gumshoe") == true, "al gumshoe on")
  -- a Gumshoe older than plugin 1.13.0 (no gum.hold) can't say when a case starts: say so
  gum = { rep = {} }
  al("al gumshoe on"); check(said():find("Your Gumshoe is too old", 1, true), "al gumshoe on: warns about a Gumshoe too old to pause for")
  al("al setup"); check(said():find("Gumshoe is too old to pause for", 1, true), "al setup: flags the old Gumshoe")
  al("al start"); check(Mode:is(Mode.Learning) and said():find("Your Gumshoe is too old", 1, true), "al start: starts, and warns about the old Gumshoe")
  al("al stop")
  gum.hold = function() end
  al("al gumshoe on"); check(not said():find("too old", 1, true), "a current Gumshoe: no warning")
  gum = nil
  al("al features"); check(said():find("learning.pause_for_gumshoe", 1, true), "al features lists them")
  al("AL feature learning.pause_for_gumshoe off"); check(ck:feature("learning.pause_for_gumshoe") == false, "AL feature <name> off")
  al("al feature learning.pause_for_gumshoe on"); check(ck:feature("learning.pause_for_gumshoe") == true, "al feature <name> on")
  al("al zeta on"); check(said():find("Unknown command: al zeta", 1, true), "al zeta is gone")
  al("AL constants"); check(said():find("learning.recall_isolation", 1, true), "AL constants lists them")
  al('AL constant learning.recall_isolation="recall;s"'); check(ck:constant("learning.recall_isolation") == "recall;s", "AL constant name=value")
  al('al constant learning.recall_isolation = "crecall;w"'); check(ck:constant("learning.recall_isolation") == "crecall;w", "al constant name = value")
  al("al recall off"); check(ck:constant("learning.recall_isolation") == "", "al recall off")
  -- stopping while paused for Gumshoe: it doesn't start again afterwards
  al("al recall crecall;w"); al("al start")
  gum = { rep = {}, hold = function() end, release = function() end }
  raiseEvent("gumshoe.repeat.starting"); al("al status")
  check(said():find("Paused for Gumshoe", 1, true), "al status: paused for Gumshoe")
  al("al stop"); raiseEvent("gumshoe.repeat.done")
  check(not Mode:is(Mode.Learning), "al stop while paused: stays off after the case")
  gum = nil
end

---------------------------------------------------------------------------
-- Lines and settings that replaced the muddler triggers and the CK database
---------------------------------------------------------------------------
realprint("=== PHASE: lines and settings ===")
do
  AL.API.Learning.watch_no_target = false
  SENT = {}
  line("kame troll who?")
  check(#SENT == 0, "'who?' is ignored while not learning")
  line("You have learned Kamehameha!")
  line("You've learned the skill 'solar flare' from Tien.")
  line("You have mastered the roundhouse technique!")
  check(AL.Player.Skills.Learned[AL.API.Skills:translate("Kamehameha")] and AL.Player.Skills.Learned[AL.API.Skills:translate("solar flare")]
    and AL.Player.Skills.Mastered["roundhouse"], "learned and mastered messages")
  SENT = {}
  line("*** PRESS RETURN: ")
  check(SENT[1] == "\n\n" and table.contains(SENT, "score") and table.contains(SENT, "learn"), "the MOTD: return, score, learn")
  AL.PromptFlags.Target = nil
  line("[Target: a troll]")
  check(AL.PromptFlags.Target == true and AL.Toggles.fighting == true, "a target on the prompt means fighting")

  -- settings go to autolearn.lua
  local file, saved_t
  table.save = function(f, t) file, saved_t = f, t end
  AL.ck:set_constant("learning.priority", "kame")
  AL.ck:set_feature("learning.pause_for_gumshoe", false)
  check(file == "/fakeprofile/autolearn.lua" and saved_t.constants["learning.priority"] == "kame"
    and saved_t.features["learning.pause_for_gumshoe"] == false, "settings saved to autolearn.lua")
  AL.ck:set_feature("learning.pause_for_gumshoe", true)

  -- a fresh load brings the old database over once, and reads autolearn.lua after that
  local keepAL = AL
  AL = nil
  io.exists = function(f) return f == "/fakeprofile/Database_autolearn.db" end
  local schema = db:create("Autolearn", { Toggles = { name = "", value = 0 }, Constants = { name = "", value = "" } })
  db.create = function() return schema end
  db:add(schema.Constants, { name = "learning.target", value = { "elder" } })
  db:add(schema.Toggles, { name = "learning.pause_for_gumshoe", value = 0 })
  saved_t = nil; LOG = {}
  run_script("src/Base.lua")
  AL.ck:define_constant("learning.target", ""); AL.ck:define_feature("learning.pause_for_gumshoe", true)
  check(AL.ck:constant("learning.target") == "elder" and AL.ck:feature("learning.pause_for_gumshoe") == false,
    "the old database's settings are brought over")
  check(saved_t and saved_t.constants["learning.target"] == "elder", "and saved to autolearn.lua")
  local fromFile = saved_t
  table.load = function(_, t) for k, v in pairs(fromFile) do t[k] = v end end
  local realOpen = io.open
  io.open = function(f, ...) if f == "/fakeprofile/autolearn.lua" then return {} end return realOpen(f, ...) end
  db.fetch = function() error("the database is read again") end
  AL = nil
  run_script("src/Base.lua")
  AL.ck:define_constant("learning.target", "")
  check(AL.ck:constant("learning.target") == "elder", "next time it comes from autolearn.lua")
  io.open, io.exists, table.load, table.save = realOpen, nil, nil, nil
  AL = keepAL
end

realprint("=== PHASE: stats straight from MSDP ===")
do
  rawset(AL.Player, "MaxGK", nil)
  MSDP.Player.MaxGK = 777
  check(AL.Player.MaxGK == 777, "AL.Player reads the MSDP package's value, no copy")
  MSDP.Room.Gravity = 13
  check(AL.Room.Gravity == 13, "AL.Room too")
  MSDP.Target.name = "a troll"
  check(AL.Target.name == "a troll", "AL.Target too")
  MSDP.Target.name = ""
  -- a reinstall over 4.0.0-4.0.2, which copied the values in: the copies go, its own fields stay
  rawset(AL.Player, "MaxGK", 1); AL.Player.Skills.Learned["kick"] = true
  run_script("src/MSDP.lua")
  check(AL.Player.MaxGK == 777 and AL.Player.Skills.Learned["kick"] and AL.Player.race ~= nil,
    "old copies dropped on reload, Autolearn's own data kept")
  -- a quiet MSDP feed no longer makes it reconnect
  LOG = {}
  local keep = MSDP.last_update
  MSDP.last_update = function() return 500 end
  raiseEvent("AL.onPrompt")
  MSDP.last_update = keep
  local reconnected = false
  for _, l in ipairs(LOG) do if l:find("RECONNECT", 1, true) then reconnected = true end end
  check(not reconnected, "doesn't reconnect by itself")
end

---------------------------------------------------------------------------
-- Summary
---------------------------------------------------------------------------
realprint("")
realprint(("=== RESULT: %d passed, %d failed ==="):format(passes, #failures))
for _, m in ipairs(failures) do realprint("  FAILED: " .. m) end
if #failures > 0 then error("harness failures", 0) end
