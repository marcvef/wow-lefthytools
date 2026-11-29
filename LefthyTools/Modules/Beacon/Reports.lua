local _, ns = ...
local LT = ns.LT
local L = ns.L
local M = LT:GetModule("beacon")
local B = ns.Beacon

-- Error reports for whoever looks after LefthyTools. A friend who switches on "Collect my friends'
-- error reports" says so (Y2;1, with every answer and when it's switched), and LefthyTools errors
-- (LT.Errors, each one once per session) go to them by Battle.net, like everything else (Z2 parts,
-- low priority). Players can also send one by hand, in their own words: /lefthy report <what
-- happened>, with diagnostics (build, client, language, realm, faction, friends, the last links
-- they clicked and whether a window opened). Reports wait (LefthyToolsDB.reportsOut) until a
-- collector is online. Collected ones are kept (LefthyToolsDB.friendReports); /lefthy reports
-- shows them, ready to copy. Setting sendReports (on) switches sending off, collectReports (off)
-- collecting on. A collected error that a newer build fixed (FIXED_ERRORS) tells its sender to update.
--
-- Protocol: Y2;<1|0> I collect reports (or stopped); Z2;<id>;<n>;<of>;<text> part n of a report.
-- The text has no colour codes, "|" or ";", and its newlines as "^". B2;bf;<build>;<1|0>;<what>: the
-- error you reported is fixed (1) or should be (0) in that build (older builds: an M2 line instead).
--
-- Cost: nothing while nothing happens; the tick looks at waiting reports at most every 2 s.

