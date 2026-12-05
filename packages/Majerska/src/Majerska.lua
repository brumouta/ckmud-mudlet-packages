-- Majerska: clears Majerska's Cursed Canopy (Earth). Type `maj help`.
-- recall, Zeno Button, s, s, the Earth vortex; fly to the Canopy (number read from `survey`), enter,
-- `where` for the boss list, then pursue and kill each boss, weakest first. Rivals are fought off.
-- `maj witch` instead summons Dark Witch Majerska with the Cursed Effigy and kills her.
maj = maj or {}
local J = maj

J.attack    = J.attack or "de"   -- "<attack> <first name>" on every boss and rival
J.fightWait = J.fightWait or 300 -- seconds a boss may take to die before it's tried again
J.loot      = J.loot or "get all"      -- after each boss
J.done      = J.done or "pursue jean"  -- once every boss is dead
J.AREA      = "Majerska's Cursed Canopy"
J.TRAVEL    = { "recall", "press button", "s", "s", "enter vortex" }
J.bosses    = J.bosses or {}

-- Dark Witch Majerska (maj witch), after the official AutoQuest recipe
J.WITCH      = "Dark Witch Majerska"
J.WITCH_KEY  = "majerska"     -- "pursue majerska", "de majerska"
J.WITCH_PL   = 5000000000     -- base PL she needs
J.EFFIGY     = "Cursed Effigy"
J.SPACESHIP  = "Babidi's Spaceship"
-- from the Spaceship's entrance down to the Hidden Room with the pocket dimension (from logs)
J.EFFIGY_ROUTE = { "n", "n", "n", "n", "d", "d", "d", "d", "d", "d", "d", "w" }

local function info(color, msg) cecho("\n<" .. color .. ">[maj] " .. msg .. "\n") end

local run = {}
local function clear()
  for _, id in ipairs(run.trigs or {}) do killTrigger(id) end
  if run.timer then killTimer(run.timer) end
  run.trigs, run.timer = {}, nil
