# FriezaQuest — Frieza's Spaceship quest helper

Command: `fq`

Automates the Frieza's Spaceship quest from Appule up to the Bridge, then Guldo, the Ginyu Force, Frieza and Cooler.

## Before you start

`fq start` runs `locate` for each item the quest uses up and refuses to start if any is missing:

- an Evermore Fusion Cell (Steering Module)
- a TuffTech x45 battery, a lump of dark matter, a premium circuit board (Power Module)

Starting at a later stage (`fq start power`) only checks what that stage still needs. Nothing is ever taken from clan storage.

## Commands

| Command | Effect |
|---|---|
| `fq help` | List the commands |
| `fq start [stage]` | Check the items, then start (from the Airlock, or a stage) |
| `fq check` | Check the items without starting |
| `fq go` (or `fq run`) | Re-run the current stage's step from where you're standing |
| `fq stage <name>` | Jump to a stage: appule, cuicui, engine, steering, revenge, comms, power, comms2, zarbon, bridge, guldo, ginyu, frieza, cooler, done |
| `fq code <number>` | Set Frieza's door code by hand |
| `fq attack <cmd>` | Attack used on the bosses (default `ss`) |
| `fq continue on\|off` | After the Bridge, go on to Guldo, the Ginyu Force, Frieza and Cooler (default on). Off stops at the Bridge |
| `fq status` / `fq stop` | Show the stage / turn the helper off |

## Stages

| Stage | Automated |
|---|---|
| appule | Kill Appule (north or south Airlock), `get caps`, walk to the Entrance and through the hatch |
| cuicui | Kill Cui Cui, read the door code, open Frieza's room, take and wear the armor |
| engine | Open the Engine Hatch, search the five lower rooms for the card, hand it over (by its `locate` number), wear the uniform the same way |
| steering | `pursue steering`, open the hatch, `repair`, collect the card. No fusion cell: stops and says so. "No repairs needed": tries `repair` again every 30s |
| revenge | Walk to the dying man, `say revenge`, wait 5s for Dodoria to spawn, `pursue dodoria` (retried every 5s for a minute) and kill him, walk back. "You must avenge me!" goes straight after Dodoria; "Go! Do this last thing for me" moves on to the Officer |
| comms / power / comms2 | Deliver the note, power the ship via the Electrical Engineer, deliver the crumpled note |
| zarbon | Step west to Zarbon a second after the Officer alerts him, `say surrender` for each card, attack Zarbon once the Holding Room stops being safe, kill him, go down to Taiko. Zarbon busy with someone else: tries again every 30s. A card missing: `say innocent` and the helper turns off |
| bridge | After Taiko hands back the Bridge Access Card (Online): walk to the Bridge terminal (the south end of the Gangway, all moves sent at once), `swipe`, `biometrics`. Bridge occupied: swipes again after 30s (60s while Security purges it). Biometrics not a match: the helper turns off |
| guldo | In Guldo's Chamber, `say rock` until you win. A tie plays again; a loss waits 3s first. Gives up after 32 rounds |
| ginyu | On the Bridge, kill Captain Ginyu if he's there, else Burter, Recoome, Jeice, then Ginyu. Then `enter bridgedeck` |
| frieza | On the Bridge Deck, `pursue frieza` and kill all three forms |
| cooler | Cooler lands on Namek after Frieza dies and stays about 16 minutes. The helper tries `pursue cooler` every 20s, switches to Neiz, Dore or Salza when they join (`target`), and attacks the Big Gete Star |

## Hatch passwords

Each hatch has its own password: kinitiras (Engine), dief (Steering), epikoin (Communications), exousia (Power). If the hatch answers "Incorrect password" or stays shut for 20s, the helper says the other three once.

## Not confirmed yet

The steps after the Bridge and the new branches (busy Zarbon, missing card, no fusion cell, busy Bridge, wrong door code) use game lines taken from another quest bot, not from our own logs. If one doesn't fire, finish the step by hand and `fq go`. Leaving the ship for Cooler isn't walked for you: if `pursue cooler` can't find him from the ship, walk out to Namek.

## Walking

Cui Cui can't be sensed, so the helper walks there from the Hatch (7 north, then up the Port and Forward rooms, 4 south down the Gangway, west, south). If you're somewhere else, walk to the Hatch and `fq go`.

After Frieza's room it walks on to the Engine Hatch the same way (from the Gangway between the Elite Quarters, `fq go` starts that walk too). On the way it searches each Engine Module room before the hatch, so it often has the card before going down. The Engine card isn't always downstairs either: if a room on the way shows "Engine Module Access Card was carelessly left here", it searches and picks it up there, and the Engineer takes it as soon as you arrive.

After the Steering Module it walks from the Steering Hatch to the Rejuvenation Chamber (`pursue dying` never works), and after Dodoria from his room back to the Chamber.

If you have a trigger that answers "The ... seems to be closed." with `unl`/`open`/move, turn it off while doing the quest: it repeats the last command *you* typed, not the move the helper sent, and walks you the wrong way.

If a step gets stuck, finish it by hand and type `fq go`.
