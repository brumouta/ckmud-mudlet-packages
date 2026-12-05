# Majerska

Clears **Majerska's Cursed Canopy** on Earth: travels there, reads the boss list and kills every
boss, weakest first. Type `maj help`.

| Command | What it does |
|---|---|
| `maj go` | Travel to the Canopy and kill every boss |
| `maj kill` | Already inside: read `where` and kill every boss |
| `maj witch` | Summon Dark Witch Majerska with the Cursed Effigy and kill her |
| `maj attack <cmd>` | Attack used on bosses and rivals (default `de`) |
| `maj stop` | Stop |

## How it works

1. **Getting there:** `recall`, `press button` (the Zeno Button to the Grand Atrium), `s`, `s`,
   `enter vortex` to Earth, then `survey`. It takes Majerska's Cursed Canopy's number from the list,
   flies there with `survey <n> fly` and `enter`s.
2. **The bosses:** `where` lists them (`[B][powerlevel]Name - Majerska's Cursed Canopy: Room`).
   They're sorted by powerlevel, weakest first.
3. **Each boss:** `pursue <first name>`, then `<attack> <first name>`, until "<Name> is dead!",
   then `get all` for the loot.
   If it moves away ("... who?") it pursues it again. If it can't be found 3 times, or is still
   alive after 5 minutes twice, it's skipped.
4. **When the list is done** it checks `where` again and kills anything still there. It stops
   when nothing is left and says how many died and which were skipped. If every boss died
   (none skipped) it sends `pursue jean`.

A rival that "flies out of nowhere and attacks you" gets the attack too. Once it's dead, the
boss is pursued again.

## Dark Witch Majerska (`maj witch`)

She needs 5 billion base PL. The steps follow the official AutoQuest recipe.

1. It travels to the Canopy and checks `where`. If she is already listed, it goes to her portal.
2. No effigy on you (GMCP inventory): it flies to Babidi's Spaceship, enters and walks
   `n n n n d d d d d d d w` to the Hidden Room. It tries `get effigy`.
3. No effigy there: `say Majerska`. "Try again in about N minutes" means it waits and says it again.
   "That's right! Never forget!" drops the effigy, and it picks it up.
4. Back in the Canopy it checks `where` again, then `pursue hooded` and `give effigy hooded`.
5. When the Cursed Portal shows up it types `enter cursed`, then `pursue majerska` and attacks
   her like any boss. `get all` once she's dead.

It stops if you also carry Majerska's Cursed Effigy (the legendary light), so `give` can't hand it
over. It also stops if there are two Cursed Portals.