local PART_BYTES, MAX_PARTS = 180, 16
local KEEP_COLLECTED, KEEP_WAITING = 40, 10
local ASSEMBLE_WAIT = 120 -- seconds before a report with parts missing is kept as it is
local FLUSH_GAP = 2
-- Friends take 60 parts a minute from one friend (Beacon's REPORT_PARTS): mine stay well under.
local PARTS_PER_MINUTE, SENT_WINDOW = 45, 65
local CLICKS = 8          -- the last links clicked, for hand-written reports

local IN_FLIGHT_TIMEOUT = 120 -- a report whose last part hasn't gone out by then is sent again
local assembling = {}     -- "<sender>:<id>" -> { sender, id, of, parts = {}, at }
local errorsIn = {}       -- errors caught this session, waiting to become reports
local clicks = {}         -- { at, link, result }
local lastFlush = -math.huge
local inFlight = {}       -- report (in reportsOut) -> { at = when its parts were queued, seq = their id }; it
                          -- stays saved until they've gone
local announced           -- what friends were last told about collecting

local function Saved(key)
	local db = LT.db
	if not db then
		return {}
	end
	db[key] = type(db[key]) == "table" and db[key] or {}
	return db[key]
end

local function Collectors()
	local list = {}
	for gameAccountID, peer in pairs(M:GetPeers()) do
		if peer.collects then
			list[#list + 1] = gameAccountID
		end
	end
	return list
end

local function NameOf(gameAccountID)
	local peer = M:GetPeers()[gameAccountID]
	if peer and peer.name then
		return peer.name
	end
	local info = C_BattleNet and C_BattleNet.GetGameAccountInfoByID and C_BattleNet.GetGameAccountInfoByID(gameAccountID)
	return info and info.characterName or ("#" .. tostring(gameAccountID))
end

---------------------------------------------------------------------------
-- What a report says
---------------------------------------------------------------------------

-- "Realm, " when the game names one (Forever hasn't since 2026-11-20: Core.lua, Realms), else "".
local function RealmPart()
	local realm = LT.Value(GetRealmName)
	return (type(realm) == "string" and realm ~= "") and (realm .. ", ") or ""
end

-- The sender's side in one line: build, client, language, realm (if named), faction, level and class.
local function Context()
	local version, build = GetBuildInfo()
	local _, classFile = UnitClass("player")
	return ("LefthyTools %s (files %s), WoW %s.%s, %s, %s%s, level %s %s"):format(LT.version, LT.FILES or "?",
		tostring(version), tostring(build), GetLocale(), RealmPart(), UnitFactionGroup("player") or "?",
		tostring(UnitLevel("player") or "?"), classFile or "?")
end

local function ErrorReport(entry)
	local lines = { "Error: " .. Context(), ("%s, %dx, first %s, LefthyTools %s"):format(entry.kind, entry.count or 1,
		entry.first or "?", entry.version or "?"), entry.msg }
	if entry.stack and entry.stack ~= "" then
		lines[#lines + 1] = entry.stack
	end
	if entry.context then
		lines[#lines + 1] = entry.context -- (last: a report too long for its parts loses this first)
	end
	return table.concat(lines, "\n")
end

-- A hand-written report: the player's words and what may help to understand them.
local function HandReport(text)
	local lines = { "Report: " .. Context(), "What happened: " .. text }
	local friends = {}
	for gameAccountID, peer in pairs(M:GetPeers()) do
		friends[#friends + 1] = ("%s (%s)"):format(NameOf(gameAccountID), peer.version or "?")
	end
	table.sort(friends)
	lines[#lines + 1] = "Beacon " .. (M.enabled and "on" or "off") .. ", friends: "
		.. (#friends > 0 and table.concat(friends, ", ") or "none")
	if #clicks > 0 then
		lines[#lines + 1] = "Last links clicked:"
		for _, click in ipairs(clicks) do
			lines[#lines + 1] = ("  %s %s -> %s"):format(click.at, click.link, click.result or "clicked")
			if click.linker then
				lines[#lines + 1] = ("    linker: %s / me: %s / the game: %s"):format(click.linker, click.me or "?", click.events or "?")
			end
		end
	end
	local errors = LT.Errors.Count()
	lines[#lines + 1] = ("Errors kept: %d (/lefthy errors)"):format(errors)
	lines[#lines + 1] = LT.Errors.Context()
	return table.concat(lines, "\n")
end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------

local Cut = LT.CutUTF8 -- (the first `limit` bytes, without splitting a UTF-8 character)

-- The text in parts small enough for one message each (UTF-8 kept whole).
local function Parts(text)
	text = text:gsub("\r", ""):gsub("\n", "^"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[|;%c]", "")
	local parts = {}
	while #text > 0 and #parts < MAX_PARTS do
		parts[#parts + 1] = Cut(text, PART_BYTES)
		text = text:sub(#parts[#parts] + 1)
	end
	if #text > 0 then
		parts[#parts] = Cut(parts[#parts], PART_BYTES - 3) .. "..."
	end
	return parts
end

-- A report's last part went out: it's no longer kept.
local function Delivered(report)
	inFlight[report] = nil
	local waiting = Saved("reportsOut")
	for i = #waiting, 1, -1 do
		if waiting[i] == report then
			table.remove(waiting, i)
		end
	end
end

-- Low priority; the report stays saved (a /reload, the collector gone) until its last part to one
-- of them has actually been sent. Returns the id its parts go under.
local function Send(report, parts, to)
	local db = LT.db
	db.reportSeq = ((tonumber(db.reportSeq) or 0) % 9999) + 1
	for _, gameAccountID in ipairs(to) do
		for n, part in ipairs(parts) do
			B.QueueLow(gameAccountID, ("Z%s;%d;%d;%d;%s"):format(B.VERSION, db.reportSeq, n, #parts, part),
				n == #parts and function() Delivered(report) end or nil)
		end
	end
	return db.reportSeq
end

-- Still on its way: queued less than IN_FLIGHT_TIMEOUT ago, or its parts still wait in Beacon's
-- low-priority queue (a long journal sync ahead of them, the server holding everything back).
-- Queued again only once they're gone without the last one sent (the collector went offline).
local function OnItsWay(flight, now)
	if not flight then
		return false
	elseif now - flight.at < IN_FLIGHT_TIMEOUT then
		return true
	elseif B.LowWaiting(("Z%s;%d;"):format(B.VERSION, flight.seq)) then
		flight.at = now -- (looked at again in a while)
		return true
	end
	return false
end

-- Parts sent in the last SENT_WINDOW seconds (the old ones forgotten). Saved: GetTime() goes on
-- over a /reload, so a reload doesn't start the budget again (after a restart it's smaller: gone).
local function RecentParts(now)
	local sentParts = Saved("reportParts")
	local total = 0
	for i = #sentParts, 1, -1 do
		local at = tonumber(sentParts[i].at)
		if not at or now - at >= SENT_WINDOW or at > now then
			table.remove(sentParts, i)
		else
			total = total + (tonumber(sentParts[i].count) or 0)
		end
	end
	return total
end

-- Waiting reports go to every collector who is online, oldest first, as many as friends take in a
-- minute (a backlog goes over a few minutes, each report whole); told in chat.
local function Flush()
	local waiting = Saved("reportsOut")
	local to = Collectors()
	if #waiting == 0 or #to == 0 then
		return
	end
	local now = GetTime()
	local room, sent, more, empty = PARTS_PER_MINUTE - RecentParts(now), 0, 0, {}
	for _, report in ipairs(waiting) do
		local parts = not OnItsWay(inFlight[report], now)
			and Parts(type(report) == "table" and type(report.text) == "string" and report.text or "")
		if parts and #parts == 0 then
			empty[#empty + 1] = report -- (nothing to send)
		elseif parts then
			if #parts > room then
				room, more = 0, more + 1 -- (oldest first: the rest waits too)
			else
				inFlight[report] = { at = now, seq = Send(report, parts, to) }
				room, sent = room - #parts, sent + 1
				local sentParts = Saved("reportParts")
				sentParts[#sentParts + 1] = { at = now, count = #parts }
			end
		end
	end
	for _, report in ipairs(empty) do
		Delivered(report)
	end
	if sent == 0 then
		return
	end
	local names = {}
	for _, gameAccountID in ipairs(to) do
		names[#names + 1] = NameOf(gameAccountID)
	end
	M:Print(("%d report(s) sent to %s (they collect LefthyTools error reports)%s."):format(sent, table.concat(names, ", "),
		more > 0 and (", %d more in a moment"):format(more) or ""))
end

local function Keep(text)
	local waiting = Saved("reportsOut")
	waiting[#waiting + 1] = { text = text }
	while #waiting > KEEP_WAITING do
		table.remove(waiting, 1)
	end
end

-- /lefthy report <what happened>
function B.ReportCommand(text)
	text = strtrim(text or "")
	if text == "" then
		M:Print("/lefthy report <what happened> - sends what you write, with what LefthyTools knows, to friends who collect error reports.")
		return
	end
	Keep(HandReport(text))
	if not M.enabled then
		M:Print("report kept: it goes out once Beacon is on (/lefthy enable beacon) and a friend who collects reports is online.")
	elseif #Collectors() == 0 then
		M:Print("report kept: it goes out when a friend who collects error reports is online.")
	else
		Flush()
	end
end

-- Another kind of report (LT.Perf's log, a piece of it): kept and sent like a hand-written one, its first
-- line "<kind>: " and the sender's side. more: further pieces follow (kept only; the last sends them all).
function B.SendReportText(kind, text, more)
	Keep(kind .. ": " .. Context() .. "\n" .. tostring(text or ""))
	if more then
		return
	elseif not M.enabled then
		M:Print("report kept: it goes out once Beacon is on (/lefthy enable beacon) and a friend who collects reports is online.")
	elseif #Collectors() == 0 then
		M:Print("report kept: it goes out when a friend who collects error reports is online.")
	else
		Flush()
	end
end

table.insert(LT.Errors.listeners, function(entry)
	errorsIn[#errorsIn + 1] = entry
end)

---------------------------------------------------------------------------
-- Errors already fixed (collectors): a friend on an older build who reports one is told to update
--
-- A report's error line (its third: kind and count come before it) is looked up in FIXED_ERRORS.
-- Friends on a build before the fix get one line in their chat, at most once per friend, fix and
-- day (saved, LefthyToolsDB.fixedTold), never while either of us is in a fight, only while I
-- collect. Builds from FIXED_SINCE on read it as B2;bf;<build>;<1|0>;<what> (Beacon's own word,
-- shown as a LefthyTools line); older ones ignore that word, so they get it as an LTC line (M2,
-- which every build that sends reports shows), in the language their report names.
---------------------------------------------------------------------------

-- pattern: plain text in the error line; also: plain text that must be in the report too (where it
-- happened); fixed: the first build without it (LT.CompareVersions); sure false: the fix should
-- help, but no one has proven it in game yet ("should be fixed"); en/de: what it was, for the friend.
B.FIXED_ERRORS = {
	-- 548035e: the sorted bag opened and closed the reagent bag's window from our code (OpenBag, CloseBag),
	-- which left Blizzard's bag setup tainted; a right-click to use an item was then refused. Before the
	-- generic fight entry below, so older builds' reports of it name this fix.
	{ pattern = "ADDON_ACTION_FORBIDDEN: UNKNOWN()", also = "UseContainerItem", fixed = "0.7.0-157-g548035e",
		en = "a blocked right-click on an item in the bag", de = "ein blockierter Rechtsklick auf ein Item in der Tasche" },
	{ pattern = "ADDON_ACTION_BLOCKED: UNKNOWN()", also = "UseContainerItem", fixed = "0.7.0-157-g548035e",
		en = "a blocked right-click on an item in the bag", de = "ein blockierter Rechtsklick auf ein Item in der Tasche" },
	-- df90faf: the settings left Blizzard's panel, whose reused rows our pages left tainted.
	{ pattern = "ADDON_ACTION_FORBIDDEN: IsUserOAuthed()", fixed = "0.7.0-34-gdf90faf", sure = true,
		en = "a blocked action in Blizzard's settings panel", de = "eine blockierte Aktion in Blizzards Einstellungen" },
	{ pattern = "ADDON_ACTION_FORBIDDEN: UNKNOWN()", also = "SettingsPanel", fixed = "0.7.0-34-gdf90faf",
		en = "a blocked action in Blizzard's settings panel", de = "eine blockierte Aktion in Blizzards Einstellungen" },
	{ pattern = "ADDON_ACTION_BLOCKED: Frame:", also = "SettingsPanel", fixed = "0.7.0-34-gdf90faf",
		en = "a blocked action with Blizzard's settings panel open", de = "eine blockierte Aktion bei offenen Blizzard-Einstellungen" },
	-- The fight stream's distances: item and interact range checks about friendly players aren't asked
	-- in a fight any more (every stack in the reports went through that branch; the combo dots, and in
	-- 0.7.0-52 / -60 enemies, weren't it).
	{ pattern = "ADDON_ACTION_BLOCKED: UNKNOWN()", fixed = "0.7.0-62-g0000000",
		en = "a blocked action in fights, from the fight stream's distances", de = "eine blockierte Aktion im Kampf, durch die Entfernungen des Kampf-Streams" },
}

local FIXED_SINCE = "0.7.0-39-g0000000" -- the first build that reads B2;bf (or later: one before gets M2, which it shows)
local FIXED_GAP = 5       -- one such line at most this often (to any friend)
local FIXED_WAITING = 10  -- friends to tell, at most
local FIXED_LINES = {     -- the LTC line for older builds, in the friend's language (TEXT_BYTES in Chat.lua: 200)
	en = { sure = "LefthyTools note: the error you reported (%s) is fixed in build %s. Update with Update-LefthyTools.cmd and restart the game.",
		likely = "LefthyTools note: the error you reported (%s) should be fixed in build %s. Update with Update-LefthyTools.cmd and restart the game." },
	de = { sure = "LefthyTools-Hinweis: Dein gemeldeter Fehler (%s) ist in Build %s behoben. Update mit Update-LefthyTools.cmd und starte das Spiel neu.",
		likely = "LefthyTools-Hinweis: Dein gemeldeter Fehler (%s) sollte in Build %s behoben sein. Update mit Update-LefthyTools.cmd und starte das Spiel neu." },
}
local fixedOut = {}       -- { gameAccountID, fix, language }: friends to tell
local fixedIn = {}        -- what collectors told me (B2;bf): { build, sure, what }, printed on the tick
local lastFixed = -math.huge

local function Older(version, than)
	return LT.CompareVersions(version, than) == -1
end

local function ShortBuild(version)
	return version:match("^%d+%.%d+%.%d+%-%d+") or version
end

-- The known fix for a collected report (its text, newlines kept), the build that sent it and the
-- friend's language ("de" or "en"); nil for a report that isn't an error, or from a build with the fix.
function B.FixedFor(text)
	if type(text) ~= "string" then
		return nil
	end
	local version, locale = text:match("^Error: LefthyTools (%S+) %(files [^)]*%), WoW [^,]*, (%a+),")
	local line = text:match("^[^\n]*\n[^\n]*\n([^\n]*)")
	if not version or not line then
		return nil
	end
	for _, fix in ipairs(B.FIXED_ERRORS) do
		if line:find(fix.pattern, 1, true) and (not fix.also or text:find(fix.also, 1, true)) and Older(version, fix.fixed) then
			return fix, version, locale == "deDE" and "de" or "en"
		end
	end
	return nil
end

-- Told today already (one key per friend and fix; other days' keys go when one is added).
local function ToldToday(name, fix, mark)
	local told, today, key = Saved("fixedTold"), date("%Y-%m-%d"), name .. " / " .. fix.pattern .. (fix.also or "")
	if told[key] == today then
		return true
	elseif mark then
		for k, day in pairs(told) do
			if day ~= today then
				told[k] = nil
			end
		end
		told[key] = today
	end
	return false
end

-- A collected report: its sender is told on the tick if it's a known fix and their build is older.
local function QueueFixed(gameAccountID, text)
	local fix, _, language = B.FixedFor(text)
	if fix and #fixedOut < FIXED_WAITING then
		fixedOut[#fixedOut + 1] = { gameAccountID, fix, language }
	end
end

-- The message for a friend on that build (nil: not known yet) whose report language was this:
-- B2;bf for builds that read it, else an LTC line (M2), which every build shows as it is.
function B.FixedMessage(fix, language, version)
	if version and LT.ParseVersion(version) and not Older(version, FIXED_SINCE) then
		return ("B%s;bf;%s;%d;%s"):format(B.VERSION, fix.fixed, fix.sure and 1 or 0, B.Clean(fix.en, 100))
	end
	local line = FIXED_LINES[language == "de" and "de" or "en"][fix.sure and "sure" or "likely"]
	return ("M%s;%s"):format(B.VERSION, B.Clean(line:format(fix[language] or fix.en, ShortBuild(fix.fixed)), 200))
end

-- One line to them. Nothing if they've updated since (their V2; the report's build was older) or
-- were told today.
local function TellFixed(gameAccountID, peer, fix, language)
	local known = peer.version and LT.ParseVersion(peer.version) -- (unknown: the report's build counts, older)
	if (known and not Older(peer.version, fix.fixed)) or ToldToday(peer.name, fix, true) then
		return
	end
	B.Queue(gameAccountID, B.FixedMessage(fix, language, peer.version))
	M:Print(("told %s the error they reported %s in %s (they have %s)."):format(peer.name,
		fix.sure and "is fixed" or "should be fixed", ShortBuild(fix.fixed), peer.version or "an older build"))
end

-- On the tick: the first friend who can be told (we're both out of a fight), one per FIXED_GAP.
local function TickFixed(now)
	if not fixedOut[1] then
		return
	elseif not M.db.collectReports then
		wipe(fixedOut)
		return
	elseif LT.InFight() or now - lastFixed < FIXED_GAP then
		return
	end
	local peers = M:GetPeers()
	for i, item in ipairs(fixedOut) do
		local peer = peers[item[1]]
		if not peer or (peer.name and not peer.combat) then
			table.remove(fixedOut, i)
			if peer then
				lastFixed = now
				TellFixed(item[1], peer, item[2], item[3])
			end
			return
		end
	end
end

-- B2;bf from a friend (OnMessage: state only): the error I reported is fixed in their newer build.
-- Only from a collector, only while my build is older.
function B.ReceiveFixed(gameAccountID, more)
	local peer = M:GetPeers()[gameAccountID]
	local build, sure, what = more:match("^([%w%.%-]+);([01]);([^;]+)$")
	if peer and peer.collects and build and #build <= 40 and LT.ParseVersion(build) and #fixedIn < 3
		and LT.CompareVersions(LT.version, build) ~= 0 and LT.CompareVersions(LT.version, build) ~= 1 then
		fixedIn[#fixedIn + 1] = { build = ShortBuild(build), sure = sure == "1", what = B.Clean(what, 100) }
	end
end

local function ShowFixed()
	while fixedIn[1] do
		local item = table.remove(fixedIn, 1)
		M:Print(("the error you reported (%s) %s in build %s (you have %s). Update with Update-LefthyTools.cmd and restart the game.")
			:format(item.what, item.sure and "is fixed" or "should be fixed", item.build, LT.version))
	end
end

---------------------------------------------------------------------------
-- Receiving (collectors)
---------------------------------------------------------------------------

-- A Z2 part (OnMessage: state only; the tick stores and tells).
function B.ReceiveReportPart(sender, id, n, of, text)
	local key = sender .. ":" .. id
	local report = assembling[key]
	if not report or report.of ~= of then
		report = { sender = sender, id = id, of = of, parts = {}, at = GetTime() }
		assembling[key] = report
	end
	report.parts[n] = (text:gsub("[|%c]", "")) -- (senders never send these: no escape codes in my window)
end

local function Store(report)
	local texts = {}
	for n = 1, report.of do
		texts[n] = report.parts[n] or ("[part %d of %d missing]"):format(n, report.of)
	end
	local list = Saved("friendReports")
	local text = table.concat(texts):gsub("%^", "\n")
	list[#list + 1] = { at = date("%Y-%m-%d %H:%M"), from = NameOf(report.sender), text = text }
	while #list > KEEP_COLLECTED do
		table.remove(list, 1)
	end
	M:Print(("%s sent a LefthyTools error report: /lefthy reports shows it."):format(list[#list].from))
	QueueFixed(report.sender, text) -- (already fixed in a newer build: they're told on the tick)
	if B.reportsWindow and B.reportsWindow:IsShown() then
		B.ShowReports()
	end
end

-- The text collectors copy: every report, newest first.
function B.ReportsText()
	local list = Saved("friendReports")
	if #list == 0 then
		return L["No reports from friends yet."]
	end
	local lines = {}
	for i = #list, 1, -1 do
		local report = list[i]
		lines[#lines + 1] = ("[%d] from %s, %s"):format(#list - i + 1, report.from or "?", report.at or "?")
		lines[#lines + 1] = report.text
		lines[#lines + 1] = ""
	end
	return table.concat(lines, "\n")
end

function B.ShowReports()
	local window = B.reportsWindow
	if not window then
		window = LT.Window.Create("LefthyToolsReportsFrame", L["Friends' error reports"], 620, 440)
		local hint = window:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		hint:SetPoint("TOPLEFT", 16, -34)
		hint:SetPoint("TOPRIGHT", -16, -34)
		hint:SetJustifyH("LEFT")
		hint:SetText(L["Click into the text, press Ctrl+A and then Ctrl+C to copy it."])
		LT.Window.AddCopyBox(window)
		LT.Window.AddButton(window, L["Clear"], function()
			wipe(Saved("friendReports"))
			B.ShowReports()
		end)
		B.reportsWindow = window
	end
	window:SetBodyText(B.ReportsText())
	window:Show()
end

LT:AddCommand("report", B.ReportCommand, "/lefthy report <what happened> - send a report to friends who collect them (Beacon)", "errors")
LT:AddCommand("reports", B.ShowReports, "/lefthy reports - the reports your friends sent you", "report")

---------------------------------------------------------------------------
-- The tick (Beacon.lua): collect, tell friends I collect, send what waits
---------------------------------------------------------------------------

-- With every answer to a friend (Beacon.lua): whether I collect reports.
function B.CollectorMessage()
	return M.db.collectReports and ("Y" .. B.VERSION .. ";1") or nil
end

function B.TickReports(now)
	for key, report in pairs(assembling) do
		local complete = true
		for n = 1, report.of do
			complete = complete and report.parts[n] ~= nil
		end
		if complete or now - report.at >= ASSEMBLE_WAIT then
			assembling[key] = nil
			if M.db.collectReports then
				Store(report)
			end
		end
	end
	local collect = M.db.collectReports == true
	if announced ~= collect then
		if announced ~= nil then -- (the first answers tell friends at the start)
			B.QueueToPeers(("Y%s;%d"):format(B.VERSION, collect and 1 or 0))
		end
		announced = collect
	end
	TickFixed(now)
	ShowFixed()
	if now - lastFlush < FLUSH_GAP then
		return
	end
	lastFlush = now
	while errorsIn[1] do
		local entry = table.remove(errorsIn, 1)
		if M.db.sendReports then
			Keep(ErrorReport(entry))
		end
	end
	Flush()
end

---------------------------------------------------------------------------
-- Links clicked, for reports: which kind, and whether a window opened
--
-- A profession link (trade:<GUID>:<spell>:<skill line>) is the game engine's business: Blizzard's
-- UI only hands it to ItemRefTooltip:SetHyperlink, the client asks the server for the linker's
-- recipes, and the profession window opens when they come; if the server says no, nothing
-- happens and no Lua error is raised. So for such a click we note what might matter (the linker's
-- server id against mine, whether this client knows the linker, their realm and faction from
-- Battle.net, combat, a modifier) and listen for 3 s to what the game says (UI error and info
-- messages, system messages, the trade skill events). If nothing opened, that goes to friends who
-- collect reports by itself (once per session), but only for a link that should have opened: from
-- another realm the game opens nothing, and it closes a player's own link again (both seen in game).
-- An enchant's link shows a tooltip: no window to wait for.
---------------------------------------------------------------------------

local WATCH_TIME = 3
local WATCH_EVENTS = { "UI_ERROR_MESSAGE", "UI_INFO_MESSAGE", "CHAT_MSG_SYSTEM", "TRADE_SKILL_SHOW",
	"TRADE_SKILL_DATA_SOURCE_CHANGED", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_CLOSE" }
local issecret = LT.IsSecret
local watcher = CreateFrame("Frame")
local watching -- the click being watched: { events = { ... } }
local linkFailureSent = false

-- What the profession API holds right now (when its data comes, before the game closes it again):
-- linked or own, how many recipes, which profession, ready; and which profession window exists.
-- (First reports: own links too go DATA_SOURCE_CHANGED, LIST_UPDATE, CLOSE, CLOSE, never SHOW.)
local function TradeProbe()
	local api = C_TradeSkillUI
	if type(api) ~= "table" then
		return "no C_TradeSkillUI"
	end
	local parts = {}
	local function Try(label, f)
		if type(f) ~= "function" then
			parts[#parts + 1] = label .. " missing"
			return
		end
		local ok, v = pcall(f)
		if not ok then
			parts[#parts + 1] = label .. " error"
		elseif issecret(v) then
			parts[#parts + 1] = label .. " secret"
		elseif type(v) == "table" then
			parts[#parts + 1] = label .. " " .. (label == "recipes" and #v or tostring(v.professionName or v.parentProfessionName or "?"))
		else
			parts[#parts + 1] = label .. " " .. tostring(v)
		end
	end
	Try("linked", api.IsTradeSkillLinked)
	Try("recipes", api.GetAllRecipeIDs)
	Try("profession", api.GetBaseProfessionInfo)
	Try("ready", api.IsTradeSkillReady)
	parts[#parts + 1] = "window " .. (ProfessionsFrame and "ProfessionsFrame" or TradeSkillFrame and "TradeSkillFrame" or "not loaded")
	return table.concat(parts, ", ")
end

watcher:SetScript("OnEvent", function(_, event, a, b)
	if not watching or #watching.events >= 12 then
		return
	end
	local text = event == "CHAT_MSG_SYSTEM" and a or b
	if type(text) ~= "string" then
		text = nil
	elseif issecret(text) then
		text = "(secret)"
	end
	local probe = (event == "TRADE_SKILL_DATA_SOURCE_CHANGED" or event == "TRADE_SKILL_LIST_UPDATE" or event == "TRADE_SKILL_SHOW")
		and (" (" .. TradeProbe() .. ")") or ""
	watching.events[#watching.events + 1] = event .. (text and (": " .. Cut(text, 80)) or "") .. probe
end)

local function Opened(kind)
	if kind == "trade" then
		local frame = ProfessionsFrame or TradeSkillFrame
		return frame and frame:IsShown() and "the profession window opened" or "nothing opened"
	elseif kind == "worldmap" then
		return C_Map.HasUserWaypoint and C_Map.HasUserWaypoint() and "the waypoint is set" or "no waypoint"
	end
end

local function ServerID(guid)
	return type(guid) == "string" and guid:match("^Player%-(%d+)%-") or nil
end

-- What this client knows about whoever linked it (the GUID in a profession link).
local function Linker(guid)
	local mine = UnitGUID("player")
	if guid == mine then
		return "my own link"
	end
	local parts = { ("their server id %s, mine %s"):format(ServerID(guid) or "?", ServerID(mine) or "?") }
	local ok, _, _, _, _, _, name, realm = pcall(GetPlayerInfoByGUID, guid)
	if ok and type(name) == "string" and name ~= "" and not issecret(name) then
		parts[#parts + 1] = ("this client knows them (%s%s)"):format(name, (type(realm) == "string" and realm ~= "") and ("-" .. realm) or "")
	else
		parts[#parts + 1] = "this client doesn't know them"
	end
	for gameAccountID, peer in pairs(M:GetPeers()) do
		if peer.guid == guid then
			local info = C_BattleNet.GetGameAccountInfoByID(gameAccountID)
			parts[#parts + 1] = ("Beacon friend %s on %s, %s"):format(peer.name or "?", info and info.realmName or "?",
				info and info.factionName or "?")
		end
	end
	return table.concat(parts, " - ")
end

local function LinkReport(click)
	return table.concat({ "Profession link: " .. Context(),
		("Clicked %s at %s -> %s"):format(click.link, click.at, click.result or "?"),
		"Linker: " .. (click.linker or "?"),
		"Me: " .. (click.me or "?"),
		"What the game did: " .. (click.events or "nothing") }, "\n")
end

local function OnLinkClicked(link)
	if type(link) ~= "string" then
		return
	end
	local click = { at = date("%H:%M:%S"), link = Cut((link:gsub("|", "")), 80) }
	table.insert(clicks, click)
	while #clicks > CLICKS do
		table.remove(clicks, 1)
	end
	local kind = link:match("^(%a+):")
	if kind == "worldmap" then
		C_Timer.After(2, function() click.result = Opened(kind) end)
	elseif kind == "trade" then
		local guid, mine = link:match("^trade:(Player%-[%w%-]+)") or "?", UnitGUID("player")
		local shouldOpen = guid ~= mine and ServerID(guid) ~= nil and ServerID(guid) == ServerID(mine)
		click.linker = Linker(guid)
		click.me = ("%s%s%s%s"):format(RealmPart(), UnitFactionGroup("player") or "?",
			InCombatLockdown() and ", in combat" or "", (IsModifiedClick and IsModifiedClick()) and ", a modified click" or "")
		watching = { events = {} }
		for _, event in ipairs(WATCH_EVENTS) do
			pcall(watcher.RegisterEvent, watcher, event)
		end
		local watched = watching
		C_Timer.After(WATCH_TIME, function()
			if watching == watched then
				watcher:UnregisterAllEvents()
				watching = nil
			end
			click.result = Opened(kind)
			click.events = #watched.events > 0 and table.concat(watched.events, " / ") or "nothing"
			if click.result == "nothing opened" and shouldOpen and not linkFailureSent and M.enabled and M.db.sendReports then
				linkFailureSent = true
				Keep(LinkReport(click)) -- goes out on the tick
			end
		end)
	end
end

if type(SetItemRef) == "function" then
	hooksecurefunc("SetItemRef", function(link) pcall(OnLinkClicked, link) end)
end
