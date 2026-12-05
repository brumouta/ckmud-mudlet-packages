# Gumshoe — Briefs mansion cases

Command: `gum`

Install `gumshoe.xml` from the [latest release](../../../../releases/latest): one file for both Mudlet (Package Manager → Install, or `lua installPackage("https://github.com/vorrac/ckmud-mudlet-packages/releases/latest/download/gumshoe.xml")`) and the CKMud client (plugin catalog). There is no separate Gumshoe.mpackage any more: `gum update` in Mudlet replaces an old one with `gumshoe.xml`. In the CKMud desktop app, point **Help → Plugin catalog** at `https://ckmud-plugin-catalog.vercel.app/api.php` and Gumshoe shows up in the Plugin catalog with every update ([how](../../catalog)). How the file is built: [Gumshoe-plugin](Gumshoe-plugin).

Solves Jaco's party cases at the Briefs house (`help mansion`). Type `gum` and it does the rest: goes to Jaco, opens a Hard case, does the legwork, works out who did it and makes the accusation (sent twice: the second confirms it). It only accuses by itself when it's sure; a best guess is shown for you to decide. `gum set auto off` goes back to doing each step by hand (`gum` to open the case, `gum` again to run it, `gum accuse` twice).

## Commands

| Command | Effect |
|---|---|
| `gum` | Start. With no case open, go to Jaco and open one (see *Getting to Jaco* below); with a case open, run it: search, question, inspect, door log, sealed rooms, confront, then solve. While it's running, `gum` shows the status |
| `gum stop` | Stop walking. Everything found so far is kept |
| `gum status` | What's left: rooms to search, guests to question, sealed rooms, secrets. Once the case is closed (or with none open), how long until Jaco has the next one: 20 minutes after *Case closed*, and again from the culprit's death if you kill them. It also tells you when the time is up, and the time is kept across restarts |
| `gum solve` | Re-read the notebook, the four statement tables and `accuse`, then show the evidence, each suspect's alibi and the accusation it points to |
| `gum accuse` | Send the suggested accusation. You still type `accuse yes` |

**Settings:** `gum set` shows them all with their values; `gum set <setting> <value>` changes one.

| Setting | Effect |
|---|---|
| `auto on\|off` | On (the default): after `gum` opens a case, start the run once Jaco has read the case out, and when the run ends sure of the answer, send the accusation twice (the second time confirms it). Off: each step by hand |
| `repeat on\|off` | Fully auto: after each case, open the next one by itself when Jaco has it. See [Gumshoe-plugin](Gumshoe-plugin) |
| `wait jaco\|<commands>` | What repeat does between cases: wait at Jaco, or send these commands from there (`;` between them) |
| `shop on\|off` | The shops only serve during a case. On: the case's legwork includes the Sun Porch stall and the Kitchen cabinet: `list` there, then `buy <n>` for each Prestige Point still left today (5 a shop, reset at server midnight EST). If the Favours or vouchers run out it buys what it can and tries again next case (each solved case pays more in), until all 5 are bought that day. `gum set shop on` checks both shops again. Off by default |
| `pause once\|always\|off` | When the case is solved, don't accuse by itself, so you can shop by hand first; then `gum accuse` sends it and confirms. `once` is this case only, `always` every case |
| `level easy\|normal\|hard` | Which case `gum` asks Jaco for. Hard by default; if Jaco says your rank is too low for Hard ("Hard cases go to Inspectors..."), it asks for a Normal one instead |

Shop, pause and level are kept across restarts in `gumshoe_shop.lua`.

**More:**

| Command | Effect |
|---|---|
| `gum go <room>` | Walk to a room, e.g. `gum go kitchen` or `gum go lab` |
| `gum question` | Only question everyone not questioned yet: walks to where it last saw each guest (looking in unseen rooms for the rest), then solves |
| `gum reset` | Forget the case (a new case resets by itself) |
| `gum update` | Mudlet: download the latest `gumshoe.xml` and swap it in (an old Gumshoe.mpackage goes too). The CKMud client updates plugins itself |

The old commands still work: `gum case [level]`, `gum run`, `gum cd`, `gum auto on`, `gum shop on`, `gum pause always`, `gum repeat on`, `gum repeat wait ...`.

