# Buffs

By **Penguin**. Keeps your buffs up: casts the ones you choose, recasts each one when it wears
off, and shows how long each has left in a small window. Type `autobuff help`.

| Command | What it does |
|---|---|
| `autobuff on\|off` | Turn auto-buffing on or off |
| `autobuff add <skill>` / `autobuff remove <skill>` | Choose which buffs to keep up |
| `autobuff` (or `autobuff list`) / `autobuff buffs` | Show your list / every buff it knows |
| `autobuff cast` | Cast everything on your list now |
| `autobuff focusall on\|off` | Use `focus 'all'` (prestige Focus Sweep) instead of one focus per buff |
| `autobuff gear <set>\|best wis\|off` | Swap to this gear to buff, then back |
| `autobuff gear back <set>\|auto` | The set to go back to (auto: the last one you loaded) |
| `autobuff newbuff <skill> :: <expire message>` / `autobuff delbuff <skill>` | Add or remove a buff it doesn't know yet |
| `autobuff setcast`, `setaffects`, `setcmd`, `setitem`, `settag`, `combat` | Fine-tune a buff (see `autobuff help`) |
| `buffwnd [show\|hide\|float]` | The buff timer window |
| `buffwnd font <size>` | The window's font size (6 to 30, default 9), kept across restarts |

Knows Energy Shield, Zanzoken, Regenerate, Swiftness, Gigantification, Hasshuken, Herculean
Force, Resonance, Hakai Barrier, Forcefield, Barrier, Infravision, Invigorate, Kino Tsurugi,
Wrathful Fury, Demonic Will, Celestial Shield, Divine Judgement, Celestial Drain, Tremor Pulse,
Kenjutsu, Iron Will and Protection Ballad. Recasts after a copyover too.

It reads your active buffs from MSDP (`AFFECTS`) and recasts the moment one drops off; the
expire messages are a backup. When MSDP sends your learned skills (`LEARNED_SKILLS`), a buff you
haven't learned is skipped instead of being retried every 3 minutes (said once), `autobuff add`
warns about it, and `autobuff buffs` marks it "(not learned)". A buff seen working is never
skipped.

**Focus Sweep** (`autobuff focusall on`, bought in the prestige shop): whenever buffs need casting
out of a fight, one `focus 'all'` replaces every buff it covers. The sweep tops up *all* your
learned self buffs under half their time, not just your list, so god ki buffs and drains (Hakai
Barrier, Tremor Pulse) come along too. Kenjutsu, Iron Will and anything cast another way
(Protection Ballad) are still cast one by one, and in a fight every buff is, since a sweep saves
no time there. Buffs ending in the same second share one sweep.

**Buffing gear** (`autobuff gear 2`, or `autobuff gear best wis`): before casting, out of a fight,
it loads that set (or runs `wear best wis`), then goes back once nothing has landed for 8 seconds
(3 minutes at most). It goes back to `autobuff gear back <set>`, or else the last set you loaded
(it reads "Loaded piccolo (#2): 29 of 29 pieces."); until it has seen one it buffs without swapping and says why.
Swapping sets keeps your health and ki only up to the new set's maximum.

**Kenjutsu and Iron Will** can't be held together: `autobuff add` refuses the second, and neither
is tried while the other is up.

**Long buffs** (Lasting Focus adds up to 160 minutes): durations are relearned at every expiry
(never from a death, which clears every buff at once, and never under 2 minutes),
the window shows hours ("2h 41m", or "up 26m" for a buff running past what it expected), and cast times are saved, so a restart of Mudlet keeps the
countdown. MSDP confirms the buff or recasts it as soon as it reconnects.

**Heal tick** (in the window): the game hour in your prompt (`[Time: 18:00]`) changes on every
heal tick, so each new hour resets the countdown, along with the dawn, dusk and isolation chamber
lines. After a quiet spell with no prompt, the new hour is only used if the countdown doesn't
already put a tick in that spell.
