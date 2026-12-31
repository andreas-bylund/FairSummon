if select(2, ...).bylundOff then return end -- After UI.Window: stands in for the parts of Wuber's window that are not in this addon. UI.Window keeps the Warlock's
-- pages; here it gets a flat frame in place of the drawn phone, and empty pages in place of the passenger's.
local _, W = ...
local KitMod = W.Mod("UI.Kit")
local ui = KitMod.ui
local T = W.Theme
local UI = W.UI

local function none() end
local function no() return false end

-- A thin border: four lines, drawn inside the frame.
local function border(f, colour, layer)
	local out = {}
	for i, p in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
		local t = T.Line(f, colour or "line", 1, layer or "BORDER")
		t:SetPoint(p[1], f, p[1], 0, 0)
		t:SetPoint(p[2], f, p[2], 0, 0)
		if i <= 2 then t:SetHeight(1) else t:SetWidth(1) end
		out[i] = t
	end
	return out
end

local L = {}
W.Bylund = L
L.Border = border

-- The line under the trade window (UI.Rider.Pay): this addon's mark at the left, the words beside it.
function L.Strip(strip)
	border(strip, "line", "ARTWORK")
	local icon = T.Tex(strip, "bylund", "OVERLAY")
	icon:SetSize(24, 24)
	icon:SetPoint("LEFT", strip, "LEFT", 10, 0)
	strip.icon = icon
	strip.label:ClearAllPoints()
	strip.label:SetPoint("LEFT", icon, "RIGHT", 10, 0)
	strip.label:SetPoint("RIGHT", strip, "RIGHT", -10, 0)
	strip.label:SetJustifyH("LEFT")
end
-- The lines under it are as wide as it is, and as high as their words need.
function L.Band(band, strip)
	local w = strip:GetWidth()
	if type(w) ~= "number" or w < 100 then return end
	band:SetWidth(w)
	band.text:SetWidth(w - 20)
	band.text:SetJustifyH("LEFT")
	band.text:SetWordWrap(true)
	band:SetHeight(math.max(24, (tonumber(band.text:GetStringHeight()) or 14) + 10))
end

local Phone = W.Module("UI.Phone", { "UI.Kit", "UI.Window" })
function Phone.buildPhone(win)
	local ph = CreateFrame("Frame", nil, win)
	ph:SetAllPoints(win)
	ph:SetFrameLevel(win:GetFrameLevel() + 1)
	ph:EnableMouse(false)
	ui.phone = ph
	win.bg:SetTexture(nil)
	win.bg:Hide()
	win.fill = T.Line(win, "black", 1, "BACKGROUND")
	win.fill:SetAllPoints(win)
	ph.over = CreateFrame("Frame", nil, win)
	ph.over:SetAllPoints(win)
	ph.over:SetFrameLevel(win:GetFrameLevel() + 85)
	ph.over:EnableMouse(false)
	border(ph.over, "line", "OVERLAY")
	local under = T.Line(ph.over, "line", 1, "OVERLAY") -- under the header, on every page
	under:SetPoint("TOPLEFT", ph.over, "TOPLEFT", 0, -48)
	under:SetPoint("TOPRIGHT", ph.over, "TOPRIGHT", 0, -48)
	under:SetHeight(1)
	return ph
end
function Phone.buildSplash(win)
	local sp = CreateFrame("Frame", nil, win)
	sp:Hide()
	return sp
end
function Phone.startSplash()
	ui.splashed = true
	local under = ui.tabbar and ui.tabbar.under -- the rounded strip under the tab bar: this frame is square and ends there
	if under and under.SetShown then under:SetShown(false) end
end
-- Which places the player looks at, for the search for drivers (Net.Discovery): none in particular, the list shows them all.
local places = {}
function UI.RiderPlaces() return places end
UI.EndSplash, UI.UpdateStatusBar, UI.ShowNextPop = none, none, none

-- the passenger's pages: List.lua has its own window for them, so these are empty and never seen
local function blank(body)
	local f = CreateFrame("Frame", nil, body)
	f:SetAllPoints(body)
	return { frame = f, update = none, enter = none, tick = none }
end
local Cards = W.Module("UI.Rider.Cards", { "UI.Kit" })
Cards.applySearch = none
local Home = W.Module("UI.Rider.Home", { "UI.Kit" })
Home.buildHome, Home.homeFrame = blank, none
local Confirm = W.Module("UI.Rider.Confirm", { "UI.Kit" })
Confirm.buildConfirm, Confirm.buildFinding = blank, blank
local Ride = W.Module("UI.Rider.Ride", { "UI.Kit" })
Ride.buildFound = blank
local Done = W.Module("UI.Rider.Done", { "UI.Kit" })
Done.buildDone, Done.buildSorry = blank, blank
local ScrollHop = W.Module("UI.Rider.ScrollHop", {})
ScrollHop.Target = none
local Wrapped = W.Module("UI.Rider.Wrapped", {})
Wrapped.Shown = no

-- what happened to the ride: List.lua says it
local Moments = W.Module("UI.Moments", { "UI.Kit" })
function Moments.onRide() if L.OnRide then L.OnRide() end end
function Moments.popCount() return 0 end
local Coach = W.Module("UI.Coach", { "UI.Kit" })
Coach.maybeCoach, Coach.maybeFrontDoor, Coach.stopCoachForNow, Coach.stopFrontDoorForNow = none, none, none, none
local Tips = W.Module("UI.Tips", {})
Tips.IsOn, Tips.SetOn, Tips.ShowAgain, Tips.ShowNow, Tips.NoteDriveAsked = no, none, no, no, none

---------------------------------------------------------------------------
-- The header of the Warlock's window (UI.Window): the page's name, List, Settings and the x, as in the list
---------------------------------------------------------------------------

local function headButton(top, words, width)
	local b = CreateFrame("Button", nil, top)
	b:SetSize(width, 32)
	b:RegisterForClicks("LeftButtonUp")
	b.bg = T.Line(b, "hover", 1, "BACKGROUND")
	b.bg:SetAllPoints(b)
	b.bg:Hide()
	b.label = T.Text(b, "body", "muted", "CENTER", "medium")
	b.label:SetPoint("CENTER", b, "CENTER", 0, 0)
	b.label:SetText(words)
	b.glyph = b.label
	b.glyph.SetVertexColor = none -- (UI.Window colours the cog that stood here)
	b:SetScript("OnEnter", function(self) self.bg:Show() self.label:SetTextColor(T.RGB("white")) end)
	b:SetScript("OnLeave", function(self) self.bg:Hide() self.label:SetTextColor(T.RGB("muted")) end)
	return b
end
function L.GearButton(top) return headButton(top, "Settings", 76) end
function L.ListButton(top, level)
	local b = headButton(top, "List", 44)
	b:SetFrameLevel(level)
	b:SetScript("OnClick", function() W.Safe("list", L.Open) end)
	T.Tip(b, "List", "The drivers and places.", "ANCHOR_BOTTOM")
	return b
end
-- the page's name at the left, on the queue's page (the others have their own beside the back arrow)
function L.DriveTitle(root)
	local t = T.Text(root, "body", "white", "LEFT", "bold")
	t:SetPoint("LEFT", root, "TOPLEFT", 16, -24)
	t:SetText("Drive")
	L.driveTitle = t
end
-- Wuber's Ride and Drive buttons live on in a frame nobody sees
function L.Nowhere(bar)
	if not L.nowhere then
		L.nowhere = CreateFrame("Frame", nil, bar)
		L.nowhere:Hide()
	end
	return L.nowhere
end
