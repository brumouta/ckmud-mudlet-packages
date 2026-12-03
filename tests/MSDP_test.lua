-- MSDP: subscription, conversion, events, score fallbacks and reload seeding.
-- Run from the repo root: lua tests/MSDP_test.lua
local handlers, sent, events, now = {}, {}, {}, 5000
msdp = { KI = "800", UPDATE_EPOCH = "4990" }        -- values already there before the package loads
function getEpoch() return now end
function cecho(s) LOG = (LOG or "") .. s end
function sendMSDP(...) sent[#sent + 1] = table.concat({ ... }, " ") end
local gmcpSent = {}
function sendGMCP(s) gmcpSent[#gmcpSent + 1] = s end
gmcp = {}
local function gmcpIn(path, value)             -- the server sends one GMCP message
  local t, parts = gmcp, {}
  for part in path:gmatch("[^%.]+") do parts[#parts + 1] = part end
  for i = 1, #parts - 1 do t[parts[i]] = t[parts[i]] or {}; t = t[parts[i]] end
  t[parts[#parts]] = value
  raiseEvent("gmcp." .. path)
end
DELETED = {}
function deleteNamedEventHandler(user, name) DELETED[#DELETED + 1] = user .. "/" .. name end
function registerNamedEventHandler(_, name, event, fn)
  handlers[event] = handlers[event] or {}
  handlers[event][name] = fn
end
function raiseEvent(event, ...)
  events[#events + 1] = { event, ... }
  for _, fn in pairs(handlers[event] or {}) do fn(event, ...) end
end
unpack = unpack or table.unpack
local function server(name, value)             -- the server sends one variable
  msdp[name] = value
  raiseEvent("msdp." .. name)
end
local function lastEvent(name)
  for i = #events, 1, -1 do if events[i][1] == name then return events[i] end end
end
local function ok(cond, what) assert(cond, what); print("OK  " .. what) end

dofile("packages/MSDP/src/MSDP.lua")
ok(MSDP.Player.Ki == 800 and MSDP.ticked, "values already in msdp are picked up on load")
ok(lastEvent("MSDP.loaded") ~= nil, "MSDP.loaded is raised so other packages copy everything")
ok(handlers["msdp.KI"] and handlers["msdp.COMBO_HISTORY"] and handlers["msdp.CHARACTER_NAME"], "listens to the known variables")

-- Connect: ask for the server's list, and subscribe to the known variables meanwhile
sent = {}
raiseEvent("sysConnectionEvent")
ok(sent[1] == "LIST REPORTABLE_VARIABLES", "asks the server what it can report")
ok(sent[2]:match("^REPORT ") and sent[2]:find(" COMBO_HISTORY ") and sent[2]:find(" POWERLEVEL "), "subscribes to the known list")

-- The server's list arrives: subscribe to everything on it, including variables we don't know
sent = {}
server("REPORTABLE_VARIABLES", { "KI", "POWERLEVEL", "SHINY_NEW_THING" })
ok(sent[1]:find(" SHINY_NEW_THING") and sent[1]:find(" UPDATE_EPOCH") and sent[1]:find(" COMBO_HISTORY"),
   "subscribes to every reportable variable, plus the known ones")
server("SHINY_NEW_THING", "42")
ok(MSDP.raw.SHINY_NEW_THING == "42", "unknown variables are kept as-is in MSDP.raw")
sent = {}
MSDP:report()
ok(sent[2]:find(" SHINY_NEW_THING"), "later reports include the server's list")

-- Conversion and events
server("POWERLEVEL_MAX", "1,234,567")
ok(MSDP.Player.MaxPl == 1234567, "numbers are converted, commas and all")
local e = lastEvent("MSDP.changed")
ok(e[2] == "Player" and e[3] == "MaxPl" and e[4] == 1234567, "MSDP.changed says what changed")
server("STR", "50"); server("INT_BASE", "55")
ok(MSDP.Player.Stats.STR == 50 and MSDP.Player.BaseStats.INT == 55, "stats go to Stats / BaseStats")
server("ROOM_GRAVITY", "10"); server("OPPONENT_NAME", "Appule")
ok(MSDP.Room.Gravity == 10 and MSDP.Target.name == "Appule", "room and target values")
server("OPPONENT_NAME", "")
ok(MSDP.Target.name == "", "an empty opponent name is kept: it means no target")
server("CMD_STACK", "0")
ok(MSDP.cmd_stack == 0, "command stack")
server("COMBO_HISTORY", "deathbeam,death saucer")
ok(MSDP.Player.ComboHistory == "deathbeam,death saucer", "combo history kept as text")
server("UPDATE_EPOCH", "4998")
ok(lastEvent("MSDP.tick") ~= nil and MSDP:last_update() == 2, "server ticks raise MSDP.tick and drive last_update")

-- Name, race and base PL from score (the MUD doesn't send them any more)
MSDP.fromScore("name", "  Vorricer ")
MSDP.fromScore("race", "Human")
MSDP.fromScore("BasePl", "2,000,000")
ok(MSDP.Player.name == "Vorricer" and MSDP.Player.race == "Human" and MSDP.Player.BasePl == 2000000,
   "name, race and base PL come from the score sheet")
server("CHARACTER_NAME", "")
ok(MSDP.Player.name == "Vorricer", "an empty CHARACTER_NAME from the server is ignored")
server("CHARACTER_NAME", "Vorrac")
ok(MSDP.Player.name == "Vorrac", "if the server sends CHARACTER_NAME again, it wins")
MSDP.fromScore("name", "Someoneelse")
ok(MSDP.Player.name == "Vorrac", "and score no longer overrides it")

-- The rest of the 55 variables the CKMud client asks for
server("ROOM_NAME", "Kame House"); server("AREA_NAME", "Kame Island")
ok(MSDP.Room.name == "Kame House" and MSDP.Room.area == "Kame Island", "room and area names")
server("LUCKY_TAILS", "1,204")
ok(MSDP.Player.Tails == 1204, "lucky tails")
server("HAS_ALL_DRAGONBALLS", "1")
ok(MSDP.Player.HasAllDragonballs == true, "all dragon balls: 1 is true")
server("HAS_ALL_DRAGONBALLS", "0")
ok(MSDP.Player.HasAllDragonballs == false, "and 0 is false")
server("BUFF_MASTERY", "Zanzoken, Energy Shield")
ok(MSDP.mastered("energy shield") and MSDP.mastered("Zanzoken") and not MSDP.mastered("barrier"), "buff mastery list")
server("LEARNED_SKILLS", "kamehameha,zanzoken")
ok(MSDP.Player.LearnedSkills == "kamehameha,zanzoken", "learned skills")
server("SERVER_ID", "ck-1"); server("WORLD_TIME", "Day 3, 14:00"); server("UPDATE_TIME", "12:00:01")
ok(MSDP.server_id == "ck-1" and MSDP.world_time == "Day 3, 14:00" and MSDP.update_time == "12:00:01", "server id and times")

server("BOSS_RESPAWN_AT", "1796261080"); server("NPC_IN_ROOM", "2"); server("SPARKING", "1")
ok(MSDP.boss_respawn_at == 1796261080 and MSDP.Room.npcs == 2 and MSDP.Player.Sparking == true,
   "the extra variables the server reports (boss respawn, room counts, sparking)")

-- GMCP: asked for on connect, copied next to the MSDP values
gmcpSent = {}
raiseEvent("sysConnectionEvent")
ok(gmcpSent[1] and gmcpSent[1]:find('^Core%.Supports%.Add %[') and gmcpSent[1]:find('"Char.Inv 1"') and gmcpSent[1]:find('"Room.Chars 1"'),
   "asks the server for the GMCP the client uses")
gmcpIn("Room.Info", { vnum = "3001", name = "Capsule Corp", area = "West City", exits = { n = 3002 } })
ok(MSDP.Room.vnum == 3001 and MSDP.Room.name == "Capsule Corp" and MSDP.Room.info.exits.n == 3002, "Room.Info fills MSDP.Room")
local ev = lastEvent("MSDP.changed")
ok(ev[2] == "Room", "and raises MSDP.changed")
gmcpIn("Room.Chars", { chars = { { name = "Bulma" }, { name = "a guard" } } })
gmcpIn("Room.Items", { items = { { name = "a capsule" } } })
ok(#MSDP.Room.chars == 2 and MSDP.Room.items[1].name == "a capsule", "who and what is in the room")
ok(MSDP.carrying("bean") == nil, "no inventory before the first list")
gmcpIn("Char.Inv.Delta", { add = { { key = 9, name = "x", count = 1 } }, update = {}, remove = {} })
ok(MSDP.Inventory == nil, "a delta before the list is ignored")
gmcpIn("Char.Inv.List", { reset = true, stacks = { { key = 1, name = "a senzu bean", count = 3 }, { key = 2, name = "a wooden shield", count = 1 } } })
ok(MSDP.carrying("senzu") == 3 and MSDP.carrying("SHIELD") == 1 and MSDP.carrying("orb") == 0, "inventory from Char.Inv.List")
gmcpIn("Char.Inv.Delta", { add = { { key = 3, name = "a glowing orb", count = 1 } }, update = { { key = 1, name = "a senzu bean", count = 2 } }, remove = { 2 } })
ok(MSDP.carrying("senzu") == 2 and MSDP.carrying("orb") == 1 and MSDP.carrying("shield") == 0, "Char.Inv.Delta adds, updates and removes")
ev = lastEvent("MSDP.changed")
ok(ev[2] == "Inventory", "inventory changes raise MSDP.changed Inventory")
gmcpIn("Char.Equip", { items = { { name = "a scouter" } } })
ok(MSDP.Equip[1].name == "a scouter", "equipment")
gmcpIn("Room.Combat", { round = 1 })
ok(MSDP.gmcpSeen["Room.Combat"].count == 1, "other GMCP is counted")

-- Reload: the new copy of the package replays what's there
events = {}
MSDP.raw.ROOM_NAME = "stale copy"                -- what an older version left in raw
dofile("packages/MSDP/src/MSDP.lua")
ok(MSDP.raw.ROOM_NAME == nil, "after an upgrade, known variables are no longer shown twice")
ok(MSDP.Player.MaxPl == 1234567 and lastEvent("MSDP.loaded"), "reload keeps values and tells the packages")
MSDP.Room.vnum, MSDP.Equip = nil, nil
dofile("packages/MSDP/src/MSDP.lua")
ok(MSDP.Room.vnum == 3001 and MSDP.Equip[1].name == "a scouter", "reload replays the GMCP room and equipment")
ok(MSDP.carrying("senzu") == 2, "and keeps the inventory as it was")

-- A copyover drops the server's subscriptions: subscribe to everything again
sent = {}
MSDP.onCopyover()
ok(sent[1] == "LIST REPORTABLE_VARIABLES" and sent[2]:find("^REPORT ") and sent[2]:find(" SHINY_NEW_THING"),
   "a copyover subscribes to everything again")
ok(not MSDP.ticked, "and waits for the server's next update")
server("UPDATE_EPOCH", "4998")                     -- the restarted server ticks again

gmcpSent = {}
MSDP.onCopyover()
ok(gmcpSent[1] and gmcpSent[1]:find("Core.Supports.Add", 1, true), "and asks for GMCP again")
gmcpIn("Room.Info", { vnum = 3002 })
server("UPDATE_EPOCH", "4998")
MSDP.command("help"); MSDP.command("status"); MSDP.command("show"); MSDP.command("gmcp"); MSDP.command("bogus")
ok(LOG:find("Room.Info") and LOG:find("Inventory") and LOG:find("area=West City", 1, true), "msdp show and msdp gmcp")
ok(LOG:find("boss_respawn_at=1796261080", 1, true), "msdp show lists the server fields (boss respawn)")
ok(LOG:find("Last update: 2s ago") and LOG:find("Name: Vorrac"), "msdp status")
ok(DELETED[1] == "Score/Enforce Protocols" and DELETED[2] == "Score/Enforce Protocols on Install", "drops the old Score's GMCP-off handlers")
-- Mudlet's protocol settings: turned on when off, said explicitly, one reconnect a minute at most
local config, reconnects, oldScore = { enableMSDP = true, enableGMCP = false, enableMNES = true }, 0, true
function getConfig(k) return config[k] end
function setConfig(k, v) config[k] = v end
function reconnect() reconnects = reconnects + 1 end
function getConnectionInfo() return "ckmud.com", 4000, true end
function getNamedEventHandlers(user) return (user == "Score" and oldScore) and { "Enforce Protocols" } or {} end
LOG = ""
raiseEvent("sysConnectionEvent")
ok(config.enableGMCP == true and config.enableMSDP == true and config.enableMNES == true, "GMCP turned on; nothing else touched")
ok(LOG:find('setConfig("enableGMCP", true)', 1, true) and LOG:find("GMCP was off", 1, true), "says what it changed and how")
ok(LOG:find("old CK Score", 1, true) and LOG:find("uninstall", 1, true), "says the old Score's check was found and removed")
ok(reconnects == 1 and LOG:find("reconnecting once now", 1, true), "reconnects once, and says why")
oldScore = false
LOG = ""; raiseEvent("sysConnectionEvent")
ok(reconnects == 1 and not LOG:find("[MSDP]", 1, true), "all on: nothing said, no reconnect")
config.enableGMCP = false; now = now + 10
LOG = ""; raiseEvent("sysConnectionEvent")
ok(reconnects == 1 and LOG:find("once a minute", 1, true), "turned off again within a minute: on again, but no second reconnect")
config.enableGMCP = false; now = now + 61
raiseEvent("sysConnectionEvent"); ok(reconnects == 2, "a minute later it may reconnect again")
MSDP.command("protocols", "off"); config.enableGMCP = false; now = now + 100
raiseEvent("sysConnectionEvent"); ok(config.enableGMCP == false and reconnects == 2, "msdp protocols off: settings left alone")
LOG = ""; MSDP.command("protocols")
ok(LOG:find("GMCP") and LOG:find("<red>off", 1, true) and LOG:find("<red>no", 1, true), "msdp protocols shows the state")
MSDP.command("protocols", "on"); ok(config.enableGMCP == true and reconnects == 3, "msdp protocols on: turns it on now")
getConfig, setConfig, reconnect, getConnectionInfo, getNamedEventHandlers = nil, nil, nil, nil, nil

print("\nMSDP: ALL PASSED")
