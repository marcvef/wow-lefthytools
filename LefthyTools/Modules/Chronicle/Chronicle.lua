local _, ns = ...
local LT = ns.LT
local L = ns.L

-- Chronicle: a journal per character, recorded automatically: level-ups (with how long each
-- took), deaths (where, and what killed you), zones discovered, first dungeon visits, bosses and
-- rare elites killed, notable loot, new mounts, pets, toys and achievements, and milestones
-- (quests, gold, professions). Plus statistics (time, distance on foot/riding/swimming/flying,
-- kills, gold, loot, ...) for all my characters and for the current session, and a feed of what
-- Battle.net friends with LefthyTools did. Highlights go to those friends through Beacon (Live.lua,
-- and the synced journals: Sync.lua).
--
-- Data: LefthyToolsChronicleDB (account-wide, so every character's chronicle can be browsed)
--   chars["<first name>-"] (or the full name's, see OnEnable; no realm: Realms below) = { name (the key's), full (the name
--     the game shows: with the surname), guid, realm (GetRealmName's when last played, "" since the game names none;
--     nothing reads it), oldRealm (the realm its key had before: only for older builds' keys, Sync.lua's WireKey),
--     classFile, race, level, first, events, stats, zoneTime, killers, levelTimes,
--     seen = { zones, dungeons, bosses, rares }, professions, session, ... }
--   friends = { { t, name, classFile, acct, k, ... }, ... } the friends' feed, newest last
--
-- Cost: event handlers only count or note things. A 1-second tick does the rest: time played,
-- time per zone, distance (one UnitPosition call), the rare-kill check on your target, sharing,
-- and redrawing the Chronicle window if it's open and something changed. Nothing else runs.

local TICK = 1
local EVENTS_MAX = 1000      -- per character; the oldest go first
local FOE_MEMORY = 15        -- seconds: whom you last fought counts as your killer this long
local TELEPORT = 150         -- yards within one tick: a portal, hearthstone or teleport, not travel
local BOSS_DEDUPE = 30       -- ENCOUNTER_END and BOSS_KILL report the same kill
local DEATH_REPEAT = 10      -- PLAYER_DEAD again this soon (or while still dead) is the same death
local QUEST_MILESTONES = { 10, 25, 50, 100, 250, 500, 750, 1000, 1500, 2000, 2500, 3000, 4000, 5000 }
local GOLD_MILESTONES = { 1, 10, 50, 100, 250, 500, 1000, 2500, 5000, 10000 }
local PROFESSION_MILESTONES = { 75, 150, 225, 300 }
local COPPER_PER_GOLD = 10000
local DAILY_DAYS = 60        -- days of per-day counters kept (the graphs show 14)
local SAMPLE_STEP, SAMPLE_MAX = 60, 240 -- the session curve: a point a minute, at most 240
local SESSION_GAP = 300 -- switched on after this long without a tick: a new session
local issecret = LT.IsSecret

local STAT_KEYS = {
	"played", "sessions", "levels", "quests", "foreverQuests", "questXP", "xp", "kills", "rares", "bosses",
	"dungeonRuns", "deaths", "moneyIn", "moneyOut", "maxMoney", "loot2", "loot3", "loot4", "jumps",
	"walked", "ridden", "swum", "flown", "flights", "mounts", "pets", "toys", "achievements", "longestSession",
	"afk", "afkTimes", "longestAfk", -- the Martin tracker
}
-- Counters that are a record, not a count: two characters (C.Totals) or two records of one (MergeChar)
-- give the best of them, not the sum.
local BEST = { maxMoney = true, longestSession = true, longestAfk = true }

local M = LT:NewModule("chronicle", {
	title = "Chronicle",
	description = L["A journal for each character, kept automatically: level-ups, deaths, dungeons, bosses, rares, loot, mounts and milestones, statistics, and what your friends did."],
	defaults = {
		share = true,
		shareAlts = true,     -- Sync.lua: friends see all my characters, not only the one I play
		relay = true,         -- Sync.lua: pass on friends' journals to other friends
		shareRecipes = true,  -- Recipes.lua: friends see my professions and recipes (also needs share)
		craftTooltip = true,  -- CraftedBy.lua: who can craft an item, in its tooltip
		mailNames = true,     -- MailNames.lua: complete the mail recipient from Chronicle's characters
		catchUp = true,       -- Recap.lua: "while you were away" after logging in
		weeklyRecap = true,   -- Recap.lua: last week's leaderboard in chat, once a week
		friendsChat = true,
		minimapButton = true,
		minimapAngle = 210, -- degrees, 0 = right, counter-clockwise: the lower left
	},
})

local C = { module = M }
ns.Chronicle = C

local store, char, charKey
local lastTick, sinceTick = 0, 0
local afkStreak -- seconds AFK in a row, nil while not AFK
local lastFoe, lastFoeAt
local lastXP, lastXPMax, lastLevel
local lastMoney
local lastPos = {}
local onTaxi = false
local zone
local zoneDirty, professionsDirty = true, true
local lastBossName, lastBossAt
C.ticks = 0 -- for tests: the driver ticks once a second

---------------------------------------------------------------------------
-- Records
---------------------------------------------------------------------------

local function NewChar()
	local c = { events = {}, stats = {}, zoneTime = {}, killers = {}, levelTimes = {}, levelCounts = {}, professions = {},
		seen = { zones = {}, dungeons = {}, bosses = {}, rares = {} }, days = {}, daily = {}, first = time() }
	return c
end

local function Fill(c)
	for _, key in ipairs({ "events", "stats", "zoneTime", "killers", "levelTimes", "levelCounts", "professions", "seen",
		"days", "daily" }) do
		c[key] = type(c[key]) == "table" and c[key] or {}
	end
	for _, key in ipairs({ "zones", "dungeons", "bosses", "rares" }) do
		c.seen[key] = type(c.seen[key]) == "table" and c.seen[key] or {}
	end
	for _, key in ipairs(STAT_KEYS) do
		c.stats[key] = type(c.stats[key]) == "number" and c.stats[key] or 0
	end
	c.first = c.first or time()
end

