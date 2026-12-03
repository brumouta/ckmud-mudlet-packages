# SacredKai

Does the trials in the Sacred World of the Kais: the **Trial of Resonance** and the **Trial of
Conviction**. `skai start` does the trial of whichever Guardian you're with.

## Trial of Resonance

Seven crystals must be touched in the right order within 90 seconds, and seven ethereal spirits
each whisper one step of that order.

Stand in the Guardian of Resonance's room and type `skai start`. It:

1. says `yes` to the Guardian, which starts the 90 seconds;
2. walks past the seven spirits (south of the room west of the Guardian) and reads their hints,
   e.g. "After the first, seek the crimson crystal." is step 2;
3. walks over the seven crystals (north of that room) and reads their colours;
4. touches them in the hinted order (`touch crystal`). When they resonate you get a
   **Fragment of Resonance**, and it takes the one more step that brings you out to the Cavern of
   Resolve corridor.

That comes to about 34 moves. Every room in the trial is called "Trial of Resonance", so the walk
counts its moves on a map of the trial instead of reading room names.

## Trial of Conviction

At the east end of the Cavern of Resolve corridor. Four relics must go on the four pedestals (north,
south, east, west) within 150 seconds. Each relic says where it goes when you pick it up: the
Sacred Sword "North... the blade points north...", the Mystic Orb "Eastern alignment...", the
Ancient Shield "The guardian's stance is southern...", the Divine Crown "Power in the west...".

`skai start` at the Guardian of Conviction says yes, then always walks to the nearest useful room:
a relic to pick up (`get all`, also in passing) or the pedestal for one in hand. When all four
resonate it walks back to the Guardian, as the game asks. If a relic isn't where it was last
time, it looks through the other rooms. About 55 moves.

Relics and their hints change between runs (the Sword has also been north of the west crossroads,
and gone south), so it reads each hint rather than remembering. To place a relic it sends
`locate sword` and then `put 3.sword pedestal` with the relic's number from that list: a plain
`put sword pedestal` can offer your own Spirit Sword, which the pedestal rejects. Change the
command with `skai place <command>` (`{item}` becomes e.g. `3.sword`).

## Commands

| Command | |
|---|---|
| `skai start` | At a Guardian: say yes and do his trial |
| `skai start conviction` | Pick the trial when it can't tell (`resonance` or `conviction`) |
| `skai go` | Same, when you already said yes and are still in his room |
| `skai touch <cmd>` | How a crystal is touched (default `touch crystal`; `{color}` becomes the colour, e.g. `touch {color}`) |
| `skai place <cmd>` | How a relic goes on a pedestal (default `put {item} pedestal`; `{item}` = e.g. `3.sword`) |
| `skai stop` | Stop |
| `skai update` | Update to the latest release |

If the touch command is wrong (the game answers "Huh?!" or "Touch what?"), it stops and asks you to
set it with `skai touch`.

Not seen yet: a wrong order or running out of time in either trial, and what the Guardian of
Conviction says when you get back to him.
The hint wording is matched on its order words (first, after the first, third, midway, beyond the
middle, near the end, final), so other wordings may need adding.
