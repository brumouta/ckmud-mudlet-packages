-- AutoBuff public API:
--   AutoBuff.enabled        true/false master toggle
--   AutoBuff.desired        list of skills to maintain (cast on enable + re-cast on expire)
--   AutoBuff.custom         user-added buffs: { skill = "expire message" }
--   AutoBuff.castMsgs       activation messages: { skill = "cast success message" }
--   AutoBuff.status         per-skill status: { active=bool, castAt=epoch, expiredAt=epoch }
--   AutoBuff:rebuff(skill)  called by expire triggers; re-casts if enabled
--   AutoBuff:onActivate(skill) called by cast triggers; sets precise castAt
--   AutoBuff:castAll()      sends focus for every skill in desired list
AutoBuff = AutoBuff or {}
AutoBuff.enabled     = AutoBuff.enabled     or false
AutoBuff.desired     = AutoBuff.desired     or {}
AutoBuff.custom      = AutoBuff.custom      or {}
AutoBuff.castMsgs    = AutoBuff.castMsgs    or {}
AutoBuff.status      = AutoBuff.status      or {}
AutoBuff.durations   = AutoBuff.durations   or {}  -- learned: { skill = seconds }
AutoBuff.affectsKeys = AutoBuff.affectsKeys or {}  -- skill -> MSDP AFFECTS name override
AutoBuff.castCmds      = AutoBuff.castCmds      or {}  -- skill -> cast command override (default: focus 'skill')
AutoBuff.itemCmds      = AutoBuff.itemCmds      or {}  -- item buff wrappers: { skill = {hold, wear} }
AutoBuff.allowInCombat = AutoBuff.allowInCombat or {}  -- skill -> true: allow recast mid-combat (default: all pause)
AutoBuff.healTickAt    = AutoBuff.healTickAt    or nil -- epoch of last heal tick (for BuffWindow display)
AutoBuff._ids         = AutoBuff._ids         or {}
AutoBuff._castIds     = AutoBuff._castIds     or {}
AutoBuff.focusAll     = AutoBuff.focusAll     or false -- use the prestige Focus Sweep (focus 'all')
AutoBuff.gearBuff     = AutoBuff.gearBuff     or nil   -- gear to buff in: a set ("2", "wis") or "best wis"
AutoBuff.gearBack     = AutoBuff.gearBack     or nil   -- set to go back to; nil = the last set you loaded
AutoBuff.gearNow      = AutoBuff.gearNow      or nil   -- the last set loaded ("Loaded wis(#2) Gear"), as a number
AutoBuff.since        = AutoBuff.since        or {}    -- skill -> castAt, kept across Mudlet restarts

-- focus 'all' never casts these (opposing stances, you hold one), so they are always focused by hand
AutoBuff.SWEEP_SKIPS = { ["kenjutsu"] = true, ["iron will"] = true }
AutoBuff.STANCES     = { ["kenjutsu"] = "iron will", ["iron will"] = "kenjutsu" }
AutoBuff.GEAR_QUIET  = 8    -- seconds with nothing landing before the buff gear comes off
AutoBuff.GEAR_MAX    = 180  -- never stay in the buff gear longer than this

-- All built-in buffs: skill name -> expire message from MUD
AutoBuff.known = {
    ["barrier"]          = "The globe of energy around your body fades.",
    ["celestial drain"]  = "Your celestial aura of resurgence fades away.",
    ["celestial shield"] = "Your divine barrier slowly fades away.",
    ["demonic"]          = "Your horns recede as you feel your demonic powers fade away.",
    ["divine judgement"] = "Your body is no longer radiating divine energy.",
    ["energy shield"]    = "Your ki shield diminishes.",
    ["forcefield"]       = "Your forcefield flickers briefly and fades away.",
    ["gigantification"]  = "Your body shrinks back to its normal size.",
    ["hakai barrier"]    = "Your hakai barrier slowly fades away.",
    ["hasshuken"]        = "Your arm movements return to normal.",
    ["herculean force"]  = "Your muscles return to their normal size.",
    ["infravision"]      = "Your night vision seems to fade.",
    ["iron will"]        = "Your iron will fades, and your mind returns to its natural state.",
    ["invigorate"]       = "You suddenly feel exceptionally tired...",
    ["kenjutsu"]         = "Your focus wanes, the clarity of your technique fading as your stance relaxes.",
    ["kino tsurugi"]     = "Your ki blades fade into nothing.",
    ["regenerate"]       = "Your regenerative abilities slowly fade away.",
    ["protection ballad"] = "You feel vulnerable as your protection ballad wears away.",
    ["resonance"]        = "The harmonious aura of resonance dissipates.",
    ["swiftness"]        = "You are no longer masking your movement.",
    ["tremor"]           = "You feel unease as your body loses sync with time.",
    ["wrath"]            = "Your aura subsides as your destructive wrath wanes.",
    ["zanzoken"]         = "You slow down.",
}

