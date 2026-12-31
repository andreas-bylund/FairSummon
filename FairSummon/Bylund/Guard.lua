-- Loads first. Wuber and this addon are the same program on the network and use the same frame names, so only one of
-- them may run. The TOC names Wuber as an optional dependency, so the game has loaded it before this file if it is
-- switched on: whether it is loaded is the whole question. (What GetAddOnEnableState says for a character differs
-- between clients.) With Wuber loaded every other file of this addon stops at its first line.
local ADDON, W = ...

local OTHER = "Wuber"
local function otherOn()
	if ADDON == OTHER then return false end -- (a build made for Wuber's own tests)
	local loaded = type(C_AddOns) == "table" and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
	if type(loaded) ~= "function" then return false end
	local ok, yes = pcall(loaded, OTHER)
	return ok and yes and true or false
end

W.bylundOff = otherOn()
if not W.bylundOff then return end

local f = CreateFrame("Frame", "FairSummonConflict", UIParent)
f:SetSize(400, 150)
f:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
f:SetFrameStrata("DIALOG")
f:EnableMouse(true)
f:Hide()
local bg = f:CreateTexture(nil, "BACKGROUND")
bg:SetAllPoints(f)
bg:SetColorTexture(0.086, 0.09, 0.094, 1)
local text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
text:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -16)
text:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -16)
text:SetJustifyH("LEFT")
text:SetText("FairSummon is off because Wuber is also switched on. They can't run at the same time.")
local function button(label, x, click)
	local b = CreateFrame("Button", nil, f)
	b:SetSize(176, 36)
	b:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", x, 16)
	local t = b:CreateTexture(nil, "ARTWORK")
	t:SetAllPoints(b)
	t:SetColorTexture(0.17, 0.18, 0.19, 1)
	local s = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	s:SetPoint("CENTER", b, "CENTER")
	s:SetText(label)
	b:SetScript("OnClick", click)
	return b
end
f.use = button("Switch Wuber off", 16, function()
	pcall(C_AddOns.DisableAddOn, OTHER)
	text:SetText("Wuber is switched off. Type /reload to start FairSummon.")
	f.use:Hide()
end)
f.keep = button("Keep Wuber", 208, function() f:Hide() end)
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function(self) self:Show() end)