**Getting to Jaco:** from inside the house it walks out to the Front Steps. Anywhere else it uses the return capsule (`use mansion`, to the Briefs Family Garden, then 6 west). With no capsule it uses `focus 'instant' bulma` (Bulma's Workshop), then `pursue jaco`. A failed instant (*You failed.*) is tried up to 3 times, then it pursues Jaco from wherever you are. If Jaco's next case isn't ready yet it warns you and goes anyway.

## What a run does

It walks to the nearest room with something left to do, does it, and repeats:

- **Search** every room the notebook lists until the game says *This room is done for now*. It searches again after every find, and waits whenever the game says *You are still turning this room over*.
- **Question** every guest, witnesses included, in whatever room it last saw them. Each answer goes straight into the alibis.
- **Inspect** where the case says: `inspect remains` at the scene of a murder (the time window and the two possible weapons), `inspect cradle` in the Study for a theft (when the loot was taken).
- **Read Garter's door log** for all four chimes in the Inner Hall.
- **Open the sealed rooms:**
  - The lab: `study portraits`, work the code out from the plaque (left to right, right to left, alphabetical, oldest to youngest or youngest to oldest), `press` it in the Lab Vestibule, then go down.
  - Bulma's Suite: `say` the phrase written on the back of a secret, on the Upper Landing East. (The game now also records the phrase in `notebook` once found; Gumshoe still takes it from the secret.)
  - The Gravity Chamber: `shut gravity` in the Robot Charging Bay. The lights go out, so it fetches the flashlight from the Hangar first, then searches the chamber.
- **Pitch dark?** If a search ever says *It is pitch dark*, it stops, fetches the flashlight from the Hangar (or, if that fails twice and the Gravity Chamber is already searched, does `reset breaker` in the Robot Charging Bay, which re-seals the chamber) and comes back to search that room again.
- **Confront** every secret, once every room has been searched.
- **Re-read** `notebook 9` to `notebook 12` (confessions change stories), `notebook guests` and `accuse`, then solve.
- If the cake clues disagree, it **plates** the top suspect in the Kitchen. If one clue is the only thing against the top suspect, it **analyzes** that clue in the Underground Lab. Then it solves again.

## The Phantom's calling cards

Sometimes a search turns up one of the Phantom's black calling cards. It isn't a finding and has nothing to do with the case, but you keep it if you solve the case in time, and three of them summon a secret boss. Gumshoe:

- says when it finds one (there's nothing to pick up: finding it is enough), and `gum status` and the solve report remind you there's one on this case;
- counts it when the case closes solved (not when it goes cold) and says once you have three or more (then `say gallery` to Jaco brings the Phantom to his Gallery, south of the Front Steps);
- reads the count from `casebook` (*Calling cards: 1*), so type `casebook` once after installing to start from your real count.

Cards turn up in 1 case in 8 on Easy, 1 in 4 on Normal and 1 in 2 on Hard. The Kitchen cabinet also sells `buy cardguarantee` (6 vouchers), which hides a card in your next case. You still have to find it and solve the case.

## How it decides

- **Witnesses** (from `notebook guests`) never lie, and nor does the seating chart, which is who sat in the Dining Room.
- **Alibis.** For each suspect, at each hour the attack could have happened:

  | Result | Meaning |
  |---|---|
  | **seen** | A witness or the chart puts them there |
  | **LIED** | A witness was in that room and doesn't name them, the chart leaves them out of the Dining Room, or the door log counts fewer heads than claim the room (when the extra ones are exactly those nobody else there names, only they lied) |
  | **unbacked** | They say they were with people in that room who name each other but not them (Roshi "confessing" to the Robot Workshop with Yamcha and Pilaf, who only name each other) |
  | **fits** | Only suspects back the story, but the door log count matches |
  | **alone** | Only suspects back the story, and no log count can check it (sensor broken) |

  A confession is checked the same way. A confession nobody backs, after a first story a witness or the chart already disproved, counts as **LIED**: they lied twice. In the first case it was mapped from, Yamcha "confessed" to being in the Family Lounge at midnight, but Krillin and Dende were there and never named him.
- **Evidence** is matched against the guest table by keyword: footprints for tread, a hair for hair colour, scorch marks or still air for ki, frosting or an untouched slice for the cake. When two clues disagree, one of them is planted, so neither counts until `analyze` or `plate` settles it. The alibi comes first (*find the one nobody saw*); a clue that doesn't fit only costs points, because a clue can be planted. When one doesn't fit the top suspect, it suggests analyzing that clue.
- **The time** is the window from the remains or the cradle, minus any hour the notebook or the party log rules out (*the radar was still in its cradle at nine*, *Dr. Briefs had found the cradle empty by midnight*, *by eleven, the alarm had already gone up*).
- **Murder:** the weapon is the one the notebook names. Until it does, it's whichever of the two was kept where the suspect had been before the attack, marked as a guess.
- **Accomplices:** one guest did it and another covered: the two swore they were together and each named the other. When the coverer is confronted they own up (*I was never in the Dining Room with Emperor Pilaf… I covered for them*), which names both. Before that, the partner is the suspect whose first story at that hour put them in the culprit's room, naming each other. The accusation is `accuse <culprit> and <partner> with <weapon> at <time>`.
- **Delayed sabotage:** the weapon was rigged earlier and went off later. Jaco wants when it was *rigged*. The window from the remains, minus any hour the party log says *nothing had gone off yet*, gives when it went off; the delay timer in the scene room (*set two chimes before it fired*) counts back to the rigging hour. The rigger stood at the scene then, so their story for that hour is the lie to find. The weapon's empty case (somewhere in the house) or the notebook names the weapon and the room it was kept in; whoever claimed that room earlier in the night scores higher. The accusation is `accuse <suspect> with <weapon> rigged at <time>`.
- **Theft:** three Hoi Poi capsules are hidden in party rooms. The stash is the capsule room the thief says they went to *after* the theft; the two decoys are in rooms they never went to afterwards. A suspect who went to exactly one capsule room afterwards scores higher. The accusation is `accuse <suspect> stash <room> at <time>`.
- Until guests are questioned there are no alibis: `gum solve` says so and never calls it solved.

## Limits

- **Case types:** murder, theft, accomplices, delayed sabotage and locked room are solved. Locked room (`accuse <suspect> through <room> at <time>`) takes the way in from the notebook ("the passage runs from the Grand Hall..."), keeps those who say they stood there at the time (and anyone caught lying), and lets the clues pick one. The time is the one hour the culprit says they stood at the way in. Only finished notebooks of two Hard cases have been seen, so how the way in is found before that lead is done is not known yet; until then every room on the notebook's Rooms line counts and it is never called sure. The scene is "bolted from inside": if the walk there to `inspect` is refused, do that lead by hand.
- **A second attack** ("somebody just went for Yamcha too") is only announced: gum says who to question, but what that guest then says is not read yet.
- **The map** is fixed, mapped from one case. If the house ever changes, the room list in `G.EXITS` needs updating.
- **Hard cases** are read from the intro: the lab analyzer is off, so it never suggests or walks to `analyze`. The extra liar and second broken log sensor need nothing special, but only the intro of a Hard case has been seen so far.
- **Monthly twists** (from `help mansion`): January a fast watch, February guest dolls, March a lying witness, April eggs, May Goten and Trunks run off with clues (tag them), June a storm, July a pair slips off, August dark rooms, September the moon roof, October masks, November a feast, December presents to unwrap. November's seating chart is read. December's presents: from the start of a Christmas case gum unwraps one present per cooldown in the Grand Hall (now 15 seconds; gum learns it from the robots' "Give it N more seconds"), between the other legwork (it walks back for the next one as soon as the robots allow it when the Grand Hall is up to 2 steps away, or 6 when the weapon itself is in a present; not at all for the gift tag once the answer is already sure), until "Under the paper: the empty case of the ...!" turns up (in an accomplices case the weapon itself: "Under the paper: the Dream Ray!"). A decoy answers "Inside: ...", the robots make you wait between presents ("Give it N more seconds", and gum waits exactly that), and "You already opened that one" is skipped. The gift tag on the case ("from someone with a quiet ki") counts as a verified clue. The one that "is not a present" is the empty case itself. Another present can hold a Capsule Corp analysis chit (useless on Hard, where the lab analyzer is off); gum keeps unwrapping even when the remains already name the weapon (and in locked-room cases), because the gift tag can turn a best guess into a sure answer; it stops once the tagged present is found, and at the end only waits for the rest if the answer isn't sure yet. Walks send the whole way at once and follow the room names as they come in; if one ends up off the way (a door that won't open, a push), gum waits for the rest of the moves and walks on from where it is (`lua gum.batchWalk = false` walks one step at a time again). A walk step or the voice lock that gets no answer (lag, a burst of other output) is retried once. When a case closes, one line says how long it took and where the time went: walking, searching, questioning, the notebook, presents and waiting, with how many of each (time it sat stopped isn't counted, and is shown apart). The others may need changes when they come.
- **Upgrading mid-case** keeps what the case has found so far and adds anything the new version needs, so you can install a fix without starting over.

## One file for Mudlet and the CKMud client

`Gumshoe-plugin/` builds `gumshoe.xml`, the same Gumshoe for Mudlet and the CKMud client's plugin catalog, with `gum set repeat on` (open the next case by itself every 20 minutes) and, in the client, the Plugins dashboard card. See [Gumshoe-plugin/README.md](Gumshoe-plugin/README.md).