-- Default cast (activation) messages. User additions via 'autobuff setcast' are merged on top.
AutoBuff._defaultCastMsgs = {
    ["barrier"]          = "You are engulfed in a globe of energy.",
    ["celestial shield"] = "A shimmering barrier of divine energy surrounds you.",
    ["energy shield"]    = "You start glowing with a blue outline of ki.",
    ["hakai barrier"]    = "An impenetrable barrier of god ki forms around you.",
    ["hasshuken"]        = "You move your arms at such speed they look like 8 arms.",
    ["herculean force"]  = "Your muscles almost instantly double in size.",
    ["invigorate"]       = "You feel refreshed and full of vigor.",
    ["iron will"]        = "Your mind sharpens as an unyielding resolve takes hold",
    ["kenjutsu"]         = "Your stance shifts as you focus, an aura of precision and discipline sharpening your every move.",
    ["protection ballad"] = "You feel an aura of protection wash over you.",
    ["kino tsurugi"]     = "Your hands begin to glow yellow as ki blades form around them.",
    ["resonance"]        = "Your mind and spirit harmonize, forming a protective aura around you.",
    ["zanzoken"]         = "You begin moving at unbelievable speeds.",
}

-- Default cast commands for skills that don't use 'focus <skill>'.
-- User overrides via 'autobuff setcmd' are merged on top.
AutoBuff._defaultCastCmds = {
    ["protection ballad"] = "play sheet ballad",
}

-- Race/availability tags. Anything not listed is assumed universal.
AutoBuff.tags = {
    ["celestial drain"]  = "Angel",
    ["celestial shield"] = "Angel",
    ["divine judgement"] = "Angel",
    ["hakai"]            = "Angel",
    ["demonic"]          = "Demon",
    ["gigantification"]  = "?",
    ["hasshuken"]        = "?",
    ["herc"]             = "?",
    ["kenjutsu"]         = "?",
    ["tremor"]           = "?",
    ["wrath"]            = "?",
}

local saveFile = getMudletHomeDir() .. "/AutoBuff_data.lua"

function AutoBuff:save()
    table.save(saveFile, {
        desired        = self.desired,
        custom         = self.custom,
        durations      = self.durations,
        tags           = self.tags,
        castMsgs       = self.castMsgs,
        affectsKeys    = self.affectsKeys,
        castCmds       = self.castCmds,
        itemCmds       = self.itemCmds,
        allowInCombat  = self.allowInCombat,
        focusAll       = self.focusAll,
        gearBuff       = self.gearBuff,
        gearBack       = self.gearBack,
        gearNow        = self.gearNow,
        since          = self.since,
    })
end

function AutoBuff:load()
    -- Seed castMsgs and castCmds from defaults first
    for skill, msg in pairs(self._defaultCastMsgs) do
        if not self.castMsgs[skill] then self.castMsgs[skill] = msg end
    end
    for skill, cmd in pairs(self._defaultCastCmds) do
        if not self.castCmds[skill] then self.castCmds[skill] = cmd end
    end
    local data = {}
    -- table.load loads into the second argument (does not return the table)
    local ok = pcall(table.load, saveFile, data)
    if ok and next(data) ~= nil then
        self.desired        = data.desired        or {}
        self.custom         = data.custom         or {}
        self.durations      = data.durations      or {}
        self.affectsKeys    = data.affectsKeys    or {}
        self.itemCmds       = data.itemCmds       or {}
        self.allowInCombat  = data.allowInCombat  or {}
        self.focusAll       = data.focusAll       or false
        self.gearBuff       = data.gearBuff
        self.gearBack       = data.gearBack
        self.gearNow        = data.gearNow
        self.since          = data.since          or {}
        -- Merge user corrections over defaults
        if data.tags then
            for skill, tag in pairs(data.tags) do self.tags[skill] = tag end
        end
        if data.castMsgs then
            for skill, msg in pairs(data.castMsgs) do self.castMsgs[skill] = msg end
        end
        if data.castCmds then
            for skill, cmd in pairs(data.castCmds) do self.castCmds[skill] = cmd end
        end
    end

    -- Migrate old shorthand skill names to full MSDP-matching names
    local _renames = { herc = "herculean force", hakai = "hakai barrier", energy = "energy shield" }
    local function _mvkey(t, old, new)
        if t[old] ~= nil then t[new] = t[old]; t[old] = nil end
    end
    for old, new in pairs(_renames) do
        for i, s in ipairs(self.desired) do
            if s == old then self.desired[i] = new end
        end
        _mvkey(self.castMsgs,      old, new)
        _mvkey(self.affectsKeys,   old, new)
        _mvkey(self.itemCmds,      old, new)
        _mvkey(self.castCmds,      old, new)
        _mvkey(self.allowInCombat, old, new)
        _mvkey(self.durations,     old, new)
    end

    -- Durations under MIN_DURATION were learned from a death (26.12.3.1 to 26.12.3.3): forget them
    for skill, d in pairs(self.durations) do
        if type(d) ~= "number" or d < self.MIN_DURATION then self.durations[skill] = nil end
    end

    -- A buff added by hand before it was built in (iron will): the built-in one takes over
    for skill in pairs(self.custom) do
        if self.known[skill] then self.custom[skill] = nil end
    end

    -- Buffs still running from before Mudlet restarted: keep their cast time, so a long buff
    -- (Lasting Focus adds up to 160 minutes) keeps its countdown. MSDP AFFECTS confirms it or
    -- recasts it as soon as it arrives.
    local now = os.time()
    for skill, at in pairs(self.since) do
        local dur = self.durations[skill]
        if type(at) ~= "number" or (dur and now - at > dur) then
            self.since[skill] = nil
        elseif not (self.status[skill] and self.status[skill].active) then
            self.status[skill] = { active = true, castAt = at, restored = true }
        end
    end
end

