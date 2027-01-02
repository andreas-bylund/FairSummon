if select(2, ...).bylundOff then return end -- Loads last. The addon's own window: the list of drivers, the ride and the settings, after the sketch. The Warlock's
-- pages stay in Wuber's window (WuberFrame), which this file opens and closes beside its own.
--
-- Speed: there is no OnUpdate here. The window is drawn again when something changed, at most four times a second and
-- only while it is shown.
-- The chat whisper of Request and Cancel needs the player's own click on a secure button. Those two buttons belong to
-- UIParent and are laid over the drawn ones out of combat; a secure child would lock the window in a fight.
local _, W = ...
local Mod = W.Module("Bylund.List", { "UI.Kit", "UI.Secure", "UI.Window" })
local Kit, Secure, Window = W.Mod("UI.Kit"), W.Mod("UI.Secure"), W.Mod("UI.Window")
local N, S, call, inCombat, now = Kit.N, Kit.S, Kit.call, Kit.inCombat, Kit.now
local rideView, rideActive, cancellable, safeScript, setShown = Kit.rideView, Kit.rideActive, Kit.cancellable, Kit.safeScript, Kit.setShown
local ui, ENDED = Kit.ui, Kit.ENDED
local T, UI, L, Fav = W.Theme, W.UI, W.Bylund, W.BylundFav
local floor, max, min = math.floor, math.max, math.min

local TITLE = "FairSummon"
local SIZE = { list = { 520, 560 }, ride = { 400, 230 }, settings = { 400, 439 } }
local HEAD, ROW, ROWS = 48, 46, 7
local win, view, body = nil, nil, {} -- body[name]: that view's frame
local secure = {}
local pick = nil          -- the chosen driver's key
local pickPlace = nil     -- or the chosen place nobody goes to
local query, openOnly, favOnly, top = "", false, false, 0
local settingsFrom = nil  -- what to go back to when Wuber's settings page closes
local driving = false     -- Wuber's own Toggle is wanted (the Warlock's window), not this file's

local orig = { Toggle = UI.Toggle, Show = UI.Show, SelectTab = UI.SelectTab, OpenSettings = UI.OpenSettings, CloseSettings = UI.CloseSettings }

---------------------------------------------------------------------------
-- Drawn parts
---------------------------------------------------------------------------

local function fill(f, colour, layer)
	local t = T.Line(f, colour, 1, layer or "BACKGROUND")
	t:SetAllPoints(f)
	return t
end
local function paint(t, colour, a) t:SetColorTexture(T.RGB(colour, a)) end

local function text(parent, size, colour, justify, weight)
	return T.Text(parent, size, colour, justify, weight or "regular")
end

