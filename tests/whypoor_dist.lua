-- WhyPoor?: a day's listing distribution (Prices.lua's P.Dist, P.DistText, P.DecodeDist): quartiles and mean
-- weighted by how many each stack holds, the far outliers; the short and the full text and their reading; a day's
-- text with it (with and without a friend and a time); a full scan's commit keeping it in the items entry (short)
-- and a watched item's daily (full); a search leaving it alone; P.DistByDay and P.Series; P.Usage.
-- Needs: no other file.
local suite = ...
local check, section, ns, LT = suite.check, suite.section, suite.ns, suite.LT
local W = ns.WhyPoor
local P = W.Prices
local DAY = 86400
local key = P.HomeKey()
local function H() return W.DB().prices.houses[key] end

section("WhyPoor? prices: the distribution of listings")
local d = P.Dist({ 100, 110, 120, 130, 5000 }, { 1, 1, 1, 1, 1 })
check(d.min == 100 and d.q1 == 110 and d.med == 120 and d.q3 == 130, "quartiles of five listings")
check(d.wh == 130 and d.max == 5000 and d.out[1] == 5000 and #d.out == 1, "the far one is an outlier, the whisker stops at 130")
check(d.n == 5 and d.mean == math.floor((100 + 110 + 120 + 130 + 5000) / 5 + 0.5), "count and mean")
local w = P.Dist({ 200, 100 }, { 1, 10 })
check(w.med == 100 and w.q3 == 100 and w.mean == 109, "weighted by count: ten at 100 outweigh one at 200")
check(w.max == 200 and w.wh == 100 and w.out[1] == 200, "a lone dearer listing beyond a flat middle is an outlier")
local flat = P.Dist({ 100, 110, 120 }, { 1, 1, 1 })
check(#flat.out == 0 and flat.wh == 120, "no outlier when the spread is the whole")
check(P.Dist({}, {}) == nil, "no listings: none")
local many = {}
local cnt = {}
for i = 1, 20 do many[i], cnt[i] = 100 + i, 1 end
many[21], cnt[21] = 9000, 1
many[22], cnt[22] = 9500, 1
many[23], cnt[23] = 9800, 1
many[24], cnt[24] = 9900, 1
local m = P.Dist(many, cnt)
check(#m.out == 3 and m.out[1] == 9900 and m.out[3] == 9500, "three outliers at most, highest first")

section("WhyPoor? prices: the text")
local short, full = P.DistText(d), P.DistText(d, true)
local ds, df = P.DecodeDist(short), P.DecodeDist(full)
check(ds.min == 100 and ds.q1 == 110 and ds.med == 120 and ds.q3 == 130 and ds.wh == 130 and ds.max == 5000, "short text reads back")
check(ds.mean == nil and ds.out[1] == 5000, "short: no mean, the max as the outlier")
check(df.mean == d.mean and df.n == 5, "full: mean and count")
local dm = P.DecodeDist(P.DistText(m, true))
check(dm.out[1] == 9900 and dm.out[2] == 9800 and dm.out[3] == 9500, "full: the next outliers")
check(#short < #full and #short <= 20, "short is short (" .. #short .. " bytes)")
check(P.DecodeDist("") == nil and P.DecodeDist("1:2") == nil and P.DecodeDist(nil) == nil, "broken: none")
local e = P.Decode("1,5,3;100,7,2," .. short .. ";99,8,1")
check(e and #e.days == 2 and e.days[1][4] == short and e.days[2][4] == nil, "an items text with and without it")
check(P.Encode(e) == "1,5,3;100,7,2," .. short .. ";99,8,1", "and written back as it was")
for _, c in ipairs({ { nil, nil }, { 3, nil }, { nil, 12 }, { 3, 12 } }) do
	local day = { 20000, 10, 12, 8, 9, 4, c[2], c[1], full }
	local back = P.DayEntry(P.DayText(day))
	check(back and back[9] == full and back[8] == c[1] and back[7] == c[2] and back[4] == 8, "a day with it, who " .. tostring(c[1]) .. " at " .. tostring(c[2]))
end
local plain = P.DayEntry(P.DayText({ 20000, 10, 12, 8, 9, 4, 12, 3 }))
check(plain and plain[8] == 3 and plain[9] == nil, "a day without it as before")

section("WhyPoor? prices: kept by a full scan")
local ITEM, WATCHED = 9951, 9952
ITEMS[ITEM] = { name = "Dist Item", quality = 1 }
ITEMS[WATCHED] = { name = "Dist Watched", quality = 1 }
local watchWas = W.DB().watch
W.DB().watch = { WATCHED }
local t = time()
local function Found()
	return {
		[ITEM] = { q = 5, p = 100, pp = { 100, 110, 120, 130, 5000 }, pc = { 1, 1, 1, 1, 1 } },
		[WATCHED] = { q = 3, p = 50, pp = { 50, 60, 70 }, pc = { 1, 1, 1 } },
	}
end
P.Commit({ key = key, t = t }, Found(), nil)
local item = P.Decode(H().items[ITEM])
check(item.days[1][4] == short, "the items entry has the short form")
check(P.DecodeDist(P.Decode(H().items[WATCHED]).days[1][4]).med == 60, "also for a watched item")
local daily = P.DecodeDaily(H().daily[WATCHED])
check(daily[1][9] and P.DecodeDist(daily[1][9]).n == 3, "a watched item's day has the full form")
check(H().daily[ITEM] == nil, "an unwatched item has no daily")
local by = P.DistByDay(ITEM)
check(by[P.Today(t)] and by[P.Today(t)].q3 == 130, "DistByDay: unwatched, from the items entry")
check(P.DistByDay(WATCHED)[P.Today(t)].mean == 60, "DistByDay: watched, from the daily")
local points = P.Series(WATCHED, t - DAY, t + DAY)
local last = points[#points]
check(last and last.dist and last.dist.med == 60, "P.Series: a day point carries it")

P.Store(key, ITEM, 90, 6, t + 600)
check(P.Decode(H().items[ITEM]).days[1][4] == short, "a single search leaves the day's distribution alone")
P.Commit({ key = key, t = t + 3600 }, { [ITEM] = { q = 2, p = 300, pp = { 300, 310 }, pc = { 1, 1 } } }, nil)
check(P.DecodeDist(P.Decode(H().items[ITEM]).days[1][4]).min == 300, "a later scan the same day replaces it")
P.Commit({ key = key, t = t + 7200 }, {}, nil)
check(P.DecodeDist(P.Decode(H().items[ITEM]).days[1][4]).min == 300, "a scan that lists none leaves it")

section("WhyPoor? prices: how much is kept")
local u = P.Usage()
local byName = {}
for _, s in ipairs(u.stores) do byName[s.name] = s end
check(u.houses >= 1 and byName.items.entries >= 2 and byName.items.bytes > 0, "items counted")
check(byName.daily.entries >= 1, "daily counted")
local sum = 0
for _, s in ipairs(u.stores) do sum = sum + s.bytes end
check(sum == u.total, "the total is the stores' sum")
check(u.itemDays.full >= 1 and u.itemDays.fullBytes > 0, "items days with box data counted")

section("WhyPoor? prices: old days keep the low only")
local oldKey = "TEST-old"
local oldT = 100 * 86400 * 365
local days = {}
for i = 0, 100 do
	days[#days + 1] = { P.Today(oldT) - i, 500 + i, 3, "1:1:1:1" }
end
local merged = P.Decode(P.Merge({ seen = oldT, low = 500, qty = 3, days = days }, oldT, 400, 2, "1:1:1:1"))
check(#merged.days == 90, "90 days kept, older go")
check(merged.days[1][4] ~= nil and merged.days[14][4] ~= nil, "the last 14 days keep their distribution")
check(merged.days[15][4] == nil and merged.days[90][4] == nil and merged.days[90][2] == 589, "older days keep the low only")
check(P.Decode(P.Encode(merged)).days[20][2] == merged.days[20][2], "round trip")
local found
for _, x in ipairs(u.watched) do found = found or x.item == WATCHED end
check(found, "the watched item is listed")
W.DB().watch = watchWas
