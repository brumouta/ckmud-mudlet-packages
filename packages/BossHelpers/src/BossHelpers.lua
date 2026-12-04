-- BossHelpers: counts down to CKMud's boss respawn. Type `boss help` for commands.
--
-- With the MSDP package installed, the server reports the next respawn itself
-- (BOSS_RESPAWN_AT), so the countdown is exact and nothing is sent. Without it, `uptime`
-- prints "Boss Respawn: 16 min 35 sec remaining": the package asks it quietly after each
-- respawn (and after you log in) and turns that into the countdown. Either way it warns
-- before the respawn.
BossHelpers = BossHelpers or BossTimer or {}
BossTimer = BossHelpers                    -- the package used to be called BossTimer: old scripts keep working
local BT = BossHelpers

-- ---------------------------------------------------------------- settings
BT.warnings   = BT.warnings or { 300, 60 }  -- seconds before the respawn to warn at
BT.cycle      = 1200                        -- bosses respawn about every 20 minutes (assumed until uptime says)
BT.recheck    = 60                          -- seconds after a respawn to ask `uptime` again
BT.afterLogin = 10                          -- seconds after connecting to ask `uptime`
BT.afterCopyover = 5                        -- seconds after a copyover to ask `uptime`
BT.unknownRetry = 300                       -- while the respawn time is unknown, ask `uptime` this often
BT.answerWait = 15                          -- an automatic check not answered by then is given up
BT.flash      = (BT.flash == nil) and true or BT.flash   -- flash Mudlet's taskbar icon at respawn

-- ---------------------------------------------------------------- state
BT.respawnAt = BT.respawnAt or nil          -- epoch of the next respawn
BT._timers   = BT._timers or {}

local function info(color, msg) cecho("\n<" .. color .. ">[Boss] " .. msg .. "\n") end

function BT.fmt(secs)
  secs = math.max(0, math.floor(secs + 0.5))
  local h, m, s = math.floor(secs / 3600), math.floor(secs % 3600 / 60), secs % 60
  if h > 0 then return string.format("%dh %02dm %02ds", h, m, s) end
  return string.format("%dm %02ds", m, s)
end

function BT.remaining()
  return BT.respawnAt and (BT.respawnAt - getEpoch()) or nil
end

-- "16 min 35 sec", "1 hour 2 min", "45 sec", "2 hours" ... -> seconds
function BT.parse(text)
  local total, found = 0, false
  for n, unit in text:lower():gmatch("(%d+)%s*(%a+)") do
    local mult = unit:match("^h") and 3600 or unit:match("^m") and 60 or unit:match("^s") and 1
    if mult then
      total, found = total + tonumber(n) * mult, true
    end
  end
  return found and total or nil
end

local function clearTimers()
  for _, id in ipairs(BT._timers) do killTimer(id) end
  BT._timers = {}
end

