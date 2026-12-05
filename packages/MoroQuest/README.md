# MoroQuest

Helpers for the Moro questline (Agent Merus, Galactic Patrol). Type `moro help`.

| Command | What it does |
|---|---|
| `moro start` | Goes up to the Galactic King on the Command Deck from anywhere (space, `pursue merus`, n, d; or just walk in there) and the rest runs by itself, each stage chaining to the next: the manifest, the bulletins, the transmission, the Power Core, the riots, the sealstone, the vials and the Macareni freighter |
| `moro stages` | List every stage, in order |
| `moro stage <name> [arg]` | Run a stage now, e.g. `moro stage riots`, `moro stage vials Iceria` |
| `moro auto [on\|off]` | Chain the stages by itself (default on). Off: it only shows the names (click to decipher) and the next command |
| `moro decode a d <words>` | Decode words by hand with any key |
| `moro space <cmd>` | What gets you somewhere you can `leave` into space (default `crecall`, the Galactic Federation clan hall) |
| `moro otherworld <cmds>` | Commands (;-separated, your aliases work, e.g. `ot`) to get above King Kai's planet (default `recall;fly;fly`) |
| `moro attack <cmd>` | Attack used on rivals and escapees (default `de`) |
| `moro stop` | Stop whatever is running |

## Stages

| Stage | What it does |
|---|---|
| `manifest` | Send `decipher` for each name on the prisoner manifest |
| `report` | Walk into Merus's office to report the names |
| `bulletins [planet]` | Post the wanted bulletins at every spaceport still to do (or just one planet) |
| `comms` | The Station's comms deck for the recorded transmission |
| `prison` | Fly to the Prison Planet, land, walk to the Power Core and solve the breaker plaque |
| `core` | Already on the Prison Planet: walk on to the Power Core from wherever you are on the way |
| `riots` | Kill the riot leaders in blocks B, D and C, then go up to the Administrative Stair |
| `vault` | Past Warden Irico to Moro's Vault, `get sealstone`, then `pursue merus` to hand it in |
| `merus` | `pursue merus` to hand in the sealstone |
| `vials [planet]` | Go to each world still to bottle (or just one), find the grey patch, kill the escapee and bottle the vial |
| `hunt` | Already on a world's surface map: find the grey patch from where you are |
| `anchorage` | Fly to the Brigade Anchorage, board the freighter, then the waybill |
| `waybill` | On the Docking Collar: check every hold's crate against the waybill and `tally` the odd one |
| `galley` | After the tally: into the galley to question the crew |
| `interrogate` | In the galley: question the crew and `unmask` the impostor |
| `bridge` | After the unmask: north from the galley to Boss Macareni on the bridge |
| `namek` | With Merus's dragon radar: Namek, the shrine east of Moori's Village, Oriz |
| `radar` | On Namek's surface: follow the radar to all seven balls, kill the two lieutenants |
| `oriz` | All seven: back to Oriz in the dragon clan shrine |
| `stone` | With the dragon stone chip: out into space and pursue Merus |
| `brigade` | The Brigade ship (starts by itself, solo): airlock code, the three coils low/middle/high, Majora, Saganbo |
| `sealhall` | Konats: Hanaki's seal hall north of Konaria Prime and the sever drill |
| `archway` | Otherworld: survey to Sacred Kai World, the archway east of it, the Kai archivist |
| `seal` | At the Kai archivist: read the five alcove tablets, inscribe them on the Seal Floor, back down, say seal to the archivist (`say`: only that) |
| `detention` | Seven-Three on the Detention Level (below Merus), then back to Merus |
| `withered` | While the tracker settles: fly to the Withered Planet (landmark 13) and land |
| `veins` | The three vein chambers (kill the husk, sever the vein), then the elder and Merus [2\|3] |
| `elder` | After the veins: the Aoru elder, then Merus's Records Vault and back to Merus |
| `raid` | Over the Withered Planet, `signal`, Moro rises |
| `final` | After the raid: pursue Merus and say report |
| `brand` | Optional: the Kai Brand for the raid, every part (`brand <part>` from that part on, `brand <part> only` just it) |
| `lost` | Lost a quest item: pursue Merus and `say lost` |
| `wardcell` | With Boss Macareni's ward cell: `pursue merus` |
| `warden` | `pursue irico` with the ward cell, then take his log back to Merus |
| `wardenpad` | Already on the Prison Planet: walk on up to Warden Irico's office |