-- kind: "main" (the one filled button), "line" (a border) or "bare" (words only)
local function button(parent, w, h, label, kind, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(w, h)
	b:RegisterForClicks("LeftButtonUp")
	b.kind = kind
	b.bg = fill(b, kind == "main" and "accent" or "hover")
	b.label = text(b, "body", kind == "main" and "ink" or kind == "bare" and "muted" or "white", "CENTER", kind == "main" and "bold" or "medium")
	b.label:SetPoint("LEFT", b, "LEFT", 6, 0)
	b.label:SetPoint("RIGHT", b, "RIGHT", -6, 0)
	b.label:SetText(label)
	if kind == "line" then L.Border(b, "line", "ARTWORK") end
	function b.Paint(self)
		if self.kind == "main" then
			paint(self.bg, self.inactive and "raised" or "accent", (self.hover and not self.inactive) and 0.86 or 1)
			self.label:SetTextColor(T.RGB(self.inactive and "off" or "ink"))
		else
			paint(self.bg, "hover", self.hover and 1 or 0)
			if self.kind == "bare" then self.label:SetTextColor(T.RGB(self.hover and "white" or "muted")) end
		end
	end
	safeScript(b, "OnEnter", function(self) self.hover = true self:Paint() end)
	safeScript(b, "OnLeave", function(self) self.hover = nil self:Paint() end)
	safeScript(b, "OnHide", function(self) self.hover = nil self:Paint() end)
	if onClick then safeScript(b, "OnClick", onClick) end
	b:Paint()
	return b
end

local function header(f, title)
	local h = CreateFrame("Frame", nil, f)
	h:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
	h:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
	h:SetHeight(HEAD)
	h.line = T.Line(h, "line", 1, "BORDER")
	h.line:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", 0, 0)
	h.line:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", 0, 0)
	h.line:SetHeight(1)
	h.title = text(h, "body", "white", "LEFT", "bold")
	h.title:SetPoint("LEFT", h, "LEFT", 16, 0)
	h.title:SetText(title)
	h.close = button(h, 44, 44, "", "bare", function() UI.Toggle(false) end)
	h.close:SetPoint("RIGHT", h, "RIGHT", -2, 0)
	h.close.x = T.Icon(h.close, "close", 14, "muted")
	h.close.x:SetPoint("CENTER", h.close, "CENTER")
	T.Tip(h.close, "Close", "Your ride carries on.", "ANCHOR_BOTTOM")
	h:EnableMouse(true)
	h.wuberNoTip = true
	h:RegisterForDrag("LeftButton")
	safeScript(h, "OnDragStart", function()
		win.moving = true
		L.HideSecure()
		win:StartMoving()
	end)
	safeScript(h, "OnDragStop", function()
		win:StopMovingOrSizing()
		win.moving = nil
		L.SavePlace()
		L.SyncSecure()
	end)
	return h
end

---------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------

-- the price a click may ask for: one that has only just risen has not been read yet (UI.Kit)
local read = Kit.ReadPrice()

-- The order: the network's own, or the column the player clicked. W.db.bylundSort = { column, true when turned round }
local RANK = { Open = 0, Busy = 2, Paused = 3 }
local STATUS = { open = "Open", paused = "Paused" }
local function status(d)
	if (d.queue or 0) > 0 then return ("%d in line"):format(d.queue) end
	return STATUS[d.state] or "Busy"
end

-- An open driver who has said nothing since the window opened, and not for a while before: how long ago, or nil. They have been asked
-- when it opened, and most answer within a few seconds.
local SILENT, openedAt = 120, 0
local function silent(d)
	local heard = d.raw and N(d.raw.heard)
	local age = heard and now() - heard
	return d.state == "open" and age and age >= SILENT and heard < openedAt and math.floor(age / 60) or nil
end

local function matches(d)
	if openOnly and status(d) ~= "Open" then return false end
	if favOnly and not Fav.Has(d.dest) then return false end
	if query == "" then return true end
	local hay = (W.PlaceLabel(d.dest) .. " " .. d.dest .. " " .. d.who .. " " .. (d.service or "")):lower()
	return hay:find(query, 1, true) ~= nil
end

local SORT = {
	function(d) return W.PlaceLabel(d.dest) end,
	function(d) return d.who:lower() end,
	function(d) return RANK[status(d)] or 1 end, -- (1: a line to wait in)
	function(d) return d.price or 0 end,
}
local function sorted(list)
	local by = W.db and W.db.bylundSort
	local value = type(by) == "table" and SORT[by[1]]
	if not value then return list end
	local out, at, key = {}, {}, {}
	for i, d in ipairs(list) do out[i], at[d], key[d] = d, i, value(d) end
	table.sort(out, function(a, b)
		if key[a] ~= key[b] then
			if by[2] then return key[a] > key[b] end
			return key[a] < key[b]
		end
		return at[a] < at[b]
	end)
	return out
end
-- a click on a column's name: by that column, then the other way round, then as it was
local function sortBy(i)
	local by = W.db.bylundSort
	if type(by) ~= "table" or by[1] ~= i then W.db.bylundSort = { i, false }
	elseif not by[2] then W.db.bylundSort = { i, true }
	else W.db.bylundSort = nil end
	top = 0
	L.Draw()
end

-- What the list shows: the drivers, favourite places first. Under them, places nobody goes to right now: the favourites
-- while only those are asked for, and any known place that fits the search, so it can be saved or asked for. The place the
-- player has asked for stands first of all; a Warlock also sees the places others have asked for.
local shown = {}
local function drivers()
	shown = {}
	local rest, seen = {}, {}
	local list = sorted(UI.Drivers())
	if not W.db.bylundSort then -- (who has not answered yet: after the others)
		local late = {}
		for i = #list, 1, -1 do if silent(list[i]) then table.insert(late, 1, table.remove(list, i)) end end
		for _, d in ipairs(late) do list[#list + 1] = d end
	end
	for _, d in ipairs(list) do
		seen[Fav.Name(d.dest)] = true
		if matches(d) then
			local to = Fav.Has(d.dest) and shown or rest
			to[#to + 1] = d
		end
	end
	for _, d in ipairs(rest) do shown[#shown + 1] = d end
	if openOnly then return shown end
	local mine = W.Bounty.Mine()
	local wants = {}
	for _, e in ipairs(Window.tabShown("Drive") and W.Bounty.Demand() or {}) do wants[e.place] = e end
	local empty, all = {}, favOnly or #query >= 2
	for _, p in ipairs(W.PLACES) do
		local label = W.PlaceLabel(p.name)
		local asked_ = mine ~= nil and mine.place == p.name
		if not seen[p.name] and p.kind ~= "zone" and (Fav.Has(p.name) or not favOnly) and (all or asked_ or wants[p.name])
			and (query == "" or (label .. " " .. p.name):lower():find(query, 1, true)) then
			local e = { place = p.name, label = label, want = wants[p.name] }
			if asked_ then e.mine = mine table.insert(shown, 1, e) else empty[#empty + 1] = e end
		end
	end
	table.sort(empty, function(a, b)
		if (a.want ~= nil) ~= (b.want ~= nil) then return a.want ~= nil end
		return a.label < b.label
	end)
	for _, p in ipairs(empty) do shown[#shown + 1] = p end
	return shown
end

local function choose(key, place)
	pick, pickPlace = key, place
	read.Pick()
	L.Draw()
end

-- Asking for a summon to a place nobody goes to: Wuber's bounty (Net.Bounty), one at a time, for half an hour or until
-- somebody goes there. It is a wish: nothing is paid until a ride.
local GOLD = 10000
local function offer() return max(W.MIN_PRICE, N(W.db.bylundOffer) or W.MIN_PRICE) end
local function offerStep(up)
	local was = offer()
	local step = (was > GOLD or (was == GOLD and up)) and GOLD / 2 or GOLD / 10
	W.db.bylundOffer = max(W.MIN_PRICE, min(20 * GOLD, was + (up and step or -step)))
	L.Draw()
end
local ASK_BLOCK = { served = "Somebody goes there now. Choose them in the list.", ride = "Not during a ride.", place = "Can't ask for that place." }
local askedAt = -1
local function askPlace()
	local mine = W.Bounty.Mine()
	if mine and (pickPlace == nil or pickPlace == mine.place) then
		if now() - askedAt < 1 then return end -- (the second half of a double click)
		W.Bounty.Cancel()
	elseif pickPlace then
		local ok, why = W.Bounty.Pin(pickPlace, offer())
		askedAt = now()
		if not ok then UI.Toast(ASK_BLOCK[why] or "Couldn't ask right now.", "warn") end
	end
	L.Draw()
end

local COLS = { { 44, 140 }, { 192, 140 }, { 340, 92 }, { 440, 64 } }
local function column(parent, i, size, colour, weight)
	local fs = text(parent, size, colour, i == 4 and "RIGHT" or "LEFT", weight)
	fs:SetPoint("LEFT", parent, "LEFT", COLS[i][1], 0)
	fs:SetWidth(COLS[i][2])
	return fs
end

local function row(list, i)
	local b = CreateFrame("Button", nil, list)
	b:SetHeight(ROW)
	b:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -(i - 1) * ROW)
	b:SetPoint("TOPRIGHT", list, "TOPRIGHT", 0, -(i - 1) * ROW)
	b:RegisterForClicks("LeftButtonUp")
	b.bg = fill(b, "accent")
	b.line = T.Line(b, "hover", 1, "BORDER")
	b.line:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
	b.line:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
	b.line:SetHeight(1)
	b.place = column(b, 1, "body", "white", "medium")
	b.name = column(b, 2, "body", "muted")
	b.status = column(b, 3, "body", "muted")
	b.price = column(b, 4, "body", "gold", "medium")
	function b.Paint(self) paint(self.bg, self.on and "accent" or "hover", self.on and 0.18 or self.hover and 1 or 0) end
	safeScript(b, "OnEnter", function(self) self.hover = true self:Paint() end)
	safeScript(b, "OnLeave", function(self) self.hover = nil self:Paint() end)
	safeScript(b, "OnClick", function(self) choose(self.key, self.empty) end)
	local s = CreateFrame("Button", nil, b)
	s:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
	s:SetSize(40, ROW)
	s:RegisterForClicks("LeftButtonUp")
	s.icon = T.Icon(s, "star_outline", 16, "off")
	s.icon:SetPoint("CENTER", s, "CENTER", 4, 0)
	function s.Paint(self)
		T.SetIcon(self.icon, self.on and "star" or "star_outline")
		self.icon:SetVertexColor(T.RGB(self.on and "gold" or self.hover and "white" or "off"))
	end
	safeScript(s, "OnEnter", function(self) self.hover = true self:Paint() end)
	safeScript(s, "OnLeave", function(self) self.hover = nil self:Paint() end)
	safeScript(s, "OnClick", function(self) Fav.Toggle(self.place) L.Draw() end)
	T.Tip(s, function() return s.on and "Remove the favourite" or "Save as a favourite" end, "Favourite places come first in the list.", "ANCHOR_LEFT")
	b.star = s
	return b
end

local function scroll(by)
	top = max(0, min(top + by, #shown - ROWS))
	L.Draw()
end

local function buildList(f)
	local h = header(f, TITLE)
	f.head = h
	f.settings = button(h, 84, 44, "Settings", "bare", function() L.Go("settings") end)
	f.settings:SetPoint("RIGHT", h.close, "LEFT", 0, 0)
	f.drive = button(h, 64, 44, "Drive", "bare", function() L.OpenDriver() end)
	f.drive:SetPoint("RIGHT", f.settings, "LEFT", 0, 0)
	T.Tip(f.drive, "Drive", "Sell summons: your queue, crew, messages and earnings.", "ANCHOR_BOTTOM")

	local box = CreateFrame("Frame", nil, f)
	box:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -(HEAD + 12))
	box:SetSize(270, 44)
	fill(box, "well")
	L.Border(box, "line")
	local e = CreateFrame("EditBox", nil, box)
	e:SetPoint("TOPLEFT", box, "TOPLEFT", 12, 0)
	e:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -12, 0)
	e:SetAutoFocus(false)
	T.OwnFont(e)
	T.SetFont(e, "body", "regular")
	e:SetTextColor(T.RGB("white"))
	e:SetMaxLetters(40)
	f.hint = text(box, "body", "off")
	f.hint:SetPoint("LEFT", box, "LEFT", 12, 0)
	f.hint:SetText("Search place or driver")
	safeScript(e, "OnTextChanged", function(self)
		T.FaceFor(self, S(self:GetText()) or "")
		local t = (S(self:GetText()) or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
		setShown(f.hint, (S(self:GetText()) or "") == "")
		if t ~= query then query, top = t, 0 L.Draw() end
	end)
	safeScript(e, "OnEscapePressed", function(self) self:ClearFocus() end)
	safeScript(e, "OnEnterPressed", function(self) self:ClearFocus() end)
	f.search = e
	-- the two that narrow the list: lit while they are on
	local function filter(w, label, get, flip)
		local b = button(f, w, 44, label, "line", function() flip() top = 0 L.Draw() end)
		function b.Paint(self) paint(self.bg, get() and "accent" or "hover", get() and 0.22 or self.hover and 1 or 0) end
		b:Paint()
		return b
	end
	f.fav = filter(104, "Favourites", function() return favOnly end, function() favOnly = not favOnly end)
	f.fav:SetPoint("LEFT", box, "RIGHT", 8, 0)
	f.open = filter(98, "Open now", function() return openOnly end, function() openOnly = not openOnly end)
	f.open:SetPoint("LEFT", f.fav, "RIGHT", 8, 0)

	local names = CreateFrame("Frame", nil, f)
	names:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -(HEAD + 68))
	names:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -(HEAD + 68))
	names:SetHeight(24)
	f.sort = {}
	for i, word in ipairs({ "Place", "Driver", "Status", "Price" }) do
		local b = CreateFrame("Button", nil, names)
		b:SetPoint("LEFT", names, "LEFT", COLS[i][1], 0)
		b:SetSize(COLS[i][2], 24)
		b:RegisterForClicks("LeftButtonUp")
		b.label = text(b, "sub", "off", i == 4 and "RIGHT" or "LEFT")
		b.label:SetText(word)
		b.arrow = T.Icon(b, "back", 9, "accent")
		if i == 4 then
			b.label:SetPoint("RIGHT", b, "RIGHT", 0, 0)
			b.arrow:SetPoint("RIGHT", b.label, "LEFT", -4, 0)
		else
			b.label:SetPoint("LEFT", b, "LEFT", 0, 0)
			b.arrow:SetPoint("LEFT", b.label, "RIGHT", 4, 0)
		end
		function b.Paint(self)
			local by = W.db.bylundSort
			local on = type(by) == "table" and by[1] == i
			setShown(self.arrow, on)
			if on then self.arrow:SetRotation(by[2] and -math.pi / 2 or math.pi / 2) end
			self.label:SetTextColor(T.RGB(on and "accent" or self.hover and "white" or "off"))
		end
		safeScript(b, "OnEnter", function(self) self.hover = true self:Paint() end)
		safeScript(b, "OnLeave", function(self) self.hover = nil self:Paint() end)
		safeScript(b, "OnClick", function() sortBy(i) end)
		f.sort[i] = b
	end

	local list = CreateFrame("Frame", nil, f)
	list:SetPoint("TOPLEFT", names, "BOTTOMLEFT", 0, 0)
	list:SetPoint("TOPRIGHT", names, "BOTTOMRIGHT", 0, 0)
	list:SetHeight(ROW * ROWS)
	list:EnableMouseWheel(true)
	safeScript(list, "OnMouseWheel", function(_, d) scroll(d > 0 and -2 or 2) end)
	list.line = T.Line(list, "line", 1, "BORDER")
	list.line:SetPoint("BOTTOMLEFT", list, "TOPLEFT", 0, 0)
	list.line:SetPoint("BOTTOMRIGHT", list, "TOPRIGHT", 0, 0)
	list.line:SetHeight(1)
	f.rows = {}
	for i = 1, ROWS do f.rows[i] = row(list, i) end
	local over = CreateFrame("Frame", nil, list)
	over:SetAllPoints(list)
	over:SetFrameLevel(list:GetFrameLevel() + 5)
	f.bar = T.Line(over, "off", 0.6, "OVERLAY")
	f.bar:SetWidth(3)
	f.none = text(list, "body", "muted")
	f.none:SetPoint("TOPLEFT", list, "TOPLEFT", 16, -24)
	f.none:SetPoint("TOPRIGHT", list, "TOPRIGHT", -16, -24)
	f.none:SetWordWrap(true)
	f.list = list

	local foot = CreateFrame("Frame", nil, f)
	foot:SetPoint("TOPLEFT", list, "BOTTOMLEFT", 1, 0)
	foot:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
	fill(foot, "panel")
	foot.line = T.Line(foot, "line", 1, "BORDER")
	foot.line:SetPoint("TOPLEFT", foot, "TOPLEFT", 0, 0)
	foot.line:SetPoint("TOPRIGHT", foot, "TOPRIGHT", 0, 0)
	foot.line:SetHeight(1)
	f.request = button(foot, 156, 44, "Request summon", "main", function(self) if self.ask then askPlace() else L.PlainRequest() end end)
	f.request:SetPoint("RIGHT", foot, "RIGHT", -16, 0)
	f.selPlace = text(foot, "body", "white", "LEFT", "bold")
	f.selPlace:SetPoint("BOTTOMLEFT", foot, "LEFT", 16, 2)
	f.selPlace:SetPoint("RIGHT", f.request, "LEFT", -16, 0)
	f.selText = text(foot, "sub", "muted")
	f.selText:SetPoint("TOPLEFT", foot, "LEFT", 16, -4)
	f.selText:SetPoint("RIGHT", f.request, "LEFT", -16, 0)
	-- what the player would pay, where a place is asked for
	local s = CreateFrame("Frame", nil, foot)
	s:SetSize(130, 44)
	s:SetPoint("RIGHT", f.request, "LEFT", -12, 0)
	s.less = button(s, 36, 44, "-", "line", function() offerStep(false) end)
	s.less:SetPoint("LEFT", s, "LEFT", 0, 0)
	s.more = button(s, 36, 44, "+", "line", function() offerStep(true) end)
	s.more:SetPoint("RIGHT", s, "RIGHT", 0, 0)
	s.price = text(s, "body", "gold", "CENTER", "medium")
	s.price:SetPoint("LEFT", s.less, "RIGHT", 0, 0)
	s.price:SetPoint("RIGHT", s.more, "LEFT", 0, 0)
	s:Hide()
	f.offer = s
	f.askPlace = text(foot, "body", "white", "LEFT", "bold")
	f.askPlace:SetPoint("TOPLEFT", foot, "TOPLEFT", 16, -20)
	f.askPlace:SetWidth(182)
	f.askText = text(foot, "sub", "muted")
	f.askText:SetPoint("TOPLEFT", f.askPlace, "BOTTOMLEFT", 0, -7)
	f.askText:SetWidth(182)
	f.askText:SetWordWrap(true)
end

local function emptyLine()
	if favOnly and not next(Fav.All()) then return "No favourites yet. Click the star beside a place to save it." end
	local note = call(W.ChannelNote)
	if note then return note end
	if #UI.Drivers(1) > 0 then return "No drivers match." end
	if not W.Mod("UI.Kit").onNetwork() then return "Can't send messages right now. It keeps trying." end
	if call(W.AskingDrivers) == true then return "Looking for drivers." end
	return "No drivers online right now. Search for a place to ask for a summon there."
end

-- whether an open driver goes to this place now: then there is somebody to ask
local function servedNow(place)
	for _, d in ipairs(UI.Drivers()) do if d.state == "open" and Fav.Name(d.dest) == place then return true end end
	return false
end

local function drawList(f)
	setShown(f.drive, Window.tabShown("Drive"))
	drivers()
	top = max(0, min(top, #shown - ROWS))
	for i, r in ipairs(f.rows) do
		local d = shown[i + top]
		setShown(r, d ~= nil)
		if d then
			local st = d.mine and "You asked" or d.want and ("%d want%s this"):format(d.want.riders, d.want.riders == 1 and "s" or "")
				or d.place and "No drivers" or status(d)
			r.key, r.empty = d.key, d.place
			r.on = d.key ~= nil and d.key == pick or d.place ~= nil and d.place == pickPlace
			r.place:SetText(d.label or W.PlaceLabel(d.dest))
			local ago = not d.place and silent(d)
			if ago then st = ("%d min ago"):format(ago) end
			r.place:SetTextColor(T.RGB((d.place or ago) and "muted" or "white"))
			r.name:SetText(d.who or "")
			r.status:SetText(st)
			r.status:SetTextColor(T.RGB((st == "Open" or d.mine or d.want) and "teal" or d.place and "off" or "muted"))
			r.price:SetText(d.mine and W.Money(d.mine.copper) or d.want and W.Money(d.want.low) or d.place and "" or W.Money(d.price))
			r.star.place = d.place or d.dest
			r.star.on = Fav.Has(r.star.place)
			r.star:Paint()
			r:Paint()
		end
	end
	setShown(f.none, #shown == 0)
	if #shown == 0 then f.none:SetText(emptyLine()) end
	local more = #shown > ROWS
	setShown(f.bar, more)
	if more then
		local h = ROW * ROWS
		local size = max(24, h * ROWS / #shown)
		f.bar:SetHeight(size)
		f.bar:ClearAllPoints()
		f.bar:SetPoint("TOPRIGHT", f.list, "TOPRIGHT", -2, -(h - size) * top / (#shown - ROWS))
	end
	f.open:Paint()
	f.fav:Paint()
	for _, b in ipairs(f.sort) do b:Paint() end

	local mine = W.Bounty.Mine()
	if pickPlace and servedNow(pickPlace) then pickPlace = nil end
	local ask = pickPlace or not pick and mine and mine.place or nil
	f.request.ask = ask ~= nil
	for _, part in ipairs({ f.selPlace, f.selText }) do setShown(part, ask == nil) end
	for _, part in ipairs({ f.askPlace, f.askText }) do setShown(part, ask ~= nil) end
	local up = ask ~= nil and mine ~= nil and mine.place == ask
	local can = ask ~= nil and W.Bounty.Place(ask) ~= nil
	setShown(f.offer, can and not up)
	f.request.label:SetText(up and "Stop asking" or ask and "Ask for a summon" or "Request summon")
	if ask then
		f.askPlace:SetText(W.PlaceLabel(ask))
		f.askText:SetWidth(up and 310 or 182)
		if up then
			f.askText:SetText(mine.sends == 0 and "Your question goes out in a moment."
				or ("Warlocks see that you would pay %s. %d min left."):format(W.Money(mine.copper), math.ceil(mine.left / 60)))
		else
			f.askText:SetText(not can and "Only the other side can go there." or "Nobody goes there now. What would you pay?")
			f.offer.price:SetText(W.Money(offer()))
		end
		read.Say(nil)
		f.request.inactive = not can
		f.request:Paint()
		return
	end

	local d = pick and UI.Driver(pick)
	local why = d and Secure.requestBlock(pick) or nil
	if d then
		f.selPlace:SetText(W.PlaceLabel(d.dest))
		f.selText:SetText(why and Secure.BLOCK_TEXT[why] or (d.who .. ", " .. W.Money(d.price) .. (d.onCall and ". A short extra wait: the clickers are on call." or "")))
		read.Say(pick .. "|" .. d.dest, d.price)
	else
		f.selPlace:SetText(pick and "That driver has gone offline" or "")
		f.selText:SetText("Choose a driver in the list.")
		read.Say(nil)
	end
	f.request.inactive = not d or why ~= nil
	f.request:Paint()
end

---------------------------------------------------------------------------
-- The ride
---------------------------------------------------------------------------

local STEPS = { "Requested", "In group", "Summon", "Pay" }
local AT = { requesting = 1, accepted = 1, invited = 1, ingroup = 2, summoning = 3, portal = 3, arrived = 4, paying = 4, done = 5 }

-- somebody else's group invite is open, so the driver's can't come (Net.Rides, W.InviteBox)
local function otherInvite(rv)
	if not rv.raw.otherInvite or rv.rank >= Kit.RIDE_RANK.ingroup then return nil end
	local whose, name = call(W.InviteBox, rv.raw)
	return whose == "other" and S(name) or nil
end

-- the driver's addon says that the summon waits for a clicker who logs in again (Drive.Kitchen, phase w)
local function clickerAway(rv)
	local g = rv.raw.ritual
	return type(g) == "table" and g.phase == "w" and rv.rank < Kit.RIDE_RANK.summoning
end

-- after the ride: whether I am still in the driver's group (Net.Rides leaves it by itself a few seconds after a payment; not a group
-- that was mine before the ride, nor in a fight)
local function stillWith(rv)
	local r = rv.raw
	if r.wasGrouped or r.crewRide or not W.InGroup() then return false end
	return W.InGroupWith(r.driverKey) or r.inviter ~= nil and W.InGroupWith(r.inviter) or false
end

-- the line, and the button that goes with it: "invite", "summon", "end", "leave", "done" or "back"
local function rideWords(rv)
	local st, who = rv.state, rv.short
	local price = W.Money(UI.PayTotal(rv))
	if st == "done" then return "The ride is finished.", stillWith(rv) and "leave" or "done" end
	if st == "declined" then return ("%s can't take this ride."):format(who), "back" end
	if st == "timeout" then return ("No answer from %s."):format(who), "back" end
	if st == "cancelled" then return "The ride was cancelled.", "back" end
	if st == "failed" then return "The ride didn't work out.", "back" end
	if rv.portalUp then return "The summon is ready.", "summon" end
	if rv.rank < Kit.RIDE_RANK.ingroup then
		if rv.raw.otherGroup then return ("Leave your group so %s can invite you."):format(who) end
		local other = otherInvite(rv)
		if other then return ("Answer %s's group invite first. Then %s can invite you."):format(W.ShowName(other, "rider"), who) end
	end
	if st == "requesting" then return ("Waiting for %s to answer."):format(who) end
	if st == "invited" and not W.InGroup() then
		if W.Plain(rv.raw.autoAccepted) == true then return ("Joining %s's group."):format(who) end
		return ("%s has invited you."):format(who), "invite"
	end
	if clickerAway(rv) then return ("A clicker is logging in again, so there is a short wait. %s summons you after that."):format(who) end
	if st == "accepted" then
		if (rv.position or 1) > 1 then return ("%s accepted. You are number %d in line."):format(who, rv.position) end
		return ("%s accepted. The group invite is on its way."):format(who)
	end
	if st == "arrived" or st == "paying" then
		if (N(rv.price) or 0) <= 0 then return "You have arrived. This ride is free.", "end" end
		return ("You have arrived. Trade %s %s."):format(rv.payto or who, price), "end"
	end
	if st == "summoning" then return ("%s is summoning you."):format(rv.summoner or who) end
	if rv.summonFailed then return ("The summon failed. %s is trying again."):format(who) end
	return "You are in the group. Stay where you are."
end

local leftId = nil -- the ride whose group the player left with the button
local DO = {
	leave = { "Leave group", function()
		if inCombat() then UI.Toast("Leave combat first", "warn") return end
		local rv = rideView()
		leftId = rv and rv.id or nil
		call(W.LeaveGroup)
	end },
	done = { "Done", function() UI.Dismiss(true) UI.Toggle(false) end },
	invite = { "Accept invite", function()
		if call(W.AcceptInvite) ~= true then UI.Toast("Click Accept on the invite window", "warn") end
	end },
	summon = { "Accept summon", function()
		local ok, line = call(W.AcceptSummon)
		if ok ~= true then UI.Toast(S(line) or "Click Accept on the summon window", "warn") end
	end },
	["end"] = { "End ride", function() call(W.EndRide, "rider") end },
	back = { "Back to the list", function() UI.Dismiss(true) L.Go("list") end },
}

local function buildRide(f)
	f.head = header(f, "")
	f.line = text(f, "body", "white")
	f.line:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -(HEAD + 14))
	f.line:SetWidth(300)
	f.line:SetHeight(36)
	f.line:SetJustifyV("TOP")
	f.line:SetWordWrap(true)
	f.price = text(f, "body", "gold", "RIGHT", "medium")
	f.price:SetPoint("TOPRIGHT", f, "TOPRIGHT", -16, -(HEAD + 14))
	f.steps = {}
	local w = (SIZE.ride[1] - 32 - 18) / 4
	for i, word in ipairs(STEPS) do
		local s = CreateFrame("Frame", nil, f)
		s:SetSize(w, 28)
		s:SetPoint("TOPLEFT", f, "TOPLEFT", 16 + (i - 1) * (w + 6), -(HEAD + 62))
		s.bar = T.Line(s, "accent", 1, "ARTWORK")
		s.bar:SetPoint("TOPLEFT", s, "TOPLEFT", 0, 0)
		s.bar:SetPoint("TOPRIGHT", s, "TOPRIGHT", 0, 0)
		s.bar:SetHeight(4)
		s.label = text(s, "sub", "muted")
		s.label:SetPoint("TOPLEFT", s, "TOPLEFT", 0, -10)
		s.label:SetText(word)
		f.steps[i] = s
	end
	f.act = button(f, 160, 44, "", "main", function(self) if self.what then DO[self.what][2]() L.Draw() end end)
	f.cancel = button(f, 120, 44, "Cancel ride", "line", function()
		-- (the secure button lies over this one out of combat: a click only gets here in a fight)
		if inCombat() then Secure.doCancel(false) L.Draw() else L.SyncSecure() end
	end)
end

local function drawRide(f)
	local rv = rideView()
	if not rv then return end
	local line, what = rideWords(rv)
	f.head.title:SetText(W.PlaceLabel(rv.dest))
	f.line:SetText(line)
	f.price:SetText((N(rv.price) or 0) > 0 and W.Money(UI.PayTotal(rv)) or "Free")
	local at = AT[rv.state] or 0
	if rv.portalUp then at = 3 end
	for i, s in ipairs(f.steps) do
		paint(s.bar, i <= at and "accent" or "raised")
		s.label:SetTextColor(T.RGB(i == at and "white" or "muted"))
	end
	f.act.what = what
	setShown(f.act, what ~= nil)
	if what then f.act.label:SetText(DO[what][1]) end
	local can = cancellable(rv) and true or false
	setShown(f.cancel, can)
	f.act:ClearAllPoints()
	f.cancel:ClearAllPoints()
	f.act:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 16)
	if what then f.cancel:SetPoint("LEFT", f.act, "RIGHT", 8, 0) else f.cancel:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 16, 16) end
end

---------------------------------------------------------------------------
-- The settings
---------------------------------------------------------------------------

local function set(key, v)
	W.db[key] = v
	W.Fire("SETTINGS", key)
end
local SETTINGS = {
	{ "Keep the list ready", "Listens in the background. Sends nothing.",
		function() return W.db.bylundListen ~= false end, function(on) set("bylundListen", on) end },
	{ "Drivers on the world map", "Off: nothing is drawn when you open the map.",
		function() return W.db.mapPins ~= false end, function(on) W.Map.SetShown(on) end },
	{ "Offers at the flight master", "Shows when a summon beats flying.",
		function() return W.db.birdTip ~= false end, function(on) W.db.flightOffers = on set("birdTip", on) end },
	{ "Tell me about favourite places", "A short line when someone starts driving to one.",
		function() return W.db.bylundTell ~= false end, function(on) set("bylundTell", on) end },
	{ "Tell me when someone wants a summon", "The place and what they would pay.",
		function() return W.db.ridersWaiting ~= false end, function(on) set("ridersWaiting", on) end, warlock = true },
	{ "Close when the ride is finished", "A few seconds after you have left the group.",
		function() return W.db.bylundClose ~= false end, function(on) set("bylundClose", on) end },
	{ "Sound when a summon is ready", "One short sound.",
		function() return W.db.bylundSound ~= false end, function(on) set("bylundSound", on) end },
	{ "Minimap button", "Opens the list.",
		function() return not W.db.minimapHidden end, function(on) set("minimapHidden", not on) end },
}

local function settingRow(f, i, name, sub)
	local b = CreateFrame("Button", nil, f)
	b:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -(HEAD + (i - 1) * 65))
	b:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -(HEAD + (i - 1) * 65))
	b:SetHeight(65)
	b:RegisterForClicks("LeftButtonUp")
	b.bg = fill(b, "hover")
	paint(b.bg, "hover", 0)
	b.line = T.Line(b, "hover", 1, "BORDER")
	b.line:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
	b.line:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
	b.line:SetHeight(1)
	b.name = text(b, "body", "white", "LEFT", "medium")
	b.name:SetPoint("BOTTOMLEFT", b, "LEFT", 15, 2)
	b.name:SetText(name)
	b.sub = text(b, "sub", "muted")
	b.sub:SetPoint("TOPLEFT", b, "LEFT", 15, -4)
	b.sub:SetText(sub)
	b.box = b:CreateTexture(nil, "ARTWORK")
	b.box:SetSize(48, 26)
	b.box:SetPoint("RIGHT", b, "RIGHT", -15, 0)
	b.word = text(b, "sub", "white", "CENTER", "medium")
	b.word:SetPoint("CENTER", b.box, "CENTER")
	safeScript(b, "OnEnter", function(self) paint(self.bg, "hover", 0.6) end)
	safeScript(b, "OnLeave", function(self) paint(self.bg, "hover", 0) end)
	return b
end

local function buildSettings(f)
	f.head = header(f, "Settings")
	f.back = button(f.head, 64, 44, "Back", "bare", function() L.Go(nil) end)
	f.back:SetPoint("RIGHT", f.head.close, "LEFT", 0, 0)
	f.rows = {}
	if not Window.tabShown("Drive") then
		for i = #SETTINGS, 1, -1 do if SETTINGS[i].warlock then table.remove(SETTINGS, i) end end
	end
	SIZE.settings[2] = HEAD + 65 * (#SETTINGS + 1) + 1
	for i, s in ipairs(SETTINGS) do
		local b = settingRow(f, i, s[1], s[2])
		safeScript(b, "OnClick", function() s[4](not s[3]()) L.Draw() end)
		f.rows[i] = b
	end
	local all = settingRow(f, #SETTINGS + 1, "All settings", "Invites, whispers, driving and the rest.")
	all.line:Hide()
	all.word:SetText("Open")
	paint(all.box, "raised")
	safeScript(all, "OnClick", function() UI.OpenSettings() end)
	f.all = all
end

local function drawSettings(f)
	for i, s in ipairs(SETTINGS) do
		local b, on = f.rows[i], s[3]()
		b.on = on
		b.word:SetText(on and "On" or "Off")
		b.word:SetTextColor(T.RGB(on and "ink" or "white"))
		paint(b.box, on and "accent" or "raised")
	end
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

local VIEWS = { list = { buildList, drawList }, ride = { buildRide, drawRide }, settings = { buildSettings, drawSettings } }

local function fitScale()
	local sw, sh = N(UIParent:GetWidth()) or 0, N(UIParent:GetHeight()) or 0
	local s = N(W.db and W.db.scale) or 1
	if sw > 0 and sh > 0 then s = min(s, (sw - 16) / SIZE.list[1], (sh - 16) / SIZE.list[2]) end
	return max(0.4, min(2, s))
end

-- the place is the top left corner, so the window keeps it when it changes size
function L.SavePlace()
	local l, t, uh = N(win:GetLeft()), N(win:GetTop()), N(UIParent:GetHeight())
	if l and t and uh and W.db then W.db.bylundPos = { floor(l + 0.5), floor(t - uh / win:GetScale() + 0.5) } end
end
local function place()
	win:SetScale(fitScale())
	win:ClearAllPoints()
	local p = W.db and W.db.bylundPos
	if type(p) == "table" and N(p[1]) and N(p[2]) then
		win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", p[1], p[2])
	else
		win:SetPoint("TOPLEFT", UIParent, "CENTER", -SIZE.list[1] / 2, SIZE.list[2] / 2)
	end
end

local function build()
	if win then return end
	win = CreateFrame("Frame", "FairSummonFrame", UIParent)
	win:Hide()
	win:SetFrameStrata("HIGH")
	win:SetToplevel(true)
	win:SetMovable(true)
	win:SetClampedToScreen(true)
	win:EnableMouse(true)
	win.wuberNoTip = true
	fill(win, "black")
	local edge = CreateFrame("Frame", nil, win)
	edge:SetAllPoints(win)
	edge:SetFrameLevel(win:GetFrameLevel() + 20)
	L.Border(edge, "line", "OVERLAY")
	if type(UISpecialFrames) == "table" and not W.GamepadUI() then table.insert(UISpecialFrames, "FairSummonFrame") end
	safeScript(win, "OnHide", function()
		if win.moving then win:StopMovingOrSizing() win.moving = nil end
		if body.list then body.list.search:ClearFocus() end
		L.HideSecure()
		if W.FindLog and not (ui.win and ui.win:IsShown()) then W.FindLog.Window(false) end
	end)
	L.win = win
end

-- the page to show: the settings while the player has them open, the ride while there is one, else the list
local asked = nil -- "settings", or "list" while the player looks at the list in a ride
local function wanted()
	if asked == "settings" then return "settings" end
	local rv = rideView()
	if rv and not ui.dismissed[rv.id] then return "ride" end
	return "list"
end

local pending = false
function L.Draw()
	if not (win and win:IsShown()) then return end
	local name = wanted()
	if not body[name] then
		local f = CreateFrame("Frame", nil, win)
		f:SetAllPoints(win)
		f:Hide()
		body[name] = f
		VIEWS[name][1](f)
	end
	if view ~= name then
		L.HideSecure()
		if view and body[view] then body[view]:Hide() end
		view = name
		win:SetSize(SIZE[name][1], SIZE[name][2])
		body[name]:Show()
	end
	VIEWS[name][2](body[name])
	L.SyncSecure()
end
local function drawSafe()
	pending = false
	W.Safe("list", L.Draw)
end
local function changed()
	if pending or not (win and win:IsShown()) then return end
	pending = true
	W.After(0.25, drawSafe)
end

function L.Go(name)
	asked = name == "settings" and name or nil
	if win and win:IsShown() then L.Draw() end
end

local function hideDriver()
	if ui.win and ui.win:IsShown() then
		driving = true
		pcall(orig.Toggle, false)
		driving = false
	end
end

local ticking = false
local function tick() -- a row that went stale, a place in the line: looked at again every 10 s while the window is shown
	if not (win and win:IsShown()) then ticking = false return end
	W.Safe("list", L.Draw)
	W.After(10, tick)
end

function L.Open()
	build()
	hideDriver()
	if W.Char then W.Char().bylundDrive = nil end
	if win:IsShown() then return L.Draw() end
	ui.opens = (ui.opens or 0) + 1
	openedAt = now()
	place()
	win:Show()
	if W.FindLog then W.FindLog.Window(true) end
	L.Draw()
	if UI.FlashMinimap then UI.FlashMinimap(false) end
	if not ticking then ticking = true W.After(10, tick) end
end

---------------------------------------------------------------------------
-- The secure buttons
---------------------------------------------------------------------------

function L.HideSecure()
	if inCombat() then return end
	for _, b in pairs(secure) do
		if b:IsShown() then
			b:SetAttribute("macrotext", "")
			b:Hide()
		end
	end
end

local function lay(b, over)
	if not (over and over:IsVisible() and not over.inactive) or win.moving then
		if b:IsShown() then b:SetAttribute("macrotext", "") b:Hide() end
		return
	end
	local l, bt, w, h = over:GetRect()
	l, bt, w, h = N(l), N(bt), N(w), N(h)
	local pe, ue = N(over:GetEffectiveScale()), N(UIParent:GetEffectiveScale())
	if not (l and bt and w and h and pe and ue) or ue <= 0 or pe <= 0 then return b:Hide() end
	local ox, oy = Kit.ScreenOrigin()
	local strata, level = Kit.OverMap("DIALOG", 100, false)
	b.over = over
	b:SetScale(pe / ue)
	b:ClearAllPoints()
	b:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l - ox / pe, bt - oy / pe)
	b:SetSize(w, h)
	b:SetFrameStrata(strata)
	b:SetFrameLevel(level)
	b:Show()
end

function L.SyncSecure()
	if inCombat() or not secure.request then return end
	local up = win and win:IsShown()
	lay(secure.request, up and view == "list" and not body.list.request.ask and body.list.request or nil)
	lay(secure.cancel, up and view == "ride" and body.ride.cancel or nil)
end

-- May this click ask the chosen driver? why, and the driver. The player agreed to the place and the price that stood
-- on the button long enough to be read.
local function requestCheck()
	if not pick then return "gone" end
	local why, d = Secure.requestBlock(pick)
	if why then return why end
	local agreed = read.Read(pick .. "|" .. d.dest)
	if not agreed then return "place", d end
	if d.price > agreed then return "price", d end
	return nil, d
end

local function refused(why)
	if why == "price" then read.Forget() end
	UI.Toast(why == "place" and "The driver now goes to another place" or Secure.BLOCK_TEXT[why] or "Couldn't send the request", "warn")
	L.Draw()
end

local function request(key, quiet)
	local ride, why = call(W.RequestRide, key)
	if not ride then return refused(why) end
	if quiet then UI.Toast("Request sent. No whisper in combat.", "info") end
	asked = nil
	L.Draw()
end

-- a click on the drawn button itself: only in a fight, when the secure one can't lie over it
function L.PlainRequest()
	if body.list.request.inactive then return end
	if not inCombat() then return L.SyncSecure() end
	local why, d = requestCheck()
	if why then return refused(why) end
	request(d.key, true)
end

local function secureButton(name, pre, post)
	local b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
	b:Hide()
	b:RegisterForClicks("LeftButtonUp")
	b:SetAttribute("useOnKeyDown", false)
	b:SetAttribute("type", "macro")
	b:SetAttribute("macrotext", "")
	b:SetScript("PreClick", function(self, _, down)
		self.armed = nil
		if down or inCombat() then return end
		self:SetAttribute("macrotext", "")
		W.Crumb("click " .. name)
		local ok, err = pcall(pre, self)
		if not ok then self.armed = nil W.Error("secure button", err) end
	end)
	b:SetScript("PostClick", function(self, _, down)
		if down then return end
		local armed = self.armed
		self.armed = nil
		if not inCombat() then self:SetAttribute("macrotext", "") end
		local ok, err = pcall(post, armed)
		if not ok then W.Error("secure button", err) end
	end)
	for _, s in ipairs({ "OnEnter", "OnLeave" }) do
		b:SetScript(s, function(self)
			local fn = self.over and self.over:GetScript(s)
			if fn then pcall(fn, self.over) end
		end)
	end
	return b
end

local function buildSecure()
	if secure.request then return end
	if inCombat() then return W.AfterCombat(buildSecure) end
	secure.request = secureButton("FairSummonRequest", function(self)
		local why, d = requestCheck()
		if why then self.armed = { why = why } return end
		local macro = Secure.requestMacro(d.key, d)
		if macro then self:SetAttribute("macrotext", macro) end
		self.armed = { key = d.key }
	end, function(armed)
		if not armed then return end
		if armed.why then return refused(armed.why) end
		request(armed.key)
	end)
	secure.cancel = secureButton("FairSummonCancel", function(self)
		if not cancellable(rideView()) then return end
		local macro = S(call(W.CancelMacro))
		if macro and #macro <= 255 and not macro:find("[\r\n|]") and macro:match("^/w %S+ %S") then
			self:SetAttribute("macrotext", macro)
			self.armed = "whisper"
		else
			self.armed = "quiet"
		end
	end, function(armed)
		if armed then Secure.doCancel(armed == "whisper") end
		L.Draw()
	end)
end

---------------------------------------------------------------------------
-- What the rest of the addon calls
---------------------------------------------------------------------------

function L.OpenDriver()
	if not Window.tabShown("Drive") then return false end
	driving = true
	local ok, res = pcall(orig.Show, "drive")
	driving = false
	if not ok then W.Error("driver window", res) return false end
	if win then win:Hide() end
	if W.Char then W.Char().bylundDrive = true end
	return res
end

function UI.IsShown()
	return (win ~= nil and win:IsShown()) or (ui.win ~= nil and ui.win:IsShown())
end

-- true opens, false closes, nil: the other one. It opens where the player was last: the list, or the Warlock's window.
function UI.Toggle(show, from)
	if driving then return orig.Toggle(show, from) end
	local open = (win and win:IsShown()) or (ui.win and ui.win:IsShown() and not ui.closing)
	if show == nil then show = not open end
	if not show then
		if win then win:Hide() end
		hideDriver()
		return
	end
	if open then return end
	local rv = rideView()
	if not (rv and rideActive(rv)) and W.Char and W.Char().bylundDrive and L.OpenDriver() then return end
	L.Open()
end

function UI.SelectTab(name)
	if driving then return orig.SelectTab(name) end
	if name == "Drive" then return L.OpenDriver() end
	if name ~= "Ride" then return false end
	L.Open()
	return true
end

function UI.Show(screen, arg)
	if driving then return orig.Show(screen, arg) end
	screen = (S(screen) or "home"):lower()
	if screen == "drive" then return L.OpenDriver() end
	if screen == "settings" or screen == "options" or screen == "help" then return UI.OpenSettings() end
	asked = nil
	if screen == "confirm" and S(arg) then
		local d = UI.Driver(arg)
		pick, pickPlace = d and d.key or W.Key(arg), nil
		read.Pick()
	end
	L.Open()
	if (screen == "book" or screen == "place") and body.list then
		local want = type(arg) == "table" and S(arg.name) or S(arg)
		body.list.search:SetText(want and W.PlaceLabel(want) or "")
	end
	L.Draw()
	return true
end

-- the list with only the drivers to one place, one of them chosen
function L.OpenPlace(place, key)
	asked, favOnly, openOnly, pick, pickPlace = nil, false, false, key, nil
	if key then read.Pick() end
	L.Open()
	if body.list then body.list.search:SetText(W.PlaceLabel(place)) end
	L.Draw()
end

-- a click on the strip at the foot of the Warlock's window (Tabs.lua)
function L.DrivePage(name)
	if ui.settingsOpen then
		settingsFrom = nil
		orig.CloseSettings(true)
	end
	if ui.tab ~= "Drive" then L.OpenDriver() end
	for _, sheet in pairs(W.Driver.ui and W.Driver.ui.sheets or {}) do
		if sheet.frame.open then sheet.frame:Close(true) end
	end
	W.Driver.ShowScreen(name)
end

-- Wuber's own settings pages live in its window. Closed again, they give way to what was there before.
function UI.OpenSettings(where)
	local fromList = win ~= nil and win:IsShown()
	if not (ui.win and ui.win:IsShown()) then settingsFrom = fromList and "list" or "shut" end
	driving = true
	local ok, res = pcall(orig.OpenSettings, where)
	driving = false
	if not ok then W.Error("settings", res) return false end
	if win then win:Hide() end
	return res
end
function UI.CloseSettings(instant)
	local was = ui.settingsOpen
	orig.CloseSettings(instant)
	if not was or driving or not settingsFrom then return end
	local from = settingsFrom
	settingsFrom = nil
	hideDriver()
	if from == "list" then L.Open() end
end

---------------------------------------------------------------------------
-- The ride says something; events
---------------------------------------------------------------------------

-- A finished ride closes its window by itself: END seconds after the player is out of the driver's group, or at once when they left it
-- with the button. Looked at once a second, and only while there is a finished ride. W.db.bylundClose = false: it stays.
local END, endId, outAt = 5, nil, nil
local function endLook()
	local rv = rideView()
	if not (rv and rv.id == endId and rv.state == "done") or ui.dismissed[rv.id] then endId, outAt = nil, nil return end
	W.After(1, function() W.Safe("ride's end", endLook) end)
	if stillWith(rv) then outAt = nil return end
	local t = now()
	if not outAt then outAt = t changed() end
	if W.db.bylundClose == false or asked == "settings" then return end
	if leftId ~= rv.id and t - max(outAt, openedAt) < END then return end
	local up = win and win:IsShown() and view == "ride"
	UI.Dismiss(true)
	if up then UI.Toggle(false) end
	changed()
end

function L.OnRide()
	local rv = rideView()
	if not rv then return changed() end
	if rv.state == "done" and endId ~= rv.id then
		endId, outAt = rv.id, nil
		W.After(1, function() W.Safe("ride's end", endLook) end)
	end
	local mark = rv.state .. (rv.portalUp and "+portal" or "")
	if ui.toasted[rv.id] ~= mark then
		ui.toasted[rv.id] = mark
		if asked == "settings" and rv.state ~= "requesting" then asked = nil end
		if rv.portalUp and W.db.bylundSound ~= false then W.Sound("alert") end
		if not (win and win:IsShown()) then
			if rv.portalUp then
				UI.Toast(("Accept the summon to %s"):format(W.PlaceLabel(rv.dest)), "info", function() L.Open() end)
			elseif rv.state ~= "requesting" and rv.state ~= "ingroup" and rv.state ~= "summoning" and rv.state ~= "cancelled" then
				UI.Toast((rideWords(rv)), ENDED[rv.state] and rv.state ~= "done" and "warn" or "info", function() L.Open() end)
			end
		end
		if rv.state == "arrived" then UI.OpenForPay("arrived") end
	end
	if win and win:IsShown() then W.Safe("list", L.Draw) end
end

-- A favourite place that had no open driver and now has one: one short line, a click on it chooses that driver.
-- The first minute after login only fills in who was there already (six while the list fills by listening alone), and a place is named at most every ten minutes.
local function quiet() return W.BylundListens() and 360 or 60 end
local AGAIN = 600
local open, told, since, looking = {}, {}, nil, false
local function look()
	looking = false
	local now_, was = now(), open
	open = {}
	for _, d in ipairs(next(Fav.All()) and UI.Drivers(nil, true) or {}) do
		if d.state == "open" and d.key ~= W.myKey and Fav.Has(d.dest) then
			local place = Fav.Name(d.dest)
			if W.Bounty.Mine() and W.Bounty.Mine().place == place then told[place] = now_ end -- (said below, once)
			if not open[place] or d.price < open[place].price then open[place] = d end
		end
	end
	if W.db.bylundTell == false or not since or now_ - since < quiet() or inCombat() or rideActive(rideView()) or UI.IsShown() then return end
	for place, d in pairs(open) do
		if not was[place] and now_ - (told[place] or -AGAIN) >= AGAIN then
			told[place] = now_
			UI.Toast(("%s: %s, %s"):format(W.PlaceLabel(place), d.who, W.Money(d.price)), "info", function() UI.Show("confirm", d.key) end)
		end
	end
end
local function lookSoon()
	if looking then return end
	looking = true
	W.After(1, function() W.Safe("favourites", look) end)
end
W.Listen("DRIVERS", lookSoon)
W.Listen("SETTINGS", function(what) if what == "bylundPlaces" then W.Safe("favourites", function()
	-- a place saved just now is not news
	for _, d in ipairs(UI.Drivers()) do if d.state == "open" and Fav.Has(d.dest) then open[Fav.Name(d.dest)] = open[Fav.Name(d.dest)] or d end end
end) end end)

-- somebody goes to the place the player asked for
W.Listen("BOUNTY", function(kind, _, why, who)
	if kind ~= "mine" or why ~= "served" then return end
	for _, d in ipairs(UI.Drivers()) do if d.name == who then
		told[Fav.Name(d.dest)] = now()
		UI.Toast(("%s goes to %s now, %s"):format(d.who, W.PlaceLabel(d.dest), W.Money(d.price)), "info", function() UI.Show("confirm", d.key) end)
	end end
end)
W.Listen("RITUAL", changed)

for _, ev in ipairs({ "DRIVERS", "BOUNTY", "SETTINGS", "NETWORK", "PROVIDER", "DRIVE_CREW", "DRIVE_MODE" }) do W.Listen(ev, changed) end
W.On("GROUP_ROSTER_UPDATE", changed)
W.On("PLAYER_REGEN_DISABLED", function() L.HideSecure() end) -- the last moment the secure buttons may change
W.On("PLAYER_REGEN_ENABLED", changed)
W.On("UI_SCALE_CHANGED", changed)
W.On("DISPLAY_SIZE_CHANGED", changed)

W.OnLogin(function()
	since = now()
	buildSecure()
	-- the passenger's page behind the Warlock's window is never the one left standing
	if ui.win then
		ui.win:HookScript("OnHide", function()
			settingsFrom = nil
			if ui.winBuilt and ui.tab ~= "Ride" then pcall(orig.SelectTab, "Ride") end
		end)
	end
end)

function W.MissingParts() return {} end -- (Wuber's check for a half-installed update would name every part left out here)

for i, cmd in ipairs({ "/summons", "/fsum" }) do _G["SLASH_FAIRSUMMON" .. i] = cmd end
SlashCmdList.FAIRSUMMON = function(msg) SlashCmdList.WUBER(msg) end
BINDING_HEADER_FAIRSUMMON = TITLE
BINDING_NAME_FAIRSUMMON_TOGGLE = "Open or close " .. TITLE

L.Button, L.Text = button, text -- (Mini.lua)

-- for tests
Mod.state = function() return { win = win, view = view, body = body, secure = secure, pick = pick, pickPlace = pickPlace, shown = shown } end
