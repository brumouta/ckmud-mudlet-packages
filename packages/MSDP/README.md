# MSDP — shared MSDP and GMCP data for CKMud packages

Command: `msdp`

The one package that talks MSDP (and GMCP) to CKMud. Install it **before** Autolearn, Chores, KaiokenTrain, Score or DataLords2. They read their stats from it, and print a red "needs the MSDP package" message if it's missing.

## What it does

- **Subscribes to everything.** On connect it asks the server which variables it can report (`LIST REPORTABLE_VARIABLES`) and subscribes to all of them, plus the 55 it knows (the same list the CKMud client asks for). New variables the MUD adds are picked up automatically.
- **Converts and shares.** Values are converted to numbers and kept in `MSDP.Player`, `MSDP.Room` and `MSDP.Target`, using the field names the CK packages always used (`Pl`, `MaxPl`, `Ki`, `Stats.STR`, `Room.Gravity`, `Target.Health`…). Variables it doesn't know are kept as sent in `MSDP.raw`.
- **GMCP too.** On connect it asks the server for the GMCP the CKMud client uses (`Room`, `Room.Chars`, `Room.Items`, `Char.Inv`, `Char.Equip`, `Room.Combat`, `Room.Casino`, `Trade`, `Help`) and copies the useful parts: the room (`MSDP.Room.vnum`, `name`, `area` and the rest of `Room.Info`), who and what is in it (`MSDP.Room.chars`, `MSDP.Room.items`), your inventory (`MSDP.Inventory`, kept up to date from `Char.Inv.List`/`Delta`) and what you wear (`MSDP.Equip`). Everything else stays in Mudlet's own `gmcp` table. GMCP must be ticked in Mudlet's settings. If you see **"!!!! Reconnecting to fix Mudlet Protocol Settings !!!!"** when you connect, the old CK Score package is still installed: it turns GMCP off on every connect. Uninstall it (this repo's Score replaces it). This package also removes that old check from Mudlet's memory when it loads.
- **Fills in what MSDP no longer sends.** Your **name**, **race** and **base PL** come from your `score` sheet. If the server ever sends `CHARACTER_NAME`, `RACE` or `BASE_PL` again, those win.
- **Survives copyovers.** A copyover (`Copyover recovery complete.`) restarts the server and drops MSDP subscriptions, so it subscribes to everything again.
- **Survives reloads.** MSDP only reports a variable when it changes, so after a reload it replays what Mudlet already has.

## Commands

| Command | Effect |
|---|---|
| `msdp` | List the commands |
| `msdp status` | When the last update arrived, how many variables the server sends, your name / race / base PL |
| `msdp show` | Every current value |
| `msdp report` | Subscribe to everything again (MSDP and GMCP) |
| `msdp gmcp` | Which GMCP messages the server has sent, and when |
| `msdp debug on\|off` | Say when updates start arriving |

Type `score` once after logging in so the name, race and base PL are filled in.

## For package authors

```lua
MSDP.Player.MaxPl, MSDP.Player.Stats.STR, MSDP.Room.Gravity, MSDP.Target.name, MSDP.cmd_stack
MSDP.Player.Tails, MSDP.Player.HasAllDragonballs, MSDP.Player.BuffMastery, MSDP.Player.LearnedSkills
MSDP.Room.vnum, MSDP.Room.name, MSDP.Room.area, MSDP.Room.chars, MSDP.Room.items, MSDP.Room.info
MSDP.Inventory, MSDP.Equip, MSDP.server_id, MSDP.world_time, MSDP.update_time
MSDP.carrying("senzu") -- how many you carry whose name contains it (GMCP; nil before the first list)
MSDP.mastered("zanzoken") -- whether BUFF_MASTERY lists it
MSDP:last_update()     -- seconds since the server's last update tick
MSDP:report()          -- subscribe again
```

Events: `MSDP.changed (kind, field, value)` for every change, where kind is `Player`, `Stats`, `BaseStats`, `Room`, `Target`, `MSDP`, `Inventory`, `Equip` or `raw`; `MSDP.tick` for each server update; `MSDP.loaded` when the package (re)loads.

The Muddler packages copy these values into their own tables through a small bridge (`scripts/.../MSDP.lua` in each), so the rest of their code didn't change.