local function at(secsFromNow, fn)
  if secsFromNow >= 0 then BT._timers[#BT._timers + 1] = tempTimer(secsFromNow, fn) end
end

-- ---------------------------------------------------------------- the countdown
-- Count down `secs` to the next respawn, with warnings. estimated = assumed (20 minutes
-- after a respawn or copyover) rather than read from `uptime`; it's shown with a "~".
function BT.startCountdown(secs, estimated)
  BT.respawnAt = getEpoch() + secs
  BT.estimated = estimated or false
  clearTimers()
  for _, w in ipairs(BT.warnings) do
    if secs > w then
      at(secs - w, function() info("yellow", "Bosses respawn in " .. BT.fmt(w) .. "!") end)
    end
  end
  at(secs, BT.respawned)
  BT.refresh()
end

-- Called by the trigger on "Boss Respawn: <time> remaining": the exact time
function BT.onRespawnLine(text)
  local secs = BT.parse(text)
  if not secs then return end
  BT.checkingAt, BT.viaMSDP = nil, false
  BT.startCountdown(secs, false)
end

function BT.respawned()
  info("green", "Bosses have respawned!")
  if BT.flash then alert(10) end
  BT.startCountdown(BT.cycle, true)              -- the next one is about 20 minutes away...
  at(BT.recheck, function() BT.check(true) end)  -- ...uptime will say exactly
end

-- ---------------------------------------------------------------- MSDP
-- The next respawn (epoch seconds) as the server reports it, when it's still ahead: Mudlet's
-- own msdp table (filled once the MSDP package subscribes), else the MSDP package's copy
function BT.msdpRespawn()
  local raw = type(rawget(_G, "msdp")) == "table" and rawget(_G, "msdp").BOSS_RESPAWN_AT
  local P = rawget(_G, "MSDP")
  local v = tonumber(raw) or (type(P) == "table" and tonumber(P.boss_respawn_at)) or nil
  if v and v > getEpoch() then return v end
end

-- Count down to what MSDP says; true if it said anything
function BT.onMSDP()
  local v = BT.msdpRespawn()
  if not v then return false end
  BT.viaMSDP = true
  if not (BT.respawnAt and not BT.estimated and math.abs(BT.respawnAt - v) < 2) then
    BT.checkingAt = nil
    BT.startCountdown(v - getEpoch(), false)
  end
  return true
end

registerNamedEventHandler("BossHelpers", "msdp", "msdp.BOSS_RESPAWN_AT", function() BT.onMSDP() end)

-- ---------------------------------------------------------------- asking `uptime`
-- quiet = hide the uptime block on screen (automatic checks). Automatic checks use MSDP
-- instead when it knows the respawn.
function BT.check(quiet)
  if quiet and BT.onMSDP() then return end
  BT.quiet = quiet or false
  BT.checkingAt = getEpoch()
  send("uptime", false)
  -- If it's never answered (lag, a disconnect), stop waiting: otherwise the next
  -- uptime you type yourself would be hidden
  if BT._answerTimer then killTimer(BT._answerTimer) end
  BT._answerTimer = tempTimer(BT.answerWait, function()
    BT._answerTimer = nil
    if not BT._gag then BT.quiet = false end
    BT.checkingAt = nil
  end)
end

local function connected()
  local ok, _, _, isConnected = pcall(getConnectionInfo)
  if ok and isConnected ~= nil then return isConnected end
  return true                                -- older Mudlet without getConnectionInfo
end

-- Ask quietly whenever the respawn time is unknown or only estimated: after installing
-- or reloading the package, after a check that went unanswered, ... (not while one is pending)
function BT.ensureKnown()
  if (BT.respawnAt and not BT.estimated) or BT.checkingAt or not connected() then return end
  BT.check(true)
end

-- The uptime block runs from "CKMud System Information:" to its second border line.
-- When the check was automatic, hide every line of it (the triggers still read them).
function BT.blockStart()
  if not BT.quiet then return end
  if BT._answerTimer then killTimer(BT._answerTimer); BT._answerTimer = nil end
  deleteLine()
  local borders = 0
  if BT._gag then killTrigger(BT._gag) end
  BT._gag = tempRegexTrigger("^", function()
    deleteLine()
    if line:match("^o%-+o$") then
      borders = borders + 1
      if borders == 2 then
        killTrigger(BT._gag)
        BT._gag, BT.quiet = nil, false
      end
    end
  end)
end

-- "Copyover recovery complete.": the server restarted, so uptime and the respawn timer
-- started over. Drop the old countdown and read the new one.
function BT.onCopyover()
  info("white", "Server restarted (copyover) - boss respawn in about 20 minutes, checking uptime")
  BT.startCountdown(BT.cycle, true)
  at(BT.afterCopyover, function() BT.check(true) end)
end

registerNamedEventHandler("BossHelpers", "login", "sysConnectionEvent", function()
  at(BT.afterLogin, function() BT.check(true) end)
end)

registerNamedTimer("BossHelpers", "unknown", BT.unknownRetry, BT.ensureKnown, true)
tempTimer(5, BT.ensureKnown)                -- just installed or reloaded mid-session

-- ---------------------------------------------------------------- window
function BT.showWindow(show)
  -- the CKMud client has no windows (no Geyser): the countdown stays in boss status there
  if show and not (rawget(_G, "Adjustable") and rawget(_G, "Geyser")) then
    return info("yellow", "The respawn window needs Mudlet; use boss status here")
  end
  if show and not BT.container then
    BT.container = Adjustable.Container:new({
      name = "Boss Respawn", x = "70%", y = "40%", width = "230px", height = "60px",
      titleText = "Boss Respawn",
    })
    BT.label = Geyser.Label:new({ name = "BossHelpersLabel", x = 0, y = 0, width = "100%", height = "100%" },
      BT.container.Inside)
    BT.label:setStyleSheet("background-color: #0a0a0a; qproperty-alignment: 'AlignCenter';")
  end
  if BT.container then
    if show then BT.container:show() else BT.container:hide() end
  end
  BT.windowOn = show
  if show then
    registerNamedTimer("BossHelpers", "window", 1, BT.refresh, true)
  else
    deleteNamedTimer("BossHelpers", "window")
  end
  BT.refresh()
end

function BT.refresh()
  if not (BT.windowOn and BT.label) then return end
  local left = BT.remaining()
  local text, color
  if not left then
    text, color = "unknown - type uptime", "grey"
  else
    text = (BT.estimated and "~" or "") .. BT.fmt(left)
    color = left <= 60 and "red" or left <= 300 and "orange" or "lime"
  end
  BT.label:echo("<center><font size=5 color='" .. color .. "'>" .. text .. "</font></center>")
end

-- ---------------------------------------------------------------- auto vitamin
-- `boss vitamin on`: in a fight, when your powerlevel drops below `vitAt`% it swallows a
-- vitamin. The keywords in `vitItems` are tried in order ("swallow <keyword>"); one you
-- don't have ("You don't seem to have a vitamin.") is skipped until the fight ends. It
-- waits for "You feel healthier after eating ..." (or 3 seconds) before swallowing again.
-- The powerlevel comes from MSDP (POWERLEVEL / POWERLEVEL_MAX), else from the prompt's
-- "[Pl: 1,234 56% |". With MSDP it only swallows while you have an opponent.
BT.vitAuto  = BT.vitAuto or false
BT.vitAt    = BT.vitAt or 40
BT.vitItems = BT.vitItems or { "vitamin" }
BT.vitWait  = 3                           -- seconds to wait for an answer before trying again
BT._vitOut  = BT._vitOut or {}            -- keyword -> true: none left this fight

local function msdpTable() local m = rawget(_G, "msdp"); return type(m) == "table" and m or nil end

function BT.vitFighting()
  local m = msdpTable()
  if not (m and m.OPPONENT_LEVEL ~= nil) then return true end   -- no MSDP: trust the threshold
  return (tonumber(m.OPPONENT_LEVEL) or 0) ~= 0
end

function BT.vitPick()
  for _, kw in ipairs(BT.vitItems) do
    if not BT._vitOut[kw] then return kw end
  end
end

function BT.vitCheck(pct)
  if pct then BT.vitPct = pct end
  pct = BT.vitPct
  if not (BT.vitAuto and pct and pct < BT.vitAt) or BT._vitPending or not BT.vitFighting() then return end
  local kw = BT.vitPick()
  if not kw then
    if not BT._vitWarned then
      BT._vitWarned = true
      info("yellow", "Powerlevel " .. pct .. "% and no vitamins left (" .. table.concat(BT.vitItems, ", ") .. ")")
    end
    return
  end
  BT._vitPending = kw
  BT._vitTimer = tempTimer(BT.vitWait, function() BT._vitTimer = nil; BT._vitPending = nil; BT.vitCheck() end)
  send("swallow " .. kw, false)
end

local function vitDone()
  if BT._vitTimer then killTimer(BT._vitTimer); BT._vitTimer = nil end
  BT._vitPending = nil
end

-- Lines that answer a swallow, and the prompt's powerlevel when there's no MSDP
function BT.vitLine(l)
  if not BT.vitAuto then return end
  if BT._vitPending then
    if l:find("^You feel healthier after eating") then
      vitDone()                            -- the next powerlevel report decides if another is needed
    elseif l:find("^You don't seem to have") or l:find("^You can only swallow senzu beans") then
      local kw = BT._vitPending
      BT._vitOut[kw] = true
      vitDone()
      if l:find("^You can only") then info("yellow", "'" .. kw .. "' isn't a vitamin you can swallow; skipping it") end
      BT.vitCheck()
    end
  end
  if not (msdpTable() and msdpTable().POWERLEVEL_MAX) then
    local pct = l:match("^%[Pl: [%d,]+ (%d+)%%")
    if pct then BT.vitCheck(tonumber(pct)) end
  end
end

function BT.vitMSDP()
  local m = msdpTable()
  local c, x = tonumber(m and m.POWERLEVEL), tonumber(m and m.POWERLEVEL_MAX)
  if c and x and x > 0 then BT.vitCheck(math.floor(c / x * 100)) end
end

-- The fight is over: vitamins you ran out of may be back (bought, picked up) next time
function BT.vitFightOver()
  local m = msdpTable()
  if m and (tonumber(m.OPPONENT_LEVEL) or 0) == 0 then BT._vitOut, BT._vitWarned = {}, nil end
end

if type(registerNamedEventHandler) == "function" then
  registerNamedEventHandler("BossHelpers", "vit pl", "msdp.POWERLEVEL", function() BT.vitMSDP() end)
  registerNamedEventHandler("BossHelpers", "vit plmax", "msdp.POWERLEVEL_MAX", function() BT.vitMSDP() end)
  registerNamedEventHandler("BossHelpers", "vit opp", "msdp.OPPONENT_LEVEL", function() BT.vitFightOver() end)
end

function BT.vitCommand(arg)
  local sub, rest = (arg or ""):match("^(%S*)%s*(.-)%s*$")
  if sub == "on" or sub == "off" then
    BT.vitAuto = sub == "on"
    if not BT.vitAuto then vitDone() end
  elseif sub == "at" then
    local n = tonumber((rest:gsub("%%", "")))
    if not (n and n > 0 and n < 100) then return info("yellow", "Use a percentage: boss vitamin at 40") end
    BT.vitAt = n
  elseif sub == "use" then
    local list = {}
    for piece in rest:gmatch("[^,]+") do
      local kw = piece:match("^%s*(.-)%s*$")
      if kw ~= "" then list[#list + 1] = kw end
    end
    if #list == 0 then return info("yellow", "Name what to swallow, best first: boss vitamin use rum, lotus, vitamin") end
    BT.vitItems, BT._vitOut, BT._vitWarned = list, {}, nil
  elseif sub ~= "" then
    return info("yellow", "Use: boss vitamin on|off, boss vitamin at <percent>, boss vitamin use <keyword, ...>")
  end
  if sub ~= "" then BT.save() end
  info("white", "Auto vitamin " .. (BT.vitAuto and "on" or "off") .. ": below " .. BT.vitAt
    .. "% powerlevel in a fight it swallows " .. table.concat(BT.vitItems, ", then ")
    .. (rawget(_G, "msdp") and "" or " (no MSDP: reads the prompt's Pl %)"))
end

-- ---------------------------------------------------------------- saved settings
-- The window, the warnings and the flash survive restarts (the window's place and size
-- are saved by Mudlet's Adjustable.Container itself).
BT.SAVE_FILE = getMudletHomeDir() .. "/BossHelpers.lua"

function BT.save()
  pcall(table.save, BT.SAVE_FILE, { window = BT.windowOn or false, warnings = BT.warnings, flash = BT.flash,
    vitAuto = BT.vitAuto, vitAt = BT.vitAt, vitItems = BT.vitItems })
end

function BT.load()
  local saved, file = {}, BT.SAVE_FILE
  if not io.exists(file) then file = getMudletHomeDir() .. "/BossTimer.lua" end   -- settings from before the rename
  if not (io.exists(file) and pcall(table.load, file, saved)) then return end
  if type(saved.warnings) == "table" then BT.warnings = saved.warnings end
  if saved.flash ~= nil then BT.flash = saved.flash end
  if saved.vitAuto ~= nil then BT.vitAuto = saved.vitAuto end
  if tonumber(saved.vitAt) then BT.vitAt = tonumber(saved.vitAt) end
  if type(saved.vitItems) == "table" and #saved.vitItems > 0 then BT.vitItems = saved.vitItems end
  if saved.window then BT.showWindow(true) end
end

-- ---------------------------------------------------------------- finding a boss on the map
-- `boss find`: walk to the nearest 👹 on the world map (for bosses `pursue` can't reach).
-- The room map is drawn between two "o----o" lines with you as 🧍. Each map cell is two
-- columns wide (an emoji, or two plain characters like "▒░" / "~ "), so the boss's offset
-- is (column difference / 2, row difference). Far away it dashes (10 rooms), close it walks.
BT.dashCmd   = BT.dashCmd or "dash %s"   -- how to dash in a direction
BT.dashFrom  = BT.dashFrom or 10         -- dash when the boss is at least this many rooms away
BT.findSteps = BT.findSteps or 40        -- give up after this many moves towards a boss
BT.searchDashes = BT.searchDashes or 150 -- give up searching after this many dashes
BT.ME, BT.BOSS = "🧍", "👹"

local WIDE = { [0x2757] = true, [0x2753] = true, [0x2754] = true, [0x2755] = true, [0x2B50] = true,
  [0x2B55] = true, [0x26A1] = true, [0x26D4] = true, [0x26EA] = true, [0x26F2] = true, [0x26F3] = true,
  [0x26F5] = true, [0x26FA] = true, [0x26FD] = true, [0x2705] = true, [0x274C] = true, [0x2728] = true,
  [0x231A] = true, [0x231B] = true, [0x23F0] = true, [0x23F3] = true, [0x2614] = true, [0x2615] = true }

-- The screen column each character starts at: { {col, char}, ... }
function BT.cells(line)
  local out, col, i = {}, 0, 1
  while i <= #line do
    local b = line:byte(i)
    local len = b >= 0xF0 and 4 or b >= 0xE0 and 3 or b >= 0xC0 and 2 or 1
    local ch = line:sub(i, i + len - 1)
    local cp = b
    if len == 2 then cp = (b % 32) * 64 + line:byte(i + 1) % 64
    elseif len == 3 then cp = (b % 16) * 4096 + (line:byte(i + 1) % 64) * 64 + line:byte(i + 2) % 64
    elseif len == 4 then cp = (b % 8) * 262144 + (line:byte(i + 1) % 64) * 4096 + (line:byte(i + 2) % 64) * 64 + line:byte(i + 3) % 64 end
    local w = (cp == 0xFE0F or cp == 0x200D) and 0 or (cp >= 0x1F000 or WIDE[cp]) and 2 or 1
    out[#out + 1] = { col, ch }
    col = col + w
    i = i + len
  end
  return out
end

-- Where 🧍 and every 👹 are in a map (a list of rows): me = {x, y}, bosses = { {dx, dy}, ... }
function BT.readMap(rows)
  local me, found = nil, {}
  for y, row in ipairs(rows) do
    for _, c in ipairs(BT.cells(row)) do
      if c[2] == BT.ME then me = { c[1], y }
      elseif c[2] == BT.BOSS then found[#found + 1] = { c[1], y } end
    end
  end
  if not me then return nil end
  local bosses = {}
  for _, b in ipairs(found) do
    bosses[#bosses + 1] = { math.floor((b[1] - me[1]) / 2 + 0.5), b[2] - me[2] }
  end
  table.sort(bosses, function(a, b)
    return math.abs(a[1]) + math.abs(a[2]) < math.abs(b[1]) + math.abs(b[2])
  end)
  return bosses
end

-- Map capture: every line is offered; "o---o" borders open and close a map.
local mapRows
function BT.line(l)
  BT.vitLine(l)
  if l:match("^%s*o%-%-%-%-%-%-%-%-%-%-+o%s*$") then
    if mapRows and #mapRows > 0 then
      local bosses = BT.readMap(mapRows)
      if bosses then mapRows = nil; return BT.onMap(bosses) end
    end
    mapRows = {}                       -- (a border with no 🧍 inside starts again)
  elseif mapRows then
    mapRows[#mapRows + 1] = l
    if #mapRows > 25 then mapRows = nil end
  end
  local h = BT.hunt
  -- How a dash ends (from the log):
  --   all 10 rooms:        ... "You fly quickly through the area!"
  --   edge after a few:    ... "Alas, you cannot go that way..." / "Your dash is halted by an obstacle."
  --                            / "You fly quickly through the area!"
  --   edge right away:     "Alas, ..." / "Your dash is halted ..." / "You can't dash in that direction."
  -- So only "fly quickly" and "can't dash" end it; "Alas" / "halted" just mark it as stopped short.
  if h and h.dashing then
    if l:find("Alas, you cannot go that way", 1, true) or l:find("Your dash is halted by an obstacle", 1, true) then
      h.blocked = true
    elseif l:find("quickly through the area", 1, true) then BT.dashDone(not h.blocked, true)
    elseif l:find("You can't dash in that direction", 1, true) then BT.dashDone(false, false) end
  elseif h and h.walking and l:find("Alas, you cannot go that way", 1, true) then
    BT.stopHunt("yellow", "Something's in the way, couldn't walk on")
  end
end

local function dist(b) return math.max(math.abs(b[1]), math.abs(b[2])) end

function BT.stopHunt(color, msg)
  local h = BT.hunt
  if h and h.timer then killTimer(h.timer) end
  BT.hunt = nil
  if msg then info(color, msg) end
end

local function huntTimeout()
  local h = BT.hunt
  if h.timer then killTimer(h.timer) end
  h.timer = tempTimer(15, function()
    if BT.hunt == h then BT.stopHunt("yellow", "Stopped looking: no answer to the last move") end
  end)
end

local function dash(dir)
  local h = BT.hunt
  h.dashing, h.walking, h.blocked, h.moves = true, false, false, h.moves + 1
  send(BT.dashCmd:format(dir))
  huntTimeout()
end

-- Searching, when no 👹 is in sight: dash north to the edge, then west (the north-west corner),
-- then sweep: east to the edge, 10 rooms south, west to the edge, 10 south... The map shows 5 rows
-- above and below you, so 10-room strips miss nothing. Any 👹 seen on the way ends the search.
local OPP = { e = "w", w = "e" }
function BT.searchNext(ok, moved)
  local h = BT.hunt
  if h.moves >= BT.searchDashes then return BT.stopHunt("yellow", "Searched " .. h.moves .. " dashes without finding a boss") end
  local st = h.stage
  if st == "north" then
    if ok then return dash("n") end
    h.stage = "west"; return dash("w")
  elseif st == "west" then
    if ok then return dash("w") end
    h.stage, h.dir = "sweep", "e"; info("white", "In the corner: sweeping the map"); return dash("e")
  elseif st == "sweep" then
    if ok then return dash(h.dir) end
    if h.lastRow then return BT.stopHunt("yellow", "Swept the whole map: no " .. BT.BOSS .. " anywhere") end
    h.stage = "down"; return dash("s")
  elseif st == "down" then
    -- couldn't go south at all: that was the bottom row. Went part of the way: sweep this last row too
    if not moved then return BT.stopHunt("yellow", "Swept the whole map: no " .. BT.BOSS .. " anywhere") end
    h.lastRow = not ok
    h.stage, h.dir = "sweep", OPP[h.dir]; return dash(h.dir)
  end
end

-- A dash finished: on (ok) or stopped at an edge / obstacle
function BT.dashDone(ok, moved)
  local h = BT.hunt
  h.dashing = false
  if h.mode == "search" and not h.spotted then return BT.searchNext(ok, moved) end
  -- approaching, or a 👹 went by during the search: look where we are now
  h.mode, h.spotted = "approach", false
  send("look")
  huntTimeout()
end

function BT.onMap(bosses)
  local h = BT.hunt
  if not h then return end
  if h.dashing then
    if h.mode == "search" and bosses[1] and not h.spotted then h.spotted = true; info("green", BT.BOSS .. " spotted!") end
    return
  end
  local b = bosses[1]
  if not b then
    if h.last and dist(h.last) <= 1 then return BT.stopHunt("green", "You're on the boss: it's in this room") end
    if h.mode == "search" or h.searched then
      return BT.stopHunt("yellow", "Lost sight of the boss")
    end
    -- nothing in sight: search the map
    info("white", "No " .. BT.BOSS .. " in sight: heading for the north-west corner, then sweeping the map")
    h.mode, h.stage, h.searched = "search", "north", true
    return dash("n")
  end
  if h.steps >= BT.findSteps then return BT.stopHunt("yellow", "Gave up after " .. h.steps .. " moves") end
  local dx, dy = b[1], b[2]
  if h.steps == 0 then
    info("white", BT.BOSS .. " " .. math.abs(dy) .. (dy < 0 and " north" or " south") .. ", " ..
      math.abs(dx) .. (dx < 0 and " west" or " east") .. ": on the way")
  end
  local dir, n
  if math.abs(dx) >= math.abs(dy) then dir, n = dx > 0 and "e" or "w", math.abs(dx)
  else dir, n = dy > 0 and "s" or "n", math.abs(dy) end
  h.last, h.steps = b, h.steps + 1
  if n >= BT.dashFrom then return dash(dir) end
  h.walking = true
  send(dir)
  huntTimeout()
end

function BT.find()
  BT.stopHunt()
  BT.hunt = { mode = "approach", moves = 0, steps = 0 }
  send("look")
  huntTimeout()
end

-- ---------------------------------------------------------------- `boss` alias
BT.HELP = {
  { "boss",                 "Time left until the bosses respawn" },
  { "boss check",           "Ask `uptime` now (shown on screen)" },
  { "boss window on|off",   "A small window with a live countdown" },
  { "boss warn <min,...>",  "When to warn before the respawn, in minutes (5,1,0.5) or seconds (30s); default 5,1" },
  { "boss flash on|off",    "Flash Mudlet's taskbar icon at the respawn" },
  { "boss find",            "Walk to the nearest boss (👹) on the world map; none in sight: sweep the map with dash" },
  { "boss find stop",       "Stop walking" },
  { "boss vitamin on|off",  "In a fight, swallow a vitamin when your powerlevel drops low" },
  { "boss vitamin at <%>",  "How low, in percent of your max powerlevel (default 40)" },
  { "boss vitamin use <kw,...>", "What to swallow, best first (default: vitamin); ones you're out of are skipped" },
  { "boss help",            "Show this list" },
  { "boss update",          "Update BossHelpers to the latest release" },
}

-- "5,1,0.5" or "10 2 30s" -> seconds, largest first, without duplicates or zero.
-- Plain numbers are minutes (decimals use a dot); a trailing s means seconds.
-- Returns nil plus the offending piece if something isn't a number.
function BT.parseWarnings(text)
  local list, seen = {}, {}
  for piece in text:gmatch("[^,%s]+") do
    local num, unit = piece:lower():match("^(%d*%.?%d+)([ms]?)$")
    if not num then return nil, piece end
    local secs = math.floor(tonumber(num) * (unit == "s" and 1 or 60) + 0.5)
    if secs > 0 and not seen[secs] then
      seen[secs] = true
      list[#list + 1] = secs
    end
  end
  table.sort(list, function(a, b) return a > b end)
  return list
end

function BT.command(cmd, arg)
  if cmd == nil then
    local left = BT.remaining()
    if left then
      info("white", "Bosses respawn in " .. (BT.estimated and ("~" .. BT.fmt(left) .. " (estimated, uptime not checked yet)")
        or (BT.fmt(left) .. (BT.viaMSDP and " (from MSDP)" or ""))))
    else
      info("white", "Respawn time unknown - type uptime (or boss check)")
    end
  elseif cmd == "help" then
    cecho("\n<cyan>Boss respawn timer (boss) commands:\n")
    for _, row in ipairs(BT.HELP) do cecho(string.format("  <yellow>%-27s<white>%s\n", row[1], row[2])) end
  elseif cmd == "find" then
    if arg == "stop" then
      return BT.stopHunt("white", "Stopped looking")
    end
    BT.find()
  elseif cmd == "vitamin" or cmd == "vit" then
    BT.vitCommand(arg)
  elseif cmd == "check" then
    BT.check(false)
  elseif cmd == "window" and (arg == "on" or arg == "off") then
    BT.showWindow(arg == "on")
    BT.save()
  elseif cmd == "flash" and (arg == "on" or arg == "off") then
    BT.flash = arg == "on"
    BT.save()
    info("white", "Flash " .. arg)
  elseif cmd == "warn" and arg then
    local list, bad = BT.parseWarnings(arg)
    if bad then return info("yellow", "Didn't understand '" .. bad .. "'. Use minutes like 5,1,0.5 or seconds like 30s") end
    BT.warnings = list
    BT.save()
    local shown = {}
    for _, w in ipairs(list) do shown[#shown + 1] = BT.fmt(w) end
    info("white", #list > 0 and ("Warning at " .. table.concat(shown, ", ") .. " before the respawn")
                             or "No warnings (the respawn itself is still announced)")
    local left = BT.remaining()
    if left then BT.onRespawnLine(math.floor(left) .. " sec") end   -- re-arm with the new warnings
  else
    info("yellow", "Unknown command. Type boss help")
  end
end

BT.load()
