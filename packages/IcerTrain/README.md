# IcerTrain

Command: `ift`

Trains the three Icer forms, True, Golden and Black, to 100% mastery, one after the other, and
stops once Black Form is mastered (nothing left to train until your next remort or prestige).

## Installation

`lua installPackage("https://github.com/vorrac/ckmud-mudlet-packages/releases/latest/download/IcerTrain.mpackage")`

It doesn't need the MSDP package: fatigue comes from your prompt (`Fatigue: 12%`). With MSDP installed it reads fatigue from the server instead, so it keeps working with a prompt that doesn't show fatigue. `ift update` updates IcerTrain.

## Usage

Type `ift start` from anywhere. `ift stop` stops it (a session already running carries on by itself).

| Command | What it does |
|---|---|
| `ift` / `ift help` | The commands, and the current settings |
| `ift start` | Start training |
| `ift stop` | Stop |
| `ift status` | Each form's mastery, session or cooldown, your form and fatigue |
| `ift gravity on\|off` | `adjust max` in the Isolation Chamber for Black Form too (default off: Black Form already burns a lot of fatigue; saved) |
| `ift senzu <%>\|off` | Swallow a senzu mid-session at this fatigue %, default 80 (saved) |
| `ift gumshoe on\|off` | Fit around Gumshoe's `gum repeat` cases (default on, saved) |
| `ift update` | Update IcerTrain to the latest release |

## How it trains

- **Where:** True and Golden Form in the gravity room on Iceria (`focus 'instant' innkeeper`,
  south ×3, west, `adjust max`); Black Form one room east, in the Isolation Chamber, a resting zone.
- **What it reads first:** `trans`, for each form's mastery, the form you're in, and any session or
  cooldown already running. The first form below 100% is the one it trains.
- **A session:** `transform train` (10 minutes). If you're not in that form yet it transforms first
  (`transform revert` for True Form, `transform golden`, `transform black`), but only once the
  cooldown is over, since a new form costs fatigue.
- **At 100%:** "You have achieved PERFECT mastery..." - it `stand`s, which ends the session early, and
  moves to the next form after the cooldown ("You feel ready to train your form again.").
- **Fatigue:** before a Black Form session it waits for 0% fatigue, before a Golden Form one for 50% or
  less. It sleeps it off (`sleep`, then `wake`, all the way to 0%), or swallows a senzu when the cooldown
  is over and one is ready. During a session it swallows a senzu at 80% fatigue (`ift senzu`), at most
  once every 5 minutes. "Your body is exhausted!" ends the session: it sleeps and starts again.
- **Gumshoe (`gum repeat` on):** a case that comes due during a session waits until the session ends
  (up to 10 minutes). One that comes due during a cooldown goes ahead; once Gumshoe is back at Jaco,
  IcerTrain leaves Jaco's area with `dash e` (instant transmission doesn't work there), travels back and carries on. After Black Form is mastered Gumshoe just keeps solving cases.
