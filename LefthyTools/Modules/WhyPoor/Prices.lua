local _, ns = ...
local LT = ns.LT
local L = ns.L
local W = ns.WhyPoor or {}
ns.WhyPoor = W

-- Auction house and vendor prices for every item, their history and how sure they are (W.Prices, P): the
-- suite's one auction house engine. Chronicle's Margins reads its prices from here and asks it to scan.
-- docs/whypoor.md ("Prices") has the contract and the rules each number follows.
--
-- Saved in LefthyToolsWhyPoorDB.prices (W.DB().prices), account-wide:
--   houses[<ruleset>-<faction>] = {        each auction house its own (a neutral one: <ruleset>-Neutral); no realm
--                                          (LT.REALM: Forever's sub-realms share one), the ruleset "" on a normal
--                                          server ("-Horde"), else PvP, RP, RPPvP, Hardcore (P.Ruleset). Houses
--                                          saved under a realm before ("<realm>-Horde") are merged in once (P.MergeOld)
--     scan = t,                          the last full scan read here
--     items[item] = "<seen>,<low>,<qty>;<day>,<low>,<qty>;..."   the last scan that covered it (low empty: none
--                                          listed), then each day's lowest for one and how many (newest first,
--                                          LOW_DAYS at most, a day over DAYS old without its 4th field, the
--                                          listing distribution); numbers in base 36, days = time() / 86400
--     flow[item] = "<day>,<gone>,<span>;..."   listings gone before they could expire, seen between two full
--                                          scans of one session (gone: how many; span: the seconds watched)
--     own[item] = "<day>,<sold>,<expired>;..."  my own auctions of it that sold or expired
--     friends[item] = "<seen>,<value>,<low>,<qty>,<days>,<unstable>,<at>;<name>"  a friend's (Share.lua)
--     scans[item] = "<t>,<low>,<qty>[,<who>];..."   a watched item's every scan (newest first, SCAN_KEEP, SCAN_MAX;
--                                          one within SCAN_MERGE of the newest replaces it; none listed: no point);
--                                          who: a friend's scan (Share.lua's points; base 36, an index into who),
--                                          none: mine (so older texts are all mine). P.AddPoint has the rules.
--     daily[item] = "<day>,<open>,<high>,<low>,<close>,<qty>,<at>[,<who>];..."   a watched item's days (newest
--                                          first, LONG_DAYS): the first, highest, lowest and last scan's price for
--                                          one (open, high, close empty: the same as low), the last scan's count
--                                          and its seconds into the day (empty: not known); seeded from items'
--                                          days; mine and friends' scans merged (P.AddDay); who: the day's last
--                                          scan was that friend's
--     sold[item] = "<day>,<gone>,<span>;..."   a watched item's flow days kept LONG_DAYS (as flow, newest first;
--                                          seeded from flow when it's watched): its estimated sales over time
--     friendSold[item] = "<day>,<gone>,<span>;..."   friends' flow of a watched item (their whole day as they
--                                          told it, newest first, LONG_DAYS): each day the one watched longest
--     who = { name, ... }                  the friends whose scans scans and daily hold (WHO_MAX; never renumbered)
--     unwatched[item] = t                  when it left the watch list: scans, daily, sold and friendSold go
--                                          UNWATCH_KEEP later
--   }
--   replicated = t                         the last ReplicateItems the game answered (it answers one every 15 min; an
--                                          aborted one that got no answer isn't kept: nobody knows if it counts)
--   summarized = t                         the last whole browse list read (P.KeepBrowse; Auctionator's default scan)
--   unread = { at, n }                     our full scan the house closed on while it was read: the game's list (n
--                                          listings, answered at) read on the next opening (P.ResumeHeld)
--   vendor[item] = copper                  what a merchant asked for one (any realm; seen in its window)
--   posted[auctionID] = "<item>,<qty>,<t>,<house>[,d]"  my auctions, to tell what sold (d: counted or gone)
--   deposit[item] = "<dur>,<d1>,<n>,<dn>"  the game's deposit for one and for n (duration index dur)
--   imported = true                        Margins' old prices (LefthyToolsDB.margins) taken over once
--
-- Watched items: LefthyToolsWhyPoorDB.watch (Stocks.lua's list), looked at once per full scan's commit and per
-- search (P.WatchSet), a set lookup per item. P.Series and P.SeriesSpan read the long history for a chart.
--
-- Events only note; a driver frame does the work a few ms a frame and is hidden while there's none. The
-- engine runs while WhyPoor? or Chronicle's margins setting is on (P.Refresh), nothing at all otherwise.

local P = {}
W.Prices = P

local AH_CUT = 0.05
local STALE = 3 * 3600         -- prices older than this are old (greyed, lower confidence)
local DAY = 86400
local DAYS = 14                -- days of daily lows and listing distributions kept
local LOW_DAYS = 90            -- items store: a day older than DAYS keeps only its low (and count) this long
local KEEP = DAYS * DAY        -- an item's data not seen for this long goes
local HALF_LIFE = 7            -- days: a daily low counts half as much as today's after this long
local QUERY_GAP = 0.65         -- seconds between our owned-auctions ask and the last request (the game takes 100 a minute)
local QUERY_WAIT = 3           -- no answer this long: the next one
local SETTLE = 0.2             -- after an answer came, before it's read
local REPLICATE_GAP = 15 * 60  -- the game answers a full scan this often
local FULL_WAIT = 90           -- a full scan: no answer and no change of the game's list this long: given up
local FULL_CAP = 180           -- ...and never waited longer than this, however the list moves
local POLL_STABLE = 1          -- the game's list counts as answered once its size held still this long
local SUMMARY_GAP = 5 * 60     -- (unused since the price check is the button's only; kept for older saved data)
local POLITE_GAP = 2           -- item by item: seconds between two of our searches (the throttle stays free for the player)
local IDLE = 5                 -- item by item: we wait this long after the player's own request to the auction house
local SEEN_MAX = 50            -- the player's searches waiting to be read at most
local READ_MS = 2              -- work this long a frame at most
local STEP = 50                -- rows or items between two looks at the clock
local SEARCH_ROWS = 50         -- an item's search rows looked at for the lowest price for one
local FLOW_GAP_MAX = 48 * 3600 -- two full scans further apart than this aren't compared
local FLOW_SPAN_MIN = 2 * 3600 -- perDay only once listings were watched this long in all
local SOLD_DAY_MIN = 3600      -- a day's own sales estimate only once its listings were watched this long
local SIGS_MAX = 100000        -- listings remembered for the next full scan's compare at most
local POSTED_KEEP = 3 * DAY    -- my auctions watched this long (48 h at most, then the mail)
local OWN_MIN = 3              -- sells from my own auctions once this many sold or expired
local NEUTRAL = { [1434] = true, [1446] = true, [1452] = true } -- Stranglethorn, Tanaris, Winterspring (classic
                               -- uiMapIDs): the neutral auction houses of Booty Bay, Gadgetzan and Everlook
local SCAN_KEEP = 31 * DAY     -- watched items: every scan's point kept this long
local SCAN_MAX = 3000          -- and this many at most (the newest)
local SCAN_MERGE = 5 * 60      -- a point this soon after the newest replaces it (the same look, twice)
local LONG_DAYS = 3 * 366      -- watched items: a point a day kept this many days
local UNWATCH_KEEP = 14 * DAY  -- an item off the watch list keeps its long history this long (added back: still there)
local NOON = DAY / 2           -- a day's point when only the day is known
local FRIEND_GAP = 15 * 60     -- a friend's scan point this close to another point: left out (theirs fill the gaps)
local WHO_MAX = 200            -- friends' names a house keeps for their points

P.AH_CUT, P.STALE, P.KEEP, P.DAYS = AH_CUT, STALE, KEEP, DAYS
P.SCAN_KEEP, P.SCAN_MAX, P.SCAN_MERGE, P.LONG_DAYS, P.UNWATCH_KEEP = SCAN_KEEP, SCAN_MAX, SCAN_MERGE, LONG_DAYS, UNWATCH_KEEP
P.FRIEND_GAP, P.WHO_MAX = FRIEND_GAP, WHO_MAX
P.REPLICATE_GAP, P.READ_MS = REPLICATE_GAP, READ_MS
P.LOW_DAYS = LOW_DAYS

local issecret = LT.IsSecret
local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"

-- State (in P's table, so the functions stay under Lua 5.1's upvalue limit).
P.rev = 0
P.running = false
P.ahOpen = false
P.lastSend = -math.huge
P.decoded = {}      -- [house key] = { [item] = { text, entry } }
P.long = {}         -- [house key] = { [item] = { scans text, daily text, scans, days } } (P.LongEntry)
P.asked = {}        -- items whose data was asked for
P.notes = {}        -- auction notifications waiting for the driver
P.seen = {}         -- [item] = { key, at }: the player's own searches answered, waiting to be read (P.ReadSeen)
P.seenN = 0         -- how many
P.wants = {}        -- who wants the engine besides the two modules (P.Want)

local function Number(v)
	return type(v) == "number" and not issecret(v) and v or nil
end

local function Text(v)
	return type(v) == "string" and not issecret(v) and v or nil
end

local function Clock()
	local ok, ms = pcall(debugprofilestop)
	return ok and type(ms) == "number" and ms or nil
end

function P.Changed()
	P.rev = P.rev + 1
end

function P.Revision()
	return P.rev
end

function P.Today(t)
	return math.floor((t or time()) / DAY)
end

---------------------------------------------------------------------------
-- The codec: whole non-negative numbers in base 36
---------------------------------------------------------------------------

function P.B36(n)
	n = math.floor(n + 0.5)
	if n <= 0 then
		return "0"
	end
	local s = ""
	while n > 0 do
		local d = n % 36
		s = DIGITS:sub(d + 1, d + 1) .. s
		n = (n - d) / 36
	end
	return s
end

local function N36(s)
	return s and s ~= "" and tonumber(s, 36) or nil
end
P.N36 = N36

-- An item's saved text as { seen, low (nil: none listed), qty, days = { { day, low, qty }, ... } } (newest first).
function P.Decode(text)
	if type(text) ~= "string" then
		return nil
	end
	local e, first = { days = {} }, true
	for part in text:gmatch("[^;]+") do
		local a, b, c, dist = part:match("^(%w*),(%w*),(%w*),?([%w:]*)$")
		if first then
			e.seen, e.low, e.qty = N36(a), N36(b), N36(c) or 0
			first = false
		elseif N36(a) and N36(b) then
			e.days[#e.days + 1] = { N36(a), N36(b), N36(c) or 0, dist ~= "" and dist or nil }
		end
	end
	return e.seen and e or nil
end

function P.Encode(e)
	local parts = { P.B36(e.seen) .. "," .. (e.low and P.B36(e.low) or "") .. "," .. P.B36(e.qty or 0) }
	for _, d in ipairs(e.days) do
		parts[#parts + 1] = P.B36(d[1]) .. "," .. P.B36(d[2]) .. "," .. P.B36(d[3] or 0) .. (d[4] and ("," .. d[4]) or "")
	end
	return table.concat(parts, ";")
end

---------------------------------------------------------------------------
-- A day's listing distribution (from a full scan: every listing's unit price and how many it holds)
---------------------------------------------------------------------------

-- Of listings pp[i] (unit price) x pc[i] (count): { min, q1, med, q3 (weighted by count), wh (the highest price within
-- q3 + 1.5 x (q3 - q1)), max, mean (weighted), n (listings), out (prices above that fence, highest first, 3 at most,
-- the first is max) }, whole copper. nil: no listings.
function P.Dist(pp, pc)
	local n = #pp
	if n == 0 then
		return nil
	end
	local idx, total, sum = {}, 0, 0
	for i = 1, n do
		idx[i] = i
		total = total + pc[i]
		sum = sum + pp[i] * pc[i]
	end
	table.sort(idx, function(a, b) return pp[a] < pp[b] end)
	local function Q(q)
		local target, cum = q * total, 0
		for _, i in ipairs(idx) do
			cum = cum + pc[i]
			if cum >= target then
				return pp[i]
			end
		end
		return pp[idx[n]]
	end
	local q1, med, q3 = Q(0.25), Q(0.5), Q(0.75)
	local fence = q3 + 1.5 * (q3 - q1)
	local d = { min = pp[idx[1]], q1 = q1, med = med, q3 = q3, max = pp[idx[n]], mean = sum / total, n = n, out = {} }
	d.wh = d.max
	for k = n, 1, -1 do
		local v = pp[idx[k]]
		if v > fence then
			if v ~= d.out[#d.out] and #d.out < 3 then
				d.out[#d.out + 1] = v
			end
		else
			d.wh = v
			break
		end
	end
	for _, k in ipairs({ "min", "q1", "med", "q3", "wh", "max", "mean" }) do
		d[k] = math.floor(d[k] + 0.5)
	end
	for i, v in ipairs(d.out) do
		d.out[i] = math.floor(v + 0.5)
	end
	return d
end

-- A distribution as text, differences along the way up (small numbers): min:q1-min:med-q1:q3-med:wh-q3:max-wh
-- (empty: none above the fence) and, when full, :mean-min:n:the next outliers as max-o (the items store keeps the
-- short form, a watched item's daily the full one).
function P.DistText(d, full)
	if not d then
		return nil
	end
	local function B(v)
		return v > 0 and P.B36(v) or ""
	end
	local parts = { P.B36(d.min), B(d.q1 - d.min), B(d.med - d.q1), B(d.q3 - d.med), B(d.wh - d.q3), B(d.max - d.wh) }
	if full then
		parts[7], parts[8] = B(math.max(0, d.mean - d.min)), B(d.n)
		for i = 2, 3 do
			parts[7 + i] = d.out[i] and B(d.max - d.out[i]) or ""
		end
		while parts[#parts] == "" do
			parts[#parts] = nil
		end
	end
	return table.concat(parts, ":")
end

-- Its text as { min, q1, med, q3, wh, max, mean (nil: not kept), n (nil), out (outliers highest first: max first when
-- above the fence) } (nil: broken).
function P.DecodeDist(text)
	if type(text) ~= "string" or text == "" then
		return nil
	end
	local f, pos = {}, 1
	while true do
		local s = text:find(":", pos, true)
		f[#f + 1] = N36(text:sub(pos, (s or 0) - 1)) or 0
		if not s then
			break
		end
		pos = s + 1
	end
	if #f < 6 or not N36(text:match("^(%w+)")) then
		return nil
	end
	local d = { min = f[1] }
	d.q1 = d.min + f[2]
	d.med = d.q1 + f[3]
	d.q3 = d.med + f[4]
	d.wh = d.q3 + f[5]
	d.max = d.wh + f[6]
	d.out = {}
	if d.max > d.wh then
		d.out[1] = d.max
		for i = 9, 10 do
			if f[i] and f[i] > 0 and d.max - f[i] > d.wh then
				d.out[#d.out + 1] = d.max - f[i]
			end
		end
	end
	if #f >= 7 then
		d.mean = d.min + f[7]
		d.n = f[8] and f[8] > 0 and f[8] or nil
	end
	return d
end

-- "<day>,<a>,<b>;..." lists (flow, own): { { day, a, b }, ... }, only days of the last DAYS.
function P.DecodeDays(text, today)
	local list = {}
	if type(text) == "string" then
		for a, b, c in text:gmatch("(%w+),(%w*),(%w*)") do
			local day = N36(a)
			if day and day > today - DAYS then
				list[#list + 1] = { day, N36(b) or 0, N36(c) or 0 }
			end
		end
	end
	return list
end

-- Adds a and b to the day's numbers of such a list and gives its text (or nil: empty).
function P.AddDays(text, today, a, b)
	local list = P.DecodeDays(text, today)
	local hit
	for _, d in ipairs(list) do
		if d[1] == today then
			hit = d
		end
	end
	if not hit then
		hit = { today, 0, 0 }
		table.insert(list, 1, hit)
	end
	hit[2], hit[3] = hit[2] + a, hit[3] + b
	local parts = {}
	for _, d in ipairs(list) do
		parts[#parts + 1] = P.B36(d[1]) .. "," .. P.B36(d[2]) .. "," .. P.B36(d[3])
	end
	return parts[1] and table.concat(parts, ";") or nil
end

---------------------------------------------------------------------------
-- Houses
---------------------------------------------------------------------------

function P.Saved()
	local db = W.DB and W.DB()
	return db and type(db.prices) == "table" and db.prices or nil
end

-- The ruleset's part of a house key: Forever's sub-realms of one ruleset (normal, PvP, RP, RP-PvP, hardcore) share
-- their auction houses, each ruleset is a server of its own. "" on a normal server (the key builds since the game
-- stopped naming the realm use: "-Horde"), else "PvP", "RP", "RPPvP" (both rules), "Hardcore". Asked of the game once
-- a session (it doesn't change while logged in); a rule the game doesn't know, an error, a secret: not active.
P.RULE_ENUMS = { pvp = "PvPRuleset", rp = "RPRuleset", hardcore = "HardcoreRuleset" }

function P.RuleActive(name)
	local G = C_GameRules
	local rule = type(Enum) == "table" and type(Enum.GameRule) == "table" and Enum.GameRule[name] or nil
	if not (type(G) == "table" and type(G.IsGameRuleActive) == "function" and rule ~= nil) then
		return false
	end
	local ok, on = pcall(G.IsGameRuleActive, rule)
	return ok and not issecret(on) and on == true
end

function P.Ruleset()
	if P.ruleset == nil then
		local E = P.RULE_ENUMS
		local hardcore = P.RuleActive(E.hardcore)
		if not hardcore and type(C_GameRules) == "table" and type(C_GameRules.IsHardcoreActive) == "function" then
			local ok, on = pcall(C_GameRules.IsHardcoreActive)
			hardcore = ok and not issecret(on) and on == true
		end
		local pvp, rp = P.RuleActive(E.pvp), P.RuleActive(E.rp)
		P.ruleset = hardcore and "Hardcore" or (pvp and rp and "RPPvP") or (pvp and "PvP") or (rp and "RP") or ""
	end
	return P.ruleset
end

-- A house's key on this server: LT.REALM (none), the ruleset, the faction ("Horde", "Alliance", "Neutral").
function P.HouseKey(faction)
	return LT.REALM .. P.Ruleset() .. "-" .. faction
end

-- My faction's auction house: "<ruleset>-<faction>" (nil: the faction isn't known yet).
function P.HomeKey()
	local faction = Text(LT.Value(UnitFactionGroup, "player"))
	if faction and faction ~= "" then
		return P.HouseKey(faction)
	end
end

-- A house's saved table, made when missing.
function P.House(key)
	local saved = P.Saved()
	if not (saved and key) then
		return nil
	end
	local h = saved.houses[key]
	if type(h) ~= "table" then
		h = {}
		saved.houses[key] = h
	end
	for _, k in ipairs({ "items", "flow", "own", "friends", "scans", "daily", "sold", "friendSold", "unwatched", "who" }) do
		h[k] = type(h[k]) == "table" and h[k] or {}
	end
	return h
end

-- The auction house open now: a neutral one in the three goblin towns' zones, else my faction's.
function P.FindHouse()
	P.houseDue = false
	local key = P.HomeKey()
	local map = Number(LT.Value(C_Map.GetBestMapForUnit, "player"))
	for _ = 1, 8 do
		if not map then
			break
		end
		if NEUTRAL[map] then
			key = P.HouseKey("Neutral")
			break
		end
		local info = LT.Value(C_Map.GetMapInfo, map)
		map = type(info) == "table" and Number(info.parentMapID) or nil
	end
	P.openKey = key
end

-- An item's decoded entry in a house (kept while its text stays the same).
function P.Entry(key, item)
	local h = P.Saved() and P.Saved().houses[key]
	local text = type(h) == "table" and type(h.items) == "table" and h.items[item]
	if not text then
		return nil
	end
	local cache = P.decoded[key]
	if not cache then
		cache = {}
		P.decoded[key] = cache
	end
	local c = cache[item]
	if not (c and c[1] == text) then
		c = { text, P.Decode(text) }
		cache[item] = c
	end
	return c[2]
end

-- A new scan's answer for an item: the last scan, and the day's lowest. Gives the new text. An answer older than the
-- last one kept (a list read late, a browse page kept after a search) never replaces it: it only adds to its day's
-- lowest (and its distribution where the day has none); "none listed" from it changes nothing.
function P.Merge(e, t, low, qty, dist)
	e = e or { days = {} }
	local older = e.seen ~= nil and t < e.seen
	if not older then
		e.seen, e.low, e.qty = t, low, qty or 0
	end
	local today, kept = P.Today(t), {}
	local hit
	for _, d in ipairs(e.days) do
		if d[1] > today - LOW_DAYS then
			if d[1] == today then
				hit = d
			end
			if d[1] <= today - DAYS then
				d[4] = nil -- (an old day keeps its low only)
			end
			kept[#kept + 1] = d
		end
	end
	if low then
		if hit and older then
			hit[2], hit[4] = math.min(hit[2], low), hit[4] or dist
		elseif hit then
			hit[2], hit[3], hit[4] = math.min(hit[2], low), qty or 0, dist or hit[4]
		else
			table.insert(kept, 1, { today, low, qty or 0, dist })
		end
	end
	table.sort(kept, function(a, b) return a[1] > b[1] end)
	while #kept > LOW_DAYS do
		kept[#kept] = nil
	end
	e.days = kept
	return P.Encode(e)
end

-- A search's or scan's price for one, rounded to whole copper (a lowest under half a copper each is 0).
local function Whole(p)
	return p and math.floor(p + 0.5) or nil
end

function P.Store(key, item, low, qty, t)
	local h = P.House(key)
	if not h then
		return
	end
	t, low = t or time(), Whole(low)
	if P.WatchSet()[item] then
		P.Record(h, item, t, low, qty)
		if W.Share and W.Share.Searched then
			LT.Guard("W.Share.Searched", W.Share.Searched, key, item)
		end
	end
	h.items[item] = P.Merge(P.Decode(h.items[item]), t, low, qty)
	P.Changed()
end

---------------------------------------------------------------------------
-- What an item is worth
---------------------------------------------------------------------------

-- The time-weighted median of the daily lows: each day weighs 0.5^(age / HALF_LIFE).
function P.Value(days, today)
	local list, total = {}, 0
	for _, d in ipairs(days) do
		local age = today - d[1]
		if age >= 0 and age < DAYS then
			local w = 0.5 ^ (age / HALF_LIFE)
			list[#list + 1] = { d[2], w }
			total = total + w
		end
	end
	if not list[1] then
		return nil, 0
	end
	table.sort(list, function(a, b) return a[1] < b[1] end)
	local sum = 0
	for _, v in ipairs(list) do
		sum = sum + v[2]
		if sum >= total / 2 - 1e-9 then
			return v[1], #list
		end
	end
	return list[#list][1], #list
end

local function Median(values)
	table.sort(values)
	local n = #values
	if n % 2 == 1 then
		return values[(n + 1) / 2]
	end
	return (values[n / 2] + values[n / 2 + 1]) / 2
end

-- Prices jump too much to rank on: three or more days whose lows lie further from their median than half of
-- it (the median of the distances), or two days with one more than three times the other.
function P.Unstable(days, today)
	local lows = {}
	for _, d in ipairs(days) do
		if today - d[1] < DAYS then
			lows[#lows + 1] = d[2]
		end
	end
	if #lows == 2 then
		local a, b = math.min(lows[1], lows[2]), math.max(lows[1], lows[2])
		return b > 3 * math.max(a, 1)
	elseif #lows >= 3 then
		local m = Median(lows)
		local dist = {}
		for i, v in ipairs(lows) do
			dist[i] = math.abs(v - m)
		end
		return Median(dist) > 0.5 * math.max(m, 1)
	end
	return false
end

-- How sure: high (4+ days, steady, fresh, 3+ listed), medium (2+ days, steady, a day old at most), else low.
function P.Confidence(days, unstable, age, qty)
	if not unstable and days >= 4 and age <= STALE and (qty or 0) >= 3 then
		return "high"
	elseif not unstable and days >= 2 and age <= DAY then
		return "medium"
	end
	return "low"
end

-- About how many leave a day, and how likely a listing sells (see the file's head and docs/whypoor.md).
function P.Flow(h, item, today)
	local perDay, sells
	local gone, span = 0, 0
	for _, d in ipairs(P.DecodeDays(h.flow[item], today)) do
		gone, span = gone + d[2], span + d[3]
	end
	if span >= FLOW_SPAN_MIN then
		perDay = gone * DAY / span
	end
	local sold, expired = 0, 0
	for _, d in ipairs(P.DecodeDays(h.own[item], today)) do
		sold, expired = sold + d[2], expired + d[3]
	end
	if sold + expired >= OWN_MIN then
		sells = sold / (sold + expired)
	end
	return perDay, sells, sold, expired
end

-- A friend's entry: { seen, value, low, qty, days, unstable, at, name }.
function P.FriendEntry(h, item)
	local text = h and h.friends[item]
	if type(text) ~= "string" then
		return nil
	end
	local nums, name = text:match("^([^;]*);(.*)$")
	local a, b, c, d, e, f, g = (nums or ""):match("^(%w*),(%w*),(%w*),(%w*),(%w*),(%w*),(%w*)$")
	if not (N36(a) and name) then
		return nil
	end
	return { seen = N36(a), value = N36(b), low = N36(c), qty = N36(d) or 0, days = N36(e) or 0, unstable = f == "1",
		at = N36(g), name = name }
end

-- The contract's P.Get: my faction's auction house (P.HomeKey).
function P.Get(item)
	local key = P.HomeKey()
	local h = key and P.Saved() and P.Saved().houses[key]
	if type(h) ~= "table" or type(item) ~= "number" then
		return nil
	end
	P.House(key)
	local now = time()
	local today = P.Today(now)
	local e = P.Entry(key, item)
	local fr = P.FriendEntry(h, item)
	if not (e or fr) then
		return nil
	end
	local r = {}
	r.perDay, r.sells = P.Flow(h, item, today)
	if e and not (fr and fr.seen > e.seen) then
		r.low, r.qty, r.seen = e.low, e.qty, e.seen
		r.value, r.days = P.Value(e.days, today)
		r.unstable = P.Unstable(e.days, today)
		r.confidence = P.Confidence(r.days, r.unstable, now - e.seen, e.qty)
	else
		r.low, r.qty, r.seen, r.value, r.days, r.unstable = fr.low, fr.qty, fr.seen, fr.value, fr.days, fr.unstable
		r.friend = fr.name
		local c = P.Confidence(r.days, r.unstable, now - fr.seen, fr.qty)
		r.confidence = c == "high" and "medium" or c -- (a friend's: never high)
	end
	return r
end

-- Margins' old shape: { p (the last scan's lowest for one; nil: none listed), q, t } or nil (never seen).
function P.AHPrice(item)
	local key = P.HomeKey()
	local e = key and P.Entry(key, item)
	return e and { p = e.low, q = e.qty, t = e.seen } or nil
end

function P.LastScan()
	local key = P.HomeKey()
	local h = key and P.Saved() and P.Saved().houses[key]
	return type(h) == "table" and h.scan or nil
end

function P.IsOpen()
	return P.ahOpen
end

---------------------------------------------------------------------------
-- Vendors, selling, the deposit
---------------------------------------------------------------------------

function P.Ask(item)
	if not P.asked[item] then
		P.asked[item] = true
		pcall(C_Item.RequestLoadItemDataByID, item)
	end
end

-- What a vendor pays for one (0: vendors don't buy it), nil while the client doesn't know the item yet.
function P.Vendor(item)
	local ok, name, _, _, _, _, _, _, _, _, _, price = pcall(C_Item.GetItemInfo, ("item:%d"):format(item))
	if ok and Text(name) and Number(price) then
		return price
	end
	P.Ask(item)
end

-- What a vendor asks for one: seen at a merchant (2nd: true), else Data/Recipes.lua's list (false).
function P.VendorBuy(item)
	local saved = P.Saved()
	local seen = saved and saved.vendor[item]
	if Number(seen) then
		return seen, true
	end
	local list = ns.RecipeData and ns.RecipeData.vendor
	local p = list and list[item]
	if type(p) == "number" then
		return p, false
	end
end

-- The duration the player last picked in the auction house (its own CVar), else the first.
function P.Duration()
	local d = tonumber(Text(LT.Value(GetCVar, "auctionHouseDurationDropdown")) or "")
	return d and d >= 1 and d <= 3 and math.floor(d) or 1
end

-- Rounded like the auction house shows it: to silver when the game doesn't take copper.
local function RoundDeposit(d)
	if LT.Value(C_AuctionHouse.SupportsCopperValues) == false then
		return math.ceil(d / 100) * 100
	end
	return d
end

-- Where an item is in my bags (an ItemLocation), or nil.
function P.InBags(item)
	if not (C_Container and ItemLocation) then
		return nil
	end
	for bag = 0, 4 do
		local slots = Number(LT.Value(C_Container.GetContainerNumSlots, bag)) or 0
		for slot = 1, slots do
			if Number(LT.Value(C_Container.GetContainerItemID, bag, slot)) == item then
				return ItemLocation:CreateFromBagAndSlot(bag, slot)
			end
		end
	end
end

-- The game's deposit for n with the auction house open (an item in my bags, else as a commodity by its ID).
function P.AskDeposit(item, n, dur)
	local A = C_AuctionHouse
	local loc = P.InBags(item)
	if loc and A.GetItemCommodityStatus and A.CalculateItemDeposit then
		local status = LT.Value(A.GetItemCommodityStatus, loc)
		local commodity = Enum and Enum.ItemCommodityStatus and Enum.ItemCommodityStatus.Commodity or 2
		if status ~= commodity then
			return Number(LT.Value(A.CalculateItemDeposit, loc, dur, n))
		end
	end
	return A.CalculateCommodityDeposit and Number(LT.Value(A.CalculateCommodityDeposit, item, dur, n)) or nil
end

-- The deposit for n: the game's with the auction house open (2nd: "game"); closed, what the game said for this
-- item at this duration before, for the same n or, once the game's deposit for more than one was seen to be n
-- times the one for one, scaled (2nd: "seen"); else nil. Rounded as the auction house shows it.
function P.Deposit(item, n)
	n = math.max(1, math.floor(n or 1))
	local saved = P.Saved()
	local dur = P.Duration()
	if P.ahOpen and saved then
		local dn = P.AskDeposit(item, n, dur)
		if dn then
			local d1 = n == 1 and dn or P.AskDeposit(item, 1, dur)
			if d1 then
				saved.deposit[item] = table.concat({ dur, P.B36(d1), P.B36(n), P.B36(dn) }, ",")
			end
			return RoundDeposit(dn), "game"
		end
	end
	local text = saved and saved.deposit[item]
	local d, a, b, c = (text or ""):match("^(%d),(%w+),(%w+),(%w+)$")
	if tonumber(d) ~= dur then
		return nil
	end
	local d1, seenN, dn = N36(a), N36(b), N36(c)
	if n == seenN then
		return RoundDeposit(dn), "seen"
	elseif n == 1 then
		return RoundDeposit(d1), "seen"
	elseif seenN > 1 and dn == seenN * d1 then
		return RoundDeposit(d1 * n), "seen"
	end
end

-- What selling n on the auction house brings: the unit price is the lower of the last scan's lowest and the
-- value (the value alone when none is listed), less the 5% cut; when how likely it sells is known (my own
-- auctions) and the deposit too, the deposit lost on what doesn't sell comes off:
--   sells * n * unit * (1 - cut) - (1 - sells) * deposit
-- Returns the copper (nil: no price), the unit price, the sell chance used (nil: assumed to sell) and the
-- deposit counted (nil: none).
function P.AHSale(item, n)
	n = n or 1
	local g = P.Get(item)
	if not g then
		return nil
	end
	local unit = g.value
	if g.low and (not unit or g.low < unit) then
		unit = g.low
	end
	if not unit then
		return nil
	end
	local gross = n * unit * (1 - AH_CUT)
	local deposit = g.sells and P.Deposit(item, n)
	if g.sells and deposit then
		return g.sells * gross - (1 - g.sells) * deposit, unit, g.sells, deposit
	end
	return gross, unit, nil, nil
end

-- The better way to sell n: "vendor" | "ah" | nil, the copper, and why:
--   "no-price" (neither known), "vendor-only" (no auction house price), "ah-only" (vendors don't buy it or its
--   sell price isn't known yet), "ah-unstable" (vendor, since the auction house's prices jump), "vendor-more",
--   "ah-more" (a tie goes to the vendor: it's certain).
function P.Best(item, n)
	n = n or 1
	local each = P.Vendor(item)
	local vendor = each and each > 0 and each * n or nil
	local ah = P.AHSale(item, n)
	if not (vendor or ah) then
		return nil, nil, "no-price"
	elseif not ah then
		return "vendor", vendor, "vendor-only"
	elseif not vendor then
		return "ah", ah, "ah-only"
	end
	local g = P.Get(item)
	if g and g.unstable then
		return "vendor", vendor, "ah-unstable"
	elseif ah > vendor then
		return "ah", ah, "ah-more"
	end
	return "vendor", vendor, "vendor-more"
end

---------------------------------------------------------------------------
-- The driver
---------------------------------------------------------------------------

P.driver = CreateFrame("Frame")
P.driver:Hide()

function P.Wake()
	if P.running then
		P.driver:Show()
	end
end

-- In a coroutine: gives the frame back once READ_MS are used.
function P.Yield()
	local now = Clock()
	if P.sliceStart and now and now - P.sliceStart >= READ_MS then
		coroutine.yield()
	end
end

-- Runs a coroutine for this frame's slice; true while it has more to do.
function P.Resume(co, ...)
	P.sliceStart = Clock()
	local ok, err = coroutine.resume(co, ...)
	if not ok then
		geterrorhandler()(err)
		return false
	end
	return coroutine.status(co) ~= "dead"
end

-- A short chat line about the auction house scans (setting scanNotes, on by default).
function P.Note(msg)
	local m = W.module
	if m and m.enabled and type(m.db) == "table" and m.db.scanNotes ~= false then
		P.noted = true
		LT.Print(msg, "WhyPoor?")
	end
end

function P.Tick()
	if P.merchantDue then
		P.ReadMerchant()
	end
	if P.houseDue then
		P.FindHouse()
	end
	if P.ownedDue then
		P.ReadOwned()
	end
	if P.notes[1] then
		P.HandleNotes()
	end
	local fight = LT.InFight()
	local now = GetTime()
	local scan = P.scan
	if scan and not fight then
		if scan.kind == "search" then
			if not P.ahOpen then
				P.Finish(scan)
			else
				P.SearchStep(scan, now)
			end
		else
			P.ReplicateStep(scan, now)
		end
	elseif scan and not P.ahOpen and not scan.committing then
		P.Finish(scan)
	end
	-- Another addon asked the game for a full scan: read as soon as nothing of ours runs.
	if P.foreign and not fight and not P.scan and P.ahOpen then
		P.StartForeign(now)
	end
	-- The player's own searches (and the Sell tab's): their answers are prices too.
	if next(P.seen) and not fight then
		P.ReadSeen(now)
	end
	-- Browse lists someone else asked for (Auctionator's default scan, the Buy tab): their prices too.
	if P.browse and not fight then
		P.BrowseStep(now)
	end
	-- The auction house opened: a full scan when the game allows one again (WhyPoor? on, its setting autoScan;
	-- Margins alone scans when asked, as it always did). One request, read locally: the auction house stays
	-- usable. Within the 15 minutes nothing is asked, but a list of ours the house closed on is read now.
	if P.autoScan and not fight and not P.scan and not P.foreign then
		P.autoScan = false
		local m = W.module
		if P.ahOpen and m and m.enabled and type(m.db) == "table" and m.db.autoScan ~= false then
			if not P.ScanFull() then
				P.ResumeHeld()
			end
		end
	end
	if P.ownedAsk and P.ahOpen and not fight and not (P.scan and P.scan.inflight) then
		P.AskOwned(now)
	end
	if P.job and not fight and not P.scan then -- (one at a time: the scan writes what it goes over)
		if not P.Resume(P.job) then
			P.job = nil
		end
	end
	if P.scan then
		P.ShowProgress()
	end
	if not P.Busy() then
		P.driver:Hide()
	end
end

-- The scan progress window (ScanWindow.lua) looks again; it's loaded after this file.
function P.ShowProgress()
	local w = W.ScanWindow
	if w then
		LT.Guard("W.ScanWindow", w.Refresh)
	end
end

P.driver:SetScript("OnUpdate", function()
	LT.Guard("W.PricesTick", P.Tick)
end)

-- Whether the browse reader has work: rows to take or keep, a whole list to say so of, a closed session to drop.
function P.BrowseBusy()
	local b = P.browse
	return b ~= nil and (b.co ~= nil or b.batches[1] ~= nil or next(b.pending) ~= nil or b.sweep ~= nil or b.closed
		or P.BrowseWhole(b))
end

-- Whether the driver has work.
function P.Busy()
	return (P.scan or P.merchantDue or P.houseDue or P.ownedDue or P.notes[1] or P.job or P.autoScan or P.foreign
		or next(P.seen) or (P.ownedAsk and P.ahOpen) or P.BrowseBusy()) and true or false
end

---------------------------------------------------------------------------
-- Searching item by item
---------------------------------------------------------------------------

local SORTS = { { sortOrder = Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price or 0, reverseSort = false } }

-- Our own requests to the auction house go through here, so the hooks (P.Hook) tell them from the player's and
-- other addons'. True when the call went through.
function P.Ask(fn, ...)
	P.asking = true
	local ok = pcall(fn, ...)
	P.asking = false
	return ok
end

-- The item's key for a search: gear by its item level (the game's, else P.levelHint's: Margins' recipe), the
-- rest without (as the auction house lists them).
function P.ItemKey(item)
	local A = C_AuctionHouse
	local ok, _, _, _, _, _, class = pcall(C_Item.GetItemInfoInstant, item)
	local level = 0
	if ok and (class == 2 or class == 4) then -- (weapons, armour)
		local okLevel, ilvl = pcall(C_Item.GetDetailedItemLevelInfo, item)
		level = okLevel and Number(ilvl) or 0
		if level == 0 and P.levelHint then
			local okHint, hint = pcall(P.levelHint, item)
			level = okHint and Number(hint) or 0
		end
	end
	local made, key = pcall(A.MakeItemKey, item, level)
	return made and type(key) == "table" and key or nil
end

-- An item's search answer: the lowest buyout for one (my own auctions left out) and how many are listed. rows:
-- how many rows of an item (not commodity) search are looked at (default SEARCH_ROWS: ours are sorted by price).
function P.ReadResults(item, key, rows)
	local A = C_AuctionHouse
	local best
	local n = Number(LT.Value(A.GetNumCommoditySearchResults, item)) or 0
	if n > 0 then
		for i = 1, math.min(n, SEARCH_ROWS) do
			local row = LT.Value(A.GetCommoditySearchResultInfo, item, i)
			local unit, count = type(row) == "table" and Number(row.unitPrice), type(row) == "table" and Number(row.quantity)
			if unit and unit > 0 and count and (Number(row.numOwnerItems) or 0) < count then
				best = math.min(best or math.huge, unit)
			end
		end
		return best, Number(LT.Value(A.GetCommoditySearchResultsQuantity, item)) or 0
	end
	n = key and Number(LT.Value(A.GetNumItemSearchResults, key)) or 0
	for i = 1, math.min(n, rows or SEARCH_ROWS) do
		local row = LT.Value(A.GetItemSearchResultInfo, key, i)
		local buyout, count = type(row) == "table" and Number(row.buyoutAmount), type(row) == "table" and Number(row.quantity)
		if buyout and buyout > 0 and count and count > 0 and row.containsOwnerItem ~= true then
			best = math.min(best or math.huge, buyout / count)
		end
	end
	return best, n > 0 and (Number(LT.Value(A.GetItemSearchResultsQuantity, key)) or 0) or 0
end

-- Searches these items, one at a time. opts: { front = true (before what a search scan has left), spell (for
-- Margins' status) }. False when the auction house is closed, the engine off or a full scan runs.
function P.ScanItems(items, opts)
	opts = opts or {}
	if not (P.running and P.ahOpen and type(items) == "table") then
		return false
	end
	if P.houseDue then
		P.FindHouse() -- (opened this frame)
	end
	local scan = P.scan
	if scan and scan.kind == "search" then
		if opts.front then
			for k = #items, 1, -1 do
				table.insert(scan.items, scan.i, items[k])
			end
		else
			for _, item in ipairs(items) do
				scan.items[#scan.items + 1] = item
			end
		end
		scan.total = scan.total + #items
		scan.spell = opts.spell or scan.spell
		return true
	elseif scan then
		return false
	end
	local copy = {}
	for k, item in ipairs(items) do
		copy[k] = item
	end
	P.scan = { kind = "search", items = copy, i = 1, total = #items, done = 0, spell = opts.spell,
		key = P.openKey or P.HomeKey() }
	P.Wake()
	return true
end

function P.SearchStep(scan, now)
	local A = C_AuctionHouse
	local f = scan.inflight
	if f then
		if (f.came and now - f.came >= SETTLE) or now - f.sent >= QUERY_WAIT then
			if f.came then
				P.Store(scan.key, f.item, P.ReadResults(f.item, f.key)) -- (no rows: none listed)
			end -- (no answer: the old price stays; rows still there would be an earlier search's)
			scan.inflight, scan.done = nil, scan.done + 1
		end
		return
	end
	local item = scan.items[scan.i]
	if not item then
		P.Finish(scan)
		return
	end
	-- polite: the Post button and the player's searches need the same throttle, so a search
	-- only POLITE_GAP after our last, never within IDLE of the player's own request or while they list an auction
	local paused = P.Paused(now)
	scan.paused = paused or nil
	local ready = LT.Value(A.IsThrottledMessageSystemReady)
	if paused or now - P.lastSend < POLITE_GAP or ready == false then
		return
	end
	scan.i = scan.i + 1
	local key = P.ItemKey(item)
	if not (key and P.Ask(A.SendSearchQuery, key, SORTS, true)) then
		scan.done = scan.done + 1
		return
	end
	P.lastSend = now
	scan.inflight = { item = item, key = key, sent = now }
end

-- The player's own searches (Blizzard's Buy and Sell tabs, other addons): each answer read once it settled, like
-- one of ours. A commodity's rows come cheapest first; an item's in the player's sort, so only a complete
-- answer (every row there) is read, all of it.
function P.ReadSeen(now)
	local A = C_AuctionHouse
	local key = P.openKey or P.HomeKey()
	for item, s in pairs(P.seen) do
		if now - s.at >= SETTLE then
			P.seen[item], P.seenN = nil, P.seenN - 1
			if P.ahOpen then
				if (Number(LT.Value(A.GetNumCommoditySearchResults, item)) or 0) > 0 then
					P.Store(key, item, P.ReadResults(item))
				elseif s.key and A.HasFullItemSearchResults and LT.Value(A.HasFullItemSearchResults, s.key) == true then
					local n = Number(LT.Value(A.GetNumItemSearchResults, s.key)) or 0
					if n > 0 then -- (no rows: it may be a key of another item level, nothing to say)
						P.Store(key, item, P.ReadResults(item, s.key, n))
					end
				end
			end
			return -- (one a frame)
		end
	end
end

-- The hooks on the auction house's requests (once, at the engine's start): ours go through P.Ask; anyone else's is
-- the player's (or another addon's) and our item-by-item searches hold back for it (P.acted, P.Paused). Their
-- browse search starts a browse session (P.BrowseAsked). Another addon's ReplicateItems is read too (P.Foreign).
-- Post-hooks: the game's and other addons' calls aren't touched.
local PLAYER_CALLS = { "SendSearchQuery", "SendSellSearchQuery", "SendBrowseQuery", "RequestMoreBrowseResults",
	"RequestMoreItemSearchResults", "RequestMoreCommoditySearchResults", "RefreshItemSearchResults",
	"RefreshCommoditySearchResults", "PostItem", "PostCommodity", "PlaceBid", "StartCommoditiesPurchase",
	"ConfirmCommoditiesPurchase", "CancelAuction", "QueryOwnedAuctions", "QueryBids" }
function P.Hook()
	local A = C_AuctionHouse
	if P.hooked or type(A) ~= "table" then
		return
	end
	P.hooked = true
	for _, name in ipairs(PLAYER_CALLS) do
		if type(A[name]) == "function" then
			hooksecurefunc(A, name, function(arg)
				if not P.asking and P.running then
					P.Acted(name, arg)
				end
			end)
		end
	end
	if type(A.ReplicateItems) == "function" then
		hooksecurefunc(A, "ReplicateItems", function()
			if not P.asking and P.running then
				P.Foreign()
			end
		end)
	end
end

-- Someone else's request to the auction house (only a note: the driver does the rest). A browse search starts a
-- browse session (its query says whether it's the whole house).
function P.Acted(name, arg)
	P.acted = GetTime()
	if name == "SendBrowseQuery" and P.ahOpen then
		P.BrowseAsked(arg)
	end
end

function P.Finish(scan)
	if P.scan == scan then
		P.scan = nil
	end
	if scan.kind == "replicate" then
		local kind = scan.committing and "done" or scan.abortSecs and "aborted" or "cancelled"
		P.lastEnd = { kind = kind, n = scan.n or 0, at = GetTime(), secs = scan.abortSecs, came = scan.came ~= nil }
		if scan.committing then
			P.Note((scan.foreign and L["Auction house: another addon's full scan read (%d items)."]
				or scan.held and L["Auction house: scan done from the game's current list (%d items)."]
				or L["Auction house: scan done (%d items)."]):format(scan.n or 0))
		end
	end
	P.Changed()
	P.ShowProgress()
	if W.Alerts and W.Alerts.Scanned then LT.Guard("W.Alerts.Scanned", W.Alerts.Scanned, scan) end -- (Alerts.lua)
end

function P.Cancel()
	if P.scan and not P.scan.committing then
		P.scan = nil
		P.Changed()
	end
end

---------------------------------------------------------------------------
-- The whole auction house at once
---------------------------------------------------------------------------

-- Whether the game allows a full scan now, and when it will (time()).
function P.CanReplicate()
	local saved = P.Saved()
	local last = saved and Number(saved.replicated) or 0
	local at = last + REPLICATE_GAP
	return C_AuctionHouse.ReplicateItems ~= nil and time() >= at, at
end

-- A full scan (ReplicateItems) if the game allows it again (manual: the scan button's, asked whenever the game
-- might answer: our 15 minutes aren't waited for). fallback: a function giving items to search instead when it
-- doesn't answer (or the answer is empty). True when it started. "replicated" is kept when the game's answer
-- comes (the event), not when it was asked: an aborted one that got no answer doesn't hold the next back.
function P.ScanFull(fallback, manual)
	if not (P.running and P.ahOpen) or P.scan or not (manual or P.CanReplicate()) then
		return false
	end
	if C_AuctionHouse.ReplicateItems == nil then
		return false
	end
	if P.houseDue then
		P.FindHouse() -- (opened this frame)
	end
	local before = P.HeldCount() -- (a list the game holds already: only a different size later counts as its answer)
	if not P.Ask(C_AuctionHouse.ReplicateItems) then
		return false
	end
	local saved = P.Saved()
	if saved then
		saved.unread = nil -- (the game's list will be a new one)
	end
	P.lastEnd, P.held, P.foreign = nil, nil, nil
	P.scan = { kind = "replicate", waiting = true, sent = GetTime(), began = GetTime(), asked = time(), total = 0,
		done = 0, fallback = fallback, key = P.openKey or P.HomeKey(), before = before, seen = before }
	P.Note(L["Auction house: scanning..."])
	P.Wake()
	P.Changed()
	P.ShowProgress()
	return true
end

-- How many listings the game holds from a full scan (its answer to ReplicateItems, whoever asked: other addons
-- ask it too). 0 when there is none or the call isn't there.
function P.HeldCount()
	local get = C_AuctionHouse.GetNumReplicateItems
	return get and Number(LT.Value(get)) or 0
end

-- The game answered the full scan (the event, or its list changing size and holding still): its limit counts
-- from this ask.
function P.ReplicateAnswered(scan)
	if scan.came then
		return
	end
	scan.came = GetTime()
	local saved = P.Saved()
	if saved then
		saved.replicated = scan.asked or time()
	end
end

-- While a full scan waits: the event may come late or not at all (a big auction house), but the list is there
-- once the game has it. A list of the same size as before we asked is no proof (it may be an older one).
function P.PollReplicate(scan, now)
	local n = P.HeldCount()
	if n ~= scan.seen then
		scan.seen, scan.moved = n, now
	end
	if n > 0 and n ~= scan.before and now - (scan.moved or now) >= POLL_STABLE then
		P.ReplicateAnswered(scan)
	end
end

-- The player's choice (the button after a silent scan): read the list the game holds now, as it is. It is not
-- from our ask, so the 15 minutes' stamp stays as it is.
function P.ReadHeld()
	if not (P.running and P.ahOpen) or P.scan or not C_AuctionHouse.GetReplicateItemInfo then
		return false
	end
	local n = P.HeldCount()
	if n <= 0 then
		P.held = nil
		return false
	end
	if P.houseDue then
		P.FindHouse()
	end
	P.lastEnd, P.held = nil, nil
	P.scan = { kind = "replicate", waiting = true, held = true, sent = GetTime(), began = GetTime(), came = GetTime(),
		total = 0, done = 0, key = P.openKey or P.HomeKey() }
	P.Note(L["Auction house: reading the game's current list..."])
	P.Wake()
	P.Changed()
	P.ShowProgress()
	return true
end

-- Another addon asked for a full scan (the ReplicateItems hook): its answer is read too, as soon as nothing else
-- of ours runs. The game's 15 minutes count from that ask as from ours.
function P.Foreign()
	if not (P.running and P.ahOpen) then
		return
	end
	local scan = P.scan
	if scan and scan.kind == "replicate" and not scan.committing and not scan.co then
		return -- (ours waits for the game's list already: the same answer)
	end
	P.foreign = { sent = GetTime(), asked = time(), before = P.HeldCount() }
	P.Wake()
end

-- The driver: starts reading another addon's full scan (P.Foreign) once nothing else of ours runs.
function P.StartForeign(now)
	local f = P.foreign
	P.foreign = nil
	if now - f.sent >= FULL_CAP then
		return
	end
	if P.houseDue then
		P.FindHouse()
	end
	P.lastEnd, P.held = nil, nil
	P.scan = { kind = "replicate", waiting = true, foreign = true, sent = f.sent, began = GetTime(), asked = f.asked,
		total = 0, done = 0, key = P.openKey or P.HomeKey(), before = f.before, seen = f.before }
	if f.came then
		P.ReplicateAnswered(P.scan)
	end
	P.Note(L["Auction house: another addon asked for a full scan, WhyPoor? reads it too..."])
	P.Changed()
	P.ShowProgress()
end

-- Opening the auction house within the game's 15 minutes after ours was answered but closed before it was read:
-- the game still holds that list (the same size as it was), so it's read now without asking again. True when
-- it started.
function P.ResumeHeld()
	local saved = P.Saved()
	local u = saved and type(saved.unread) == "table" and saved.unread
	if not u or not (P.running and P.ahOpen) or P.scan or not C_AuctionHouse.GetReplicateItemInfo then
		return false
	end
	if time() - (Number(u.at) or 0) >= REPLICATE_GAP or Number(u.n) ~= P.HeldCount() or P.HeldCount() <= 0 then
		saved.unread = nil
		return false
	end
	saved.unread = nil
	if P.houseDue then
		P.FindHouse()
	end
	P.lastEnd, P.held = nil, nil
	P.scan = { kind = "replicate", waiting = true, held = true, resumed = true, sent = GetTime(), began = GetTime(),
		came = GetTime(), at = Number(u.at), total = 0, done = 0, key = P.openKey or P.HomeKey() }
	P.Note(L["Auction house: reading the full scan the game still holds (the auction house closed before it was read)..."])
	P.Wake()
	P.Changed()
	P.ShowProgress()
	return true
end

function P.Fallback(scan)
	P.scan = nil
	if scan.foreign then -- (another addon's scan we only listened to: no answer is its business, not a note)
		P.ShowProgress()
		P.Changed()
		return
	end
	-- (a full scan that keeps nothing says so: no answer in time, or an empty one)
	local silent = not scan.came
	local held = silent and P.HeldCount() or 0
	if held > 0 then
		P.held = { n = held }
		P.lastEnd = { kind = "held", n = held, at = GetTime() }
		P.Note(L["Auction house: the game didn't answer (probably a full scan ran in the last 15 minutes, possibly from another addon). Its current list has %d listings: the Use game's list button reads it."]:format(held))
	elseif silent then
		P.lastEnd = { kind = "noanswer", n = 0, at = GetTime() }
		P.Note(L["Auction house: the game gave no answer in %d seconds, nothing was kept."]:format(math.floor(GetTime() - scan.sent + 0.5)))
	else
		P.lastEnd = { kind = "empty", n = 0, at = GetTime() }
		P.Note(L["Auction house: the game's answer was empty, nothing was kept."])
	end
	P.ShowProgress()
	local items = scan.fallback and scan.fallback()
	if type(items) == "table" then
		P.ScanItems(items)
	end
	P.Changed()
end

function P.ReplicateStep(scan, now)
	if scan.waiting then
		if not P.ahOpen then
			P.Finish(scan)
			return
		end
		if not scan.came then
			P.PollReplicate(scan, now)
		end
		if scan.came and now - scan.came >= SETTLE then
			scan.waiting = false
			scan.n = Number(LT.Value(C_AuctionHouse.GetNumReplicateItems)) or 0
			scan.total, scan.t = scan.n, scan.at or time() -- (at: a list held since then, P.ResumeHeld)
			if scan.n == 0 or not C_AuctionHouse.GetReplicateItemInfo then
				P.Fallback(scan)
			else
				scan.co = coroutine.create(P.ReadAll)
			end
		elseif not scan.came and (now - math.max(scan.sent, scan.moved or 0) >= FULL_WAIT or now - scan.sent >= FULL_CAP) then
			P.Fallback(scan) -- (no answer; a list still growing gets longer, up to the cap)
		end
		return
	end
	if not scan.committing and not P.ahOpen then
		P.Finish(scan) -- (closed while reading: nothing kept of it)
		return
	end
	if not P.Resume(scan.co, scan) then
		P.Finish(scan)
	end
end

-- Reading the browse list (Auctionator's default scan, the player's own browsing). The game's browse list answers a
-- browse search (C_AuctionHouse.SendBrowseQuery, more with RequestMoreBrowseResults), 500 item keys a page, each
-- with its lowest price (minPrice; my own listings included: the rows don't say) and how many are listed
-- (totalQuantity). Auctionator's default scan is an empty browse search paged to the end; the Buy tab's searches are
-- browse searches too. WhyPoor? asks none of its own (its price check button is gone): it reads what someone else
-- asked, as the rows come, so it costs no traffic. The events only queue the rows (P.BrowseEvent); the driver takes
-- BROWSE_ROWS a frame into the session's items (P.TakeBrowse), and once the list held still BROWSE_SETTLE (or the
-- house closed) keeps what's new (P.KeepBrowse: a coroutine, 2 ms a frame, never while one of our scans or the prune
-- job runs: they go over the same items). Each item is kept like a single search's answer, at the time its row was
-- read (never older over newer: P.Merge). A whole list (P.WholeQuery: an empty search, no filters but qualities, read
-- to the end, not refreshed meanwhile) also says "none listed" for the items it didn't have, at the time it was
-- asked. Nothing of it is offered to friends as a scan of the house (h.scan stays the last full scan's): only the
-- items a friend watches go to them, as after a search (Share.lua's S.Searched, the wf points).
local BROWSE_ROWS = 500   -- browse rows taken a frame at most
local BROWSE_SETTLE = 2   -- the list held still this long: what's new is kept
P.BROWSE_ROWS, P.BROWSE_SETTLE = BROWSE_ROWS, BROWSE_SETTLE

-- Whether a browse search is the whole auction house: no search text, no item classes, no level range, and no
-- filter but qualities (all of them or none: the game's defaults).
function P.WholeQuery(q)
	if type(q) ~= "table" then
		return false
	end
	if (q.searchString ~= nil and q.searchString ~= "") or (Number(q.minLevel) or 0) > 0 or (Number(q.maxLevel) or 0) > 0 then
		return false
	end
	if type(q.itemClassFilters) == "table" and next(q.itemClassFilters) ~= nil then
		return false
	end
	local filters = type(q.filters) == "table" and q.filters or {}
	if filters[1] == nil then
		return true
	end
	local enum = Enum and Enum.AuctionHouseFilter
	if type(enum) ~= "table" then
		return false
	end
	local quality, all = {}, 0
	for name, v in pairs(enum) do
		if type(name) == "string" and name:find("Quality$") then
			quality[v], all = true, all + 1
		end
	end
	local n, seen = 0, {}
	for _, v in ipairs(filters) do
		if not quality[v] then
			return false
		end
		if not seen[v] then
			seen[v], n = true, n + 1
		end
	end
	return n == all
end

-- A new browse session: someone asked the game for a browse list (P.Acted), or its answer came without us seeing
-- the ask (whole: unknown, so no). A whole list read before still says "none listed" (b.sweep) when it's kept.
function P.BrowseAsked(query, unseen)
	if P.houseDue then
		P.FindHouse() -- (opened this frame)
	end
	local b = P.browse
	if not b then
		b = { batches = {}, pending = {} }
		P.browse = b
	elseif not b.sweep and P.BrowseWhole(b) then
		b.sweep = { found = b.found, t = b.t0, key = b.key }
	end
	b.key, b.t0 = P.openKey or P.HomeKey(), time()
	b.whole = not unseen and P.WholeQuery(query)
	b.found, b.started, b.dirty, b.full, b.closed, b.last = {}, false, false, false, false, GetTime()
	b.bi = b.bi or 1
	P.Wake()
	return b
end

-- Whether a browse session read the whole auction house.
function P.BrowseWhole(b)
	return b.whole and b.started and b.full and not b.dirty and next(b.found) ~= nil
end

-- The browse list's events: the first UPDATED after an ask is its answer (its rows copied once), ADDED brings each
-- further page with it. A later UPDATED is the list refreshed or replaced by an ask we didn't see: not whole any more.
function P.BrowseEvent(event, added)
	if not P.ahOpen then
		return
	end
	local b = P.browse
	local rows
	if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then
		if not b or b.closed then
			b = P.BrowseAsked(nil, true)
		end
		if b.started then
			b.dirty, b.last = true, GetTime()
			return
		end
		b.started = true
		rows = LT.Value(C_AuctionHouse.GetBrowseResults)
	elseif b and b.started and not b.closed then
		rows = added
	else
		return -- (a page of a list we never had the start of)
	end
	if type(rows) == "table" and rows[1] then
		b.batches[#b.batches + 1] = { rows = rows, found = b.found, t = time() }
	end
	b.full = LT.Value(C_AuctionHouse.HasFullBrowseResults) == true
	b.last = GetTime()
	P.Wake()
end

-- Browse rows into their session's items (BROWSE_ROWS a frame): per item the lowest minPrice of its item keys and
-- their quantities added. Each item read is due to be kept (b.pending).
function P.TakeBrowse(b)
	local batch = b.batches[1]
	local rows, found, pending = batch.rows, batch.found, b.pending
	local i, last = b.bi, math.min(#rows, b.bi + BROWSE_ROWS - 1)
	for j = i, last do
		local r = rows[j]
		local key = type(r) == "table" and r.itemKey
		local item = type(key) == "table" and Number(key.itemID)
		local qty, price = type(r) == "table" and Number(r.totalQuantity), type(r) == "table" and Number(r.minPrice)
		if item and qty and qty > 0 and price and price > 0 then
			local f = found[item]
			if not f then
				f = { q = 0 }
				found[item] = f
			end
			f.q, f.p, f.t = f.q + qty, math.min(f.p or math.huge, price), batch.t
			pending[item] = f
		end
	end
	if last >= #rows then
		table.remove(b.batches, 1)
		b.bi = 1
	else
		b.bi = last + 1
	end
end

-- The browse reader's turn on the driver: rows first, then (the list still, nothing of ours going over the items)
-- keeping them; a closed house's session goes once all of it is kept.
function P.BrowseStep(now)
	local b = P.browse
	if b.co then
		if P.scan or P.job then
			return
		end
		if not P.Resume(b.co, b.keeping, b.sweeping) then
			b.co, b.keeping, b.sweeping = nil, nil, nil
		end
		return
	end
	if b.batches[1] then
		P.TakeBrowse(b)
		return
	end
	local whole = not b.sweep and P.BrowseWhole(b)
	if not (next(b.pending) or b.sweep or whole) then
		if b.closed then
			P.browse = nil
		end
		return
	end
	if P.scan or P.job or (not b.closed and now - b.last < BROWSE_SETTLE) then
		return
	end
	if whole then
		b.sweep = { found = b.found, t = b.t0, key = b.key }
		b.whole = false -- (once: later pages, if any, are kept as they come)
	end
	b.keeping, b.sweeping = { items = b.pending, key = b.key }, b.sweep
	b.pending, b.sweep = {}, nil
	b.co = coroutine.create(P.KeepBrowse)
end

-- The coroutine keeping browse rows: each item like a single search's answer (a watched one's point too, and
-- fresh for the friends who watch it); then a whole list's "none listed" for every other item of its house.
function P.KeepBrowse(keeping, sweep)
	local key, items = keeping.key, keeping.items
	local h = P.House(key)
	if not h then
		return
	end
	local watch = P.WatchSet()
	local share = W.Share and W.Share.Searched
	local k, n = 0, 0
	for item, f in pairs(items) do
		local low = Whole(f.p)
		if watch[item] then
			P.Record(h, item, f.t, low, f.q)
			if share then
				LT.Guard("W.Share.Searched", share, key, item)
			end
		end
		h.items[item] = P.Merge(P.Decode(h.items[item]), f.t, low, f.q)
		n, k = n + 1, k + 1
		if k >= STEP then
			k = 0
			P.Yield()
		end
	end
	P.Changed()
	if sweep then
		local sh = P.House(sweep.key)
		local found, m = sweep.found, 0
		for item in pairs(found) do
			m = m + 1
		end
		for _, item in ipairs(sh and P.Keys(sh.items) or {}) do
			if not found[item] then
				local e = P.Decode(sh.items[item])
				if e then
					sh.items[item] = P.Merge(e, sweep.t, nil, 0) -- (the whole house: not in it means none listed)
				end
			end
			k = k + 1
			if k >= STEP then
				k = 0
				P.Yield()
			end
		end
		local saved = P.Saved()
		if saved then
			saved.summarized = sweep.t
		end
		P.Changed()
		P.Note(L["Auction house: the whole browse list was read (%d items)."]:format(m))
	end
	if n > 0 or sweep then
		if W.Alerts and W.Alerts.Scanned then LT.Guard("W.Alerts.Scanned", W.Alerts.Scanned, { key = key }) end
	end
end

-- Whether a scan holds back for the player: their own request to the auction house a moment ago, or an auction
-- being listed (the Post button waits for the throttle).
function P.Paused(now)
	if now - (P.acted or -math.huge) < IDLE then
		return true
	end
	local ah = _G.AuctionHouseFrame
	if type(ah) == "table" and ah.IsListingAuctions then
		local ok, listing = pcall(ah.IsListingAuctions, ah)
		return ok and listing == true
	end
	return false
end

-- A time-left band's shortest time (seconds; the game's GetTimeLeftBandInfo), nil: unknown.
function P.BandSeconds(band)
	P.bands = P.bands or {}
	if P.bands[band] == nil then
		local f = C_AuctionHouse.GetTimeLeftBandInfo
		P.bands[band] = f and Number(LT.Value(f, band)) or false
	end
	return P.bands[band] or nil
end

-- The coroutine reading a full scan, then keeping it. Rows: a stack's buyout for its count; one with no buyout
-- (bids only) isn't counted. My own listings count in how many are listed, not in the lowest.
function P.ReadAll(scan)
	local get, left = C_AuctionHouse.GetReplicateItemInfo, C_AuctionHouse.GetReplicateItemTimeLeft
	local found, cnt, bnd = {}, {}, {}
	local tracked = 0
	local track = left ~= nil and P.BandSeconds(0) ~= nil
	local i = 0
	while i < scan.n do
		local _, _, count, _, _, _, _, _, _, buyout, _, _, _, owner, _, _, item = get(i)
		i = i + 1
		item, count, buyout = Number(item), Number(count), Number(buyout)
		if item and count and count > 0 and buyout and buyout > 0 then
			owner = Text(owner) or ""
			local f = found[item]
			if not f then
				f = { q = 0, pp = {}, pc = {} }
				found[item] = f
			end
			f.q = f.q + count
			if not LT.Names.IsMine(owner ~= "" and owner or nil) then
				f.p = math.min(f.p or math.huge, buyout / count)
				f.pp[#f.pp + 1], f.pc[#f.pc + 1] = buyout / count, count
			end
			if track and tracked < SIGS_MAX then
				local band = Number(LT.Value(left, i - 1))
				if band then
					local sig = count .. "/" .. buyout .. "/" .. owner
					local c, b = cnt[item], bnd[item]
					if not c then
						c, b = {}, {}
						cnt[item], bnd[item] = c, b
					end
					c[sig] = (c[sig] or 0) + 1
					b[sig] = math.min(b[sig] or band, band)
					tracked = tracked + 1
				end
			end
		end
		if i % STEP == 0 then
			scan.done = i
			P.Yield()
			if not P.ahOpen then
				return
			end
		end
	end
	scan.done, scan.committing = scan.n, true
	P.Commit(scan, found, track and { cnt = cnt, bnd = bnd } or nil)
end

-- Keeps a full scan: every item in it, and every item known here that wasn't (none listed); data not seen
-- for KEEP goes. Then compares it with the session's last full scan of this house (listings gone early).
function P.Commit(scan, found, sigs)
	local key, t = scan.key, scan.t
	local h = P.House(key)
	if not h then
		return
	end
	local items, k = h.items, 0
	local watch = P.WatchSet() -- (once: a set lookup per item)
	for item, f in pairs(found) do
		local low = Whole(f.p)
		local dist = low and f.pp and P.Dist(f.pp, f.pc) -- (the others' listings, like the lowest)
		if watch[item] then
			P.Record(h, item, t, low, f.q, nil, P.DistText(dist, true))
		end
		items[item] = P.Merge(P.Decode(items[item]), t, low, f.q, P.DistText(dist))
		k = k + 1 + math.floor(#(f.pp or "") / 200) -- (sorting a long list counts for more)
		f.pp, f.pc = nil, nil -- (nothing left to read)
		if k >= STEP then
			k = 0
			P.Yield()
		end
	end
	for item, text in pairs(items) do
		if not found[item] then
			local e = P.Decode(text)
			if not e or t - e.seen > LOW_DAYS * DAY then
				items[item] = nil
			else
				items[item] = P.Merge(e, t, nil, 0) -- (the whole auction house: not in it means none listed)
			end
			k = k + 1
			if k % STEP == 0 then
				P.Yield()
			end
		end
	end
	local last = P.last
	if sigs and last and last.key == key and t - last.t >= REPLICATE_GAP and t - last.t <= FLOW_GAP_MAX then
		P.CompareScans(h, last, sigs, t)
	end
	P.last = sigs and { key = key, t = t, cnt = sigs.cnt, bnd = sigs.bnd } or nil
	h.scan = t
	P.decoded[key] = nil
	P.Changed()
	if W.Share and W.Share.Scanned then
		LT.Guard("W.Share.Scanned", W.Share.Scanned, key)
	end
end

-- Listings of the earlier scan whose time left was longer than the time between the scans couldn't have
-- expired: those gone in the later one were bought or taken back (the game doesn't say which). Gone listings of
-- a seller who listed as many again count as relisted, not gone (sellers the game names).
function P.CompareScans(h, last, sigs, t)
	local gap = t - last.t
	local today, k = P.Today(t), 0
	for item, before in pairs(last.cnt) do
		local now = sigs.cnt[item] or {}
		local bands = last.bnd[item]
		local goneBy, newBy, watched = {}, {}, 0
		for sig, n in pairs(before) do
			local min = P.BandSeconds(bands[sig])
			if min and min >= gap then
				local count, owner = sig:match("^(%d+)/[^/]*/(.*)$")
				count = tonumber(count) or 0
				watched = watched + n * count
				local gone = n - (now[sig] or 0)
				if gone > 0 then
					goneBy[owner] = (goneBy[owner] or 0) + gone * count
				end
			end
		end
		if watched > 0 then
			for sig, n in pairs(now) do
				local count, owner = sig:match("^(%d+)/[^/]*/(.*)$")
				local more = n - (before[sig] or 0)
				if owner ~= "" and more > 0 then
					newBy[owner] = (newBy[owner] or 0) + more * (tonumber(count) or 0)
				end
			end
			local gone = 0
			for owner, q in pairs(goneBy) do
				gone = gone + (owner == "" and q or math.max(0, q - (newBy[owner] or 0)))
			end
			h.flow[item] = P.AddDays(h.flow[item], today, gone, gap)
			if P.watchSet and P.watchSet[item] then
				h.sold[item] = P.AddSold(h.sold[item], today, gone, gap)
			end
		end
		k = k + 1
		if k % STEP == 0 then
			P.Yield()
		end
	end
end

-- { open, running, kind ("search" | "replicate"), done, total, spell, nextFull (time() a full scan is allowed) }.
function P.Status()
	local s = { open = P.ahOpen }
	local scan = P.scan
	if scan then
		s.running, s.kind, s.done, s.total, s.spell = true, scan.kind, scan.done, scan.total, scan.spell
		s.waiting, s.committing = scan.waiting == true, scan.committing == true
		s.paused, s.foreign = scan.paused == true, scan.foreign == true
	end
	s.nextFull = select(2, P.CanReplicate())
	s.held = P.held and P.ahOpen and not scan and P.held.n or nil -- (listings of the game's own list to read)
	return s
end

---------------------------------------------------------------------------
-- Merchants
---------------------------------------------------------------------------

-- What the merchant on screen sells for gold, for one.
function P.ReadMerchant()
	P.merchantDue = false
	local saved = P.Saved()
	if not saved then
		return
	end
	local n = Number(LT.Value(GetMerchantNumItems)) or 0
	local learned = false
	for i = 1, n do
		local item = Number(LT.Value(GetMerchantItemID, i))
		if item then
			local price, stack, extended
			if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
				local info = LT.Value(C_MerchantFrame.GetItemInfo, i)
				if type(info) == "table" then
					price, stack, extended = Number(info.price), Number(info.stackCount), info.hasExtendedCost
				end
			elseif GetMerchantItemInfo then
				local ok, _, _, p, q, _, _, _, ext = pcall(GetMerchantItemInfo, i)
				if ok then
					price, stack, extended = Number(p), Number(q), ext
				end
			end
			if price and price > 0 and extended ~= true then
				local unit = price / math.max(1, stack or 1)
				if saved.vendor[item] ~= unit then
					saved.vendor[item] = unit
					learned = true
				end
			end
		end
	end
	if learned then
		P.Changed()
	end
end

---------------------------------------------------------------------------
-- My own auctions: what sold, what expired
---------------------------------------------------------------------------

-- Asks the game for my auctions (after I posted one), once the throttle is ready.
function P.AskOwned(now)
	local A = C_AuctionHouse
	if not A.QueryOwnedAuctions then
		P.ownedAsk = false
		return
	end
	if now - P.lastSend < QUERY_GAP or LT.Value(A.IsThrottledMessageSystemReady) == false then
		return
	end
	P.ownedAsk = false
	if P.Ask(A.QueryOwnedAuctions, SORTS) then
		P.lastSend = now
	end
end

function P.Posted(id)
	local saved = P.Saved()
	local text = saved and saved.posted[id]
	local item, q, t, house, done = (text or ""):match("^(%d+),(%d+),(%d+),([^,]*),?(d?)$")
	if item then
		return { item = tonumber(item), q = tonumber(q), t = tonumber(t), house = house, done = done == "d" }
	end
end

function P.SetPosted(id, p)
	P.Saved().posted[id] = ("%d,%d,%d,%s%s"):format(p.item, p.q, p.t, p.house or "", p.done and ",d" or "")
end

-- An outcome of mine: sold (true) or expired (false), counted once.
function P.Outcome(house, item, sold)
	local h = P.House(P.NewKey(house)) -- (an auction posted under a realm's key: its house without it)
	if h and item then
		h.own[item] = P.AddDays(h.own[item], P.Today(), sold and 1 or 0, sold and 0 or 1)
		P.Changed()
	end
end

-- My auctions as the game lists them: new ones remembered (what, how many, where), sold ones counted.
function P.ReadOwned()
	P.ownedDue = false
	local saved = P.Saved()
	local A = C_AuctionHouse
	if not (saved and A.GetNumOwnedAuctions and A.GetOwnedAuctionInfo) then
		return
	end
	local sold = Enum and Enum.AuctionStatus and Enum.AuctionStatus.Sold or 1
	local n = Number(LT.Value(A.GetNumOwnedAuctions)) or 0
	for i = 1, n do
		local a = LT.Value(A.GetOwnedAuctionInfo, i)
		local id = type(a) == "table" and Number(a.auctionID)
		local item = id and type(a.itemKey) == "table" and Number(a.itemKey.itemID)
		if item then
			local p = P.Posted(id) or { item = item, q = Number(a.quantity) or 1, t = time(), house = P.openKey or P.HomeKey() }
			if Number(a.status) == sold and not p.done then
				p.done = true
				P.Outcome(p.house, p.item, true)
			end
			P.SetPosted(id, p)
		end
	end
end

-- The game's notifications (AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION, anywhere): sold or expired, by the
-- auction's ID when it comes, else by the item's name among my auctions, else by the name alone.
function P.HandleNotes()
	local saved = P.Saved()
	local list = P.notes
	P.notes = {}
	if not saved then
		return
	end
	for _, note in ipairs(list) do
		local p = note.id and P.Posted(note.id)
		if note.cancel then
			if p then
				p.done = true
				P.SetPosted(note.id, p)
			end
		elseif p then
			if not p.done then
				p.done = true
				P.SetPosted(note.id, p)
				P.Outcome(p.house, p.item, note.sold)
			end
		elseif note.name then
			P.ByName(note.name, note.sold)
		end
	end
end

function P.NameOf(item)
	local ok, name = pcall(C_Item.GetItemInfo, ("item:%d"):format(item))
	return ok and Text(name) or nil
end

function P.ByName(name, sold)
	local saved = P.Saved()
	local link = tonumber(name:match("|Hitem:(%d+)") or "")
	local plain = name:match("|h%[(.-)%]|h") or name
	local bestId, best
	for id in pairs(saved.posted) do
		local p = P.Posted(id)
		if p and not p.done and (p.item == link or (not link and P.NameOf(p.item) == plain)) and (not best or p.t < best.t) then
			bestId, best = id, p
		end
	end
	if best then
		best.done = true
		P.SetPosted(bestId, best)
		P.Outcome(best.house, best.item, sold)
		return
	end
	local item = link
	if not item then
		local ok, _, itemLink = pcall(C_Item.GetItemInfo, plain)
		item = ok and Text(itemLink) and tonumber(itemLink:match("item:(%d+)") or "")
	end
	if item then
		P.Outcome(P.HomeKey(), item, sold)
	end
end

---------------------------------------------------------------------------
-- Pruning (a job over frames when the engine starts)
---------------------------------------------------------------------------

-- A table's keys (one pass, no work per key): what's gone over across frames, as others may add keys meanwhile.
-- An item's history on my faction's auction house, for a graph: { { day, low, qty }, ... } the
-- oldest first (each day's lowest buyout for one and how many were listed then; days without a scan are
-- missing), up to DAYS days; then the robust value and whether it jumps around. Empty: never scanned.
function P.History(item)
	local key = P.HomeKey()
	local e = key and P.Entry(key, item)
	if not e then
		return {}
	end
	local today = P.Today()
	local list = {}
	for _, d in ipairs(e.days or {}) do
		if d[1] > today - DAYS and d[2] and d[2] > 0 then
			list[#list + 1] = { day = d[1], low = d[2], qty = d[3] or 0 }
		end
	end
	table.sort(list, function(a, b) return a.day < b.day end)
	local value = P.Value(e.days, today)
	return list, value, P.Unstable(e.days, today)
end

---------------------------------------------------------------------------
-- Long history of watched items (the series)
---------------------------------------------------------------------------

-- A scan point's text (who: a friend's, see the file's head; nil: mine).
function P.ScanText(t, low, qty, who)
	return P.B36(t) .. "," .. P.B36(low) .. "," .. P.B36(qty or 0) .. (who and ("," .. P.B36(who)) or "")
end

-- A day's entry: { day, open, high, low, close, qty, at (seconds into the day; nil: not known), who (the day's
-- last scan was this friend's; nil: mine) }.
function P.DayEntry(part)
	local a, b, c, d, e, f, g, w, dist = (part or ""):match("^(%w+),(%w*),(%w*),(%w+),(%w*),(%w*),(%w*),?(%w*),?([%w:]*)$")
	local day, low = N36(a), N36(d)
	if not (day and low) then
		return nil
	end
	return { day, N36(b) or low, N36(c) or low, low, N36(e) or low, N36(f) or 0, N36(g), N36(w), dist ~= "" and dist or nil }
end

function P.DayText(d)
	local low = d[4]
	local function Or(v)
		return v and v ~= low and P.B36(v) or ""
	end
	return table.concat({ P.B36(d[1]), Or(d[2]), Or(d[3]), P.B36(low), Or(d[5]), P.B36(d[6] or 0),
		d[7] and P.B36(d[7]) or "" }, ",") .. (d[9] and ("," .. (d[8] and P.B36(d[8]) or "") .. "," .. d[9])
		or (d[8] and ("," .. P.B36(d[8])) or ""))
end

-- scans[item]'s points: { { t, low, qty, who (nil: mine) }, ... } newest first (broken ones left out).
function P.DecodeScans(text)
	local list = {}
	if type(text) == "string" then
		for part in text:gmatch("[^;]+") do
			local a, b, c, w = part:match("^(%w+),(%w+),(%w*),?(%w*)$")
			if N36(a) and N36(b) then
				list[#list + 1] = { N36(a), N36(b), N36(c) or 0, N36(w) }
			end
		end
	end
	return list
end

-- daily[item]'s days: P.DayEntry's, newest first (broken ones left out).
function P.DecodeDaily(text)
	local list = {}
	if type(text) == "string" then
		for part in text:gmatch("[^;]+") do
			list[#list + 1] = P.DayEntry(part)
		end
	end
	return list
end

-- An items entry's daily lows as day entries (open = high = low = close), newest first; the day of its last scan
-- knows when that was.
function P.ItemDays(e)
	local list = {}
	local seenDay = e.seen and P.Today(e.seen)
	for _, d in ipairs(e.days or {}) do
		list[#list + 1] = { d[1], d[2], d[2], d[2], d[2], d[3] or 0, d[1] == seenDay and e.seen - d[1] * DAY or nil, nil, d[4] }
	end
	table.sort(list, function(a, b) return a[1] > b[1] end)
	return list
end

-- An item just watched: its daily history starts from the daily lows its items entry has.
function P.Seed(h, item)
	local e = P.Decode(h.items[item])
	if not e then
		return
	end
	local parts = {}
	for i, d in ipairs(P.ItemDays(e)) do
		parts[i] = P.DayText(d)
	end
	h.daily[item] = parts[1] and table.concat(parts, ";") or nil
	if not h.sold[item] and h.flow[item] then
		h.sold[item] = h.flow[item] -- (its estimated sales so far: the same format)
	end
end

-- A day's gone and span added to a newest-first "<day>,<gone>,<span>;..." text (sold): only its first entry is
-- read and rewritten, the same work however long the history. A day older than its newest: left out.
function P.AddSold(text, today, gone, span)
	gone, span = math.max(0, math.floor((gone or 0) + 0.5)), math.max(0, math.floor((span or 0) + 0.5))
	local first, rest = (text or ""):match("^([^;]*)(.*)$")
	local d, a, b = first:match("^(%w+),(%w+),(%w+)$")
	d, a, b = N36(d), N36(a), N36(b)
	if d and a and b and d == today then
		return P.B36(today) .. "," .. P.B36(a + gone) .. "," .. P.B36(b + span) .. rest
	elseif d and d > today then
		return text
	end
	local entry = P.B36(today) .. "," .. P.B36(gone) .. "," .. P.B36(span)
	return (text and text ~= "") and (entry .. ";" .. text) or entry
end

-- An item's estimated sales a day here: listings gone before they could expire over the time they were watched
-- (flow's 14 days; a watched item's sold for longer). Oldest first: { { t (the day's noon), day, gone, span,
-- perDay, friend (true: a friend's numbers) } } for the days touching from..to whose listings were watched
-- SOLD_DAY_MIN or more; then over those days: perDay (nil: watched less than FLOW_SPAN_MIN in all), gone, span.
-- A day a friend watched longer than I did takes their numbers instead of mine (friendSold): never both added,
-- as their scans and mine see the same listings.
function P.SoldSeries(item, from, to)
	from, to = tonumber(from) or -math.huge, tonumber(to) or math.huge
	local out, gone, span = {}, 0, 0
	local key = P.HomeKey()
	local h = key and type(item) == "number" and P.House(key)
	if not h then
		return out, nil, 0, 0
	end
	local byDay = {}
	for _, text in ipairs({ h.sold[item] or "", h.flow[item] or "" }) do -- (no sold text: still the flow's)
		for entry in (text or ""):gmatch("[^;]+") do
			local d, a, b = entry:match("^(%w+),(%w+),(%w+)$")
			d, a, b = N36(d), N36(a), N36(b)
			if d and a and b and not byDay[d] then
				byDay[d] = { a, b }
			end
		end
	end
	for entry in (h.friendSold[item] or ""):gmatch("[^;]+") do
		local d, a, b = entry:match("^(%w+),(%w+),(%w+)$")
		d, a, b = N36(d), N36(a), N36(b)
		if d and a and b and (not byDay[d] or byDay[d][2] < b) then
			byDay[d] = { a, b, true }
		end
	end
	for day, e in pairs(byDay) do
		if (day + 1) * DAY > from and day * DAY <= to and e[2] >= SOLD_DAY_MIN then
			out[#out + 1] = { t = day * DAY + NOON, day = day, gone = e[1], span = e[2], perDay = e[1] * DAY / e[2],
				friend = e[3] }
			gone, span = gone + e[1], span + e[2]
		end
	end
	table.sort(out, function(a, b) return a.t < b.t end)
	return out, span >= FLOW_SPAN_MIN and gone * DAY / span or nil, gone, span
end

-- The watched items (LefthyToolsWhyPoorDB.watch, Stocks.lua's list) as a set, built anew each call (the list is
-- short; Stocks.lua changes it without telling). Compared with the last call's: an item that came onto it loses
-- its unwatched mark and gets its daily history seeded in each house that has none yet; one that left is marked
-- (P.PruneLong drops its long history UNWATCH_KEEP later).
function P.WatchSet()
	local db = W.DB and W.DB()
	local set = {}
	for _, item in ipairs(db and type(db.watch) == "table" and db.watch or {}) do
		if type(item) == "number" then
			set[item] = true
		end
	end
	local before = P.watchSet
	P.watchSet = set
	local saved = P.Saved()
	if not (saved and type(saved.houses) == "table") then
		return set
	end
	for item in pairs(set) do
		if not (before and before[item]) then
			for _, key in ipairs(P.Keys(saved.houses)) do
				local h = P.House(key)
				h.unwatched[item] = nil
				if not h.daily[item] and h.items[item] then
					P.Seed(h, item)
				elseif not h.sold[item] and h.flow[item] then
					h.sold[item] = h.flow[item]
				end
			end
		end
	end
	for item in pairs(before or {}) do
		if not set[item] then
			for _, key in ipairs(P.Keys(saved.houses)) do
				local h = P.House(key)
				if (h.daily[item] or h.scans[item] or h.sold[item] or h.friendSold[item]) and not h.unwatched[item] then
					h.unwatched[item] = time()
				end
			end
		end
	end
	return set
end

-- A watched item's price at t in a house (low nil: none listed, nothing kept; who: a friend's scan, an index into
-- the house's who, see P.Who; nil: mine): a scan point (P.AddPoint) and, if it went in, its day (P.AddDay). Mine
-- come in time order and land at the texts' heads: the same work however long the history. Gives whether it went in.
function P.Record(h, item, t, low, qty, who, dist)
	if not low then
		return false
	end
	qty = qty or 0
	if not h.daily[item] then
		P.Seed(h, item)
	end
	local text, kept = P.AddPoint(h.scans[item], t, low, qty, who)
	if not kept then
		return false
	end
	h.scans[item] = text
	h.daily[item] = P.AddDay(h.daily[item], t, low, qty, who, dist)
	return true
end

-- Puts a point into a newest-first scans text in its place by time, walking only the points newer than it (mine
-- are the newest; a friend's are hours old at most). Mine: one of mine or a friend's within SCAN_MERGE before it is
-- replaced (the same look twice), a friend's within SCAN_MERGE after it goes (mine win at the same time), and one
-- older than a point of mine is left out (they come in time order). A friend's: left out within FRIEND_GAP of
-- another point, mine or anyone's (theirs fill the hours no one else watched), except that it replaces that
-- friend's own older one. Gives the text and whether the point went in.
function P.AddPoint(text, t, low, qty, who)
	local point = P.ScanText(t, low, qty, who)
	if type(text) ~= "string" or text == "" then
		return point, true
	end
	local pos, n = 1, #text
	local n1, n2, nt, o1, o2, ot, ow -- the nearest newer point (start, end, time), the nearest older or as old
	while pos <= n do
		local s, e = text:find("[^;]+", pos)
		if not s then
			break
		end
		local a, w = text:sub(s, e):match("^(%w+),%w+,%w*,?(%w*)$")
		local et = N36(a)
		if et and et <= t then
			o1, o2, ot, ow = s, e, et, N36(w)
			break
		elseif et then
			if not who and w == "" then
				return text, false
			end
			n1, n2, nt = s, e, et
		end
		pos = e + 2
	end
	local dropNewer, dropOlder = false, false
	if who then
		if (nt and nt - t < FRIEND_GAP) or (ot and t - ot < FRIEND_GAP and ow ~= who) then
			return text, false
		end
		dropOlder = ot ~= nil and t - ot < FRIEND_GAP
	else
		dropNewer = nt ~= nil and nt - t < SCAN_MERGE
		dropOlder = ot ~= nil and t - ot < SCAN_MERGE
	end
	local from = dropNewer and n1 or o1
	local to = dropOlder and o2 or (dropNewer and n2 or nil)
	if to then
		return text:sub(1, from - 1) .. point .. text:sub(to + 1), true
	elseif o1 then
		return text:sub(1, o1 - 1) .. point .. ";" .. text:sub(o1), true
	end
	return text .. ";" .. point, true
end

-- A scan's price merged into its day in a newest-first daily text (made in its place when missing): the high and
-- low over every scan, mine and friends'; the close, count and time of the day's newest scan (a friend's only when
-- it's newer than the day's last, never at the same time as mine), and whose that was. The open stays the day's
-- first known. Walks only the days newer than it.
function P.AddDay(text, t, low, qty, who, dist)
	local day = P.Today(t)
	local at = t - day * DAY
	local new = { day, low, low, low, low, qty, at, who, dist }
	if type(text) ~= "string" or text == "" then
		return P.DayText(new)
	end
	local pos, n = 1, #text
	while pos <= n do
		local s, e = text:find("[^;]+", pos)
		if not s then
			break
		end
		local d = P.DayEntry(text:sub(s, e))
		if d and d[1] == day then
			d[3], d[4] = math.max(d[3], low), math.min(d[4], low)
			if not d[7] or at > d[7] or (at == d[7] and not who) then
				d[5], d[6], d[7], d[8] = low, qty, at, who
			end
			d[9] = dist or d[9] -- (a full scan's listings of mine: the day's last one)
			return text:sub(1, s - 1) .. P.DayText(d) .. text:sub(e + 1)
		elseif d and d[1] < day then
			return text:sub(1, s - 1) .. P.DayText(new) .. ";" .. text:sub(s)
		end
		pos = e + 2
	end
	return text .. ";" .. P.DayText(new)
end

-- A friend's whole day of flow (gone, span) in a newest-first friendSold text: kept when that day has none yet or
-- one watched for less time (the same friend's day told again later, or a friend who watched longer); never added
-- up, as two friends' scans see the same listings.
function P.AddFriendSold(text, day, gone, span)
	local entry = P.B36(day) .. "," .. P.B36(gone) .. "," .. P.B36(span)
	if type(text) ~= "string" or text == "" then
		return entry
	end
	local pos, n = 1, #text
	while pos <= n do
		local s, e = text:find("[^;]+", pos)
		if not s then
			break
		end
		local d, b = text:sub(s, e):match("^(%w+),%w+,(%w+)$")
		d, b = N36(d), N36(b)
		if d and d == day then
			return b < span and (text:sub(1, s - 1) .. entry .. text:sub(e + 1)) or text
		elseif d and d < day then
			return text:sub(1, s - 1) .. entry .. ";" .. text:sub(s)
		end
		pos = e + 2
	end
	return text .. ";" .. entry
end

-- A friend's scan of a watched item (Share.lua's points): their flow that day (gone, span; nil: none), then the
-- point and its day. Gives whether the point went in.
function P.RecordFriend(h, item, t, low, qty, who, gone, span)
	if gone and span and span > 0 then
		h.friendSold[item] = P.AddFriendSold(h.friendSold[item], P.Today(t), gone, span)
	end
	return P.Record(h, item, t, low, qty, who)
end

-- A friend's index in a house's who (added when new; nil: the list is full) and an index's name.
function P.Who(h, name)
	for i, n in ipairs(h.who) do
		if n == name then
			return i
		end
	end
	if #h.who >= WHO_MAX then
		return nil
	end
	h.who[#h.who + 1] = name
	return #h.who
end

function P.WhoName(h, i)
	local name = i and type(h) == "table" and type(h.who) == "table" and h.who[i]
	return type(name) == "string" and name or nil
end

-- An item's long history in a house, decoded (kept while its texts stay the same): scans, days (newest first).
function P.LongEntry(key, item)
	local saved = P.Saved()
	local h = saved and type(saved.houses) == "table" and saved.houses[key]
	local s = type(h) == "table" and type(h.scans) == "table" and h.scans[item] or nil
	local d = type(h) == "table" and type(h.daily) == "table" and h.daily[item] or nil
	if not (s or d) then
		return nil, nil
	end
	local cache = P.long[key]
	if not cache then
		cache = {}
		P.long[key] = cache
	end
	local c = cache[item]
	if not (c and c[1] == s and c[2] == d) then
		c = { s, d, P.DecodeScans(s), P.DecodeDaily(d) }
		cache[item] = c
	end
	return c[3], c[4]
end

-- The contract's P.Series: an item's prices between from and to (time(); nil: no bound) on my
-- faction's auction house, oldest first: { { t, price, qty, open, high, low, close }, ... }, and "scan" (every
-- scan's point: the whole span lies within the watched item's kept scan points, from its oldest on) or "day"
-- (a point a day: the long daily history, the items entry's daily lows for days it hasn't; price = the day's
-- low; t = the day's last scan, else its noon). A friend's scan point, or a day whose last scan was a friend's,
-- has from = their name. A new list each call.
function P.Series(item, from, to)
	from, to = tonumber(from) or -math.huge, tonumber(to) or math.huge
	local points = {}
	local key = P.HomeKey()
	if type(item) ~= "number" or not key then
		return points, "day"
	end
	P.WatchSet() -- (seeds an item just watched)
	local scans, days = P.LongEntry(key, item)
	local saved = P.Saved()
	local h = saved and type(saved.houses) == "table" and saved.houses[key] or nil
	local oldest = scans and scans[#scans]
	if oldest and from >= oldest[1] then
		for i = #scans, 1, -1 do
			local s = scans[i]
			if s[1] >= from and s[1] <= to then
				points[#points + 1] = { t = s[1], price = s[2], qty = s[3], from = P.WhoName(h, s[4]) }
			end
		end
		return points, "scan"
	end
	local byDay = {}
	for _, d in ipairs(days or {}) do
		byDay[d[1]] = byDay[d[1]] or d
	end
	local e = P.Entry(key, item)
	for _, d in ipairs(e and P.ItemDays(e) or {}) do
		byDay[d[1]] = byDay[d[1]] or d
	end
	for day, d in pairs(byDay) do
		local t = day * DAY + (d[7] or NOON)
		if t >= from and t <= to then
			points[#points + 1] = { t = t, price = d[4], qty = d[6], open = d[2], high = d[3], low = d[4], close = d[5],
				from = P.WhoName(h, d[8]), dist = P.DecodeDist(d[9]) }
		end
	end
	table.sort(points, function(a, b) return a.t < b.t end)
	return points, "day"
end

-- An item's day distributions in my faction's house: { [day] = P.DecodeDist's table } (the long history's, the items
-- entry's for days it hasn't). For the Alt chart.
function P.DistByDay(item)
	local out = {}
	local key = P.HomeKey()
	if type(item) ~= "number" or not key then
		return out
	end
	local _, days = P.LongEntry(key, item)
	for _, d in ipairs(days or {}) do
		out[d[1]] = out[d[1]] or P.DecodeDist(d[9])
	end
	local e = P.Entry(key, item)
	for _, d in ipairs(e and e.days or {}) do
		if not out[d[1]] then
			out[d[1]] = P.DecodeDist(d[4])
		end
	end
	return out
end

-- How much WhyPoor? keeps (the saved variables write each entry as `[id] = "text",`: the text and about 14 more):
-- { houses = n, stores = { { name, entries, bytes } ... } (summed over the houses), watched = { { item, bytes } ... }
-- (biggest first), total (bytes), itemDays = { full, fullBytes, low, lowBytes } (the items days with a listing
-- distribution and those with a low only) }. Reads the saved tables only, no decoding.
P.STORES = { "items", "daily", "scans", "sold", "friendSold", "flow", "own", "friends" }

function P.Usage()
	local saved = P.Saved()
	local out = { houses = 0, stores = {}, watched = {}, total = 0, itemDays = { full = 0, fullBytes = 0, low = 0, lowBytes = 0 } }
	if not saved then
		return out
	end
	local per, by = {}, {}
	for _, name in ipairs(P.STORES) do
		by[name] = { name = name, entries = 0, bytes = 0 }
		out.stores[#out.stores + 1] = by[name]
	end
	for _, h in pairs(type(saved.houses) == "table" and saved.houses or {}) do
		if type(h) == "table" then
			out.houses = out.houses + 1
			for _, name in ipairs(P.STORES) do
				for item, text in pairs(type(h[name]) == "table" and h[name] or {}) do
					if type(text) == "string" then
						local b = #text + 14
						by[name].entries, by[name].bytes = by[name].entries + 1, by[name].bytes + b
						if name == "items" then
							local first = true
							for part in text:gmatch("[^;]+") do -- (the first part is the last scan, not a day)
								if first then
									first = false
								elseif part:find(",[^,]*,[^,]*,") then
									out.itemDays.full, out.itemDays.fullBytes = out.itemDays.full + 1, out.itemDays.fullBytes + #part + 1
								else
									out.itemDays.low, out.itemDays.lowBytes = out.itemDays.low + 1, out.itemDays.lowBytes + #part + 1
								end
							end
						end
						out.total = out.total + b
						if name == "daily" or name == "scans" or name == "sold" or name == "friendSold" then
							per[item] = (per[item] or 0) + b
						end
					end
				end
			end
		end
	end
	for item, b in pairs(per) do
		out.watched[#out.watched + 1] = { item = item, bytes = b }
	end
	table.sort(out.watched, function(a, b) return a.bytes > b.bytes or (a.bytes == b.bytes and a.item < b.item) end)
	return out
end

-- The contract's P.SeriesSpan: the first and last point's time known of an item here (nil, nil: none) and whether
-- its history is kept long (it's watched).
function P.SeriesSpan(item)
	local long = P.WatchSet()[item] == true
	local days = P.Series(item)
	local first, last = days[1] and days[1].t, days[#days] and days[#days].t
	local key = P.HomeKey()
	local scans = key and type(item) == "number" and P.LongEntry(key, item)
	if scans and scans[1] then
		first, last = math.min(first or math.huge, scans[#scans][1]), math.max(last or -math.huge, scans[1][1])
	end
	return first, last, long
end

-- Every item with data on my faction's auction house (mine or a friend's), for the ideas'
-- market pass: a new list each call; nil before the saved table is there.
function P.Items()
	local key = P.HomeKey()
	local h = key and P.House(key)
	if not h then
		return nil
	end
	local out, seen = {}, {}
	for _, list in ipairs({ h.items, h.friends }) do
		for item in pairs(list) do
			if type(item) == "number" and not seen[item] then
				seen[item] = true
				out[#out + 1] = item
			end
		end
	end
	table.sort(out)
	return out
end

function P.Keys(list)
	local keys = {}
	for k in pairs(list) do
		keys[#keys + 1] = k
	end
	return keys
end

function P.PruneJob()
	local saved = P.Saved()
	local now = time()
	local today = P.Today(now)
	local k = 0
	local function Tick()
		k = k + 1
		if k % STEP == 0 then
			P.Yield()
		end
	end
	local function Seen(text)
		return type(text) == "string" and N36(text:match("^(%w+),")) or nil
	end
	P.MergeOld(saved, Tick) -- (houses saved under a realm: first, so the pruning goes over what they became)
	local watch = P.WatchSet()
	for _, key in ipairs(P.Keys(saved.houses)) do
		local h = saved.houses[key]
		if type(h) ~= "table" then
			saved.houses[key] = nil
		else
			P.House(key)
			for _, item in ipairs(P.Keys(h.unwatched)) do
				if not (h.daily[item] or h.scans[item] or h.sold[item] or h.friendSold[item]) or not Number(h.unwatched[item]) then
					h.unwatched[item] = nil -- (nothing left, or broken: looked at again below)
				end
			end
			local long = P.Keys(h.daily)
			for item in pairs(h.scans) do
				if not h.daily[item] then
					long[#long + 1] = item
				end
			end
			for item in pairs(h.sold) do
				if not (h.daily[item] or h.scans[item]) then
					long[#long + 1] = item
				end
			end
			for item in pairs(h.friendSold) do
				if not (h.daily[item] or h.scans[item] or h.sold[item]) then
					long[#long + 1] = item
				end
			end
			for _, item in ipairs(long) do
				P.PruneLong(h, item, watch, now)
				Tick()
			end
			for _, list in ipairs({ h.items, h.friends }) do
				local keep = list == h.items and LOW_DAYS * DAY or KEEP -- (an item's old lows stay 90 days)
				for _, item in ipairs(P.Keys(list)) do
					local seen = Seen(list[item])
					if not seen or now - seen > keep then
						list[item] = nil
					end
					Tick()
				end
			end
			for _, list in ipairs({ h.flow, h.own }) do
				for _, item in ipairs(P.Keys(list)) do
					if not P.DecodeDays(list[item], today)[1] then
						list[item] = nil
					end
					Tick()
				end
			end
			if not (next(h.items) or next(h.friends) or next(h.own) or next(h.flow) or next(h.daily) or next(h.scans) or h.scan) then
				saved.houses[key] = nil
			end
		end
	end
	for _, id in ipairs(P.Keys(saved.posted)) do
		local p = P.Posted(id)
		if not p or now - p.t > POSTED_KEEP then
			saved.posted[id] = nil
		end
		Tick()
	end
	for _, item in ipairs(P.Keys(saved.vendor)) do
		if not Number(saved.vendor[item]) then
			saved.vendor[item] = nil
		end
	end
	P.decoded, P.long = {}, {}
	P.Changed()
end

-- A watched item's long history in a house at the start: kept while watched; off the watch list, marked and dropped
-- UNWATCH_KEEP later; scan points older than SCAN_KEEP (or beyond SCAN_MAX) and days older than LONG_DAYS go.
function P.PruneLong(h, item, watch, now)
	if watch[item] then
		h.unwatched[item] = nil
	elseif not h.unwatched[item] then
		h.unwatched[item] = now -- (it left the list while the engine was off)
	elseif now - h.unwatched[item] > UNWATCH_KEEP then
		h.scans[item], h.daily[item], h.sold[item], h.friendSold[item], h.unwatched[item] = nil, nil, nil, nil, nil
		return
	end
	local scans, cut = P.DecodeScans(h.scans[item]), now - SCAN_KEEP
	local n = #scans
	while n > 0 and (scans[n][1] < cut or n > SCAN_MAX) do
		scans[n], n = nil, n - 1
	end
	if n == 0 then
		h.scans[item] = nil
	elseif n < select(2, (h.scans[item] or ""):gsub(";", "")) + 1 then
		local parts = {}
		for i, s in ipairs(scans) do
			parts[i] = P.ScanText(s[1], s[2], s[3], s[4])
		end
		h.scans[item] = table.concat(parts, ";")
	end
	P.Yield()
	local days, first = P.DecodeDaily(h.daily[item]), P.Today(now) - LONG_DAYS
	n = #days
	while n > 0 and days[n][1] <= first do
		days[n], n = nil, n - 1
	end
	if n == 0 then
		h.daily[item] = nil
	elseif n < select(2, (h.daily[item] or ""):gsub(";", "")) + 1 then
		local parts = {}
		for i, d in ipairs(days) do
			parts[i] = P.DayText(d)
		end
		h.daily[item] = table.concat(parts, ";")
	end
	for _, list in ipairs({ h.sold, h.friendSold }) do
		local kept = {}
		for entry in (list[item] or ""):gmatch("[^;]+") do
			local d = N36(entry:match("^(%w+),%w+,%w+$"))
			if d and d > first then
				kept[#kept + 1] = entry
			end
		end
		list[item] = kept[1] and table.concat(kept, ";") or nil
	end
	if not (h.scans[item] or h.daily[item] or h.sold[item] or h.friendSold[item]) then
		h.unwatched[item] = nil
	end
	P.Yield()
end

---------------------------------------------------------------------------
-- Houses saved under a realm, merged once
---------------------------------------------------------------------------

-- Until the game stopped naming the realm (about 2026-11-20) a house was "<realm>-<faction>" ("CAMWOW EU1 Realm 2
-- PvE-Horde"), since then "-<faction>": the same auction house (Forever's sub-realms share it). So an old one is
-- merged into its key of now when the engine starts (P.PruneJob, before the pruning, over frames) and goes; each
-- item is taken out of the old house as it's merged, so a stop halfway (a logout) never merges one twice. A realm's
-- name ends with its ruleset: "PvP" goes to "PvP-<faction>", "RP-PvP" to "RPPvP-", "RP" to "RP-", "Hardcore" to
-- "Hardcore-", the rest ("PvE", anything unknown) to the normal server's "-<faction>".
P.FACTIONS = { Horde = true, Alliance = true, Neutral = true }
P.RULESET_KEYS = { [""] = true, PvP = true, RP = true, RPPvP = true, Hardcore = true }

function P.RulesetOfRealm(realm)
	local words = {}
	for w in tostring(realm or ""):lower():gmatch("%w+") do
		words[#words + 1] = w
	end
	local last, before = words[#words] or "", words[#words - 1] or ""
	if last == "hardcore" then
		return "Hardcore"
	elseif last == "rppvp" or (last == "pvp" and (before == "rp" or before == "roleplay")) then
		return "RPPvP"
	elseif last == "pvp" then
		return "PvP"
	elseif last == "rp" or last == "roleplay" or last == "roleplaying" then
		return "RP"
	end
	return ""
end

-- A house key of now for an old realm-named one ("CAMWOW EU1 Realm 2 PvE-Horde": "-Horde"); a key of now, or
-- anything else: itself.
function P.NewKey(key)
	if type(key) ~= "string" then
		return key
	end
	local realm, faction = key:match("^(.*)%-(%a+)$")
	if not (realm and P.FACTIONS[faction]) or P.RULESET_KEYS[realm] then
		return key
	end
	return LT.REALM .. P.RulesetOfRealm(realm) .. "-" .. faction
end

-- Two newest-first "<day>,<a>,<b>;..." texts (flow, own, sold, friendSold) as one, newest first: every day of
-- both; a day both have: Both(the target's entry, the old one's) gives its text.
function P.UnionDays(a, b, Both)
	if type(b) ~= "string" or b == "" then
		return a
	elseif type(a) ~= "string" or a == "" then
		return b
	end
	local mine, theirs, days = {}, {}, {}
	for entry in a:gmatch("[^;]+") do
		local d = N36(entry:match("^(%w+),"))
		if d and not mine[d] then
			mine[d] = entry
			days[#days + 1] = d
		end
	end
	for entry in b:gmatch("[^;]+") do
		local d = N36(entry:match("^(%w+),"))
		if d and not theirs[d] then
			theirs[d] = entry
			if not mine[d] then
				days[#days + 1] = d
			end
		end
	end
	table.sort(days, function(x, y) return x > y end)
	local parts = {}
	for i, d in ipairs(days) do
		parts[i] = (mine[d] and theirs[d]) and Both(mine[d], theirs[d]) or mine[d] or theirs[d]
	end
	return parts[1] and table.concat(parts, ";") or nil
end

local function DayNumbers(entry)
	local d, a, b = entry:match("^(%w+),(%w*),(%w*)$")
	return N36(d), N36(a) or 0, N36(b) or 0
end

-- A day of flow, own or sold in both: added up (different scans, different auctions: as one house would have).
function P.SumDay(x, y)
	local d, a1, b1 = DayNumbers(x)
	local _, a2, b2 = DayNumbers(y)
	return d and (P.B36(d) .. "," .. P.B36(a1 + a2) .. "," .. P.B36(b1 + b2)) or x
end

-- A friend's day of flow (friendSold) in both: the one watched longer (P.AddFriendSold's rule).
function P.LongerDay(x, y)
	local _, _, bx = DayNumbers(x)
	local _, _, by = DayNumbers(y)
	return by > bx and y or x
end

-- An item's items text of both: every day of both (90 at most, older than 14 days without distribution, the last 14 days of the newer), a day both have
-- its lowest of both and the newer's count; the last scan (seen, low, qty) the newer's.
function P.MergeItem(a, b)
	local ea, eb = P.Decode(a), P.Decode(b)
	if not (ea and eb) then
		return ea and a or b
	end
	local new, old = ea, eb
	if eb.seen > ea.seen then
		new, old = eb, ea
	end
	local byDay, days = {}, {}
	for _, list in ipairs({ new.days, old.days }) do
		for _, d in ipairs(list) do
			local hit = byDay[d[1]]
			if hit then
				hit[2], hit[4] = math.min(hit[2], d[2]), hit[4] or d[4]
			else
				hit = { d[1], d[2], d[3] or 0, d[4] }
				byDay[d[1]] = hit
				days[#days + 1] = hit
			end
		end
	end
	table.sort(days, function(x, y) return x[1] > y[1] end)
	local today, kept = P.Today(new.seen), {}
	for _, d in ipairs(days) do
		if d[1] > today - LOW_DAYS and #kept < LOW_DAYS then
			if d[1] <= today - DAYS then
				d[4] = nil
			end
			kept[#kept + 1] = d
		end
	end
	return P.Encode({ seen = new.seen, low = new.low, qty = new.qty, days = kept })
end

-- A watched item's scan points of both, newest first (SCAN_MAX at most); a time both have: the target's. Who:
-- the old house's index as the target's (Remap; nil: no room for the name, the point goes).
function P.MergeScans(a, b, Remap)
	local list, at = P.DecodeScans(a), {}
	for _, s in ipairs(list) do
		at[s[1]] = true
	end
	for _, s in ipairs(P.DecodeScans(b)) do
		local who = s[4] and Remap(s[4])
		if not at[s[1]] and (who or not s[4]) then
			at[s[1]] = true
			list[#list + 1] = { s[1], s[2], s[3], who }
		end
	end
	table.sort(list, function(x, y) return x[1] > y[1] end)
	local parts = {}
	for i = 1, math.min(#list, SCAN_MAX) do
		local s = list[i]
		parts[i] = P.ScanText(s[1], s[2], s[3], s[4])
	end
	return parts[1] and table.concat(parts, ";") or nil
end

-- A watched item's days of both, newest first; a day both have: its high and low over both, the open of the one
-- whose last scan was earlier, the close (count, time, whose) of the later one (P.AddDay's rules). Who as above.
function P.MergeDaily(a, b, Remap)
	local list, byDay = P.DecodeDaily(a), {}
	for _, d in ipairs(list) do
		byDay[d[1]] = byDay[d[1]] or d
	end
	for _, d in ipairs(P.DecodeDaily(b)) do
		local who = d[8] and Remap(d[8])
		if who or not d[8] then
			d[8] = who
			local x = byDay[d[1]]
			if not x then
				byDay[d[1]] = d
				list[#list + 1] = d
			else
				local first, last = x, d
				if (d[7] or -1) < (x[7] or -1) then
					first, last = d, x
				end
				x[2], x[3], x[4] = first[2], math.max(x[3], d[3]), math.min(x[4], d[4])
				x[5], x[6], x[7], x[8], x[9] = last[5], last[6], last[7], last[8], last[9] or x[9] or d[9]
			end
		end
	end
	table.sort(list, function(x, y) return x[1] > y[1] end)
	local parts, seen = {}, {}
	for _, d in ipairs(list) do
		if not seen[d[1]] then
			seen[d[1]] = true
			parts[#parts + 1] = P.DayText(d)
		end
	end
	return parts[1] and table.concat(parts, ";") or nil
end

local function Newer(a, b)
	local ta = type(a) == "string" and N36(a:match("^(%w+),")) or nil
	local tb = type(b) == "string" and N36(b:match("^(%w+),")) or nil
	return (tb and (not ta or tb > ta)) and b or a
end

local function Later(a, b)
	return (Number(b) and (not Number(a) or b > a)) and b or a
end

-- An old house (old) merged into one of now (h, P.House's), item by item, each taken out of the old one as it goes.
function P.MergeHouse(old, h, Tick)
	local whoOf = {}
	local function Remap(i)
		if whoOf[i] == nil then
			local name = P.WhoName(old, i)
			whoOf[i] = name and P.Who(h, name) or false
		end
		return whoOf[i] or nil
	end
	local function Sum(a, b) return P.UnionDays(a, b, P.SumDay) end
	local function Longer(a, b) return P.UnionDays(a, b, P.LongerDay) end
	local function Scans(a, b) return P.MergeScans(a, b, Remap) end
	local function Daily(a, b) return P.MergeDaily(a, b, Remap) end
	local lists = { { "items", P.MergeItem }, { "friends", Newer }, { "flow", Sum }, { "own", Sum }, { "sold", Sum },
		{ "friendSold", Longer }, { "scans", Scans }, { "daily", Daily }, { "unwatched", Later } }
	local known = { who = true, scan = true, friendScan = true }
	for _, l in ipairs(lists) do
		local name, Merge = l[1], l[2]
		known[name] = true
		local from = old[name]
		if type(from) == "table" then
			for _, item in ipairs(P.Keys(from)) do
				local value = from[item]
				h[name][item] = h[name][item] == nil and value or Merge(h[name][item], value)
				from[item] = nil
				Tick()
			end
		end
	end
	h.scan = Later(h.scan, old.scan)
	h.friendScan = Later(h.friendScan, old.friendScan)
	for k, v in pairs(old) do
		if not known[k] and h[k] == nil then
			h[k] = v -- (nothing else is kept in a house today; something of a later build stays)
		end
	end
end

-- Every old house merged into its key of now (and gone); my auctions and the price alerts' marks of an old house
-- moved to it too. Cheap when there's none: a look at the keys.
function P.MergeOld(saved, Tick)
	Tick = Tick or function() end
	for _, key in ipairs(P.Keys(saved.houses)) do
		local to = P.NewKey(key)
		if to ~= key then
			local old = saved.houses[key]
			if type(old) == "table" then
				P.MergeHouse(old, P.House(to), Tick)
			end
			saved.houses[key] = nil
			P.decoded[key], P.long[key], P.decoded[to], P.long[to] = nil, nil, nil, nil
		end
	end
	for _, id in ipairs(P.Keys(saved.posted)) do
		local p = P.Posted(id)
		if p and P.NewKey(p.house) ~= p.house then
			p.house = P.NewKey(p.house)
			P.SetPosted(id, p)
		end
	end
	local db = W.DB and W.DB()
	local fired = type(db) == "table" and type(db.alertsFired) == "table" and db.alertsFired or {}
	for _, key in ipairs(P.Keys(fired)) do
		local to = P.NewKey(key)
		if to ~= key then
			local into = type(fired[to]) == "table" and fired[to] or {}
			for item, st in pairs(type(fired[key]) == "table" and fired[key] or {}) do
				if into[item] == nil then
					into[item] = st
				end
			end
			fired[to], fired[key] = into, nil
		end
	end
end

---------------------------------------------------------------------------
-- Margins' old prices, once
---------------------------------------------------------------------------

function P.Import()
	local saved = P.Saved()
	if not saved or saved.imported then
		return
	end
	saved.imported = true
	local old = type(LT.db) == "table" and type(LT.db.margins) == "table" and LT.db.margins
	if not old then
		return
	end
	for key, list in pairs(type(old.ah) == "table" and old.ah or {}) do
		if type(key) == "string" and type(list) == "table" then
			local h = P.House(key)
			for item, e in pairs(list) do
				if type(item) == "number" and type(e) == "table" and Number(e.t) then
					local low = Number(e.p)
					h.items[item] = P.Merge(P.Decode(h.items[item]), e.t, Whole(low), Number(e.q) or 0)
				end
			end
		end
	end
	for item, e in pairs(type(old.vendor) == "table" and old.vendor or {}) do
		if type(item) == "number" and type(e) == "table" and Number(e.p) and not saved.vendor[item] then
			saved.vendor[item] = e.p
		end
	end
	local last = 0
	for _, t in pairs(type(old.replicated) == "table" and old.replicated or {}) do
		last = math.max(last, Number(t) or 0)
	end
	saved.replicated = math.max(Number(saved.replicated) or 0, last)
	LT.db.margins = nil -- (taken over: Margins keeps nothing of its own any more)
end

---------------------------------------------------------------------------
-- Events, switching
---------------------------------------------------------------------------

local function SameItem(key, item)
	if type(key) == "table" then
		return Number(key.itemID) == item
	end
	return Number(key) == item
end

P.events = CreateFrame("Frame")
P.events:SetScript("OnEvent", function(_, event, a, b, c)
	local scan = P.scan
	if event == "AUCTION_HOUSE_SHOW" then
		P.ahOpen, P.houseDue, P.autoScan = true, true, true
		P.Changed()
		P.Wake()
	elseif event == "AUCTION_HOUSE_CLOSED" then
		P.ahOpen, P.ownedAsk, P.held, P.foreign = false, false, nil, nil
		wipe(P.seen)
		P.seenN = 0
		local aborting = scan and not scan.committing and scan.kind == "replicate"
		if P.browse then
			P.browse.closed = true -- (what it read is still kept: the driver does it)
		end
		if aborting then
			scan.abortSecs = math.max(0, math.floor(GetTime() - (scan.began or GetTime()) + 0.5))
		end
		-- ours answered but not read to the end: the game still holds the list, the next opening reads it
		-- (P.ResumeHeld; within the 15 minutes, while the list keeps its size)
		local saved = P.Saved()
		if aborting and scan.kind == "replicate" and scan.came and (not scan.held or scan.resumed) and not scan.foreign and saved then
			saved.unread = { at = scan.t or time(), n = scan.n or P.HeldCount() }
		end
		if P.noted then
			P.noted = false
			if aborting and scan.came then
				P.Note(L["Auction house closed %d s after the scan was asked, while reading: aborted, nothing was kept."]:format(scan.abortSecs))
			elseif aborting then
				P.Note(L["Auction house closed %d s after the scan was asked, before the game answered: aborted, nothing was kept."]:format(scan.abortSecs))
			else
				P.Note(scan and not scan.committing and L["Auction house closed, scan cancelled."] or L["Auction house closed."])
			end
		end
		P.Changed()
		P.ShowProgress()
		if scan or P.browse then
			P.Wake() -- (the driver ends it)
		end
	elseif event == "MERCHANT_SHOW" or event == "MERCHANT_UPDATE" then
		P.merchantDue = true
		P.Wake()
	elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
		if scan and scan.kind == "replicate" and scan.waiting and not scan.came then
			P.ReplicateAnswered(scan)
		elseif P.foreign then
			P.foreign.came = true -- (another addon's list came while ours ran: read once ours is done)
		end
	elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
		P.BrowseEvent(event, a)
	elseif event == "OWNED_AUCTIONS_UPDATED" then
		P.ownedDue = true
		P.Wake()
	elseif event == "AUCTION_HOUSE_AUCTION_CREATED" then
		P.ownedAsk = true
		P.Wake()
	elseif event == "AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION" then
		local kind = Number(a)
		local sold = Enum and Enum.AuctionHouseNotification and Enum.AuctionHouseNotification.AuctionSold or 4
		local expired = Enum and Enum.AuctionHouseNotification and Enum.AuctionHouseNotification.AuctionExpired or 5
		if (kind == sold or kind == expired) and #P.notes < 50 then
			P.notes[#P.notes + 1] = { sold = kind == sold, name = Text(b), id = Number(c) }
			P.Wake()
		end
	elseif event == "AUCTION_CANCELED" then
		if Number(a) and #P.notes < 50 then
			P.notes[#P.notes + 1] = { cancel = true, id = Number(a) }
			P.Wake()
		end
	elseif scan and scan.inflight and not scan.inflight.came and SameItem(a, scan.inflight.item) then
		scan.inflight.came = GetTime() -- (COMMODITY_SEARCH_RESULTS_UPDATED, ITEM_SEARCH_RESULTS_UPDATED)
	elseif P.ahOpen and (event == "COMMODITY_SEARCH_RESULTS_UPDATED" or event == "ITEM_SEARCH_RESULTS_UPDATED") then
		-- (someone else's search answered: the player's, the Sell tab's, another addon's)
		local item = type(a) == "table" and Number(a.itemID) or Number(a)
		if item and (P.seen[item] or P.seenN < SEEN_MAX) then
			if not P.seen[item] then
				P.seenN = P.seenN + 1
			end
			P.seen[item] = { key = type(a) == "table" and a or nil, at = GetTime() }
			P.Wake()
		end
	end
end)
P.EVENTS = { "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED",
	"REPLICATE_ITEM_LIST_UPDATE", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "MERCHANT_SHOW", "MERCHANT_UPDATE", "OWNED_AUCTIONS_UPDATED", "AUCTION_HOUSE_AUCTION_CREATED",
	"AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", "AUCTION_CANCELED" }

-- Whether something wants the engine: WhyPoor? on (its Crafting tab is the crafting margins), or P.Want's.
function P.Wanted()
	local wp = W.module
	if wp and wp.enabled then
		return true
	end
	return next(P.wants) ~= nil
end

function P.Want(who, on)
	P.wants[who] = on and true or nil
	P.Refresh()
end

function P.Start()
	local saved = P.Saved()
	if not saved then
		return
	end
	P.running = true
	for _, key in ipairs({ "houses", "vendor", "posted", "deposit" }) do
		saved[key] = type(saved[key]) == "table" and saved[key] or {}
	end
	P.Import()
	P.Hook()
	local frame = _G.AuctionHouseFrame
	P.ahOpen = type(frame) == "table" and frame.IsShown and frame:IsShown() == true or false
	P.houseDue = P.ahOpen
	for _, event in ipairs(P.EVENTS) do
		pcall(P.events.RegisterEvent, P.events, event)
	end
	P.job = coroutine.create(P.PruneJob)
	P.decoded = {}
	P.Changed()
	P.Wake()
end

function P.Stop()
	P.events:UnregisterAllEvents()
	P.running = false
	P.scan, P.job, P.merchantDue, P.houseDue, P.ownedDue, P.ownedAsk, P.ahOpen = nil, nil, false, false, false, false, false
	P.notes, P.last, P.decoded, P.long = {}, nil, {}, {}
	P.seen, P.seenN, P.foreign, P.autoScan, P.browse = {}, 0, nil, false, nil
	P.driver:Hide()
	P.Changed()
end

-- Starts or stops the engine as the modules want (safe to call any time).
function P.Refresh()
	local want = P.Wanted() and P.Saved() ~= nil
	if want and not P.running then
		P.Start()
	elseif not want and P.running then
		P.Stop()
	end
end

-- Modules switching on or off (WhyPoor?, Chronicle) and the login: looked at again.
hooksecurefunc(LT, "ApplyModuleState", function()
	P.Refresh()
end)
LT.onLogin[#LT.onLogin + 1] = function()
	C_Timer.After(0, P.Refresh) -- (the modules start right after onLogin)
end

-- /lefthy perf: what the engine is doing.
LT.PerfState("WhyPoor prices", function()
	if not P.running then
		return "off"
	end
	local s = P.scan
	local scan = "none"
	if s then
		scan = ("%s %s/%s%s"):format(tostring(s.kind), tostring(s.done or 0), tostring(s.total or "?"),
			s.committing and " (keeping it)" or s.waiting and " (waiting for the game)" or "")
	end
	return ("auction house %s, scan %s, job %s, driver %s, notes %d, revision %d"):format(P.ahOpen and "open" or "closed",
		scan, P.job and "running" or "none", P.driver:IsShown() and "running" or "idle", #P.notes, P.rev or 0)
end)
