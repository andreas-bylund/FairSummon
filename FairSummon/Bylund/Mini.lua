if select(2, ...).bylundOff then return end -- The small panel under the Warlock's big button: the queue, one line for each rider, and one line of words under it.
-- It replaces the layout of UI/Driver/Mini.lua, which still decides when the panel shows, where it stands and how often it
-- is drawn (at most once a second). No secure parts here: the big button is the only one, and this file leaves it alone.
local _, W = ...
local T, D, DR, UI, L = W.Theme, W.Driver, W.Drive, W.UI, W.Bylund
local Screens = W.Mod("UI.Driver.Screens")
local dr, toast = Screens.dr, Screens.toast
local N, S = W.Num, W.Str
local floor, min = math.floor, math.min

local PAD, ROW, ROWS, FOOT = 8, 30, 6, 32

local function raidMode() return D.kit ~= nil and D.kit.RaidMode ~= nil and D.kit.RaidMode() == true end

local function row(f, i)
	local r = CreateFrame("Button", nil, f)
	r:SetHeight(ROW)
	r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	r.bg = T.Line(r, "hover", 1, "BACKGROUND")
	r.bg:SetAllPoints(r)
	r.bg:Hide()
	r.right = L.Text(r, "sub", "muted", "RIGHT", "medium")
	r.right:SetPoint("RIGHT", r, "RIGHT", -PAD, 0)
	r.name = L.Text(r, "sub", "white", "LEFT", "bold")
	r.name:SetPoint("LEFT", r, "LEFT", PAD, 0)
	r.what = L.Text(r, "sub", "muted", "LEFT")
	r.what:SetPoint("LEFT", r.name, "RIGHT", 8, 0)
	r.what:SetPoint("RIGHT", r.right, "LEFT", -6, 0)
	r:SetScript("OnEnter", function(self) self.bg:Show() end)
	r:SetScript("OnLeave", function(self) self.bg:Hide() end)
	r:SetScript("OnHide", function(self) self.bg:Hide() end)
	r:SetScript("OnClick", function(self, button)
		W.Safe("queue row", self.raid and D.RaidRowClick or D.RowClick, self.c, button or "LeftButton", self)
	end)
	T.Tip(r, function(self) return self.c and W.ShowName(self.c.name, "rider", "as") or "Rider" end,
		function(self) return self.raid and D.RaidTip(self.c) or D.RowTip(self.c) end)
	f.rows[i] = r
	return r
end

local function paintRow(r, c, raid, t)
	local describe = raid and D.DescribeRaid or D.Describe
	local what, right, colour = describe(c, t)
	r.c, r.raid = c, raid
	r.name:SetText(W.ShowName(c.name, "rider"))
	r.what:SetText(what or "")
	r.right:SetText(right or "")
	r.right:SetTextColor(T.RGB(colour == "gold" and "gold" or colour == "red" and "red" or "muted"))
	r:SetAlpha(c.state == "lead" and c.busy and 0.5 or 1)
	r:Show()
end

function L.MiniBuild(f, grip)
	L.Border(f, "line", "OVERLAY")
	f.rows = {}
	f.pause = L.Button(f, 60, FOOT, "Pause", "bare", function() D.SetPaused(dr("IsPaused") ~= true) end)
	T.Tip(f.pause, function() return dr("IsPaused") == true and "Resume" or "Pause" end,
		"Paused: no new invites. Riders in your group are still summoned.")
	f.close = L.Button(f, 60, FOOT, "Close", "bare", function()
		local was = dr("IsOpen") == true
		D.SetOnline(not was)
		if was and dr("IsOpen") ~= true then D.DelistOnOffline() end
	end)
	T.Tip(f.close, function() return dr("IsOpen") == true and "Close" or "Open" end, function()
		if dr("IsOpen") ~= true and dr("IsCaptain") ~= false and dr("CrewStops") == true and D.OPEN_WHY then return D.OPEN_WHY.crew end
		return dr("IsOpen") == true and "Nobody new can join. Riders in your group, or who have paid, still get their summon." or "Take riders again."
	end)
	f.main = L.Button(f, 60, FOOT, "Window", "bare", function()
		local may, why = UI.MayOpen("mini")
		if not may then return toast(why == "cinematic" and "Not during a cinematic." or "Not in combat.", "warn") end
		UI.Show("drive")
	end)
	T.Tip(f.main, "Window", "Opens the whole Warlock window.")
	f.line = T.Line(f, "line", 1, "BORDER")
	f.line:SetHeight(1)
	f.more = L.Text(f, "caption", "muted", "LEFT")
	f.openHeader = D.BuildOpenHeader(f, 284)
	f.grip = grip(f)
	f.grip.fill:SetShown(false)
	f:HookScript("OnShow", function()
		if D._updatingMini or W.InCombat() then return end
		local uis = UI.state
		if UI.SyncSecure and ((uis.win and uis.win:IsShown()) or uis.armedPlace) then W.Safe("secure", UI.SyncSecure) end
	end)
end

-- list: the queue; mayMove: whether the button can be dragged
function L.MiniDraw(f, list, open, paused, canPause, mayMove)
	local raid, t = raidMode(), GetTime()
	local w = N(f.baseW) or 300
	f.fullAt = nil -- (nothing here is kept between two drawings)
	f:SetWidth(w)
	local room = (N(f.ay) or 9999) - FOOT - 1
	local y = 0
	local warn, wh = D.PaintOpenHeader(f.openHeader, w - 2 * PAD, true)
	if warn then
		f.openHeader:ClearAllPoints()
		f.openHeader:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -PAD)
		y = PAD + wh + PAD
	end
	local cap = type(DR.Button.MiniRows) == "function" and N(DR.Button.MiniRows()) or nil
	local n = min(#list, ROWS, cap and floor(cap * 48 / ROW) or ROWS)
	n = math.max(0, min(n, floor((room - y - (#list > n and 20 or 0)) / ROW)))
	for i = 1, math.max(n, #f.rows) do
		if i <= n then
			local r = f.rows[i] or row(f, i)
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -y)
			r:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -y)
			paintRow(r, list[i], raid, t)
			y = y + ROW
		elseif f.rows[i] then
			f.rows[i]:Hide()
		end
	end
	f.lastN = n
	f.more:SetShown(#list > n)
	if #list > n then
		f.more:SetText(("%d more in the window"):format(#list - n))
		f.more:ClearAllPoints()
		f.more:SetPoint("TOPLEFT", f, "TOPLEFT", PAD + 1, -(y + 3))
		y = y + 20
	end
	f.line:SetShown(y > 0)
	f.line:ClearAllPoints()
	f.line:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -y)
	f.line:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -y)

	f.grip:SetShown(mayMove)
	f.grip:ClearAllPoints()
	f.grip:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -(y + (FOOT - f.grip:GetHeight()) / 2))
	local x = mayMove and 4 + f.grip:GetWidth() or 1
	local pause = open and canPause
	f.pause:SetShown(pause)
	f.pause.label:SetText(paused and "Resume" or "Pause")
	f.close.label:SetText(open and "Close" or raid and "Start" or "Open")
	local shown = pause and { f.pause, f.close, f.main } or { f.close, f.main }
	local each = (w - x - 1) / #shown
	for i, b in ipairs(shown) do
		b:SetWidth(each)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", f, "TOPLEFT", x + (i - 1) * each, -y)
	end
	f:SetHeight(y + FOOT)
	if not f:IsShown() then f:Show() end
end