-- An entry in this character's timeline. Entries friends may see (Sync.lua's C.Shareable) get a
-- number and a stamp, so friends' clients can tell what they still lack.
local function Record(kind, fields)
	fields.t, fields.k = time(), kind
	local events = char.events
	events[#events + 1] = fields
	if #events > EVENTS_MAX then
		table.remove(events, 1)
	end
	if C.Stamp then
		C.Stamp(char, fields)
	end
	C.dirty, C.eventsDirty = true, true
	return fields
end

-- A highlight for friends (Live.lua sends it on the tick, through Beacon).
local function Share(kind, a, b)
	C.Share(kind, a, b)
end

-- Noon of the day `back` days before today (negative: ahead), by the calendar: stepping back
-- 86400 s at a time skips or repeats a day around a daylight saving change.
function C.DayAgo(back)
	local t = date("*t")
	return time({ year = t.year, month = t.month, day = t.day - back, hour = 12 })
end

-- Per day (for the graphs, and for friends: Sync.lua): daily["YYYY-MM-DD"] = { played, xp, quests,
-- kills, deaths, levels, afk, bosses, rares, runs, jumps, dist (yards), level and gold (whole gold
-- held, both at the day's last tick) }. Counter -> its key in the day.
local DAILY = { played = "played", xp = "xp", quests = "quests", kills = "kills", deaths = "deaths", levels = "levels",
	afk = "afk", bosses = "bosses", rares = "rares", dungeonRuns = "runs", jumps = "jumps" }

local function Today()
	local day = date("%Y-%m-%d")
	local bucket = char.daily[day]
	if not bucket then
		bucket = { played = 0, xp = 0, quests = 0, kills = 0, deaths = 0, levels = 0, afk = 0 }
		char.daily[day] = bucket
		char.days[day] = true -- a day played (also when a session runs past midnight)
	end
	return bucket
end

local function Add(stat, amount)
	amount = amount or 1
	char.stats[stat] = char.stats[stat] + amount
	local key = DAILY[stat]
	if key then
		local bucket = Today()
		bucket[key] = (bucket[key] or 0) + amount -- older buckets lack newer fields
	end
	C.dirty = true
end

-- Keeps the last DAILY_DAYS days.
local function PruneDaily()
	local oldest = date("%Y-%m-%d", C.DayAgo(DAILY_DAYS))
	for day in pairs(char.daily) do
		if day < oldest then -- ISO dates sort as text
			char.daily[day] = nil
		end
	end
end

-- This session as a curve for the graphs: { played, xp, money } every `step` seconds of play
-- (60 s; when it gets long, every other point goes and the step doubles, so it stays small).
local function SampleSession()
	local s = char.session
	if not s then
		return
	end
	s.series = s.series or {}
	s.step = s.step or SAMPLE_STEP
	local played = char.stats.played - s.stats.played
	local lastPoint = s.series[#s.series]
	if lastPoint and played - lastPoint.played < s.step then
		return
	end
	s.series[#s.series + 1] = { played = played, xp = char.stats.xp - s.stats.xp, money = GetMoney() - (s.money or 0) }
	if #s.series > SAMPLE_MAX then
		local kept = {}
		for i = 1, #s.series, 2 do
			kept[#kept + 1] = s.series[i]
		end
		s.series, s.step = kept, s.step * 2
	end
end

local function ZoneAndSubzone()
	local area, sub = GetRealZoneText() or "", GetSubZoneText() or ""
	return area, (sub ~= "" and sub ~= area) and sub or nil
end

local function Milestone(list, before, after)
	local hit
	for _, value in ipairs(list) do
		if before < value and after >= value then
			hit = value
		end
	end
	return hit
end

---------------------------------------------------------------------------
-- Session: since the last real login (a /reload continues it)
---------------------------------------------------------------------------

local function StartSession()
	local snapshot = {}
	for _, key in ipairs(STAT_KEYS) do
		snapshot[key] = char.stats[key]
	end
	char.session = { start = time(), stats = snapshot, money = GetMoney() }
	Add("sessions")
	char.days[date("%Y-%m-%d")] = true
end

-- { played, xp, levels, quests, kills, deaths, money, distance } gained this session.
function C.Session(c)
	c = c or char
	local s, now = c and c.session, c and c.stats
	if not s then
		return nil
	end
	local function diff(key) return (now[key] or 0) - (s.stats[key] or 0) end
	return {
		played = diff("played"), xp = diff("xp"), levels = diff("levels"), quests = diff("quests"),
		kills = diff("kills"), deaths = diff("deaths"), money = (c == char and GetMoney() or s.money) - (s.money or 0),
		distance = diff("walked") + diff("ridden") + diff("swum") + diff("flown"), afk = diff("afk"),
	}
end

-- The level before `level`, for the level-up window: { took (seconds played), kills, quests,
-- fastest (the quickest level so far, of at least three timed ones) }, or nil if not recorded.
function C.LevelReport(level)
	if not (M.enabled and char) then
		return nil
	end
	local took = char.levelTimes[level - 1]
	if not took then
		return nil
	end
	local counts = char.levelCounts[level - 1] or {}
	local timed = 0
	for _ in pairs(char.levelTimes) do
		timed = timed + 1
	end
	return { took = took, kills = counts.kills, quests = counts.quests,
		fastest = timed >= 3 and took <= (char.fastestLevel or took) }
end

---------------------------------------------------------------------------
-- Events (record only; the tick does anything that shows or sends)
---------------------------------------------------------------------------

local handlers = {}

local sessionJustStarted = false -- OnEnable started one; the login's PLAYER_ENTERING_WORLD follows

function handlers.PLAYER_ENTERING_WORLD(isInitialLogin)
	if (isInitialLogin and not sessionJustStarted) or not char.session then
		StartSession()
	end
	sessionJustStarted = false
	zoneDirty = true
end

handlers.ZONE_CHANGED_NEW_AREA = function() zoneDirty = true end
handlers.SKILL_LINES_CHANGED = function() professionsDirty = true end

function handlers.PLAYER_LEVEL_UP(level)
	local took = char.levelStart and (char.stats.played - char.levelStart) or nil
	if took then
		char.levelTimes[level - 1] = took
		if not char.fastestLevel or took < char.fastestLevel then
			char.fastestLevel = took
		end
	end
	-- Kills and quests during the level that just ended (the level-up window shows them).
	local s, from = char.stats, char.levelFrom
	if from then
		char.levelCounts[level - 1] = { kills = s.kills - (from.kills or 0), quests = s.quests - (from.quests or 0) }
	end
	char.levelFrom = { kills = s.kills, quests = s.quests }
	char.levelStart = char.stats.played
	char.level = level
	Add("levels")
	Record("level", { level = level, zone = ZoneAndSubzone(), took = took })
end

-- The game can fire PLAYER_DEAD more than once for one death (seen up to five seconds apart, in
-- journals here and friends'): a death counts once. The next one counts once the tick has seen you
-- alive again, DEATH_REPEAT after it at the earliest.
local deadSince -- GetTime() of the death counted; nil once alive again
C.DEATH_REPEAT = DEATH_REPEAT -- (the pages show deaths saved twice before this once: Window.lua, Characters.lua)

local function Dead()
	local dead = UnitIsDeadOrGhost("player")
	return not issecret(dead) and dead == true
end

function handlers.PLAYER_DEAD()
	if deadSince then
		return
	end
	local now = GetTime()
	deadSince = now
	local foe = lastFoeAt and now - lastFoeAt <= FOE_MEMORY and lastFoe or nil
	Add("deaths")
	-- Your own doing (Mishaps.lua): the cause goes in the foe's place, as text friends' builds show.
	local cause = C.DeathCause and C.DeathCause(now)
	if cause then
		foe = C.CauseWire(cause)
	elseif foe then
		char.killers[foe] = (char.killers[foe] or 0) + 1
	end
	local area, sub = ZoneAndSubzone()
	Record("death", { zone = area, sub = sub, foe = foe, cause = cause, level = UnitLevel("player") })
	lastFoe, lastFoeAt = nil, nil
end

function handlers.QUEST_TURNED_IN(questID, xpReward)
	local before = char.stats.quests
	Add("quests")
	if ns.IsForeverQuest and ns.IsForeverQuest(questID) then
		Add("foreverQuests")
	end
	if type(xpReward) == "number" and not issecret(xpReward) then
		Add("questXP", xpReward)
	end
	local hit = Milestone(QUEST_MILESTONES, before, char.stats.quests)
	if hit then
		Record("quests", { count = hit })
		Share("quests", hit)
	end
	-- Every quest goes to friends' feeds (not their chat): what you're up to.
	local title = C_QuestLog.GetTitleForQuestID(questID)
	if type(title) == "string" and not issecret(title) then
		Share("quest", title)
	end
end

function handlers.PLAYER_XP_UPDATE()
	local xp, xpMax, level = UnitXP("player"), UnitXPMax("player"), UnitLevel("player")
	if issecret(xp) or issecret(xpMax) then
		return
	end
	if lastXP then
		local gained = level == lastLevel and xp - lastXP or (lastXPMax - lastXP) + xp
		if gained > 0 then
			Add("xp", gained)
		end
	end
	lastXP, lastXPMax, lastLevel = xp, xpMax, level
end

local function RecordRare(guid, name)
	if char.seen.rares[guid] then
		return
	end
	char.seen.rares[guid] = true -- this spawn, not the name: rares respawn
	Add("rares")
	local area = ZoneAndSubzone()
	Record("rare", { name = name, zone = area })
	Share("rare", name, area)
end

-- Rares, and world bosses outdoors: inside dungeons and raids "worldboss" is how Classic marks
-- their bosses (counted as bosses instead).
local function IsRareTarget()
	local class = UnitClassification("target")
	if issecret(class) or UnitIsPlayer("target") then
		return false
	end
	if class == "worldboss" then
		local inInstance, instanceType = IsInInstance()
		return not (inInstance and (instanceType == "party" or instanceType == "raid"))
	end
	return class == "rare" or class == "rareelite"
end

function handlers.PARTY_KILL(attackerGUID, targetGUID)
	if issecret(attackerGUID) or issecret(targetGUID) or attackerGUID ~= UnitGUID("player") then
		return
	end
	Add("kills")
	local targetNow = UnitGUID("target")
	if not issecret(targetNow) and targetGUID == targetNow and IsRareTarget() then -- (a secret can't be compared)
		local name = UnitName("target")
		if not issecret(name) then
			RecordRare(targetGUID, name)
		end
	end
end

local function RecordBoss(name)
	if type(name) ~= "string" or issecret(name) then
		return
	end
	local now = GetTime()
	if lastBossName == name and now - lastBossAt < BOSS_DEDUPE then
		return
	end
	lastBossName, lastBossAt = name, now
	Add("bosses")
	if not char.seen.bosses[name] then
		char.seen.bosses[name] = true
		local instance = IsInInstance() and GetInstanceInfo() or nil
		Record("boss", { name = name, instance = instance })
		Share("boss", name, instance)
	end
end

function handlers.ENCOUNTER_END(_, name, _, _, success)
	if success == 1 or success == true then
		RecordBoss(name)
	end
end

function handlers.BOSS_KILL(_, name)
	RecordBoss(name)
end

local function GoldMilestones(before, after)
	local hit = Milestone(GOLD_MILESTONES, before / COPPER_PER_GOLD, after / COPPER_PER_GOLD)
	if hit then
		Record("gold", { gold = hit })
		Share("gold", hit)
	end
end

function handlers.PLAYER_MONEY()
	local money = GetMoney()
	if lastMoney then
		local delta = money - lastMoney
		if delta > 0 then
			Add("moneyIn", delta)
		elseif delta < 0 then
			Add("moneyOut", -delta)
		end
	end
	if money > char.stats.maxMoney then
		local before = char.stats.maxMoney
		char.stats.maxMoney = money
		GoldMilestones(before, money)
	end
	lastMoney = money
end

-- Only my own loot counts ("You receive loot: %s." and friends: LT.OwnLoot).
function handlers.CHAT_MSG_LOOT(text)
	local link, itemID, count, quality = LT.OwnLoot(text)
	if not link then
		return
	end
	if quality and quality >= 2 then
		Add("loot" .. math.min(quality, 4), count)
	end
	if quality and quality >= 3 then
		local name = link:match("|h%[(.-)%]|h") or link
		local icon = itemID and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID)
		Record("loot", { link = link, name = name, quality = quality, icon = icon })
		if quality >= 4 then
			Share("loot", name, quality)
		end
	end
end

function handlers.NEW_MOUNT_ADDED(mountID)
	local name = C_MountJournal and C_MountJournal.GetMountInfoByID and C_MountJournal.GetMountInfoByID(mountID)
	Add("mounts")
	if name then
		Record("mount", { name = name })
		Share("mount", name)
	end
end

function handlers.NEW_PET_ADDED(petGUID)
	local name
	if C_PetJournal and C_PetJournal.GetPetInfoByPetID then
		name = select(8, C_PetJournal.GetPetInfoByPetID(petGUID))
	end
	Add("pets")
	if name then
		Record("pet", { name = name })
	end
end

function handlers.NEW_TOY_ADDED(itemID)
	local name = C_ToyBox and C_ToyBox.GetToyInfo and select(2, C_ToyBox.GetToyInfo(itemID))
	Add("toys")
	if name then
		Record("toy", { name = name })
	end
end

function handlers.ACHIEVEMENT_EARNED(achievementID, alreadyEarned)
	if alreadyEarned then
		return
	end
	local _, name, _, _, _, _, _, _, _, icon = GetAchievementInfo(achievementID)
	Add("achievements")
	if name then
		Record("achievement", { name = name, icon = icon })
		Share("achievement", name)
	end
end

function handlers.TIME_PLAYED_MSG(total)
	if type(total) == "number" and not issecret(total) then
		char.playedTotal, char.playedTotalAt = total, time() -- what /played said
	end
end

-- Jumps: a post-hook on the jump binding's function (it runs after the jump, untouched).
local jumpHooked = false
local function OnJump()
	if M.enabled and char and not (IsSwimming and IsSwimming()) and not (IsFlying and IsFlying()) then
		Add("jumps")
	end
end

---------------------------------------------------------------------------
-- The 1-second tick
---------------------------------------------------------------------------

local function CheckZone()
	zoneDirty = false
	zone = GetRealZoneText()
	local inInstance, instanceType = IsInInstance()
	-- (Inside a dungeon, raid or battleground the "zone" is the instance: a first visit, not a zone.)
	if zone and zone ~= "" and not inInstance and not char.seen.zones[zone] then
		char.seen.zones[zone] = true
		Record("zone", { zone = zone })
		Share("zone", zone) -- friends' feeds only
	end
	if inInstance and (instanceType == "party" or instanceType == "raid") then
		local name = GetInstanceInfo()
		-- (kept in the record: a /reload or a disconnect inside isn't another run)
		if name and name ~= char.instance then
			char.instance = name
			Add("dungeonRuns")
			if not char.seen.dungeons[name] then
				char.seen.dungeons[name] = true
				Record("dungeon", { name = name })
				Share("dungeon", name)
			end
		end
	elseif not inInstance then
		char.instance = nil
	end
end

local function CheckProfessions()
	professionsDirty = false
	if C.RecipesDirty then
		C.RecipesDirty() -- Recipes.lua: my skills and recipes are looked at
	end
	if not GetProfessions then
		return
	end
	local firstScan = not char.professionsScanned
	char.professionsScanned = true
	for _, index in pairs({ GetProfessions() }) do
		local name, icon, level = GetProfessionInfo(index)
		if name and type(level) == "number" then
			local before = char.professions[name]
			char.professions[name] = level
			if not firstScan then
				if not before then
					Record("profession", { name = name, icon = icon })
				else
					local hit = Milestone(PROFESSION_MILESTONES, before, level)
					if hit then
						Record("profession", { name = name, icon = icon, level = hit })
						Share("profession", name, hit)
					end
				end
			end
		end
	end
end

local function TrackTravel()
	local north, west, _, continent = UnitPosition("player")
	if not north or issecret(north) then
		lastPos.continent = nil
		return
	end
	local taxi = UnitOnTaxi("player")
	if taxi and not onTaxi then
		Add("flights")
	end
	onTaxi = taxi
	if lastPos.continent == continent then
		local dn, dw = north - lastPos.north, west - lastPos.west
		local d = math.sqrt(dn * dn + dw * dw)
		if d > 0.5 and d < TELEPORT then
			local kind = taxi and "flown" or (IsSwimming() and "swum") or (IsMounted() and "ridden") or "walked"
			char.stats[kind] = char.stats[kind] + d
			local today = Today()
			today.dist = (today.dist or 0) + d
		end
	end
	lastPos.continent, lastPos.north, lastPos.west = continent, north, west
end

local function TrackTarget(now)
	if not UnitExists("target") then
		return
	end
	if UnitAffectingCombat("player") and UnitCanAttack("player", "target") then
		local name = UnitName("target")
		if type(name) == "string" and not issecret(name) then
			lastFoe, lastFoeAt = name, now
		end
	end
	-- A rare you were fighting dies while you have it targeted (and it isn't someone else's tap).
	if IsRareTarget() and UnitIsDead("target") and not UnitIsTapDenied("target") then
		local guid, name = UnitGUID("target"), UnitName("target")
		if guid and not issecret(guid) and not issecret(name) then
			RecordRare(guid, name)
		end
	end
end

local function Tick(now, elapsed)
	C.ticks = C.ticks + 1
	local stats = char.stats
	stats.played = stats.played + elapsed
	local today = Today()
	today.played = today.played + elapsed
	-- Where the day ends: level and gold (for friends' graphs too).
	local level = UnitLevel("player")
	if type(level) == "number" and not issecret(level) then
		today.level = level
	end
	today.gold = math.floor(GetMoney() / COPPER_PER_GOLD)
	SampleSession()
	if zoneDirty then
		CheckZone() -- first: a loading screen's time goes to the zone you arrived in
	end
	if zone then
		char.zoneTime[zone] = (char.zoneTime[zone] or 0) + elapsed
	end
	if char.session then
		char.session.last = time()
		stats.longestSession = math.max(stats.longestSession, char.session.last - char.session.start)
	end
	-- The Martin tracker: time spent AFK, how often, the longest stretch.
	local afk = UnitIsAFK("player")
	if not issecret(afk) and afk == true then
		if not afkStreak then
			afkStreak = 0
			stats.afkTimes = stats.afkTimes + 1
		end
		afkStreak = afkStreak + elapsed
		Add("afk", elapsed) -- (per day too, for the graphs)
		stats.longestAfk = math.max(stats.longestAfk, afkStreak)
	else
		afkStreak = nil
	end
	if professionsDirty then
		CheckProfessions()
	end
	if deadSince and now - deadSince >= DEATH_REPEAT and not Dead() then
		deadSince = nil -- (alive again: the next death counts)
	end
	TrackTravel()
	TrackTarget(now)
	if C.MishapsTick then
		LT.Guard("C.MishapsTick", C.MishapsTick, now) -- Mishaps.lua: falling, breath
	end
	-- The other files' hooks go through LT.Guard: one that fails doesn't stop the tick, and rests a
	-- while instead of failing every second.
	LT.Guard("C.ShareDays", C.ShareDays, now) -- Live.lua: my days for friends' graphs (older builds')
	LT.Guard("C.SyncTick", C.SyncTick, now) -- Sync.lua: my journal for friends, theirs from whoever is online
	LT.Guard("C.RecipesTick", C.RecipesTick, now) -- Recipes.lua: my recipes scanned, friends' passed on
	store.lastSeenAt = time()
	LT.Guard("C.ShareHighlights", C.ShareHighlights, now) -- Live.lua: this tick's highlights to friends
	-- Window.lua: redraws only while open, and only the page whose data changed (marked until a
	-- redraw works).
	if LT.Guard("C.OnTick", C.OnTick, now, C.dirty, C.eventsDirty, C.feedDirty) or not C.OnTick then
		C.dirty, C.eventsDirty, C.feedDirty = false, false, false
	end
end

local driver = CreateFrame("Frame")
driver:Hide()
driver:SetScript("OnUpdate", function(_, elapsed)
	sinceTick = sinceTick + elapsed
	if sinceTick >= TICK then
		local now = GetTime()
		local since = now - lastTick
		lastTick, sinceTick = now, 0 -- first: an error in the tick must not make it run every frame
		Tick(now, since)
	end
end)

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, ...)
	if char and handlers[event] then
		handlers[event](...)
	end
end)

---------------------------------------------------------------------------
-- Realms: none in a key (Core's LT.REALM, LT.NoRealm)
---------------------------------------------------------------------------

-- In WoW: Forever the realm doesn't matter, and since about 2026-11-20 the game names none
-- (GetRealmName() is ""). So a character played since then got a second record: "Anna-" beside
-- "Anna-CAMWOW EU1 Realm 2 PvE", the same GUID, its days and highlights split between them. No key
-- holds a realm now: a record saved under one is merged into the realm-less key (MergeRealms, when
-- Chronicle starts; a second start finds nothing to merge). Friends' journals: Sync.lua's MergeBook.
--
-- Builds before this one numbered the highlights of such a realm-less record from 1 again (a new
-- record), while friends knew its realm record's numbers (Sync.lua: a friend keeps highlights by
-- number). Those go on as they were; the realm-less record's are kept NUMBERS_APART higher, here and
-- in friends' books, so the two never take each other's place.
local NUMBERS_APART = 1000000
C.NUMBERS_APART = NUMBERS_APART

-- Two records of one character? The same GUID (both known), else the same full name (both with a
-- surname); nothing saying otherwise: the same (their keys' names are).
local function SameChar(a, b)
	if a.guid and b.guid then
		return a.guid == b.guid
	end
	local HasSurname = LT.Names.HasSurname
	if HasSurname(a.full) and HasSurname(b.full) then
		return a.full == b.full
	end
	return true
end
C.SameChar = SameChar

-- The first time this build starts: the highlights of a realm-less record (an older build's, since
-- the game stopped naming the realm) move NUMBERS_APART up, and so does its count.
local function MoveNumbersApart(c)
	for _, e in ipairs(type(c.events) == "table" and c.events or {}) do
		if type(e) == "table" and type(e.n) == "number" and e.n < NUMBERS_APART then
			e.n = e.n + NUMBERS_APART
		end
	end
	c.sync = type(c.sync) == "table" and c.sync or {}
	local seq = tonumber(c.sync.seq) or 0
	c.sync.seq = seq < NUMBERS_APART and seq + NUMBERS_APART or seq
end

-- Fields MergeChar sets itself (everything else into doesn't have comes from from).
local MERGED = { stats = true, zoneTime = true, killers = true, seen = true, professions = true, days = true, daily = true,
	levelTimes = true, levelCounts = true, levelStart = true, levelFrom = true, session = true, events = true, sync = true,
	trade = true, tradeU = true, recipes = true, tradeScan = true, tradeDirty = true }

-- One character's two records in one: from (saved under its realm: the older) into into (the
-- realm-less key's), the way C.Totals adds up characters. Counters added up (records the best of
-- them), time per zone and deadly foes added up, zones, dungeons, bosses, rares and days played
-- joined; a day both have: the more complete one (more time played), never both added up. Time per
-- level and the fastest level joined; into's level start and session counters move up by from's
-- (they counted from into's 0). The timelines in one, oldest first, the newest EVENTS_MAX; their
-- numbers as they were (MoveNumbersApart kept them apart). Professions and recipes: the record scanned last.
local function MergeChar(into, from)
	Fill(into)
	Fill(from)
	local before = {}
	for _, key in ipairs(STAT_KEYS) do
		local a, b = into.stats[key], from.stats[key]
		before[key] = b
		into.stats[key] = BEST[key] and math.max(a, b) or a + b
	end
	for _, field in ipairs({ "zoneTime", "killers" }) do
		for name, n in pairs(from[field]) do
			if type(n) == "number" then
				into[field][name] = (tonumber(into[field][name]) or 0) + n
			end
		end
	end
	for kind, list in pairs(from.seen) do
		into.seen[kind] = type(into.seen[kind]) == "table" and into.seen[kind] or {}
		for name in pairs(type(list) == "table" and list or {}) do
			into.seen[kind][name] = true
		end
	end
	for name, level in pairs(from.professions) do
		if type(level) == "number" and level > (tonumber(into.professions[name]) or 0) then
			into.professions[name] = level
		end
	end
	for day in pairs(from.days) do
		into.days[day] = true
	end
	for day, b in pairs(from.daily) do
		local had = into.daily[day]
		if type(b) == "table" and (type(had) ~= "table" or (tonumber(b.played) or 0) > (tonumber(had.played) or 0)) then
			into.daily[day] = b
		end
	end
	for _, field in ipairs({ "levelTimes", "levelCounts" }) do
		for level, v in pairs(from[field]) do
			if into[field][level] == nil then
				into[field][level] = v
			end
		end
	end
	if from.fastestLevel and from.fastestLevel < (into.fastestLevel or math.huge) then
		into.fastestLevel = from.fastestLevel
	end
	if type(into.levelStart) == "number" then
		into.levelStart = into.levelStart + before.played
	end
	if type(into.levelFrom) == "table" then
		into.levelFrom = { kills = (tonumber(into.levelFrom.kills) or 0) + before.kills,
			quests = (tonumber(into.levelFrom.quests) or 0) + before.quests }
	end
	local s = into.session
	if type(s) == "table" and type(s.stats) == "table" then
		for _, key in ipairs(STAT_KEYS) do
			if not BEST[key] and type(s.stats[key]) == "number" then
				s.stats[key] = s.stats[key] + before[key]
			end
		end
	elseif type(from.session) == "table" then
		into.session = from.session
	end
	if (tonumber(from.playedTotalAt) or 0) > (tonumber(into.playedTotalAt) or 0) then
		into.playedTotal, into.playedTotalAt = from.playedTotal, from.playedTotalAt
	end
	into.first = math.min(into.first, from.first)
	if type(from.level) == "number" and from.level > (tonumber(into.level) or 0) then
		into.level = from.level
	end
	if not LT.Names.HasSurname(into.full) and from.full then
		into.full = from.full
	end
	-- (the newest EVENTS_MAX, oldest first; the same second: from's first)
	local list = {}
	for i, e in ipairs(from.events) do
		list[#list + 1] = { e, i }
	end
	for i, e in ipairs(into.events) do
		list[#list + 1] = { e, #from.events + i }
	end
	table.sort(list, function(x, y)
		local tx, ty = tonumber(x[1].t) or 0, tonumber(y[1].t) or 0
		return tx < ty or (tx == ty and x[2] < y[2])
	end)
	local events = {}
	for i = math.max(1, #list - EVENTS_MAX + 1), #list do
		events[#events + 1] = list[i][1]
	end
	into.events = events
	local function Seq(c) return type(c.sync) == "table" and tonumber(c.sync.seq) or 0 end
	into.sync = { seq = math.max(Seq(into), Seq(from)) } -- (stamped anew: Sync.lua, C.realmFix)
	if from.trade and (not into.trade or (tonumber(from.tradeScan) or 0) > (tonumber(into.tradeScan) or 0)) then
		into.trade, into.tradeU, into.recipes, into.tradeScan, into.tradeDirty = from.trade, from.tradeU, from.recipes, from.tradeScan,
			from.tradeDirty
	end
	for field, v in pairs(from) do
		if into[field] == nil and not MERGED[field] then
			into[field] = v -- (guid, classFile, race, oldRealm, ...)
		end
	end
end

-- Where a record saved under a realm goes: the realm-less record with its GUID; else its realm-less
-- key, unless another character has it (then the full name's, the way OnEnable keys two characters
-- with one first name); nil: nothing tells it apart, it stays.
local function Target(chars, bare, from)
	local here = chars[bare]
	if from.guid then
		if type(here) == "table" and here.guid == from.guid then
			return bare
		end
		local found
		for key, c in pairs(chars) do
			if type(c) == "table" and c.guid == from.guid and LT.NoRealm(key) == key and (not found or key < found) then
				found = key
			end
		end
		if found then
			return found
		end
	end
	if type(here) ~= "table" or SameChar(here, from) then
		return bare
	end
	local full = LT.Names.HasSurname(from.full) and (from.full .. "-")
	local there = full and full ~= bare and chars[full]
	if full and full ~= bare and (type(there) ~= "table" or SameChar(there, from)) then
		return full
	end
end

-- Every record of mine saved under a realm, merged into its realm-less key. Returns whether one was.
local function MergeRealms(chars)
	local keys = {}
	for key, c in pairs(chars) do
		local bare = type(key) == "string" and LT.NoRealm(key)
		if bare and bare ~= key and bare ~= "-" and type(c) == "table" then
			keys[#keys + 1] = key
		end
	end
	table.sort(keys) -- (the same result whatever order pairs gives)
	local merged = false
	for _, key in ipairs(keys) do
		local from, bare = chars[key], LT.NoRealm(key)
		local target = Target(chars, bare, from)
		if target then
			merged = true
			from.oldRealm = from.oldRealm or key:sub(#bare + 1)
			local into = chars[target]
			if type(into) == "table" then
				MergeChar(into, from)
			else
				into = from
			end
			into.name, into.realm = target:sub(1, -2), LT.REALM
			chars[target], chars[key] = into, nil
		end
	end
	return merged
end
C.MergeRealms = MergeRealms

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

local EVENTS = {
	"PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "SKILL_LINES_CHANGED", "PLAYER_LEVEL_UP", "PLAYER_DEAD",
	"QUEST_TURNED_IN", "PLAYER_XP_UPDATE", "PARTY_KILL", "ENCOUNTER_END", "BOSS_KILL", "PLAYER_MONEY",
	"CHAT_MSG_LOOT", "NEW_MOUNT_ADDED", "NEW_PET_ADDED", "NEW_TOY_ADDED", "ACHIEVEMENT_EARNED", "TIME_PLAYED_MSG",
}

-- MinimapButton.lua's, looked up when it runs: after an update that added that file, a /reload
-- doesn't load it (only a restart does), and C_Timer.After must never get nil.
local function UpdateMinimapButton()
	if C.UpdateMinimapButton then
		C.UpdateMinimapButton()
	end
end

function M:OnEnable()
	LefthyToolsChronicleDB = type(LefthyToolsChronicleDB) == "table" and LefthyToolsChronicleDB or {}
	store = LefthyToolsChronicleDB
	store.chars = type(store.chars) == "table" and store.chars or {}
	store.friends = type(store.friends) == "table" and store.friends or {}
	store.friendStats = type(store.friendStats) == "table" and store.friendStats or {}
	C.LiveEnable() -- Live.lua: friends' days kept, Beacon's news listened to
	-- No realm in a key (Realms, above): the first time this build starts, realm-less records' highlights
	-- move apart; then records saved under a realm are merged into the realm-less keys. When either
	-- happened, Sync.lua and Recipes.lua stamp all of mine anew and ask friends for everything again
	-- (C.realmFix: builds before this one dropped every realm-less record they were sent).
	local firstRealmless = (tonumber(store.realmless) or 0) < 1
	if firstRealmless then
		for key, c in pairs(store.chars) do
			if type(key) == "string" and type(c) == "table" and LT.NoRealm(key) == key then
				MoveNumbersApart(c)
			end
		end
	end
	C.realmFix = MergeRealms(store.chars) or firstRealmless
	store.realmless = 1
	-- The character's names: UnitName gives the first name and, in WoW: Forever, the surname as its
	-- second return; the game (and Battle.net) shows them together. Its record keeps the first name's
	-- key, the one friends' builds know it by, unless that's another character of mine with the same
	-- first name (its GUID or full name says so): then this one goes by its full name. Never a realm,
	-- whatever GetRealmName says (LT.REALM).
	local full, name, surname = LT.Names.Mine() -- (surname nil: none, or the game keeps it secret)
	local guid = UnitGUID("player")
	guid = type(guid) == "string" and not issecret(guid) and guid or nil
	local key, fullKey = name .. "-" .. LT.REALM, full .. "-" .. LT.REALM
	local other = store.chars[key]
	if store.chars[fullKey] or (other and ((guid and other.guid and other.guid ~= guid)
		or (surname and other.full and other.full ~= other.name and other.full ~= full))) then
		key, name = fullKey, full
	end
	charKey = key
	char = store.chars[charKey] or NewChar()
	store.chars[charKey] = char
	Fill(char)
	local _, classFile = UnitClass("player")
	-- (a surname known from before stays if UnitName doesn't say one this time: every character in
	-- WoW: Forever has one; this record's is how friends learn it)
	char.name, char.guid = name, guid or char.guid
	char.full = (surname or not (C.HasSurname and C.HasSurname(char.full))) and full or char.full
	-- (realm: what the game says, "" since it names none; nothing here reads it, no key holds it. WhyPoor's
	-- crafting margins compared it with GetRealmName.)
	local realm = LT.Value(GetRealmName)
	char.realm, char.classFile, char.race = type(realm) == "string" and realm or LT.REALM, classFile, UnitRace("player")
	local level = UnitLevel("player")
	if char.level and char.level ~= level then
		-- Levelled where Chronicle didn't see it (off, another PC): this level's start is unknown.
		char.levelStart, char.levelFrom = nil, nil
	end
	char.level = level
	lastMoney = GetMoney()
	char.stats.maxMoney = math.max(char.stats.maxMoney, lastMoney)
	lastXP, lastXPMax, lastLevel = nil, nil, nil
	handlers.PLAYER_XP_UPDATE() -- the starting point for counting experience
	zoneDirty, professionsDirty, lastPos.continent = true, true, nil
	local taxi = UnitOnTaxi("player")
	onTaxi = not issecret(taxi) and taxi == true -- (a /reload mid-flight isn't another flight)
	deadSince = Dead() and GetTime() or nil -- (nor a /reload while dead another death)
	sessionJustStarted = false
	-- A new character, or Chronicle switched on mid-game after being off: the session it knows
	-- ended long ago (a /reload or switching it off and on keeps it; those take seconds).
	local session = char.session
	-- (Sessions from before the stamp existed go by their start.)
	if not session or time() - (session.last or session.start or 0) > SESSION_GAP then
		StartSession()
		sessionJustStarted = true
	end
	PruneDaily()

	for _, event in ipairs(EVENTS) do
		pcall(events.RegisterEvent, events, event)
	end
	if not jumpHooked and type(JumpOrAscendStart) == "function" then
		jumpHooked = true
		hooksecurefunc("JumpOrAscendStart", OnJump)
	end
	lastTick, sinceTick = GetTime(), 0
	driver:Show()
	C_Timer.After(0, UpdateMinimapButton) -- MinimapButton.lua
	if C.MishapsEnable then
		C.MishapsEnable() -- Mishaps.lua
	end
	if C.SyncEnable then
		C.SyncEnable() -- Sync.lua
	end
	if C.RecipesEnable then
		C.RecipesEnable() -- Recipes.lua
	end
	C.realmFix = nil
end

function M:OnDisable()
	events:UnregisterAllEvents()
	driver:Hide()
	if C.MishapsDisable then
		C.MishapsDisable()
	end
	C.LiveDisable() -- (highlights not sent yet go)
	if C.SyncDisable then
		C.SyncDisable()
	end
	if C.RecipesDisable then
		C.RecipesDisable()
	end
	if C.window then
		C.window:Hide()
	end
	C_Timer.After(0, UpdateMinimapButton)
end

function M:OnSettingChanged()
	C_Timer.After(0, UpdateMinimapButton) -- the minimap button's checkbox
	if C.SyncSettingChanged then
		C.SyncSettingChanged() -- Sync.lua: sharing all characters or not
	end
	if C.RecipesSettingChanged then
		C.RecipesSettingChanged() -- Recipes.lua: the same, and sharing them at all
	end
end

---------------------------------------------------------------------------
-- For the window, the AFK screen and the commands
---------------------------------------------------------------------------

function C.Store()
	return store
end

-- Makes a record complete (records from older versions lack newer statistics).
C.Fill = Fill

function C.CurrentKey()
	return charKey
end

function C.Char()
	return char
end

-- All my characters as one record, the person behind them (the window's Timeline, Statistics and
-- Graphs). Counters added up (records like the longest session: the best of them), time per zone
-- and deadly foes added up, zones, dungeons and days played joined, each day's counters added up.
-- What only makes sense per character stays with them: current is the one I play (its session and
-- time per level), chars every character (the one I play first, then by time played). (BEST: above.)
function C.Totals()
	local t = { me = true, current = char, chars = {}, stats = {}, zoneTime = {}, killers = {},
		seen = { zones = {}, dungeons = {} }, days = {}, daily = {}, first = char.first }
	local stats = t.stats
	for _, key in ipairs(STAT_KEYS) do
		stats[key] = 0
	end
	for _, c in pairs(store.chars) do
		Fill(c)
		t.chars[#t.chars + 1] = c
		for _, key in ipairs(STAT_KEYS) do
			local v = c.stats[key]
			stats[key] = BEST[key] and math.max(stats[key], v) or stats[key] + v
		end
		for name, seconds in pairs(c.zoneTime) do
			t.zoneTime[name] = (t.zoneTime[name] or 0) + seconds
		end
		for name, times in pairs(c.killers) do
			t.killers[name] = (t.killers[name] or 0) + times
		end
		for _, kind in ipairs({ "zones", "dungeons" }) do
			for name in pairs(c.seen[kind]) do
				t.seen[kind][name] = true
			end
		end
		for day in pairs(c.days) do
			t.days[day] = true
		end
		for day, b in pairs(c.daily) do
			local sum = t.daily[day] or {}
			t.daily[day] = sum
			for key, v in pairs(b) do
				if type(v) == "number" and key ~= "level" and key ~= "gold" then -- (where the day ended: per character)
					sum[key] = (sum[key] or 0) + v
				end
			end
		end
		if c.fastestLevel and c.fastestLevel < (t.fastestLevel or math.huge) then
			t.fastestLevel = c.fastestLevel
		end
		t.first = math.min(t.first or c.first, c.first)
	end
	table.sort(t.chars, function(a, b)
		if (a == char) ~= (b == char) then
			return a == char
		end
		return a.stats.played > b.stats.played or (a.stats.played == b.stats.played and (a.name or "") < (b.name or ""))
	end)
	return t
end

-- How many entries a table has (zones seen, dungeons, ...).
function C.Count(t)
	local n = 0
	for _ in pairs(t or {}) do
		n = n + 1
	end
	return n
end

-- The key with the highest value, and that value (ties: alphabetically first, so it doesn't change
-- from one draw to the next): a favourite zone, a deadliest foe.
function C.Top(t)
	local best, most
	for key, value in pairs(t or {}) do
		if not most or value > most or (value == most and key < best) then
			best, most = key, value
		end
	end
	return best, most
end

-- An item name in its quality colour.
function C.QualityText(name, quality)
	local hex
	if quality and C_Item and C_Item.GetItemQualityColor then
		hex = select(4, C_Item.GetItemQualityColor(quality))
	end
	return hex and ("|c" .. hex .. name .. "|r") or name
end

-- "1h 12m", "3d 4h" (German "3T 4h": Tage), "45s"; english: for chat lines, which
-- stay English.
function C.Duration(seconds, english)
	seconds = math.floor((seconds or 0) + 0.5)
	if seconds < 60 then
		return seconds .. "s"
	elseif seconds < 3600 then
		return math.floor(seconds / 60) .. "m"
	elseif seconds < 86400 then
		return ("%dh %dm"):format(math.floor(seconds / 3600), math.floor(seconds / 60) % 60)
	end
	return (english and "%dd %dh" or L["%dd %dh"]):format(math.floor(seconds / 86400), math.floor(seconds / 3600) % 24)
end

-- "just now", "5 min ago", "3 h ago", "yesterday", "4 days ago" (localized; Core's).
C.Ago = LT.Ago

function C.Number(n)
	n = math.floor((n or 0) + 0.5)
	return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n)
end

function C.Money(copper)
	copper = math.floor(copper or 0)
	local sign = copper < 0 and "-" or ""
	copper = math.abs(copper)
	if GetMoneyString then
		return sign .. GetMoneyString(copper, true)
	end
	return ("%s%dg %ds %dc"):format(sign, math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100)
end

-- "12.3 km" ("12,3 km" in German; chat lines, which stay English, ask for the point).
function C.Distance(yards, english)
	return LT.Decimal(("%.1f km"):format((yards or 0) * 0.9144 / 1000), english)
end

-- This session in one line, for the AFK screen (localized) or chat (English).
function C.SessionLine(english)
	local s = C.Session()
	if not s then
		return nil
	end
	if english then
		return ("this session: %s played, %s XP, %d level(s), %d quest(s), %d killing blow(s), %d death(s), %s, %s gold.")
			:format(C.Duration(s.played, true), C.Number(s.xp), s.levels, s.quests, s.kills, s.deaths, C.Distance(s.distance, true),
				C.Money(s.money))
	end
	return L["This session: %s played, %s XP, %d quests, %d kills"]:format(C.Duration(s.played), C.Number(s.xp), s.quests, s.kills)
end

if ns.AFKScreen then
	table.insert(ns.AFKScreen.sections, function()
		return M.enabled and { C.SessionLine() } or nil
	end)
end

function M:Toggle()
	if C.Toggle then
		C.Toggle()
	end
end

function M:BuildOptions(o)
	o:Header(L["Sharing"])
	o:Checkbox("share", L["Share highlights with friends"],
		L["Bosses, rares, first dungeon visits, epic loot, new mounts, achievements and milestones go to Battle.net friends with LefthyTools (needs Beacon), and your days for their graphs."])
	o:Checkbox("shareAlts", L["Share all my characters"],
		L["Friends see the journals of all your characters, not only the one you're playing."])
	o:Checkbox("relay", L["Pass on friends' journals"],
		L["Battle.net messages only reach friends who are online, so friends' clients pass each other's journals on: whoever is online brings the news of those who aren't. Only to people who have that player as a Battle.net friend too."])
	o:Checkbox("shareRecipes", L["Share my professions and recipes"],
		L["Friends see your professions and the recipes you know in the journal's Professions tab, also while you're offline (needs Beacon, and sharing highlights on). Switched off, nothing new goes out; what friends already have stays with them until it's replaced."])
	o:Checkbox("friendsChat", L["Show friends' highlights in chat"],
		L["A chat line when a friend shares a highlight. They're always in Chronicle's News tab."])
	o:Checkbox("catchUp", L["While you were away"],
		L["A minute after you log in, a chat line with what friends did since you last played."])
	o:Checkbox("weeklyRecap", L["Weekly recap"],
		L["Once a week, the first time you play: last week's leaderboard among you and your friends, in chat."])
	o:Header(L["Journal"])
	o:Button(L["Open the journal"], L["Open"], function() M:Toggle() end,
		L["Your timeline, your statistics and your friends' news. Also /chronicle or a key binding."])
	o:Checkbox("craftTooltip", L["Who can craft it, in item tooltips"],
		L["An item's tooltip says which of your characters and friends know a recipe for it, best skill first, from the journal's Professions tab. Hold Shift for its reagents."])
	o:Checkbox("mailNames", L["Complete mail recipients"],
		L["Typing the first letters of a name in the mail's To box completes it with a character from your journal: yours and your friends'."])
	o:Checkbox("minimapButton", L["Minimap button"],
		L["A button on the edge of the minimap: click opens the journal, right-click these settings. Drag it to move it."])
end

function M:OnSlashCommand(msg)
	local cmd = strtrim(msg or ""):lower()
	if cmd == "" or cmd == "open" then
		self:Toggle()
	elseif cmd == "session" then
		self:Print(C.SessionLine(true) or "no session yet.")
	elseif cmd == "settings" or cmd == "options" then
		LT:OpenSettings(self)
	elseif cmd == "margins" then -- (crafting margins went to WhyPoor?: its Crafting tab)
		local Wn = ns.WhyPoor and ns.WhyPoor.Window
		if Wn then
			Wn.Open("crafting")
		end
	elseif cmd == "dumb" or cmd == "dumb last" or cmd == "dumb share" then
		local last = cmd == "dumb last"
		local from, upTo = C.WeekRange(last)
		local lines = C.StupidDeathLines(from, upTo)
		if #lines == 0 then
			self:Print("no stupid deaths " .. (last and "last" or "this") .. " week.")
		elseif cmd == "dumb share" then
			C.ShareLine("Stupid deaths this week: " .. table.concat(lines, "  "))
		else
			self:Print("stupid deaths " .. (last and "last" or "this") .. " week:")
			for _, line in ipairs(lines) do
				print("   " .. line)
			end
		end
	elseif cmd == "minimap" then
		LT:SetModuleSetting(self, "minimapButton", not self.db.minimapButton)
		self:Print("minimap button " .. (self.db.minimapButton and "on." or "off."))
	else
		self:Print("/chronicle - open or close the journal")
		self:Print("/chronicle session - this session in one line")
		self:Print("/chronicle dumb - this week's stupid deaths (dumb last: last week, dumb share: to LTC)")
		self:Print("/chronicle margins - your recipes' crafting margins")
		self:Print("/chronicle minimap - show or hide the minimap button")
		self:Print("/chronicle settings - Chronicle's settings")
	end
end

BINDING_NAME_LEFTHYTOOLS_CHRONICLE_TOGGLE = L["Chronicle: open or close the journal"]

SLASH_LEFTHYTOOLS_CHRONICLE1 = "/chronicle"
SlashCmdList.LEFTHYTOOLS_CHRONICLE = function(msg)
	if M.enabled then
		M:OnSlashCommand(msg)
	else
		M:Print("Chronicle is off: switch it on with /lefthy enable chronicle.")
	end
end
