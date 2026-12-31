if select(2, ...).bylundOff then return end -- In place of Wuber's UI.Map.Pins: a place with drivers on the world map is a purple circle with a B, with their number when
-- there are several. The card beside it names them, the cheapest open one first. Nothing turns, pulses or glows. Left
-- click chooses the driver (or opens the list at that place), right click saves the place.
local _, W = ...
local Mod = W.Module("UI.Map.Pins", { "UI.Map.Base" })
local Base = W.Mod("UI.Map.Base")
local call, NewFrame, Canvas, PIN = Base.call, Base.NewFrame, Base.Canvas, Base.PIN
local T, Fav = W.Theme, W.BylundFav

local function metrics(child)
	local okw, w = call(child, "GetWidth")
	local okh, h = call(child, "GetHeight")
	local oks, s = call(child, "GetScale")
	w, h, s = okw and W.Num(w), okh and W.Num(h), oks and W.Num(s)
	if not (w and h and w > 0 and h > 0) then return nil end
	return w, h, s and s > 0 and s or 1
end

-- constant size on the screen; pin.dx, pin.dy: beside its spot, in pin widths
local function place(pin, child, w, h, s)
	local scale = (1 / s) * (pin.hover and 1.15 or 1)
	local step = PIN / s
	pin:SetScale(scale)
	pin:ClearAllPoints()
	pin:SetPoint("CENTER", child, "TOPLEFT", (pin.nx * w + (pin.dx or 0) * step) / scale, -(pin.ny * h + (pin.dy or 0) * step) / scale)
end
local function placeOne(pin)
	local child = Canvas()
	if not child then return end
	local w, h, s = metrics(child)
	if w then place(pin, child, w, h, s) end
end

---------------------------------------------------------------------------
-- The card beside a pin
---------------------------------------------------------------------------

local WIDTH, PAD, TOP, LINE, MOST = 260, 12, 48, 20, 6 -- MOST: drivers named on the card
local card

local function buildCard()
	card = CreateFrame("Frame", nil, UIParent)
	card:Hide()
	card:SetFrameStrata("TOOLTIP")
	card:SetWidth(WIDTH)
	card:SetClampedToScreen(true)
	card:EnableMouse(false)
	T.Line(card, "black", 1, "BACKGROUND"):SetAllPoints(card)
	W.Bylund.Border(card, "line", "BORDER")
	card.icon = T.Tex(card, "bylund", "ARTWORK")
	card.icon:SetSize(20, 20)
	card.icon:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -10)
	card.star = T.Icon(card, "star", 14, "gold")
	card.star:SetPoint("TOPRIGHT", card, "TOPRIGHT", -PAD, -13)
	card.place = T.Text(card, "body", "white", "LEFT", "bold")
	card.place:SetPoint("LEFT", card.icon, "RIGHT", 8, 0)
	card.place:SetWidth(WIDTH - 2 * PAD - 28 - 20)
	local line = T.Line(card, "line", 1, "BORDER")
	line:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -40)
	line:SetPoint("TOPRIGHT", card, "TOPRIGHT", -1, -40)
	line:SetHeight(1)
	local function label(size, colour, justify, w, x, y)
		local fs = T.Text(card, size, colour, justify, "regular")
		fs:SetPoint("TOPLEFT", card, "TOPLEFT", PAD + x, -y)
		fs:SetWidth(w)
		return fs
	end
	card.rows = {}
	for i = 1, MOST do
		local y = TOP + (i - 1) * LINE
		card.rows[i] = { name = label("body", "white", "LEFT", 100, 0, y), status = label("sub", "muted", "LEFT", 74, 106, y + 1),
			price = label("body", "gold", "RIGHT", 52, WIDTH - 2 * PAD - 52, y) }
	end
	card.more = label("sub", "muted", "LEFT", WIDTH - 2 * PAD, 0, 0)
	card.hint = label("sub", "off", "LEFT", WIDTH - 2 * PAD, 0, 0)
	card.save = label("sub", "off", "LEFT", WIDTH - 2 * PAD, 0, 0)
end

local function hideCard(pin)
	if card and card.owner == pin then
		card.owner = nil
		card:Hide()
	end
end