The old one-word commands (`moro riots`, `moro vials` and so on) still work.

## The manifest

The broken seal gives a letter shift ("A reads as D" means every letter was moved 3 forward), so
moving each letter back gives the names: Ydqwd, Eudnnd, Ulphedfn, Whnwhn, Vdjdqer are Vanta,
Brakka, Rimeback, Tektek, Saganbo. Any key works, and so does a manifest the game wraps.

## The bulletins

Every leg starts with `recall` and `press button` (the Zeno Button to the Grand Atrium), walks to
the planet's vortex and goes through, then on to the spaceport and `post bulletin`:

| Planet | From the Grand Atrium | To the spaceport |
|---|---|---|
| Earth | `s s enter vortex` | `pursue bartender`, `w`, `s` (Landing Pad) |
| Vegeta | `s e e enter vortex` | `pursue pod master` (Zenkonia Spaceport) |
| Namek | `s w w enter vortex` | fly to Guru's Compound (`survey`), `enter`, `pursue guide` |
| Iceria | `n w w enter vortex` | fly to City of Zero Nexus (`survey`), `enter`, `n n n w` |
| Konats | `n e e enter vortex` | `pursue porter`, `s` (Landing Pad) |

The survey number is read from the `survey` list, not fixed. After each post it reads "Still to
post:" and goes on with what's left, so it can be stopped and started again. A rival that flies
out of nowhere gets `moro attack` (first word of their name); once they're dead the step is done
again (the pursue, or the flight). A command they made you miss ("You're fighting for your life",
e.g. `enter` at the shrine door) is sent again, unless it was a move.

## The recorded transmission

After the fifth bulletin it heads to the Station's comms deck: `crecall` (the Galactic Federation
clan hall; change it with `moro space`), `leave`, fly to the Galactic Patrol Station (number read from `survey`), `enter`,
then `n n w` to the Communications Deck, where Jaco's recording plays. It shows the landmark it
gives for the Prison Planet (landmark 12 on the Space Map survey).

## The Power Core

After the transmission it flies to the Prison Planet (`survey`, then `land`, not `enter`) and walks
the route the landing pad's notice gives: north to the Admission Stair, east to the Workshop Stair,
down to Workers' Muster, west through the Tool Issue Cage and Maintenance Office to the Pump Repair
Bay, down, then north through the Power Control Vestibule to the Power Core. It goes one room at a
time by the room names, so a rival on the way doesn't throw it off.

There it reads `look plaque` and tries every order of the four breakers against the clues, e.g.
"Green is never last. Green goes last unless red goes first. Gold sits beside red." gives red, gold,
green, blue, then sends `reroute <color>` for each. The plaque changes each time; the solver doesn't store answers, it reads
whatever clues are there. It knows these wordings (and their *not* / *never* forms):

- *X is first / second / last*, *X is never last*, *X is neither first nor last*, *X is first or last*, *X is at one end*
- *X goes last unless Y goes first*, *X goes first if Y goes last*
- *X sits beside Y*, *X is next to Y*, *X and Y are side by side / next to each other / adjacent*
- *X goes before / after Y*, *X is somewhere before Y*, *X comes right / directly / immediately after Y*
- *One breaker sits between X and Y*, *two breakers between*, *no breaker between*
 A clue it
doesn't know is shown; if the rest still leave only one order it goes ahead, otherwise it lists the
orders that fit and leaves it to you.

## The riots

