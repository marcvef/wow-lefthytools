local _, ns = ...
local LT = ns.LT

-- Misc Tweaks: hideXpBar keeps Blizzard's experience / reputation bars hidden all the time, also
-- while playing (Mirage's xpbars group only fades them when idle). Off by default.
-- The bars live in StatusTrackingBarManager. Hide() isn't used: Blizzard shows and lays the manager
-- out itself. Its alpha is held at 0 instead (SetAlpha isn't protected, nothing is written on
-- Blizzard's frame): a post-hook on SetAlpha puts 0 back whenever something (Blizzard, Mirage's
-- fade) sets another value while the tweak is on. Switched off, the alpha goes back to 1 and
-- Mirage's own fading, if on, takes over again on its next tick.

local on = false
local hooked = false
local setting = false

local function Manager()
	return StatusTrackingBarManager
end

local function Hold(frame)
	if setting then
		return
	end
	setting = true
	frame:SetAlpha(0)
	setting = false
end

function ns.ApplyHideXpBar(enable)
	local m = Manager()
	on = enable and true or false
	if not m then
		return
	end
	if on and not hooked then
		hooked = true
		hooksecurefunc(m, "SetAlpha", function(self, a)
			if on and not setting and a ~= 0 then
				Hold(self)
			end
		end)
	end
	if on then
		Hold(m)
	else
		setting = true
		m:SetAlpha(1)
		setting = false
	end
end
