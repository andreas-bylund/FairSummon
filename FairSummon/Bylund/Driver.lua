if select(2, ...).bylundOff then return end -- After UI.Driver.Build: the big driver button's fill is one flat colour, no gradients.
local _, W = ...
local T, D = W.Theme, W.Driver

local Fill = {}
Fill.__index = Fill
function Fill:Paint(lit)
	lit = math.max(0, math.min(1, tonumber(lit) or 1))
	if self.lit == lit then return end
	self.lit = lit
	self.violet:SetColor("accent", 0.12 * lit)
end
function Fill:SetShown(on) self.violet:SetShown(on) end
function D.HeroFill(frame, w, h, radius, sub)
	local f = setmetatable({ w = w, h = h, r = radius or 2 }, Fill)
	f.violet = T.NineSlice(frame, "rounded", 2, 0.25, "BACKGROUND", sub or 1)
	f.night = f.violet
	f.parts = f.violet.parts
	f:Paint(1)
	return f
end

-- not on the queue's page: the first shift's check marks and the race for a number
local Build = W.Mod("UI.Driver.Build")
function Build.drawFirstShiftCard(_, y) return y end
function Build.drawPioneerRace(_, y) return y end
function W.Drive.FirstShiftTicks() end