end
local function on(text, fn) run.trigs[#run.trigs + 1] = tempTrigger(text, fn) end
local function onRe(re, fn) run.trigs[#run.trigs + 1] = tempRegexTrigger(re, fn) end
local function timeout(secs, what, fn)
  if run.timer then killTimer(run.timer) end
  run.timer = tempTimer(secs, function()
    run.timer = nil
    if fn then return fn() end
    local witch = run.witch
    J.stop()
    info("yellow", "Timed out waiting for " .. what
      .. (witch and " - type maj witch to try again" or " - maj kill carries on from inside the Canopy"))
  end)
end
local function after(secs, fn)
  if run.timer then killTimer(run.timer) end
  run.timer = tempTimer(secs, function() run.timer = nil; if run.active then fn() end end)
end

function J.stop()
  local was = run.active
  clear(); run = {}
  if was then info("yellow", "Stopped") end
end

local function key(name) return name:match("^(%S+)"):lower() end
local function bossKey(b) return b.key or key(b.name) end
local function giveUp(msg) J.stop(); info("yellow", msg) end

-- ---------------------------------------------------------------- the boss list (`where`)
-- "[B][1,021,013,972,463]Malakar the Damned - Majerska's Cursed Canopy: Lower Canopy"
function J.parseBoss(l)
  local pl, name, room = l:match("^%[B%]%[([%d,]+)%](.-)%s+%- Majerska's Cursed Canopy: (.+)$")
  if not pl then return end
  return { pl = tonumber((pl:gsub(",", ""))), name = name, room = room }
end

local nextBoss
local function advance() return (run.next or nextBoss)() end

local function finish()
  clear(); run.active = false
  local skipped = {}
  for n in pairs(run.skip or {}) do skipped[#skipped + 1] = n end
  table.sort(skipped)
  if (run.killed or 0) == 0 and #skipped == 0 then
    return info("green", "No bosses listed by where: the Canopy is clear (or you aren't in it)")
  end
  info("green", "Majerska's Cursed Canopy is clear (" .. run.killed .. " killed)"
    .. (#skipped > 0 and (", skipped: " .. table.concat(skipped, ", ")) or ""))
  if #skipped == 0 and J.done ~= "" then send(J.done) end
end

local function readList()
  clear()
  run.resume = nil
  local list = {}
  send("where")
  onRe([[^\[B\]\[]], function()
    local b = J.parseBoss(line or "")
    if b and not run.skip[b.name] then list[#list + 1] = b end
    after(1, function()   -- the list is done when no boss line has come for a second
      clear()
      table.sort(list, function(a, b) return a.pl < b.pl end)
      J.bosses = list
      if #list == 0 then return finish() end
      local names = {}
      for _, x in ipairs(list) do names[#names + 1] = x.name end
      info("green", #list .. " bosses, weakest first: " .. table.concat(names, ", "))
      run.queue, run.killed = list, run.killed or 0
      nextBoss()
    end)
  end)
  timeout(10, "the boss list", finish)   -- nothing listed
end

-- ---------------------------------------------------------------- one boss at a time
local fight
local function pursue()
  local b = run.boss
  clear()
  send("pursue " .. bossKey(b))
  on("You have successfully tracked down", fight)
  on("You're already in the same room!!", fight)
  on("You sense no ki.", function()
    run.misses = (run.misses or 0) + 1
    if run.misses >= 3 then
      info("yellow", "Can't find " .. b.name .. ": skipping")
      run.skip[b.name] = true
      return advance()
    end
    after(3, pursue)
  end)
  timeout(90, "pursue " .. bossKey(b))
end

fight = function()
  local b = run.boss
  clear()
  send(J.attack .. " " .. bossKey(b))
  on(b.name .. " is dead!", function()
    clear()
    run.killed = run.killed + 1
    info("green", b.name .. " down (" .. run.killed .. ")")
    if J.loot ~= "" then send(J.loot) end
    after(2, advance)
  end)
  -- "Death Beam who?": it moved, go after it again
  onRe([[^[A-Z][\w' ]* who\?$]], function() after(2, pursue) end)
  timeout(J.fightWait, b.name .. " to die", function()
    run.retries = (run.retries or 0) + 1
    if run.retries > 1 then
      info("yellow", b.name .. " won't die: skipping")
      run.skip[b.name] = true
      return advance()
    end
    info("yellow", b.name .. " still alive after " .. J.fightWait .. "s: going after it again")
    pursue()
  end)
end

nextBoss = function()
  clear()
  run.boss = table.remove(run.queue, 1)
  run.misses, run.retries = 0, 0
  if not run.boss then return readList() end   -- check nothing is left (or a respawn)
  info("white", "Next: " .. run.boss.name .. " (" .. run.boss.room .. ")")
  pursue()
end

-- ---------------------------------------------------------------- getting there
-- recall to Earth, fly to `area` (its number read from `survey`), enter, then landed()
local function travelTo(area, landed)
  clear()
  run.resume = function() travelTo(area, landed) end
  for _, c in ipairs(J.TRAVEL) do send(c) end
  on("You step through the portal.", function()
    clear()
    send("survey")
    onRe([[^\s*(\d+)\. (.+), go \w+]], function()
      if matches[3] ~= area then return end
      clear()
      send("survey " .. matches[2] .. " fly")
      on("You land on the ground in front of " .. area .. ".", function()
        clear()
        send("enter")
        after(2, landed)
      end)
      timeout(180, "the flight to " .. area)
    end)
    timeout(15, area .. " in the survey list")
  end)
  timeout(60, "the Earth vortex")
end
local function travel() travelTo(J.AREA, readList) end

-- ---------------------------------------------------------------- Dark Witch Majerska (maj witch)
-- Order from the AutoQuest recipe: is she up already (`where` in the Canopy)? If not, the Cursed
-- Effigy (carried, or fetched from Babidi's Spaceship), given to the Hooded Figure; then her portal.
local W = {}

-- a `where` row for the witch (not a player). Its format is unconfirmed: we assume the boss format,
-- "[B][6,250,000,384]Dark Witch Majerska - Majerska's Cursed Canopy: Dark and Murky Swamp"
function J.witchRow(l)
  local kind = (l or ""):match("^%[(%a)%]%[[%d,]+%]" .. J.WITCH .. "%s")
  return kind ~= nil and kind ~= "P"
end

-- Do you carry the Cursed Effigy (GMCP inventory)? Second value: Majerska's Cursed Effigy (a
-- legendary light, another item) is carried too. nil when the inventory isn't known.
function J.carryingEffigy()
  local inv = type(rawget(_G, "MSDP")) == "table" and MSDP.Inventory or nil
  if type(inv) ~= "table" then return nil end
  local plain, legendary = false, false
  for _, s in pairs(inv) do
    local n = tostring(type(s) == "table" and s.name or s):lower()
    if n:find("majerska's cursed effigy", 1, true) then legendary = true
    elseif n:find("cursed effigy", 1, true) then plain = true end
  end
  return plain, legendary
end

-- Base PL from the MSDP package (score), or Mudlet's msdp table
function J.basePl()
  local P = type(rawget(_G, "MSDP")) == "table" and MSDP.Player or nil
  local n = type(P) == "table" and P.BasePl or nil
  if not n then n = type(rawget(_G, "msdp")) == "table" and msdp.BASE_PL or nil end
  return n and tonumber((tostring(n):gsub(",", ""))) or nil
end

local function commas(n)
  local s = tostring(math.floor(n))
  repeat local k; s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2") until k == 0
  return s
end

W.done = function()
  local dead = not run.skip[J.WITCH]
  clear(); run = {}
  if dead then info("green", J.WITCH .. " defeated")
  else info("yellow", "Couldn't finish " .. J.WITCH .. ": type maj witch to try again") end
end

-- in the Dark and Murky Swamp: the package's pursue and fight
W.fight = function()
  clear()
  run.resume = nil
  run.boss = { name = J.WITCH, key = J.WITCH_KEY, room = "Dark and Murky Swamp" }
  run.misses, run.retries = 0, 0
  run.next = W.done
  info("white", "Fighting " .. J.WITCH)
  pursue()
end

-- at the Hooded Figure: her portal, then `enter cursed`
W.portal = function()
  clear()
  run.resume = W.portal
  local function go()
    if (line or ""):match("^%(%s*%d+%)") then   -- "( 2) A Cursed Portal ...": AQ won't pick one
      return giveUp("More than one Cursed Portal here: enter the right one yourself")
    end
    clear()
    send("enter cursed")
    after(2, W.fight)
  end
  on("A Cursed Portal shimmers into existence.", go)
  on("A Cursed Portal shimmers ominously here.", go)
  send("look")
  timeout(15, "the Cursed Portal", function()
    giveUp("No Cursed Portal at the Hooded Figure: try maj witch again in a minute")
  end)
end

-- give the effigy to the Hooded Figure (mob 20518)
W.give = function()
  clear()
  run.resume = W.give
  local _, legendary = J.carryingEffigy()
  if legendary then
    return giveUp("You carry Majerska's Cursed Effigy too: put it away, `give effigy` could hand it over")
  end
  send("give effigy hooded")
  local function summoned()
    clear()
    run.effigy = nil
    info("green", J.WITCH .. " is summoned: to her portal")
    W.portal()
  end
  -- AQ's lines (the first is in our logs)
  on("only for it to explode in a burst of stardust.", summoned)
  on("Majerska is already amplifying the curse.", summoned)
  timeout(20, "the Hooded Figure to take the effigy")
end

-- to the Hooded Figure in the Gloomy Treetop (room 20597), then next()
W.treetop = function(next)
  clear()
  run.resume = function() W.treetop(next) end
  send("pursue hooded")   -- AQ tracks it as "hooded"
  local function there() clear(); after(1, next) end
  on("You have successfully tracked down", there)
  on("You're already in the same room!!", there)
  on("You sense no ki.", function() giveUp("Can't sense the Hooded Figure: walk to the Gloomy Treetop, then maj witch") end)
  timeout(90, "pursue hooded")
end

-- `where` inside the Canopy: is she up already?
W.check = function()
  clear()
  run.resume = W.check
  local listed = false
  send("where")
  on("]" .. J.WITCH, function() if J.witchRow(line) then listed = true end end)
  after(3, function()
    if listed then
      info("white", J.WITCH .. " is already up: to her portal")
      return W.treetop(W.portal)
    end
    if run.effigy or J.carryingEffigy() then return W.treetop(W.give) end
    W.fetch()
  end)
end

local function backToCanopy()
  run.effigy = true
  info("green", "Got the " .. J.EFFIGY .. ": back to the Canopy")
  travelTo(J.AREA, W.check)
end

-- `say Majerska` in the Hidden Room (room 2589) makes the pocket dimension drop the effigy
W.summon = function()
  clear()
  run.resume = W.summon
  run.says = (run.says or 0) + 1
  if run.says > 3 then return giveUp("No " .. J.EFFIGY .. " after 3 tries: is someone else holding it?") end
  send("say Majerska")
  onRe([[Try again in about (\d+) minute]], function()
    local mins = tonumber(matches[2])
    clear()
    run.says = run.says - 1
    info("yellow", "The pocket dimension is cooling down: trying again in about " .. mins .. " min")
    after(mins * 60 + 2, W.summon)
  end)
  on("resides where the pocket dimension previously was.", function() clear(); after(1, W.take) end)
  on("That's right! Never forget!", function()
    timeout(10, "the effigy to appear", W.take)   -- the "resides" line should follow
  end)
  timeout(15, "an answer to say Majerska")
end

-- pick up the effigy (item 20500); not there: say Majerska
W.take = function()
  clear()
  run.resume = W.take
  send("get effigy")
  on("You get " .. J.EFFIGY, function() clear(); backToCanopy() end)   -- unconfirmed line
  after(3, W.summon)
end

W.fetch = function()
  info("white", "Fetching the " .. J.EFFIGY .. " from " .. J.SPACESHIP)
  travelTo(J.SPACESHIP, function()
    for _, c in ipairs(J.EFFIGY_ROUTE) do send(c) end
    after(3, W.take)
  end)
end

function J.start(skipTravel)
  J.stop()
  run = { active = true, trigs = {}, killed = 0, queue = {}, skip = {} }
  if skipTravel then return readList() end
  info("green", "Off to " .. J.AREA)
  travel()
end

function J.witch()
  J.stop()
  local pl = J.basePl()
  if pl and pl < J.WITCH_PL then
    return info("yellow", J.WITCH .. " needs " .. commas(J.WITCH_PL) .. " base PL (you have " .. commas(pl) .. ")")
  end
  run = { active = true, trigs = {}, killed = 0, queue = {}, skip = {}, witch = true }
  info("green", "Off to summon " .. J.WITCH .. (pl and "" or " (base PL unknown: type score to check it)"))
  travelTo(J.AREA, W.check)
end

-- A rival jumps you: fight back, then pick up the boss again
function J.rival(name)
  if not run.active or run.rival then return end
  run.rival = name
  clear()
  info("yellow", "Rival: " .. name .. " - fighting back")
  send(J.attack .. " " .. key(name))
  on(name .. " is dead!", function()
    run.rival = nil
    clear()
    info("green", "Rival down")
    after(2, function()
      if run.boss then pursue() elseif run.resume then run.resume() else readList() end
    end)
  end)
  timeout(J.fightWait, "the fight with " .. name)
end

-- ---------------------------------------------------------------- every line
function J.line(l)
  if type(l) ~= "string" then return end
  local rival = l:match("^(.-) flies out of nowhere and attacks you!")
  if rival then return J.rival(rival) end
end

-- ---------------------------------------------------------------- `maj` alias
J.HELP = {
  { "maj go",           "Travel to Majerska's Cursed Canopy (Earth) and kill every boss, weakest first" },
  { "maj kill",         "Already inside: read where and kill every boss" },
  { "maj witch",        "Summon Dark Witch Majerska with the Cursed Effigy and kill her (5 billion base PL)" },
  { "maj attack <cmd>", "Attack used on bosses and rivals (now: " .. J.attack .. ")" },
  { "maj stop",         "Stop" },
  { "maj update",       "Update Majerska to the latest release" },
}
function J.help()
  cecho("\n<cyan>Majerska's Cursed Canopy (maj):\n")
  for _, h in ipairs(J.HELP) do cecho(string.format("  <yellow>%-18s<white>%s\n", h[1], h[2])) end
end

function J.command(c, arg)
  if c == "go" or c == "start" then J.start(false)
  elseif c == "kill" then J.start(true)
  elseif c == "witch" then J.witch()
  elseif c == "attack" and arg then J.attack = arg; info("white", "Attack: " .. arg)
  elseif c == "stop" then J.stop()
  else J.help() end
end