With the core back on, a riot leader waits at the far end of three cell blocks. From the Power
Core it walks back up to the Central Guard Post (under Arrival Records) and on to block B's
Exercise Pen, block D's Nest (down the Cell Wing Stair, west) and block C's Chapel (east), fighting
each leader as it steps out ("... goes down. 2 of 3 blocks quiet."). After the last one it goes up
to the Administrative Stair, towards Warden Irico. Clerk Ista's 'records' job isn't part of it.

## The vault

After the riots it goes up the Administrative Stair to Warden Irico's office (he opens his vault),
then through the Records Passage, the archives and the Evidence Lockup down to Moro's Vault and
takes the sealstone. `pursue merus` gets you from there straight to his office, where he takes it
and pays you (1,000,000,000 zenni and 10,000 tokens). Analyst Venn's 'inspectors' job on the way
isn't part of it.

## The vials

Merus wants a vial from four worlds: Earth, Vegeta, Iceria and Konats. When he says which are
left ("1 of 4 vials. Still to bottle: Vegeta, Iceria and Konats.") it goes to each one through
the Zeno Button's vortex. On the surface map it keeps using `calibrate`. "Drain trace: 31 squares"
is the distance to the grey patch counted along the grid, so while the number drops one a square it
walks several squares per reading (half the distance; when it overshoots, the reading says by how
much, so it steps back and the rest is all along the other axis, walked in one go). A blocked
square starts it over one step at a time. Once the needle shows ("The needle swings south east") it
follows the needle. At zero the escapee rises: it kills it, then uses `calibrate` again to bottle
the light. After the last vial ("All four vials are full") it goes up into space (`crecall`, `leave`), because `pursue` can't sense Merus from a planet, then pursues him to hand them in. When he says "Say 'ready'" it says ready; if he says nothing after a handover it steps out and back into his office. His spectrometer line starts the vials on all four worlds.  In a city `calibrate`
finds nothing, so start `moro stage hunt` out on the map. If Hollow Vess fades out of the fight it
calibrates again to bring it back, and an escapee that's "still feeding here" gets attacked. If you
lose the spectrometer, the case or the radar, `moro stage lost` goes to Merus and says `lost`.

## The waybill

