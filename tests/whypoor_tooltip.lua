-- WhyPoor?'s item tooltip (Tooltip.lua): off by default (nothing added), on: the trend line, the red warning when
-- the newest price is over a day old (English and German text), the hint without Alt, the panel only while Alt is
-- held (on the right, on the left near the screen's edge; no days of supply), none for an item never seen, the
-- panel gone when the tooltip hides or the setting goes off, and nothing built before Alt.
-- Needs: no other file.
local suite = ...
local check, section, ns, LT = suite.check, suite.section, suite.ns, suite.LT

local W = ns.WhyPoor
local P, Tp = W.Prices, W.Tip
local M = W.module
local DAY = 86400
local key = P.HomeKey()
local SEEN, STALE, NONE = 9811, 9812, 9813
ITEMS[SEEN] = { name = "Tip Bandage", quality = 1 }
ITEMS[STALE] = { name = "Old Bandage", quality = 1 }
ITEMS[NONE] = { name = "Unseen Bandage", quality = 1 }

local function Plain(t) return (tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function Hover(item)
	GameTooltip:SetOwner(UIParent)
	GameTooltip:SetHyperlink("item:" .. item)
	local out = {}
	for _, l in ipairs(TOOLTIP.lines) do out[#out + 1] = Plain(l) end
	return out
end
local function Has(lines, needle)
	for _, l in ipairs(lines) do if l:find(needle, 1, true) then return true end end
	return false
end

-- A tooltip with what the real one has (shown, a place, a hide hook).
local shown, hideHooks, right = true, {}, 300
local was = { IsShown = GameTooltip.IsShown, HookScript = GameTooltip.HookScript, GetRight = GameTooltip.GetRight }
GameTooltip.IsShown = function() return shown end
GameTooltip.GetRight = function() return right end
GameTooltip.HookScript = function(_, ev, fn) if ev == "OnHide" then hideHooks[#hideHooks + 1] = fn end end

-- Prices: SEEN has 6 days of daily lows ending now; STALE's last scan was 3 days ago.
local now = time()
local today = P.Today(now)
for d = 6, 0, -1 do
	P.Store(key, SEEN, 5000 - d * 100, 100 - d * 5, now - d * DAY)
end
for d = 6, 3, -1 do
	P.Store(key, STALE, 4000, 50, now - d * DAY)
end
P.Store(key, STALE, 4000, 50, now - 3 * DAY)
-- SEEN's days with the listings' spread (as a full scan keeps them)
do
	local h = W.DB().prices.houses[key]
	for d = 6, 0, -1 do
		local lo = 5000 - d * 100
		local dist = P.DistText(P.Dist({ lo, lo + 50, lo + 100, lo + 3000 }, { 5, 3, 2, 1 }))
		h.items[SEEN] = P.Merge(P.Decode(h.items[SEEN]), now - d * DAY, lo, 100 - d * 5, dist)
	end
end

local settingWas = M.db.priceTip

section("WhyPoor? tooltip: on by default")
check(M.defaults and M.defaults.priceTip == true, "the setting is on by default")
M.db.priceTip = false
check(#Hover(SEEN) == 0, "off: the tooltip gets nothing")
Tp.Hidden()

section("WhyPoor? tooltip: the lines")
M.db.priceTip = true
STATE.alt = false
local lines = Hover(SEEN)
check(Has(lines, "AH 50s") and Has(lines, "%"), "a price and its move: " .. table.concat(lines, " | "))
check(Has(lines, "Hold Alt for price history"), "without Alt: the hint")
check(not Has(lines, "outdated"), "fresh prices: no warning")
lines = Hover(STALE)
check(Has(lines, "Price data outdated (3 days)"), "3 days old: the warning, got " .. table.concat(lines, " | "))
check(#Hover(NONE) == 0, "never seen: no lines")
local info = Tp.Lines(STALE, false)
local red = info[#info - 1]
check(red and red[2] == 1 and red[3] < 0.5, "the warning is red")
P.Store(key, STALE, 4000, 50, now - 30 * 3600)
check(Has(Hover(STALE), "Price data outdated (1 day)"), "30 hours: 1 day")
P.Store(key, STALE, 4000, 50, now - 3600)
check(not Has(Hover(STALE), "outdated"), "an hour: none")

section("WhyPoor? tooltip: the panel")
local made = 0
local pw = rawget(_G, "LefthyToolsWhyPoorTipPanel")
check(pw == nil, "nothing built before Alt")
STATE.alt = true
Hover(SEEN)
local panel = _G.LefthyToolsWhyPoorTipPanel
check(panel and panel:IsShown(), "Alt held: the panel is shown")
local days = Tp.Days(SEEN)
check(days and #days >= 2 and days[1].dist and days[1].dist.q1 <= days[1].dist.q3, "the box plot has days with their listings")
check(panel.pools.box and #panel.pools.box >= 2 and panel.pools.box[1]:IsShown(), "default: boxes")
M.db.priceTipLine = true
Tp.Update()
check(panel.pools.seg and panel.pools.seg[1]:IsShown() and not panel.pools.box[1]:IsShown(), "option: the line, no boxes")
M.db.priceTipLine = false
Tp.Update()
check(panel.pools.box[1]:IsShown(), "back to boxes")
check(Has({ panel.title:GetText() or "" }, "price history"), "its title")
check(not Has({ panel.legend:GetText() or "", panel.sub:GetText() or "" }, "supply"), "no days of supply")
Fire("MODIFIER_STATE_CHANGED", "LALT", 0)
check(panel:IsShown(), "still shown after the key event")
local p1 = panel.points and panel.points[1]
right = 1900
Tp.Update()
STATE.alt = false
Fire("MODIFIER_STATE_CHANGED", "LALT", 0)
check(not panel:IsShown(), "Alt released: the panel is gone")
STATE.alt = true
Fire("MODIFIER_STATE_CHANGED", "LALT", 1)
check(panel:IsShown(), "Alt again: back")
for _, fn in ipairs(hideHooks) do fn() end
check(not panel:IsShown(), "the tooltip hid: the panel too")
M.db.priceTip = false
Hover(SEEN)
check(not panel:IsShown(), "off: no panel")

M.db.priceTip = settingWas
STATE.alt = false
GameTooltip.IsShown, GameTooltip.HookScript, GameTooltip.GetRight = was.IsShown, was.HookScript, was.GetRight
Tp.Hidden()
