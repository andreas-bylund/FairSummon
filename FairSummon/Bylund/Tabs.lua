if select(2, ...).bylundOff then return end -- After the Warlock's pages. The strip at the foot of that window: the queue, the crew, the messages, the customers and the
-- earnings, one click apart. (Wuber has Ride and Drive there, and the pages as rows under the queue.)
local _, W = ...
local T, D, L = W.Theme, W.Driver, W.Bylund
local ui = W.UI.state

local TABS = { { "console", "Queue" }, { "places", "Places" }, { "crew", "Crew" }, { "messages", "Messages" }, { "customers", "Customers" }, { "earnings", "Earnings" } }
local HELPER = { console = true, crew = true, earnings = true } -- a clicker in somebody's crew has no riders of their own
local bar

function L.PaintTabs()
	if not bar then return end
	if D.ui and D.ui.root and not L.driveTitle then L.DriveTitle(D.ui.root) end
	if L.driveTitle then
		local seg = D.ui.console and D.ui.console.modeBar -- (Sell summons, Raid summons: stands in the header when it fits there)
		L.driveTitle:SetShown(not (seg and seg:IsShown() and seg.zone))
	end
	local on = D.ui and D.ui.mode == "console"
	local helper = on and D.Role() == "helper"
	local at = ui.settingsOpen and "" or D.CurrentScreen()
	local shown = {}
	for _, b in ipairs(bar.tabs) do
		local want = on and (not helper or HELPER[b.what]) or false
		b:SetShown(want)
		if want then shown[#shown + 1] = b end
		b.on = b.what == at
		b.label:SetTextColor(T.RGB(b.on and "accent" or b.hover and "white" or "muted"))
		b.line:SetShown(b.on)
	end
	if bar.count == #shown then return end
	bar.count = #shown
	-- each as wide as its word, with the room that is left shared between them
	local words, x = 0, 0
	for _, b in ipairs(shown) do words = words + b.label:GetStringWidth() end
	local spare = (bar.width - words) / math.max(1, #shown)
	for _, b in ipairs(shown) do
		local w = b.label:GetStringWidth() + spare
		b:SetWidth(w)
		b:ClearAllPoints()
		b:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", x, 0)
		x = x + w
	end
end

function L.DriveTabs(parent, width, height)
	bar = parent
	bar.width, bar.tabs = width, {}
	for i, tab in ipairs(TABS) do
		local b = CreateFrame("Button", nil, bar)
		b:SetSize(width / #TABS, height)
		b:RegisterForClicks("LeftButtonUp")
		b.what = tab[1]
		b.label = T.Text(b, "sub", "muted", "CENTER", "medium")
		b.label:SetPoint("CENTER", b, "CENTER", 0, 0)
		b.label:SetText(tab[2])
		b.line = T.Line(b, "accent", 1, "ARTWORK")
		b.line:SetPoint("TOPLEFT", b, "TOPLEFT", 8, 0)
		b.line:SetPoint("TOPRIGHT", b, "TOPRIGHT", -8, 0)
		b.line:SetHeight(2)
		b:SetScript("OnEnter", function(self) self.hover = true L.PaintTabs() end)
		b:SetScript("OnLeave", function(self) self.hover = nil L.PaintTabs() end)
		b:SetScript("OnClick", function(self) W.Safe("tab", L.DrivePage, self.what) end)
		bar.tabs[i] = b
	end
	L.PaintTabs()
end

local show = D.ShowScreen
function D.ShowScreen(...)
	local res = show(...)
	W.Safe("tabs", L.PaintTabs)
	return res
end
for _, ev in ipairs({ "PAGE", "DRIVE", "PROVIDER", "SETTINGS" }) do W.Listen(ev, function() W.Safe("tabs", L.PaintTabs) end) end