Merus's next job is the Macareni gang freighter at the Brigade Anchorage (landmark 11 on the
survey). You need to be able to breathe in vacuum. After Merus's briefing it goes there by
itself: `crecall`, `leave`, `survey 11 fly` (the landmark number comes from Merus's line), then
`enter`. On the Docking Collar it runs `look waybill`, then walks north through the eight holds (Forward
Cargo Checkpoint to the Secured Energy Freight Bay) and runs `look crates` in each one. It
checks every crate against its waybill line (units, contents, seal) and shows the line that
doesn't match, and sends `tally <crate number>` (it wants the crate number, not the line). Then it
goes north into the Macareni Galley, runs `interrogate` on each of the crew (Linguin, Orzo, Penna,
Fusill, Rigatto) in the order the room lists them. A Patrol notice on the wall gives the rule ("Seven-Three
copies what he has just heard"), so it unmasks the one whose answer repeats the answer just
before theirs. In the first run that was Penna, who repeated Orzo's "Three contracts and one
mutiny". The first one asked may instead repeat your question back ("Linguin repeats your question
back to you"), and that one is the impostor. Answers are remembered between tries: asked again, the
crew only say "has already answered you". `moro stage interrogate` gets you to the galley
first, from the holds or from anywhere else (it flies back to the freighter). If the notice says
something else, it shows the answers and leaves `unmask` to you. Run
`moro stage anchorage` to start it by hand, or `moro stage waybill` if you're already on the Docking
Collar.

Once unmasked, Seven-Three vanishes ("Boss Macareni is on the bridge, north of the galley"), and
it walks north to the Macareni Bridge and attacks Boss Macareni. He drops a humming ward cell, and
`pursue merus` reaches Merus straight from the freighter. Merus wants the cell taken to Warden
Irico, and `pursue irico` reaches him straight from Merus's office. Irico takes the cell and reads
the restored log ("Saganbo's crew filed a flight plan for Namek"), and it pursues Merus again to
hand that in (1,000,000,000 zenni and 10,000 tokens). When Merus says "Say 'ready'" it answers.
He hands you a dragon radar for Namek. Clerk Ista's 'records' job at the Duty Clerk's Counter isn't part of it.

## The dragon balls

With Merus's dragon radar it goes through Namek's vortex, flies to Moori's Village (`survey`),
steps east to the dragon clan shrine door, `enter`, and goes north to Oriz in the basin hall. Then
it walks back out (`s`, `leave`) and keeps using `radar`. It always says the nearest signal's
distance and direction ("Nearest signal: 11 squares, south east."), so it follows that, a few
steps at a time when far away and one at a time when close. Five balls lie on the plain ("The
radar chimes. You lift the ... 3 of 7."). Two walk with the Brigade's lieutenants ("The radar
shrieks: Yuzun is here"), and it kills them for the ball. With all seven it flies back to Oriz
(`pursue` can't find him from the surface). He turns them to stone and gives you a chip, and it
takes the chip to Merus (out into space, then `pursue merus`) and says ready. His next job is the
Brigade ship.

## The Brigade ship

Merus says to bring a group, but it goes on solo: when he says it, the stage starts by itself
(or run `moro stage brigade`). It goes out into space, flies to the Brigade Anchorage, enters, and walks
east along the boarding tube to the Brigade Airlock. There it runs `look waybill` (the last line
gives the code: "Your tally names crate 846") and `hail 846`. The hatch stays open for ten
minutes. It listens in all three coil chambers (port: north twice from the Boarding Passage;
starboard: south twice; crown: east, then up) and kills the corridor guards on the way. Each coil
hums low, in the middle or high, so it uses `shunt coil` in that order. Then it goes east along
the Drive Gallery and Aft Passage, north into the Brigade Mess Hall to kill Majora ("Majora turns to bar your way"), and east to
Saganbo's Bridge to kill Saganbo. He swells with Moro's power twice. When "You receive the Brigade
star chart" appears it pursues Merus, which works straight from the ship, and he pays out. The
coils stay quiet once shunted, so if you come back (for example the hatch shut on you) it goes
straight from the airlock to Majora. It only remembers this until you restart Mudlet.

## Hanaki's drill and the First Seal

When Merus sends you to Hanaki, it goes through the Konats vortex, flies to Konaria Prime
(`survey`), goes north to the Konatsu pagoda gate, `enter pagoda`, and north to the Drill Hall. It
says drill, then answers each call ("Hanaki calls: edge.") with `sever edge`. "A strike" means
repeat the same word. After the eighth call it goes to Otherworld: `moro otherworld` (default
`recall;fly;fly`; set it to your own `ot` if you like) gets above King Kai's planet, then it
surveys to Sacred Kai World, steps east to the old stone archway, `enter archway`, and goes north
to the Kai archivist. Then it reads the five alcove tablets with `look tablet`, spelled out in full, since `l tablet`
only describes the stone. The tablets are in the Sunken (west), Pillared (east), Upper (north
twice), Quiet (west of Upper) and High (east of Upper) alcoves, each with one line like "The second
mark is the eye.". It goes up to the Seal Floor (north of the Upper Alcove), runs `inscribe` on
the five marks in order, a second apart. Once "The five marks join around the empty center", it
goes back down (s, s, s) to the archivist in the First Seal Antechamber and says seal to him. Keep
the sealstone loose in your inventory, not in a bag. A wrong mark costs sixty seconds; then run
`moro stage seal`. With the marks already in, `moro stage seal say` only goes down and says seal.

## Seven-Three and the tracker

With the seal rubbing, Seven-Three waits on the Detention Level below Merus. The game calls it a group
fight, but it starts by itself once the First Seal is done (or run `moro stage detention`). It goes out into space (pursue can't sense Merus from Otherworld), pursues Merus, goes down to the Patrol Concourse, down to the Brig Corridor,
then north, and attacks him. When "Seven-Three's fingers drift toward your neck" it answers `sever`
by itself ("Use 'sever' by itself against a warned attack"). On "You receive Seven-Three's copy
lattice" it pursues Merus to hand it in, even if you fought him without the stage. Keep the dragon chip, star chart, seal
rubbing and copy lattice loose for his tracker. When he says the tracker needs three minutes it
says tracker and flies to the Withered Planet (landmark 13) and lands.

## The Withered Planet veins and Moro's raid

`moro stage veins` (chained from the landing with `moro auto` on) walks the old road north to Last
Road, west past the survey stakes to the Western Scar, and into each of the three vein chambers. When
the vein wakes its guardian it attacks the husk; when "Your guardian falls" it sends `sever vein` and
answers each "The vein calls: X" with `sever X` until "You separate the stolen light". After the
third it pursues the Aoru elder (and says `memory` for the stone if he doesn't give it), pursues Merus, goes east into the Records Vault,
and back west to Merus for the reward. `moro stage veins 2` or `3` starts from a chamber you've
already cleared; `moro stage elder` does just the elder-to-Merus part.

Moro's raid needs breathing protection. It starts by itself once the veins are cut (no group
needed), or run `moro stage raid`. It flies up over the Withered
Planet and sends `signal`, and Moro, the Sealed Sorcerer rises. If the beacon says the next boss
reset is a few minutes off, it waits and signals again. The fight is yours, with some help:

- It answers every "Sever ..." warning with `sever`: Moro's stars dimming, the planet splitting open,
  his copied technique, and Seven-Three's Full Copy and neck touch.
- Adds are killed first, in this order: Seven-Three's husk, Zauyogi, Yunba, then the echoes of
  Saganbo, Majora and Yuzun (`target <add>` and your attack), then back to Moro. The same goes for
  Moro's gift sigil in Saganbo's fight and the split body in Yuzun's.
- With the Kai Brand in hand it sends `brand moro` once he's Moro, the World Devourer ("The Kai brand
  sears into Moro's chest").

These came from the official AutoQuest plugin's code, not from your logs, so the exact lines are
unconfirmed until you see them.

## The Kai Brand (optional)

`moro stage brand` makes the Kai Brand, which strips what Moro stole when it lands on him in the raid.
Six parts, one after another; `moro stage brand <part>` starts from a part, `moro stage brand <part>
only` does just that one:

| Part | What it does |
|---|---|
| `clue` | Otherworld: on the Seal Floor `look seam`, then `say brand` to the Kai archivist. He names the world with the cold trace (saved) |
| `ink` | `look tablet` in the five alcoves now also names seven older marks: `inscribe` all seven on the Seal Floor ("Seven threads lift") |
| `stone` | Namek's surface: follow `radar` ("Old stone: N squares, ...") to the splinter, then by Oriz in the basin hall |
| `cord` | Konats: Hanaki's `say longdrill`, twelve calls answered with `sever <call>`. One strike breaks it, then half an hour's wait |
| `starlight` | The world the archivist named, at night: follow `calibrate` ("Cold trace: N squares, ...") to the drained starlight. In daylight it waits for night |
| `craft` | Back to the archivist with all four loose: he sets the brand in twenty minutes (one every two hours). Run `craft` again to collect it |

`moro brand` shows whether you hold it. Keep the parts and the brand loose in your inventory, not in a
bag. Like the raid help, this is all from AutoQuest's code: unconfirmed until you run it.

When Moro is down, Merus asks for your final report. Loot up, then `moro stage final` pursues him
and says `report` ("Moro's story is complete for this remort"). With `moro auto` on, walking into his
office yourself also says report when he asks for it. The questline repeats each remort.

## Gumshoe

With Gumshoe's repeat on (`gum set repeat on`), a case that comes up while a stage is running waits until moro has
finished it (and been idle a few seconds), so it doesn't pull you away mid-stage.