local function statusOf(d)
	local queue = W.Num(d.queue) or 0
	if d.state == "paused" then return "Paused", "off" end
	if queue > 0 then return ("%d in line"):format(queue), "muted" end
	if d.state ~= "open" then return "Busy", "muted" end
	return "Open", "teal"
end

local function showCard(pin)
	local g = pin.group
	if not g then return end
	if not card then buildCard() end
	local list = g.list
	local first, fav = list[1], Fav.Has(g.dest)
	local mine = W.myKey ~= nil and first.key == W.myKey
	card.owner = pin
	card.place:SetText(W.PlaceLabel(W.Str(g.dest) or "?"))
	card.star:SetShown(fav)
	for i, r in ipairs(card.rows) do
		local d = list[i]
		for _, fs in pairs(r) do fs:SetShown(d ~= nil) end
		if d then
			local word, colour = statusOf(d)
			r.name:SetText(mine and "You" or W.ShowName(W.Str(d.name) or "?", "driver", "as"))
			r.status:SetText(word)
			r.status:SetTextColor(T.RGB(colour))
			r.price:SetText(W.Money(W.Num(d.price) or 0))
		end
	end
	local y = TOP + math.min(#list, MOST) * LINE
	local function put(fs, words)
		fs:SetShown(words ~= nil)
		if not words then return end
		fs:ClearAllPoints()
		fs:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, -y)
		fs:SetText(words)
		y = y + 16
	end
	local more
	if #list > MOST then
		more = ("%d more"):format(#list - MOST)
	elseif #list == 1 and first.state == "open" then
		local team = W.Num(first.team)
		local n = team and team < 3 and 3 - math.max(1, math.floor(team)) or 0
		more = n == 1 and "Bring 1 clicker" or n > 1 and ("Bring %d clickers"):format(n) or nil
	end
	put(card.more, more)
	y = y + 6
	put(card.hint, #list > 1 and "Click to see them in the list" or not mine and first.state ~= "paused" and "Click to choose" or nil)
	put(card.save, not W.GamepadUI() and (fav and "Right-click to remove the favourite" or "Right-click to save the place") or nil)
	card:SetHeight(y + 8)
	card:ClearAllPoints()
	-- on the side of the pin that has room
	local l, sw = W.Num(pin:GetRight()), W.Num(UIParent:GetWidth())
	local ps, us = W.Num(pin:GetEffectiveScale()), W.Num(UIParent:GetEffectiveScale())
	if l and sw and ps and us and l * ps / us + WIDTH + 16 > sw then
		card:SetPoint("TOPRIGHT", pin, "TOPLEFT", -8, 0)
	else
		card:SetPoint("TOPLEFT", pin, "TOPRIGHT", 8, 0)
	end
	card:Show()
end

---------------------------------------------------------------------------
-- One pin for a place
---------------------------------------------------------------------------

local ORDER = { open = 0, busy = 1, paused = 3 }
local function order(d) return (ORDER[d.state] or 1) + (d.state == "open" and (W.Num(d.queue) or 0) > 0 and 0.5 or 0) end
local function before(a, b)
	local oa, ob = order(a), order(b)
	if oa ~= ob then return oa < ob end
	local pa, pb = W.Num(a.price) or math.huge, W.Num(b.price) or math.huge
	if pa ~= pb then return pa < pb end
	return tostring(a.key) < tostring(b.key)
end

-- group(drivers, chosenKey): a row for each place, which UI.Map.Map draws as if it were a driver. row.list: its drivers,
-- the open ones first and the cheapest of them at the top. The row stands on the place's own spot; a place without
-- one (row.mapID ...) where its first driver stands.
local function group(drivers, chosenKey)
	local out, at = {}, {}
	for _, d in ipairs(drivers) do
		local place = Fav.Name(d.dest)
		if d.key and d.key == W.myKey then
			out[#out + 1] = { key = d.key, dest = d.dest, list = { d }, mapID = d.mapID, x = d.x, y = d.y }
		elseif d.key and place then
			local g = at[place]
			if not g then
				g = { key = "@" .. place, dest = place, list = {} }
				at[place], out[#out + 1] = g, g
			end
			g.list[#g.list + 1] = d
			if d.key == chosenKey then g.chosen = true end
		end
	end
	for _, g in ipairs(out) do
		table.sort(g.list, before)
		g.state = g.list[1].state
		if not g.mapID and not Base.Stand(g) then
			for _, d in ipairs(g.list) do
				if Base.Stand(d) then g.mapID, g.x, g.y = d.mapID, d.x, d.y break end
			end
		end
	end
	return out
end

local function choose(pin)
	W.Safe("map pin", function()
		local g = pin.group
		local d = g and g.list[1]
		if not d or (W.myKey and d.key == W.myKey) or (#g.list == 1 and d.state == "paused") then return end
		hideCard(pin)
		W.Sound("click")
		if #g.list > 1 then W.Bylund.OpenPlace(g.dest, d.state ~= "paused" and d.key or nil) else W.UI.Show("confirm", d.key) end
	end)
end
local function save(pin)
	W.Safe("map pin", function()
		if not pin.group then return end
		Fav.Toggle(pin.group.dest)
		showCard(pin)
	end)
end

local function newPin(parent)
	local pin = NewFrame("Button", parent)
	pin:SetSize(PIN, PIN)
	pin:EnableMouse(true)
	pin:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local function tex(name, size, layer)
		local t = pin:CreateTexture(nil, layer)
		t:SetTexture(Base.MEDIA .. name)
		t:SetSize(size, size)
		t:SetPoint("CENTER", pin, "CENTER", 0, 0)
		return t
	end
	pin.rim = tex("circle", PIN + 4, "BACKGROUND")
	pin.glyph = tex("karta", PIN, "ARTWORK")
	-- how many drivers, when there is more than one
	pin.badge = tex("circle", 15, "OVERLAY")
	pin.badge:ClearAllPoints()
	pin.badge:SetPoint("CENTER", pin, "BOTTOMRIGHT", -2, 3)
	pin.badge:SetVertexColor(T.RGB("black"))
	pin.count = T.Text(pin, "caption", "white", "CENTER", "bold", "OVERLAY")
	pin.count:SetPoint("CENTER", pin.badge, "CENTER", 0, 0)
	pin.count:SetDrawLayer("OVERLAY", 2)
	pin:SetScript("OnEnter", function(self)
		W.Safe("map pin", function() self.hover = true placeOne(self) showCard(self) end)
	end)
	pin:SetScript("OnLeave", function(self)
		W.Safe("map pin", function() self.hover = false placeOne(self) hideCard(self) end)
	end)
	pin:SetScript("OnHide", hideCard)
	if W.GamepadUI() then
		Base.ClickOver(pin, choose)
	else
		pin:SetScript("OnClick", function(self, b) if b == "RightButton" then save(self) else choose(self) end end)
	end
	pin:Hide()
	return pin
end

-- open: full colour; busy: paler; paused: grey. A white rim: the chosen driver's place; a gold one: a favourite.
local function paint(pin, g, chosen)
	if not g.list then g = { dest = g.dest, state = g.state, list = { g } } end -- (the player's own pin comes as it is)
	pin.group, pin.chosen = g, chosen
	local rim = chosen and "white" or Fav.Has(g.dest) and "gold" or "black"
	if pin.rimSet ~= rim then
		pin.rimSet = rim
		pin.rim:SetVertexColor(T.RGB(rim))
	end
	if pin.stateSet ~= g.state then
		pin.stateSet = g.state
		pin.glyph:SetDesaturated(g.state == "paused")
		pin:SetAlpha(g.state == "open" and 1 or g.state == "paused" and 0.5 or 0.7)
	end
	if pin.countSet ~= #g.list then
		pin.countSet = #g.list
		pin.badge:SetShown(#g.list > 1)
		pin.count:SetText(#g.list > 9 and "9+" or #g.list > 1 and tostring(#g.list) or "")
	end
	if card and card.owner == pin then showCard(pin) end
end

local function none() end
Mod.Group = group
Mod.CanvasMetrics, Mod.NewPin, Mod.Paint, Mod.Place = metrics, newPin, paint, place
Mod.StopCreator, Mod.StopPulse, Mod.StopPortalSpin = none, none, none
function Mod.SetLevels(pin, level)
	if pin.level == level then return end
	pin.level = level
	pin:SetFrameLevel(level)
end
Mod.card = function() return card end -- for tests
