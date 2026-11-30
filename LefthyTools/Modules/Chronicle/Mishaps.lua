local _, ns = ...
local LT = ns.LT
local C = ns.Chronicle
local M = C.module
local L = ns.L

-- Stupid deaths: what killed you when it was your own doing (a fall, lava, drowning, fatigue, your
-- own spell or trap, Shadow Word: Death's backlash, dying AFK), and the week's ranking of them.
-- The combat log can't be registered (docs/beacon.md), so the cause comes from what the game still
-- says: the environmental damage lines and your own spells' hits on you in chat, a Shadow Word:
-- Death cast, the breath and fatigue timers, falling (sampled on Chronicle's tick) and AFK.
-- Handlers only note a time and a kind; the tick samples; nothing here draws or sends.
-- A death's cause goes to friends as its foe text (the English name below): older builds show it as
-- "Died to Fall damage"; this one knows the names again (C.CauseOf).
--
-- Not detectable without the combat log, so not counted: your pet, a mob pulled by accident, a
-- friendly NPC or a guard.

local issecret = LT.IsSecret
local WINDOW = 4 -- s: a hit, a fall or a low breath this recent is what the death was

-- key, English name (the wire text and the key of its translation), the order of the listing
C.CAUSES = {
	{ key = "fall", name = "Fall damage", text = L["Fall damage"] },
	{ key = "lava", name = "Lava", text = L["Lava"] },
	{ key = "slime", name = "Slime", text = L["Slime"] },
	{ key = "fire", name = "Fire", text = L["Fire"] },
	{ key = "drowning", name = "Drowning", text = L["Drowning"] },
	{ key = "fatigue", name = "Fatigue", text = L["Fatigue"] },
	{ key = "swd", name = "Shadow Word: Death", text = L["Shadow Word: Death"] },
	{ key = "self", name = "Own spell", text = L["Own spell"] },
	{ key = "afk", name = "While AFK", text = L["While AFK"] },
}
local BY_NAME, BY_KEY = {}, {}
for _, cause in ipairs(C.CAUSES) do
	BY_NAME[cause.name], BY_KEY[cause.key] = cause, cause
end

-- The key of a death's foe text, if it is one of the causes.
function C.CauseOf(text)
	local cause = type(text) == "string" and BY_NAME[text]
	return cause and cause.key or nil
end

-- The cause as text (localized) for the pages; the English name for the wire.
function C.CauseName(key)
	local cause = BY_KEY[key]
	return cause and cause.text or nil
end
function C.CauseWire(key)
	local cause = BY_KEY[key]
	return cause and cause.name or nil
end

-- A game format string ("You fall and lose %d health.") as a pattern, its first %s captured.
local function Pattern(format)
	if type(format) ~= "string" then
		return nil
	end
	local pattern = format:gsub("[%(%)%.%+%-%*%?%[%]%^%$]", "%%%0")
	pattern = pattern:gsub("%%s", "(.+)"):gsub("%%d", "%%d+")
	return "^" .. pattern .. "$"
end

-- Environmental damage lines: the global's name -> cause
local ENVIRONMENT = { -- (the English text where the game has no such global)
	VSENVIRONMENTALDAMAGE_FALLING_SELF = { "fall", "You fall and lose %d health." },
	VSENVIRONMENTALDAMAGE_LAVA_SELF = { "lava", "You lose %d health for swimming in lava." },
	VSENVIRONMENTALDAMAGE_SLIME_SELF = { "slime", "You lose %d health for swimming in slime." },
	VSENVIRONMENTALDAMAGE_FIRE_SELF = { "fire", "You suffer %d points of fire damage." },
	VSENVIRONMENTALDAMAGE_DROWNING_SELF = { "drowning", "You are drowning and lose %d health." },
	VSENVIRONMENTALDAMAGE_FATIGUE_SELF = { "fatigue", "You are exhausted and lose %d health." },
}
-- My own spells hitting me ("Your %s hits you for %d.")
local SELF_HITS = { "SPELLLOGSELFSELF", "SPELLLOGCRITSELFSELF", "SPELLLOGSCHOOLSELFSELF", "SPELLLOGCRITSCHOOLSELFSELF" }
-- Shadow Word: Death's spell ids (its backlash is what kills the priest)
local SWD_SPELLS = { [32379] = true, [32996] = true, [48157] = true }

local environment, selfHits
local lastEnv, lastEnvAt -- the cause of the last environmental damage line, and when
local lastSelfAt, lastSelfSpell -- my own spell that last hit me
local swdAt -- GetTime() of my last Shadow Word: Death cast
local fallAt -- GetTime() the tick last saw me falling
local lowAt, lowKind -- GetTime() the tick last saw the breath or fatigue timer nearly out, and which

local function Build()
	environment, selfHits = {}, {}
	for name, info in pairs(ENVIRONMENT) do
		local pattern = Pattern(_G[name] or info[2])
		if pattern then
			environment[#environment + 1] = { pattern = pattern, key = info[1] }
		end
	end
	for _, name in ipairs(SELF_HITS) do
		local pattern = Pattern(_G[name])
		if pattern then
			selfHits[#selfHits + 1] = pattern
		end
	end
end

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, ...)
	local now = GetTime()
	if event == "UNIT_SPELLCAST_SUCCEEDED" then
		local _, _, spellID = ...
		if not issecret(spellID) and SWD_SPELLS[spellID] then
			swdAt = now
		end
		return
	end
	local text = ...
	if type(text) ~= "string" or issecret(text) then
		return
	end
	if not environment then
		Build()
	end
	for _, entry in ipairs(environment) do
		if text:find(entry.pattern) then
			lastEnv, lastEnvAt = entry.key, now
			return
		end
	end
	for _, pattern in ipairs(selfHits) do
		local spell = text:match(pattern)
		if spell then
			lastSelfAt, lastSelfSpell = now, spell
			return
		end
	end
end)

local CHAT_EVENTS = { "CHAT_MSG_COMBAT_SELF_HITS", "CHAT_MSG_SPELL_SELF_DAMAGE", "CHAT_MSG_SPELL_SELF_BUFF" }

function C.MishapsEnable()
	for _, event in ipairs(CHAT_EVENTS) do
		pcall(frame.RegisterEvent, frame, event)
	end
	pcall(frame.RegisterUnitEvent, frame, "UNIT_SPELLCAST_SUCCEEDED", "player")
end

function C.MishapsDisable()
	frame:UnregisterAllEvents()
end

-- On Chronicle's tick: am I falling, is my breath (or fatigue) about to run out.
function C.MishapsTick(now)
	if type(IsFalling) == "function" then
		local falling = IsFalling()
		if not issecret(falling) and falling == true then
			fallAt = now
		end
	end
	if type(GetMirrorTimerInfo) == "function" then
		for i = 1, 3 do
			local timer, value, _, _, paused = GetMirrorTimerInfo(i)
			if type(timer) == "string" and not issecret(timer) and timer ~= "UNKNOWN" and type(value) == "number"
				and not issecret(value) and value <= 3000 and not paused then
				lowAt, lowKind = now, timer == "BREATH" and "drowning" or timer == "EXHAUSTION" and "fatigue" or nil
			end
		end
	end
end

local function Recent(at, now)
	return at and now - at <= WINDOW
end

-- The cause of the death that just happened ("PLAYER_DEAD"), or nil: dying AFK first, then what the
-- game said (environment, own spell), then what the tick saw. Used once: what it read is forgotten.
function C.DeathCause(now)
	local afk = UnitIsAFK and UnitIsAFK("player")
	local cause
	if not issecret(afk) and afk == true then
		cause = "afk"
	elseif Recent(lastEnvAt, now) then
		cause = lastEnv
	elseif Recent(swdAt, now) and Recent(lastSelfAt, now) then
		cause = "swd"
	elseif Recent(lastSelfAt, now) then
		cause = (lastSelfSpell == C.SWDName) and "swd" or "self"
	elseif Recent(fallAt, now) then
		cause = "fall"
	elseif Recent(lowAt, now) and lowKind then
		cause = lowKind
	end
	lastEnv, lastEnvAt, lastSelfAt, lastSelfSpell, swdAt, fallAt, lowAt, lowKind = nil, nil, nil, nil, nil, nil, nil, nil
	return cause
end

-- Shadow Word: Death's name in the client's language, for a chat line naming it.
if C_Spell and C_Spell.GetSpellName then
	C.SWDName = C_Spell.GetSpellName(32379)
end

---------------------------------------------------------------------------
-- The ranking
---------------------------------------------------------------------------

-- Stupid deaths between two times: [{ key, name, classFile, partial, count, causes = { [key] = n } }],
-- most first, then by name. Mine (every character's journal) and friends' (their synced journals and
-- what came live).
function C.StupidDeaths(from, upTo)
	local people, order = {}, {}
	local function Count(who, name, classFile, partial, cause)
		local p = people[who]
		if not p then
			p = { key = who, name = name, classFile = classFile, partial = partial, count = 0, causes = {} }
			people[who], order[#order + 1] = p, p
		end
		p.count = p.count + 1
		p.causes[cause] = (p.causes[cause] or 0) + 1
	end
	local store = C.Store()
	for key, c in pairs(store and store.chars or {}) do
		if type(c) == "table" and type(c.events) == "table" then
			for _, e in ipairs(c.events) do
				local cause = e.k == "death" and e.t and e.t >= from and e.t < upTo and (e.cause or C.CauseOf(e.foe))
				if cause then
					Count("me:" .. key, C.NameOf(c), c.classFile, false, cause)
				end
			end
		end
	end
	for _, f in ipairs(C.FriendNews()) do
		local cause = f.k == "death" and f.t >= from and f.t < upTo and (f.cause or C.CauseOf(f.foe))
		if cause then
			Count(f.key, f.name, f.classFile, f.partial, cause)
		end
	end
	table.sort(order, function(a, b)
		return a.count > b.count or (a.count == b.count and ((a.name or "") < (b.name or "")
			or (a.name == b.name and a.key < b.key)))
	end)
	return order
end

-- "3x Fall damage, Lava" (English, for chat, or localized for the pages)
function C.CauseList(causes, localized)
	local list = {}
	for _, cause in ipairs(C.CAUSES) do
		local n = causes[cause.key]
		if n then
			local name = localized and cause.text or cause.name
			list[#list + 1] = n > 1 and ("%dx %s"):format(n, name) or name
		end
	end
	return table.concat(list, ", ")
end

-- Chat lines (English): "1. Anna Brook: 3 (2x Fall damage, Lava)", the top `max`.
function C.StupidDeathLines(from, upTo, max)
	local lines = {}
	for i, p in ipairs(C.StupidDeaths(from, upTo)) do
		if i > (max or 5) then
			break
		end
		lines[#lines + 1] = ("%d. %s%s: %d (%s)"):format(i, LT.Window.ClassColorCode(p.classFile) .. (p.name or "?") .. "|r",
			C.Mark(p.partial), p.count, C.CauseList(p.causes))
	end
	return lines
end

-- This week's (Monday on) or last week's range.
function C.WeekRange(last)
	local monday = C.Monday(0)
	local y, mo, d = monday:match("(%d+)-(%d+)-(%d+)")
	local start = time({ year = tonumber(y), month = tonumber(mo), day = tonumber(d), hour = 0 })
	if last then
		local ly, lmo, ld = C.Monday(1):match("(%d+)-(%d+)-(%d+)")
		return time({ year = tonumber(ly), month = tonumber(lmo), day = tonumber(ld), hour = 0 }), start
	end
	return start, time() + 1
end
