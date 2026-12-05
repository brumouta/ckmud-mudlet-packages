# Cumber

Does **Chief Rusk's containment assignment** on the Prison Planet, start to finish: the test that
lets you into Cumber's Confinement. Type `cumber help`.

| Command | What it does |
|---|---|
| `cumber start` | The whole assignment (500,000 zenni and 40 tokens from Rusk) |
| `cumber solve` | Standing at the workshop rig: just solve the load cards |
| `cumber fight` | Fight Cumber's containment echo (needs 25 billion base PL) |
| `cumber travel <cmds>` | Gets you to space before `pursue rusk`, `;`-separated (default `crecall;leave`, saved; `off` skips it) |
| `cumber attack <cmd>` | Attack used on rivals (default `de`, saved) |
| `cumber stop` | Stop |
| `cumber update` | Update Cumber to the latest release |

You need Rusk's test coupler.

## How it works

1. **Rusk:** `crecall` and `leave` into space (the clan hall is Galactic Federation HQ), then `pursue rusk`, `say containment`, then
   `look testcoupler` for the card the coupler is on (a fresh one says to study the records first).
2. **Card 1, the prep:** `study containment` in Containment Records, `read west plate` at Western Coil
   Access, `read east plate` at Eastern Coil Access, `inspect cooling loop` and `vent coupler` at
   Northern Cooling Walk, then on to the Restraint Workshop. If the coupler is already on card 2 or 3
   it goes straight to the workshop.
3. **The rig:** each card asks for load units ("Card 1 calls for west 6 load units and east 12").
   A west notch gives 2 units and an east notch 3 (the plates say so; it reads them). So it sends
   `calibrate west 3`, `calibrate east 4`, `loadtest coupler`, and the same for cards 2 and 3.
   A failed test starts again at card 1; it retries up to 3 times.
4. **Back to Rusk:** `say coupler` hands it in.

It skips what is already done. If Rusk says the work is complete, it stops. If the coupler's three
cards are already signed, it hands it straight in. If Rusk wants the coupler loose, it sends
`remove testcoupler` and asks again. If the rig says the setup is not complete, it walks back and
does the prep again.

## The Cumber fight

`cumber fight` checks your base PL first (from the MSDP package; it needs 25 billion). Then it goes
to space, `pursue cumber`, and goes `south` into Cumber's Confinement.

- If the interlock says you have not done the rehearsal, it does Rusk's assignment first, then comes back.
- If Rusk's interlock stays shut, or Cumber can't be sensed, it tries again every minute (up to half an hour).
- Inside it sends `inspect restraints`, then `challenge`.
- When Cumber's rush is aimed at you, it sends `flee`, waits for the rush to pass, goes back in and challenges again.
  It knows your name from the MSDP package; without it, it flees every rush.
- When Cumber dies it tells you if you got Cumber's bitten chain link.

A rival that "flies out of nowhere and attacks you" gets the attack; once it's dead the step it
interrupted is done again.
