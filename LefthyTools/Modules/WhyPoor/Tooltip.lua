local _, ns = ...
local LT = ns.LT
local L = ns.L
local W = ns.WhyPoor or {}
ns.WhyPoor = W

-- WhyPoor?'s item tooltip (W.Tip, Tp), setting priceTip, on by default: for any item with auction
-- house prices, not only watched ones.
--   * The item tooltip gets one short trend line ("AH 38s 10c  -12% (7d)  low": the price now, its move over
--     the days known, at most 7, and low/high when it is well under/over the usual price), a red warning when
--     the newest price (mine or a friend's) is older than a day, and a hint to hold Alt.
--   * Alt held: a panel on the tooltip's right (its left near the screen's edge) with one box per day of the
--     last 30 days (what's known) from a scan's listings: the box the middle half of the listed items (by how many
--     each stack holds), a tick at the median, a dot for the mean, the whisker from the lowest to the highest not
--     far out, dots for the far ones; a day without that data (older than the feature) is a point on the price
--     line; no day with it: the line. The listed counts under it as bars (orange where fewer were listed than the bucket
--     before, blue otherwise). Setting priceTipLine: the price line instead (the usual price dotted), same bars.
--     No days of supply.
-- What it costs: off, nothing; on, a post-call on item tooltips that reads the saved prices (no scan), and while
-- an item tooltip is up one key event (MODIFIER_STATE_CHANGED) that only looks for Alt. The panel is built only
-- while Alt is held, from pools made once, and redrawn only when the item, the prices or the size changed.

local Tp = {}
W.Tip = Tp

local DAY = 86400
local DAYS = 90            -- the panel's span at most (days over 14 old have a low only: dots and a line)
local BUCKETS = 30         -- the points the panel's line and bars are cut to
local TREND_DAYS = 7
local W_PANEL, H_PANEL = 380, 298
local PLOT_L, PLOT_R, PLOT_T, PLOT_H = 44, 8, 52, 128
local BAR_H, BAR_GAP = 46, 26 -- (the gap holds the time labels)
local ORANGE, BLUE = { 1, 0.62, 0.24 }, { 0.29, 0.56, 0.89 }

local function Num(v)
	return type(v) == "number" and not LT.IsSecret(v) and v or nil
end

local function On()
	local M = W.module
	return M and M.enabled and M.db and M.db.priceTip and true or false
end

local function M_Line()
	local M = W.module
	return M and M.db and M.db.priceTipLine and true or false
end

---------------------------------------------------------------------------
-- What is known of an item
---------------------------------------------------------------------------

-- { low (copper now; nil: none listed), seen, usual, days (how old: whole days when over a day, else nil),
--   change (fraction since ref), refDays, tag ("low" | "high" | nil) } or nil (never seen here).
function Tp.Info(item)
	local P = W.Prices
	local get = P and P.Get and P.Get(item)
	if type(get) ~= "table" or not Num(get.seen) then
		return nil
	end
	local now = time()
	local out = { low = Num(get.low) and get.low > 0 and get.low or nil, seen = get.seen, usual = Num(get.value) }
	local age = now - get.seen
	if age > DAY then
		out.days = math.max(1, math.floor(age / DAY))
	end
	if out.low then
		local list = P.History and P.History(item) or {}
		local today = P.Today and P.Today() or math.floor(now / DAY)
		local ref
		for _, d in ipairs(list) do
			if Num(d.day) and Num(d.low) and d.day >= today - TREND_DAYS and d.day < today then
				ref = d
				break -- (the oldest within the days: list is oldest first)
			end
		end
		if ref and ref.low > 0 then
			out.change, out.refDays = (out.low - ref.low) / ref.low, math.max(1, today - ref.day)
		end
		if out.usual and out.usual > 0 then
			local r = out.low / out.usual
			out.tag = r <= 0.85 and "low" or r >= 1.15 and "high" or nil
		end
	end
	return out
end

-- The tooltip's lines for an item: { { text, r, g, b }, ... } (none: the item has no prices here).
function Tp.Lines(item, altDown)
	local info = Tp.Info(item)
	if not info then
		return {}
	end
	local out = {}
	local money = W.Money(info.low)
	local text = money and L["AH %s"]:format(money) or L["AH: none listed"]
	if info.change then
		local pct = math.floor(math.abs(info.change) * 100 + 0.5)
		local sign = info.change > 0.005 and "+" or info.change < -0.005 and "-" or ""
		text = text .. "  " .. (pct > 0 and sign or "") .. pct .. "% (" .. L["%dd"]:format(info.refDays) .. ")"
	end
	if info.tag then
		text = text .. "  " .. (info.tag == "low" and L["low"] or L["high"])
	end
	local color = { 1, 0.82, 0 }
	out[#out + 1] = { text, color[1], color[2], color[3] }
	if info.days then
		out[#out + 1] = { info.days == 1 and L["Price data outdated (1 day)"] or L["Price data outdated (%d days)"]:format(info.days),
			1, 0.2, 0.2 }
	end
	if not altDown then
		out[#out + 1] = { L["Hold Alt for price history"], 0.5, 0.5, 0.5 }
	end
	return out
end

-- The panel's data: at most BUCKETS { t, price, qty } over the last DAYS days, oldest first, and the span in
-- days; nil when fewer than two points.
function Tp.Series(item)
	local Ch = W.Chart
	if not (Ch and Ch.Points) then
		return nil
	end
	local now = time()
	local points = Ch.Points(item, now - DAYS * DAY, now)
	if Ch.TrimHigh then
		points = Ch.TrimHigh(points) -- (drawn only: the saved data keeps its outliers)
	end
	if #points < 2 then
		return nil
	end
	local first, last = points[1].t, points[#points].t
	if last <= first then
		return nil
	end
	local out = {}
	if #points <= BUCKETS then
		for i, p in ipairs(points) do
			out[i] = { t = p.t, price = p.price, qty = p.qty }
		end
	else
		local width = (last - first) / BUCKETS
		local slot
		for _, p in ipairs(points) do
			local b = math.min(BUCKETS, math.floor((p.t - first) / width) + 1)
			if slot == b then
				out[#out] = { t = p.t, price = p.price, qty = p.qty } -- (the bucket's last point)
			else
				out[#out + 1] = { t = p.t, price = p.price, qty = p.qty }
				slot = b
			end
		end
	end
	return out, math.max(1, math.floor((last - first) / DAY + 0.5))
end

-- The box plot's data: one { t, low, qty, dist (P.DecodeDist's: that day's listings; nil: not known) } per day over
-- the last DAYS days, oldest first, and the span in days; nil when fewer than two days or none has listings data
-- (then the price line is drawn).
function Tp.Days(item)
	local Ch = W.Chart
	if not (Ch and Ch.Points) then
		return nil
	end
	local now = time()
	local points = Ch.Points(item, now - DAYS * DAY, now)
	local dists = W.Prices and W.Prices.DistByDay and W.Prices.DistByDay(item) or {}
	-- extreme high outliers: days whose cheapest price is far out aren't drawn, a day's far listings are drawn at the fence
	local fence
	if Ch.Fence then
		local lows = {}
		for i, p in ipairs(points) do
			lows[i] = p.low or p.price
		end
		fence = Ch.Fence(lows)
	end
	local out, day, any = {}, nil, false
	for _, p in ipairs(points) do
		local d = math.floor(p.t / DAY)
		local lo = p.low or p.price
		if fence and lo > fence then
			-- (not drawn)
		elseif d == day then
			local o = out[#out]
			o.low = math.min(o.low, lo)
			o.qty, o.t = p.qty, p.t
		else
			local dist = dists[d]
			if dist and fence and dist.max > fence then
				local c = {}
				for k, v in pairs(dist) do
					c[k] = v
				end
				c.max, c.wh, c.q3 = math.min(c.max, fence), math.min(c.wh, fence), math.min(c.q3, fence)
				c.med, c.q1, c.min = math.min(c.med, fence), math.min(c.q1, fence), math.min(c.min, fence)
				c.out = {}
				for _, v in ipairs(dist.out or {}) do
					if v <= fence then
						c.out[#c.out + 1] = v
					end
				end
				dist = c
			end
			out[#out + 1] = { t = p.t, low = lo, qty = p.qty, dist = dist }
			any = any or dist ~= nil
			day = d
		end
	end
	if #out < 2 or not any then
		return nil
	end
	return out, math.max(1, math.floor((out[#out].t - out[1].t) / DAY + 0.5))
end

---------------------------------------------------------------------------
-- The panel
---------------------------------------------------------------------------

local panel

local function Pools(f, kind, n, make)
	local pool = f.pools[kind]
	if not pool then
		pool = {}
		f.pools[kind] = pool
	end
	for i = 1, n do
		if not pool[i] then
			pool[i] = make()
		end
		pool[i]:Show()
	end
	for i = n + 1, #pool do
		pool[i]:Hide()
	end
	return pool
end

local function Build()
	local f = CreateFrame("Frame", "LefthyToolsWhyPoorTipPanel", UIParent)
	f:SetSize(W_PANEL, H_PANEL)
	f:SetFrameStrata("TOOLTIP")
	f:SetClampedToScreen(true)
	if LT.Window and LT.Window.Dress then
		LT.Window.Dress(f)
	end
	f.pools = {}
	f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	f.title:SetPoint("TOPLEFT", 11, -9)
	f.sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	f.sub:SetPoint("TOPLEFT", 11, -28)
	f.sub:SetTextColor(0.6, 0.63, 0.67)
	f.plot = CreateFrame("Frame", nil, f)
	f.plot:SetPoint("TOPLEFT", PLOT_L, -PLOT_T)
	f.plot:SetSize(W_PANEL - PLOT_L - PLOT_R, PLOT_H + BAR_GAP + BAR_H)
	f.back = f.plot:CreateTexture(nil, "BACKGROUND")
	f.back:SetAllPoints()
	f.back:SetColorTexture(1, 1, 1, 0.035)
	f.legend = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	f.legend:SetPoint("BOTTOMLEFT", 11, 8)
	f.legend:SetJustifyH("LEFT")
	f.legend:SetTextColor(0.6, 0.63, 0.67)
	f:Hide()
	return f
end

local function Ch_Ticks(a, b, n)
	local Ch = W.Chart
	return Ch and Ch.Ticks and Ch.Ticks(a, b, n) or {}
end

-- Draws the item's series; false when there is nothing to draw.
local function Draw(f, item, line)
	local points, span
	if not line then
		points, span = Tp.Days(item)
	end
	local boxes = points ~= nil -- (a box plot needs two days; else the line)
	if not boxes then
		points, span = Tp.Series(item)
	end
	if not points then
		return false
	end
	local info = Tp.Info(item) or {}
	local name = C_Item and C_Item.GetItemInfo and select(1, C_Item.GetItemInfo(item)) or ("#" .. item)
	f.title:SetText((name or ("#" .. item)) .. " · " .. L["price history"])
	local sub = L["Last %d days"]:format(span)
	local now = info.low or points[#points].price
	sub = sub .. " · " .. L["now %s"]:format(W.Money(now) or "-")
	if info.usual then
		sub = sub .. " · " .. L["usual %s"]:format(W.Money(info.usual))
	end
	f.sub:SetText(sub)

	local lo, hi = math.huge, 0
	for _, p in ipairs(points) do
		local d = p.dist
		lo, hi = math.min(lo, d and d.min or p.low or p.price), math.max(hi, d and d.max or p.low or p.price)
	end
	if info.usual and not boxes then
		lo, hi = math.min(lo, info.usual), math.max(hi, info.usual)
	end
	local pad = math.max((hi - lo) * 0.1, hi * 0.02, 1)
	lo, hi = math.max(0, lo - pad), hi + pad
	local pw = W_PANEL - PLOT_L - PLOT_R
	local t0, t1 = points[1].t, points[#points].t
	-- bar width from the smallest real gap between points (days are not evenly spaced), never wider than that gap
	local minGap = math.huge
	for i = 2, #points do
		local g = points[i].t - points[i - 1].t
		if g > 0 and g < minGap then minGap = g end
	end
	local bw = math.max(2, pw / #points - 2)
	if minGap < math.huge and t1 > t0 then
		bw = math.max(2, math.min(bw, minGap / (t1 - t0) * (pw - 10) - 2))
	end
	local inset = math.max(5, math.ceil(bw / 2) + 1) -- (the first and last bar and the dot stay inside the background)
	local function X(t) return inset + (t - t0) / (t1 - t0) * (pw - 2 * inset) end
	local function Y(v) return (v - lo) / (hi - lo) * PLOT_H + BAR_H + BAR_GAP end
	local plot = f.plot

	-- grid lines with labels
	local grid = Pools(f, "grid", 4, function() return plot:CreateLine(nil, "BACKGROUND") end)
	local labels = Pools(f, "label", 4, function()
		local fs = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		fs:SetTextColor(0.6, 0.63, 0.67)
		return fs
	end)
	for i = 1, 4 do
		local v = lo + (hi - lo) * (i - 0.5) / 4
		local y = Y(v)
		grid[i]:SetThickness(1)
		grid[i]:SetColorTexture(1, 1, 1, 0.08)
		grid[i]:SetStartPoint("BOTTOMLEFT", plot, 0, y)
		grid[i]:SetEndPoint("BOTTOMLEFT", plot, pw, y)
		labels[i]:ClearAllPoints()
		labels[i]:SetPoint("RIGHT", plot, "BOTTOMLEFT", -4, y)
		labels[i]:SetText(W.Money(v) or "")
	end

	if boxes then
		-- one box per day: the middle half of the listed items (by quantity), a tick at the median, a whisker from the
		-- lowest to the highest not far out, dots for the far ones; a day without listings data: the price line
		Pools(f, "dash", 0)
		Pools(f, "dot", 0)
		local nd = 0
		for _, p in ipairs(points) do
			nd = nd + (p.dist and 1 or 0)
		end
		local whisk = Pools(f, "whisk", nd * 3, function() return plot:CreateLine(nil, "ARTWORK") end)
		local box = Pools(f, "box", nd, function() return plot:CreateTexture(nil, "OVERLAY") end)
		local med = Pools(f, "med", nd, function() return plot:CreateTexture(nil, "OVERLAY", nil, 2) end)
		local mean = Pools(f, "mean", nd, function() return plot:CreateTexture(nil, "OVERLAY", nil, 2) end)
		local out = Pools(f, "out", nd * 3, function() return plot:CreateTexture(nil, "OVERLAY") end)
		local solo = Pools(f, "ldot", #points, function() return plot:CreateTexture(nil, "OVERLAY") end)
		local nseg = 0
		for i = 1, #points - 1 do
			nseg = nseg + ((not points[i].dist and not points[i + 1].dist) and 1 or 0)
		end
		local segs = Pools(f, "seg", nseg, function() return plot:CreateLine(nil, "OVERLAY") end)
		local k, ns2 = 0, 0
		for i, p in ipairs(points) do
			local x = X(p.t)
			local d = p.dist
			local last = i == #points
			if d then
				k = k + 1
				local cap = math.max(2, bw / 2)
				local segs3 = { { x, d.min, x, d.wh }, { x - cap, d.min, x + cap, d.min }, { x - cap, d.wh, x + cap, d.wh } }
				for j, sg in ipairs(segs3) do
					local ln = whisk[(k - 1) * 3 + j]
					ln:SetThickness(1)
					ln:SetColorTexture(0.6, 0.63, 0.67, 1)
					ln:SetStartPoint("BOTTOMLEFT", plot, sg[1], Y(sg[2]))
					ln:SetEndPoint("BOTTOMLEFT", plot, sg[3], Y(sg[4]))
				end
				local y1, y2 = Y(d.q1), Y(d.q3)
				box[k]:SetColorTexture(1, 0.82, 0, last and 1 or 0.75)
				box[k]:SetSize(bw, math.max(3, y2 - y1))
				box[k]:ClearAllPoints()
				box[k]:SetPoint("BOTTOM", plot, "BOTTOMLEFT", x, y1)
				med[k]:SetColorTexture(1, 1, 1, 1)
				med[k]:SetSize(bw, 2)
				med[k]:ClearAllPoints()
				med[k]:SetPoint("CENTER", plot, "BOTTOMLEFT", x, Y(d.med))
				if d.mean and d.mean >= d.min and d.mean <= d.max then
					mean[k]:SetColorTexture(0.25, 0.2, 0, 1)
					mean[k]:SetSize(3, 3)
					mean[k]:ClearAllPoints()
					mean[k]:SetPoint("CENTER", plot, "BOTTOMLEFT", x, Y(d.mean))
					mean[k]:Show()
				else
					mean[k]:Hide()
				end
				for j = 1, 3 do
					local o = out[(k - 1) * 3 + j]
					local v = d.out and d.out[j]
					if v then
						o:SetColorTexture(1, 0.82, 0, 0.9)
						o:SetSize(3, 3)
						o:ClearAllPoints()
						o:SetPoint("CENTER", plot, "BOTTOMLEFT", x, Y(v))
						o:Show()
					else
						o:Hide()
					end
				end
				solo[i]:Hide()
			else
				solo[i]:SetColorTexture(1, 0.82, 0, 1)
				solo[i]:SetSize(5, 5)
				solo[i]:ClearAllPoints()
				solo[i]:SetPoint("CENTER", plot, "BOTTOMLEFT", x, Y(p.low))
				solo[i]:Show()
				local nx = points[i + 1]
				if nx and not nx.dist then
					ns2 = ns2 + 1
					segs[ns2]:SetThickness(2)
					segs[ns2]:SetColorTexture(1, 0.82, 0, 1)
					segs[ns2]:SetStartPoint("BOTTOMLEFT", plot, x, Y(p.low))
					segs[ns2]:SetEndPoint("BOTTOMLEFT", plot, X(nx.t), Y(nx.low))
				end
			end
		end
	else
		Pools(f, "whisk", 0)
		Pools(f, "box", 0)
		Pools(f, "med", 0)
		Pools(f, "mean", 0)
		Pools(f, "out", 0)
		Pools(f, "ldot", 0)
		-- the usual price, dotted (dashes), then the price line
		local dashes = info.usual and math.floor(pw / 10) or 0
		local dash = Pools(f, "dash", dashes, function() return plot:CreateLine(nil, "ARTWORK") end)
		for i = 1, dashes do
			local y = Y(info.usual)
			dash[i]:SetThickness(1)
			dash[i]:SetColorTexture(0.42, 0.45, 0.5, 1)
			dash[i]:SetStartPoint("BOTTOMLEFT", plot, (i - 1) * 10, y)
			dash[i]:SetEndPoint("BOTTOMLEFT", plot, (i - 1) * 10 + 5, y)
		end
		local segs = Pools(f, "seg", #points - 1, function() return plot:CreateLine(nil, "OVERLAY") end)
		for i = 1, #points - 1 do
			segs[i]:SetThickness(2)
			segs[i]:SetColorTexture(1, 0.82, 0, 1)
			segs[i]:SetStartPoint("BOTTOMLEFT", plot, X(points[i].t), Y(points[i].price))
			segs[i]:SetEndPoint("BOTTOMLEFT", plot, X(points[i + 1].t), Y(points[i + 1].price))
		end
		local dot = Pools(f, "dot", 1, function()
			local d = plot:CreateTexture(nil, "OVERLAY")
			d:SetSize(7, 7)
			return d
		end)[1]
		dot:SetColorTexture(1, 0.82, 0, 1)
		dot:ClearAllPoints()
		dot:SetPoint("CENTER", plot, "BOTTOMLEFT", X(t1), Y(points[#points].price))
	end

	-- the listed counts: bars, orange where fewer than before
	local top = 0
	for _, p in ipairs(points) do
		top = math.max(top, p.qty or 0)
	end
	local bars = Pools(f, "bar", #points, function() return plot:CreateTexture(nil, "ARTWORK") end)
	for i, p in ipairs(points) do
		local q = p.qty or 0
		local c = (i > 1 and q < (points[i - 1].qty or 0)) and ORANGE or BLUE
		bars[i]:SetColorTexture(c[1], c[2], c[3], 1)
		bars[i]:SetSize(bw, math.max(1, top > 0 and BAR_H * q / top or 1))
		bars[i]:ClearAllPoints()
		bars[i]:SetPoint("BOTTOM", plot, "BOTTOMLEFT", X(p.t), 0)
	end

	-- time labels in the gap above the bars: hours for a day or two, else days
	local ticks = Ch_Ticks(t0, t1, 5)
	local xl = Pools(f, "xlab", #ticks, function()
		local fs = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		fs:SetTextColor(0.6, 0.63, 0.67)
		return fs
	end)
	local lastRight
	for i, tk in ipairs(ticks) do
		local x = X(tk.t)
		xl[i]:SetText(tk.text)
		local half = (xl[i]:GetStringWidth() or 0) / 2
		if x - half < 0 or x + half > pw or (lastRight and x - half < lastRight + 4) then
			xl[i]:Hide()
		else
			xl[i]:ClearAllPoints()
			xl[i]:SetPoint("TOP", plot, "BOTTOMLEFT", x, BAR_H + BAR_GAP - 4)
			lastRight = x + half
		end
	end
	f.legend:SetText((boxes and L["Box: middle half of the listings, tick: median, dots: far outliers"] .. "\n" or "")
		.. L["|cffff9f3dListed fewer|r   |cff4a90e2Listed the same or more|r   (bars: how many were listed)"])
	return true
end

-- Shows or hides the panel for the tooltip now up (Alt held, an item with a series).
function Tp.Update()
	local tip = Tp.tip
	local item = Tp.item
	local want = On() and item and tip and (not tip.IsShown or tip:IsShown()) and IsAltKeyDown and IsAltKeyDown()
	if not want then
		if panel and panel:IsShown() then
			panel:Hide()
		end
		return
	end
	panel = panel or Build()
	local line = M_Line()
	local key = item .. ":" .. (line and "l" or "b") .. ":" .. (W.Prices and W.Prices.Revision and W.Prices.Revision() or 0)
	if panel.key ~= key then
		panel.key = key
		panel.has = Draw(panel, item, line)
	end
	if not panel.has then
		panel:Hide()
		return
	end
	panel:ClearAllPoints()
	local right = tip.GetRight and Num(tip:GetRight())
	local screen = Num(GetScreenWidth and GetScreenWidth())
	if right and screen and right + 4 + W_PANEL > screen then
		panel:SetPoint("TOPRIGHT", tip, "TOPLEFT", -4, 0)
	else
		panel:SetPoint("TOPLEFT", tip, "TOPRIGHT", 4, 0)
	end
	panel:Show()
end

---------------------------------------------------------------------------
-- The hooks
---------------------------------------------------------------------------

local listener = CreateFrame("Frame")
listener:SetScript("OnEvent", function(_, _, key)
	if key == nil or key == "LALT" or key == "RALT" then
		LT.Guard("WhyPoor.tip", Tp.Pressed)
	end
end)

-- Alt went down or up: rebuild the tooltip's lines (the hint) when the game can, and the panel.
function Tp.Pressed()
	local tip = Tp.tip
	if tip and Tp.item and tip.RefreshData and (not tip.IsShown or tip:IsShown()) then
		tip:RefreshData() -- (runs the post-call again)
	end
	Tp.Update()
end

local hooked = false

function Tp.Hidden()
	Tp.item = nil
	listener:UnregisterEvent("MODIFIER_STATE_CHANGED")
	if panel and panel:IsShown() then
		panel:Hide()
	end
end

local function OnItemTooltip(tooltip, info)
	if tooltip ~= GameTooltip then
		return
	end
	if not On() then
		Tp.item = nil
		return
	end
	local item = info and info.id
	if type(item) ~= "number" or LT.IsSecret(item) then
		Tp.item = nil
		return
	end
	local alt = IsAltKeyDown and IsAltKeyDown() or false
	local lines = Tp.Lines(item, alt)
	if #lines == 0 then
		Tp.Hidden()
		return
	end
	for _, line in ipairs(lines) do
		tooltip:AddLine(line[1], line[2], line[3], line[4])
	end
	Tp.tip, Tp.item = tooltip, item
	listener:RegisterEvent("MODIFIER_STATE_CHANGED")
	if not hooked and tooltip.HookScript then
		hooked = true
		tooltip:HookScript("OnHide", function() LT.Guard("WhyPoor.tip", Tp.Hidden) end)
	end
	Tp.Update()
end

-- The setting changed: off takes the panel away.
function Tp.SettingsChanged()
	if not On() then
		Tp.Hidden()
	end
end
-- (W.Changed calls W.Chart.SettingsChanged; this one is called from there too, see WhyPoor.lua.)

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType
	and Enum.TooltipDataType.Item then
	TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, info)
		LT.Guard("WhyPoor.tip", OnItemTooltip, tooltip, info)
	end)
end