-- Re-register temp triggers for custom buff expire messages
function AutoBuff:_registerAll()
    for _, id in pairs(self._ids) do killTrigger(id) end
    self._ids = {}
    for skill, msg in pairs(self.custom) do
        local id = tempTrigger(msg, string.format("AutoBuff:rebuff('%s')", skill))
        self._ids[skill] = id
    end
end

-- Re-register temp triggers for all known cast (activation) messages
function AutoBuff:_registerCastTriggers()
    for _, id in pairs(self._castIds) do killTrigger(id) end
    self._castIds = {}
    for skill, msg in pairs(self.castMsgs) do
        local id = tempTrigger(msg, string.format("AutoBuff:onActivate('%s')", skill))
        self._castIds[skill] = id
    end
end

-- A buff seen working (cast message, or in AFFECTS) is never skipped, whatever LEARNED_SKILLS says
function AutoBuff:_markWorked(skill)
    self._worked = self._worked or {}
    self._worked[skill] = true
    if self._skipped then self._skipped[skill] = nil end
end

-- Called when the MUD confirms a buff has activated.
-- Sets the precise castAt timestamp, overriding the optimistic one set in rebuff/castAll.
-- Also fires for manual casts (user types 'focus energy' directly).
function AutoBuff:onActivate(skill)
    -- Fresh table: clears stale msdpActive so _onAffects must re-confirm before
    -- treating a missing-from-AFFECTS as an expiry. Also resets castAt so the
    -- countdown starts from now rather than staying in "any moment" state.
    self.status[skill] = { active = true, castAt = os.time() }
    self:_markWorked(skill)
    self:_remember(skill, os.time())
    self:_gearTouch()
    if BuffWindow and BuffWindow.visible then BuffWindow:refresh() end
end

-- Keep (or forget, at=nil) a buff's cast time in the save file, for after a Mudlet restart
function AutoBuff:_remember(skill, at)
    if self.since[skill] == at then return end
    self.since[skill] = at
    self:save()
end

-- Learn how long a buff lasts from its cast time to now (Lasting Focus changes it, so always relearn).
-- No buff lasts under MIN_DURATION: a shorter time is a death or a wipe, not the buff running out.
-- fromMSDP (the buff left AFFECTS, no fade line): only ever lengthens what we know, since dying
-- also empties AFFECTS; the fade line is the exact measure.
AutoBuff.MIN_DURATION = 120
function AutoBuff:_learn(skill, st, now, fromMSDP)
    if st and st.active and st.castAt and not st.restored then
        local observed = now - st.castAt
        if observed < self.MIN_DURATION then return end
        if fromMSDP and self.durations[skill] and observed < self.durations[skill] then return end
        self.durations[skill] = observed
    end
end

-- Called by expire triggers. Learns duration, marks expired, re-casts if enabled.
-- Early-returns if MSDP already caught this expiry (avoids double-cast).
function AutoBuff:rebuff(skill)
    local now = os.time()
    local st  = self.status[skill]

    -- Learn duration using real castAt (set by onActivate) for maximum accuracy
    self:_learn(skill, st, now)
    self.since[skill] = nil
    self:save()

    if not (st and st.active) then
        -- MSDP already marked this expired and handled the re-cast
        return
    end

    self.status[skill] = { active = false, expiredAt = now }
    if BuffWindow and BuffWindow.visible then BuffWindow:refresh() end

    if self.enabled then
        if not self.allowInCombat[skill] and self:_inCombat() then
            -- paused during combat; retry timer will recast after the fight ends
        else
            if self:_cast(skill) and not self.castMsgs[skill] then
                self.status[skill] = { active = true, castAt = now }
                if BuffWindow and BuffWindow.visible then BuffWindow:refresh() end
            end
        end
    end
end

-- Returns the MSDP AFFECTS key for a skill (lowercase, trimmed).
-- Defaults to the skill name itself.
function AutoBuff:_getAffectsKey(skill)
    return (self.affectsKeys[skill] or skill):lower()
end

-- The command for one buff: castCmds overrides the default 'focus <skill>' (protection ballad:
-- 'play sheet ballad'); itemCmds wraps it with hold/remove/rewear for an instrument not worn.
function AutoBuff:_sendOne(skill)
    local cmd = self.castCmds[skill] or string.format("focus '%s'", skill)
    local ic  = self.itemCmds[skill]
    if ic then
        send("hold " .. ic.hold)
        send(cmd)
        send("remove " .. ic.hold)
        send("wear " .. ic.wear)
    else
        send(cmd)
    end
end

-- Whether a buff may be cast now. Says once when it's skipped for not being learned.
function AutoBuff:_ready(skill)
    if not self:_canCast(skill) then
        self._skipped = self._skipped or {}
        if not self._skipped[skill] then
            self._skipped[skill] = true
            cecho(f"\n<yellow>Auto buff: skipping '<sky_blue>{skill}<reset><yellow>': it isn't in your learned skills (MSDP).<reset>\n")
        end
        return false
    end
    -- Kenjutsu and Iron Will can't be held together: don't try one while the other is up
    local other = self.STANCES[skill]
    if other and self.status[other] and self.status[other].active then return false end
    return true
end

-- focus 'all' covers this buff (it never casts the stances, or anything cast another way)
function AutoBuff:_sweepable(skill)
    return self.focusAll and not self.SWEEP_SKIPS[skill] and not self.castCmds[skill] and not self.itemCmds[skill]
end

local function clock() return (getEpoch and getEpoch()) or os.time() end

-- Cast a list of buffs. With focusAll, one focus 'all' replaces every buff it covers (it tops up
-- all your learned self buffs that are under half their time), and the stances are focused by hand.
-- With gearBuff, the buff gear goes on first and comes off once the buffs have landed.
-- Returns { skill = true } for each buff sent.
function AutoBuff:_castMany(skills)
    local sent, ready, stance = {}, {}, nil
    for _, skill in ipairs(skills) do
        if self:_ready(skill) then
            local other = self.STANCES[skill]
            if other and stance == other then
                -- both stances asked for at once: only the first one, the other would be refused
            else
                if other then stance = skill end
                ready[#ready + 1] = skill
            end
        end
    end
    if #ready == 0 then return sent end

    local inCombat = self:_inCombat()
    if not inCombat then self:_gearIn() end
    local swept = false
    for _, skill in ipairs(ready) do
        if not inCombat and self:_sweepable(skill) then
            -- one sweep a second at most: expiries seen together share it
            if not swept and not (self._sweepAt and clock() - self._sweepAt < 1) then
                send("focus 'all'")
                self._sweepAt = clock()
            end
            swept = true
        else
            self:_sendOne(skill)
        end
        sent[skill] = true
    end
    self:_gearTouch()
    return sent
end

-- One buff (kept for callers and other packages)
function AutoBuff:_cast(skill)
    return self:_castMany({ skill })[skill] == true
end

-- Gear for buffing -------------------------------------------------------------------------

function AutoBuff:_gearCmd()
    local g = self.gearBuff
    if not g then return nil end
    if g:match("^best ") then return "wear " .. g end
    return "gear " .. g
end

-- Put the buff gear on (out of combat), remembering the set to go back to
function AutoBuff:_gearIn()
    if not self.gearBuff or self._gearWrapped then return end
    local back = self.gearBack or self.gearNow
    if not back then
        if not self._gearWarned then
            self._gearWarned = true
            cecho("\n<yellow>Auto buff: not swapping gear to buff, as I don't know which set to go back to. " ..
                "Load your usual set once (<white>gear 1<yellow>) or set it: <white>autobuff gear back 1<reset>\n")
        end
        return
    end
    if tostring(back) == tostring(self.gearBuff) then return end  -- already wearing it
    self._gearWrapped = tostring(back)
    self._gearSince = os.time()
    send(self:_gearCmd())
    cecho(f"\n<slate_grey>  Auto buff: <white>{self:_gearCmd()}<slate_grey> to buff, back to <white>gear {back}<slate_grey> once the buffs have landed.<reset>\n")
end

-- Something landed (or was sent): wait GEAR_QUIET more seconds before taking the buff gear off
function AutoBuff:_gearTouch()
    if not self._gearWrapped then return end
    if self._gearTimer then killTimer(self._gearTimer) end
    if os.time() - (self._gearSince or 0) >= self.GEAR_MAX then
        self._gearTimer = nil
        return self:_gearOut()
    end
    self._gearTimer = tempTimer(self.GEAR_QUIET, function()
        AutoBuff._gearTimer = nil
        AutoBuff:_gearOut()
    end)
end

function AutoBuff:_gearOut()
    local back = self._gearWrapped
    if not back then return end
    self._gearWrapped = nil
    if self._gearTimer then killTimer(self._gearTimer); self._gearTimer = nil end
    send("gear " .. back)
end

-- The set you wear now, from "Loaded piccolo (#2): 29 of 29 pieces.", "You are already wearing
-- piccolo (#2), ..." (the trigger passes the 2) or the older "Loaded wis(#2) Gear (28 items)!".
-- Our own swap to the buff gear doesn't count, so we always go back to your set.
function AutoBuff:onGearLoaded(name)
    if self._gearWrapped then return end
    name = tostring(name)
    local n = name:match("^(%d+)$") or name:match("%(#(%d+)%)$") or name:match("^Set (%d+)$")
    local now = n and tonumber(n) or name
    if self.gearNow ~= now then
        self.gearNow = now
        self:save()
    end
end

-- autobuff focusall [on|off]
function AutoBuff:setFocusAll(v)
    if v == "on" then self.focusAll = true elseif v == "off" then self.focusAll = false end
    if v then self:save() end
    if self.focusAll then
        cecho("\n<green>Auto buff uses <white>focus 'all'<green> (the prestige Focus Sweep) for every buff it covers.<reset>\n" ..
            "<white>  It tops up ALL your learned self buffs under half their time, not just your list, so god ki\n" ..
            "  buffs (hakai barrier) and drains (tremor pulse) come too. Kenjutsu and Iron Will are still\n" ..
            "  focused one by one. In a fight buffs are focused one by one, as a sweep saves no time there.\n" ..
            "  If the game says you haven't bought it: <sky_blue>autobuff focusall off<reset>\n")
    else
        cecho("\n<white>Auto buff focuses each buff on its own. <sky_blue>autobuff focusall on<white> to use the Focus Sweep.<reset>\n")
    end
end

-- autobuff gear [<set>|best <stat>|off|back <set>|back auto]
function AutoBuff:setGear(arg)
    arg = arg and arg:match("^%s*(.-)%s*$") or ""
    local back = arg:match("^back%s+(.+)$")
    if back then
        self.gearBack = (back ~= "auto") and back or nil
    elseif arg == "off" then
        self.gearBuff = nil
    elseif arg ~= "" then
        self.gearBuff = arg:gsub("^wear%s+", ""):gsub("^gear%s+", "")
    end
    if arg ~= "" then self:save() end
    self._gearWarned = nil
    if not self.gearBuff then
        cecho("\n<white>Auto buff buffs in whatever you wear. <sky_blue>autobuff gear <set><white> or " ..
            "<sky_blue>autobuff gear best wis<white> to swap gear for buffing.<reset>\n")
        return
    end
    local to = self.gearBack and ("gear " .. self.gearBack)
        or (self.gearNow and ("gear " .. self.gearNow .. " (the last set you loaded)"))
        or "the last set you load; none seen yet, so load one or use autobuff gear back <set>"
    cecho(f"\n<green>Auto buff swaps to <white>{self:_gearCmd()}<green> before buffing and back to <white>{to}<green> after.<reset>\n" ..
        "<white>  Never in a fight.\n" ..
        "  Swapping sets keeps your health and ki only up to the new set's maximum.<reset>\n")
end

-- Your learned skills from MSDP LEARNED_SKILLS (lowercase); nil until the server sends them
function AutoBuff:_learned()
    local raw = (msdp or {}).LEARNED_SKILLS
    if type(raw) ~= "string" or raw == "" then return nil end
    local list = {}
    for item in raw:gmatch("[^,]+") do list[#list + 1] = item:match("^%s*(.-)%s*$"):lower() end
    return list
end

-- False only when MSDP lists your skills and this one isn't there. focus takes the start of a
-- name ('demonic' for demonic will), so a learned skill starting with it counts. Buffs cast
-- another way (setcmd: protection ballad) are always allowed.
function AutoBuff:_canCast(skill)
    if self.castCmds[skill] or (self._worked or {})[skill] then return true end
    local learned = self:_learned()
    if not learned then return true end
    for _, s in ipairs(learned) do
        if s:sub(1, #skill) == skill then return true end
    end
    return false
end

function AutoBuff:_inCombat()
    return (tonumber((msdp or {}).OPPONENT_LEVEL) or 0) ~= 0
end

-- Called whenever msdp.AFFECTS changes. Compares server-side active buffs
-- against desired list and re-casts anything missing. This is the primary
-- source of truth — expire triggers are a secondary fallback.
--
-- msdpActive flag: _onAffects only re-casts a buff when MSDP itself previously
-- confirmed it as active. Without this, a freshly-cast buff that hasn't appeared
-- in MSDP AFFECTS yet (server lag) would be immediately re-cast when onActivate
-- sets active=true before MSDP catches up — causing an infinite cast loop.
function AutoBuff:_onAffects()
    local raw = (msdp or {}).AFFECTS or ""
    local active = {}
    for item in raw:gmatch("[^,]+") do
        active[item:match("^%s*(.-)%s*$"):lower()] = true
    end
    self:_gearTouch()

    local now     = os.time()
    local changed = false
    local recast  = {}
    local dropped = {}
    for _, skill in ipairs(self.desired) do
        local key = self:_getAffectsKey(skill)
        local st  = self.status[skill]
        if active[key] then
            self:_markWorked(skill)
            if not (st and st.active) then
                -- MSDP says it's up but we didn't know; confirm status.
                -- Preserve castAt if we have it (same session); otherwise nil —
                -- we don't know when it was cast, so don't fabricate a time.
                self.status[skill] = { active = true, castAt = st and st.castAt, msdpActive = true }
                changed = true
            elseif not st.msdpActive then
                -- Already marked active (e.g. via onActivate, or kept from before a restart);
                -- MSDP now confirms it
                st.msdpActive = true
                st.restored = nil
                changed = true
            end
        else
            -- Only re-cast if MSDP previously confirmed this buff was active.
            -- If msdpActive is nil the cast is still in flight (onActivate fired but
            -- MSDP hasn't seen it yet) — wait for MSDP confirmation before re-casting.
            -- A buff kept from before a restart that MSDP doesn't list has run out meanwhile.
            if st and st.active and (st.msdpActive or st.restored) then
                dropped[#dropped + 1] = { skill, st }
                self.since[skill] = nil
                self.status[skill] = { active = false, expiredAt = now }
                changed = true
                if self.enabled and (self.allowInCombat[skill] or not self:_inCombat()) then
                    recast[#recast + 1] = skill
                end
            end
        end
    end
    -- three or more gone in one update is a death or a wipe: learn nothing from it
    if #dropped < 3 then
        for _, d in ipairs(dropped) do self:_learn(d[1], d[2], now, true) end
    end
    if changed then self:save() end
    local sent = self:_castMany(recast)
    for skill in pairs(sent) do
        -- For no-cast-message skills, stamp castAt now so the countdown
        -- is correct when MSDP confirms the buff is active again.
        if not self.castMsgs[skill] then self.status[skill].castAt = now end
    end
    if changed and BuffWindow and BuffWindow.visible then BuffWindow:refresh() end
end

-- Called by the heal-tick triggers (same patterns as the healTick package).
-- Records the timestamp so BuffWindow can display a live countdown to the next tick.
function AutoBuff:_onHealTick(at)
    self.healTickAt = at or os.time()
    if BuffWindow and BuffWindow.visible then BuffWindow:refresh() end
end

AutoBuff.TICK = 75  -- seconds per game hour: the heal tick

-- The prompt's "[Time: 18:00]": the game hour changes on every heal tick, so this catches the
-- ticks the message triggers (dawn, dusk, isolation chamber) never see. A prompt only comes
-- with output, so a new hour after a quiet spell means the tick was somewhere in that spell:
-- trusted when the last prompt was a few seconds ago, otherwise only used when the countdown
-- doesn't already put a tick in that spell.
function AutoBuff:_onGameHour(hour)
    local now = os.time()
    local lastHour, lastAt = self._gameHour, self._gameHourAt
    self._gameHour, self._gameHourAt = hour, now
    if lastHour == nil or hour == lastHour then return end
    if now - lastAt <= 5 or not self.healTickAt then
        return self:_onHealTick(now)
    end
    local since = now - self.healTickAt
    local predicted = self.healTickAt + since - since % self.TICK   -- last tick by the countdown
    if predicted < lastAt then self:_onHealTick(now) end
end

-- Called on hotboot/copyover recovery. Re-subscribes to MSDP variables that
-- the server forgets after a restart (connection stays alive but state resets).
function AutoBuff:_onCopyover()
    pcall(sendMSDP, "REPORT", "AFFECTS")
    pcall(sendMSDP, "REPORT", "OPPONENT_LEVEL")
    pcall(sendMSDP, "REPORT", "LEARNED_SKILLS")
end

-- Override the cast command for a skill that doesn't use the standard 'focus <skill>'.
-- Example: autobuff setcmd protection ballad :: play sheet ballad
function AutoBuff:setcmd(skill, cmd)
    skill = skill:lower()
    if not self.known[skill] and not self.custom[skill] then
        cecho(f"\n<red>'{skill}' is not a known buff.\n")
        return
    end
    self.castCmds[skill] = cmd
    self:save()
    cecho(f"\n<green>Cast command set for '<sky_blue>{skill}<reset><green>': <white>{cmd}<reset>\n")
end

-- Set the instrument hold/rewear wrapper for a skill.
-- Optional — only needed when the instrument isn't already equipped at cast time.
-- The cast command itself comes from castCmds (or the built-in default).
-- Example: autobuff setitem protection ballad :: lute :: chainmail
function AutoBuff:setitem(skill, hold, wear)
    skill = skill:lower()
    if not self.known[skill] and not self.custom[skill] then
        cecho(f"\n<red>'{skill}' is not a known buff.\n")
        return
    end
    self.itemCmds[skill] = { hold = hold, wear = wear }
    self:save()
    local cmd = self.castCmds[skill] or string.format("focus '%s'", skill)
    cecho(f"\n<green>Item wrapper set for '<sky_blue>{skill}<reset><green>'.<reset>\n")
    cecho(f"<white>  Hold   : {hold}\n")
    cecho(f"<white>  Cast   : {cmd}\n")
    cecho(f"<white>  Wear   : {wear}\n")
end

-- Set the MSDP AFFECTS identifier for a skill (if it differs from the focus name).
function AutoBuff:setaffects(skill, key)
    skill = skill:lower()
    if not self.known[skill] and not self.custom[skill] then
        cecho(f"\n<red>'{skill}' is not a known buff.\n")
        return
    end
    self.affectsKeys[skill] = key:lower()
    self:save()
    cecho(f"\n<green>AFFECTS key for '<sky_blue>{skill}<reset><green>' set to '<white>{key}<reset><green>'.<reset>\n")
end

-- Toggle allow-during-combat for a skill.
-- By default ALL buffs pause mid-combat. This toggles the exemption for a specific skill.
-- Automatically re-casts non-exempt paused buffs when combat ends (msdp.OPPONENT_LEVEL -> 0).
function AutoBuff:setcombat(skill)
    skill = skill:lower()
    if not self.known[skill] and not self.custom[skill] then
        cecho(f"\n<red>'{skill}' is not a known buff.\n")
        return
    end
    if self.allowInCombat[skill] then
        self.allowInCombat[skill] = nil
        self:save()
        cecho(f"\n<green>'{skill}' <white>will now pause during combat (default).<reset>\n")
    else
        self.allowInCombat[skill] = true
        self:save()
        cecho(f"\n<green>'{skill}' <white>will now recast normally during combat.<reset>\n")
    end
    if BuffWindow and BuffWindow.visible then BuffWindow:refresh() end
end

function AutoBuff:castAll()
    local now, list = os.time(), {}
    local inCombat = self:_inCombat()
    for _, skill in ipairs(self.desired) do
        if self.allowInCombat[skill] or not inCombat then list[#list + 1] = skill end
    end
    for skill in pairs(self:_castMany(list)) do
        if not self.castMsgs[skill] then
            self.status[skill] = { active = true, castAt = now }
        else
            self.status[skill] = nil
        end
    end
    if BuffWindow and BuffWindow.visible then BuffWindow:refresh() end
end

function AutoBuff:_retryExpired()
    local list, now = {}, os.time()
    for _, skill in ipairs(self.desired) do
        local st  = self.status[skill]
        local dur = self.durations[skill]
        -- Past-due: active=true, castAt known, duration known, elapsed > duration,
        -- but MSDP hasn't confirmed the buff is still present. This is the "any moment"
        -- state that can get stuck after a skill rename if msdpActive was never set.
        local pastDue = st and st.active and st.castAt and dur and
                        (now - st.castAt) > dur and not st.msdpActive
        if not st or not st.active or pastDue then
            if st and st.expiredAt and (now - st.expiredAt) < 15 then
                -- recently expired, re-cast in flight
            elseif not self.allowInCombat[skill] and self:_inCombat() then
                -- paused during combat
            else
                -- Clear the stale "any moment" entry so status is clean after recast
                if pastDue then self.status[skill] = nil end
                list[#list + 1] = skill
            end
        end
    end
    local retrying = {}
    local sent = self:_castMany(list)
    for _, skill in ipairs(list) do
        if sent[skill] then
            retrying[#retrying + 1] = skill
            if not self.castMsgs[skill] then self.status[skill] = { active = true, castAt = now } end
        end
    end
    if #retrying > 0 then
        local names = "<sky_blue>" .. table.concat(retrying, "<reset>, <sky_blue>") .. "<reset>"
        cecho(f"\n<slate_grey>  Auto buff retry:<reset> {names}\n")
        if BuffWindow and BuffWindow.visible then BuffWindow:refresh() end
    end
end

-- Named repeating timer — can't be duplicated, no ID tracking needed.
-- Replaces the old tempTimer chain which could leave ghost timers if
-- _startRetryTimer was called while one was already running.
function AutoBuff:_startRetryTimer()
    deleteNamedTimer("Buffs", "AutoBuff.retry")
    registerNamedTimer("Buffs", "AutoBuff.retry", 180, function()
        if AutoBuff.enabled then AutoBuff:_retryExpired() end
    end, true)
end

function AutoBuff:_stopRetryTimer()
    deleteNamedTimer("Buffs", "AutoBuff.retry")
end

function AutoBuff:setcast(skill, msg)
    skill = skill:lower()
    if not self.known[skill] and not self.custom[skill] then
        cecho(f"\n<red>'{skill}' is not a known buff.\n")
        return
    end
    self.castMsgs[skill] = msg
    self:_registerCastTriggers()
    self:save()
    cecho(f"\n<green>Cast message set for '<sky_blue>{skill}<reset><green>'.<reset>\n")
    cecho(f"<white>  Message: {msg}\n")
end

function AutoBuff:add(skill)
    skill = skill:lower()
    for _, s in ipairs(self.desired) do
        if s == skill then
            cecho(f"\n<yellow>{skill} is already in your desired list.\n")
            return
        end
    end
    if not self.known[skill] and not self.custom[skill] then
        cecho(f"\n<red>'{skill}' is not a known buff.\n")
        cecho("<white>  Use 'autobuff buffs' to see available buffs.\n")
        cecho("<white>  Use 'autobuff newbuff <skill> :: <expire message>' to add a new one.\n")
        return
    end
    local other = self.STANCES[skill]
    if other then
        for _, s in ipairs(self.desired) do
            if s == other then
                cecho(f"\n<yellow>Kenjutsu and Iron Will can't be held together. Remove '{other}' first: " ..
                    f"<white>autobuff remove {other}<reset>\n")
                return
            end
        end
    end
    table.insert(self.desired, skill)
    self:save()
    cecho(f"\n<green>Added '{skill}' to desired list.\n")
    if not self:_canCast(skill) then
        cecho(f"<yellow>  '{skill}' isn't in your learned skills (MSDP), so it won't be cast until you learn it.<reset>\n")
    end
    if BuffWindow and BuffWindow.visible then BuffWindow:refresh() end
end

function AutoBuff:remove(skill)
    skill = skill:lower()
    for i, s in ipairs(self.desired) do
        if s == skill then
            table.remove(self.desired, i)
            self.status[skill] = nil
            self:save()
            cecho(f"\n<green>Removed '{skill}' from desired list.\n")
            if BuffWindow and BuffWindow.visible then BuffWindow:refresh() end
            return
        end
    end
    cecho(f"\n<yellow>'{skill}' was not in your desired list.\n")
end

function AutoBuff:newbuff(skill, msg)
    skill = skill:lower()
    if self.known[skill] then
        cecho(f"\n<yellow>'{skill}' is already a built-in buff.\n")
        return
    end
    if self.custom[skill] then
        cecho(f"\n<yellow>'{skill}' is already registered as a custom buff.\n")
        return
    end
    self.custom[skill] = msg
    self:_registerAll()
    self:save()
    cecho(f"\n<green>Registered new buff: <sky_blue>{skill}<reset>\n")
    cecho(f"<white>  Expire message : {msg}\n")
    cecho(f"<white>  Use 'autobuff add {skill}' to add it to your desired list.\n")
    cecho(f"<white>  Use 'autobuff setcast {skill} :: <message>' to register its cast message.\n")
end

function AutoBuff:delbuff(skill)
    skill = skill:lower()
    if self.known[skill] then
        cecho(f"\n<red>Cannot remove built-in buff '{skill}'.\n")
        return
    end
    if not self.custom[skill] then
        cecho(f"\n<yellow>'{skill}' is not a custom buff.\n")
        return
    end
    self.custom[skill] = nil
    self.castMsgs[skill] = nil
    self:_registerAll()
    self:_registerCastTriggers()
    for i, s in ipairs(self.desired) do
        if s == skill then table.remove(self.desired, i) break end
    end
    self.status[skill] = nil
    self:save()
    cecho(f"\n<green>Removed custom buff '{skill}'.\n")
    if BuffWindow and BuffWindow.visible then BuffWindow:refresh() end
end

function AutoBuff:settag(skill, tag)
    skill = skill:lower()
    if not self.known[skill] and not self.custom[skill] then
        cecho(f"\n<red>'{skill}' is not a known buff.\n")
        return
    end
    self.tags[skill] = tag
    self:save()
    cecho(f"\n<green>Tag for '{skill}' set to '{tag}'.\n")
end

function AutoBuff:showList()
    local sep = "<medium_purple>" .. string.rep("─", 70) .. "<reset>\n"
    local state = self.enabled and "<green>on<reset>" or "<red>off<reset>"
    cecho("\n" .. sep)
    cecho(f"<slate_grey>  Auto Buff<reset> [{state}]\n")
    cecho(sep)
    if #self.desired == 0 then
        cecho("<white>  (none -- use 'autobuff add <name>')<reset>\n")
    else
        for _, s in ipairs(self.desired) do
            cecho(f"<sky_blue>  {s}<reset>\n")
        end
    end
    cecho(sep)
    local sweep = self.focusAll and "<green>focus 'all'<reset>" or "<white>one by one<reset>"
    local gear = self.gearBuff and string.format("<white>%s<reset>, back to <white>gear %s<reset>", self:_gearCmd(),
        tostring(self.gearBack or self.gearNow or "?")) or "<white>no swap<reset>"
    cecho(f"<slate_grey>  Casting:<reset> {sweep}   <slate_grey>Gear:<reset> {gear}\n")
    cecho(sep)
end

function AutoBuff:showBuffs()
    local sep = "<medium_purple>" .. string.rep("─", 70) .. "<reset>\n"
    local inDesired = {}
    for _, s in ipairs(self.desired) do inDesired[s] = true end

    local groups = {}
    local allSkills = {}
    for skill in pairs(self.known) do table.insert(allSkills, skill) end
    table.sort(allSkills)
    for _, skill in ipairs(allSkills) do
        local tag = self.tags[skill] or "All"
        groups[tag] = groups[tag] or {}
        table.insert(groups[tag], skill)
    end

    local customSkills = {}
    for skill in pairs(self.custom) do table.insert(customSkills, skill) end
    table.sort(customSkills)
    if #customSkills > 0 then groups["Custom"] = customSkills end

    local order = {"All"}
    local otherGroups = {}
    for tag in pairs(groups) do
        if tag ~= "All" and tag ~= "Custom" then table.insert(otherGroups, tag) end
    end
    table.sort(otherGroups)
    for _, tag in ipairs(otherGroups) do table.insert(order, tag) end
    if groups["Custom"] then table.insert(order, "Custom") end

    cecho("\n" .. sep)
    local tagColor = { All = "white", Custom = "orange", ["?"] = "ansiLightBlack" }
    for _, tag in ipairs(order) do
        local skills = groups[tag]
        if skills then
            local tc = tagColor[tag] or "medium_purple"
            cecho(string.format("<slate_grey>  Buffs<reset>      <%s>[%s]<reset>\n", tc, tag))
            cecho(sep)
            for _, skill in ipairs(skills) do
                local desired = inDesired[skill] and "<green>[+]<reset>" or "   "
                local cast    = self.castMsgs[skill] and "<cyan>[C]<reset>" or "   "
                local note = self:_canCast(skill) and "" or "<ansiLightBlack>(not learned) <reset>"
                cecho(string.format("%s%s <sky_blue>%-20s<reset> %s<white>%s<reset>\n",
                    desired, cast, skill, note, self.known[skill] or self.custom[skill] or ""))
            end
            cecho(sep)
        end
    end

    cecho("<green>[+]<reset> in desired list  <cyan>[C]<reset> cast message known  |  'autobuff setcast <skill> :: <msg>'\n")
    cecho(sep)
end

registerNamedEventHandler("Buffs", "AutoBuff.connect", "sysConnectionEvent", function()
    AutoBuff:_registerAll()
    AutoBuff:_registerCastTriggers()
    if AutoBuff.enabled then AutoBuff:_startRetryTimer() end
    pcall(sendMSDP, "REPORT", "AFFECTS")
    pcall(sendMSDP, "REPORT", "OPPONENT_LEVEL")
    pcall(sendMSDP, "REPORT", "LEARNED_SKILLS")
end)

registerNamedEventHandler("Buffs", "AutoBuff.affects", "msdp.AFFECTS", function()
    AutoBuff:_onAffects()
end)

-- When combat ends (OPPONENT_LEVEL drops to 0), immediately recast any paused expired buffs.
registerNamedEventHandler("Buffs", "AutoBuff.combatEnd", "msdp.OPPONENT_LEVEL", function()
    if AutoBuff:_inCombat() or not AutoBuff.enabled then return end
    local now, list = os.time(), {}
    for _, skill in ipairs(AutoBuff.desired) do
        local st = AutoBuff.status[skill]
        if not AutoBuff.allowInCombat[skill] and not (st and st.active) then list[#list + 1] = skill end
    end
    local sent = AutoBuff:_castMany(list)
    for skill in pairs(sent) do
        if not AutoBuff.castMsgs[skill] then AutoBuff.status[skill] = { active = true, castAt = now } end
    end
    if next(sent) and BuffWindow and BuffWindow.visible then BuffWindow:refresh() end
end)

AutoBuff:load()
AutoBuff:_registerAll()
AutoBuff:_registerCastTriggers()
-- Kill any stale timer from a previous load, then restart if enabled
AutoBuff:_stopRetryTimer()
if AutoBuff.enabled then AutoBuff:_startRetryTimer() end
pcall(sendMSDP, "REPORT", "AFFECTS")
pcall(sendMSDP, "REPORT", "OPPONENT_LEVEL")
pcall(sendMSDP, "REPORT", "LEARNED_SKILLS")
