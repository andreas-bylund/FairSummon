if select(2, ...).bylundOff then return end -- For the Warlock who sells: word of a new question at once, where people want to go, and what the others at the same place
-- ask. Everything here is read from what the network already told this client (Net.Bounty, Net.DriverList). Nothing is sent.
local _, W = ...
local T, D, UI, L = W.Theme, W.Driver, W.UI, W.Bylund
local Screens, State, Demand = W.Mod("UI.Driver.Screens"), W.Mod("UI.Driver.State"), W.Mod("UI.Driver.Demand")
local dr, st, PAD, INNER = Screens.dr, Screens.st, Screens.PAD, Screens.INNER
local N, money = W.Num, W.Money
local ceil, max = math.ceil, math.max

local function here()
	local h = W.DestHere()
	return type(h) == "table" and h.name or W.Str(h)
end
local function amHere(place)
	local h = here()
	return h ~= nil and W.SamePlace(h, place) == true
end

---------------------------------------------------------------------------
-- Somebody asked for a place: one line, at once
---------------------------------------------------------------------------

local AGAIN, GAP = 600, 30 -- the same place at most every ten minutes, two lines at least half a minute apart
local known, toldAt, lastAt = {}, {}, nil

local function mayTell()
	if W.db.ridersWaiting == false or not W.IsWarlock() or not Demand.IsEligible() then return false end
	if dr("IsCaptain") == false or dr("Lock") or W.InCombat() then return false end
	return not State.RidersHere() and UI.MayOpen("toast") == true -- (a queue of one's own comes first)
end

local function serve(place)
	L.DrivePage("console")
	D.ShowSheet("sheet", { dest = place })
end

local function look()
	local fresh, seen = {}, {}
	for place, list in pairs(W.bounties) do
		for key in pairs(list) do
			seen[key] = place
			if known[key] ~= place then fresh[place] = true end
		end
	end
	known = seen
	if next(fresh) == nil or not mayTell() then return end
	local t = GetTime()
	if lastAt and t - lastAt < GAP then return end
	for _, e in ipairs(Demand.List(20)) do -- (most askers first)
		if fresh[e.place] and t - (toldAt[e.place] or -AGAIN) >= AGAIN then
			local text = e.riders == 1 and ("Someone wants %s and would pay %s"):format(W.PlaceLabel(e.place), money(e.low))
				or ("%d want %s and would pay up to %s"):format(e.riders, W.PlaceLabel(e.place), money(e.high or e.low))
			local go = amHere(e.place) and not W.InCombat() and { label = "Serve it", tip = "Opens your price with this place chosen.", fn = function() serve(e.place) end } or nil
			if UI.Toast(text, "ask", function() L.DrivePage("places") end, nil, go) then toldAt[e.place], lastAt = t, t end
			return
		end
	end
end
W.Listen("BOUNTY", function(kind) if kind == "demand" then W.Safe("seller", look) end end)

---------------------------------------------------------------------------
-- The page Places: where to drive now
---------------------------------------------------------------------------

local ROW, MOST = 54, 8

local function asks(e) return e.bountyRiders * 100 + e.waiting * 10 + e.askedHour end
local function line(e)
	local out = {}
	if e.bountyRiders > 0 then
		out[1] = ("%d ask%s now, up to %s"):format(e.bountyRiders, e.bountyRiders == 1 and "s" or "", money(e.bountyHigh or e.bountyLow))
	end
	if e.waiting > 0 then out[#out + 1] = ("%d in line"):format(e.waiting) end
	if e.askedHour > 0 then out[#out + 1] = ("%d asked in the last hour"):format(e.askedHour) end
	return #out > 0 and table.concat(out, ", ") or "Nobody asks right now"
end

local function placeRow(parent)
	local r = CreateFrame("Frame", nil, parent)
	r:SetSize(INNER, ROW)
	r.line = T.Line(r, "hover", 1, "BORDER")
	r.line:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 0)
	r.line:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT", 0, 0)
	r.line:SetHeight(1)
	r.price = L.Text(r, "body", "gold", "RIGHT", "medium")
	r.price:SetPoint("TOPRIGHT", r, "TOPRIGHT", -4, -9)
	r.place = L.Text(r, "body", "white", "LEFT", "medium")
	r.place:SetPoint("TOPLEFT", r, "TOPLEFT", 4, -9)
	r.place:SetPoint("RIGHT", r.price, "LEFT", -8, 0)
	r.sub = L.Text(r, "sub", "muted")
	r.sub:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 4, 10)
	r.serve = L.Button(r, 78, 34, "Serve it", "main", function() serve(r.what) end)
	r.serve:SetPoint("RIGHT", r, "RIGHT", 0, 0)
	return r
end

D.screens.places = function(parent)
	local s = Screens.Screen(parent, "Places")
	st.screens.places = s
	local c, rows, heads = s.content, {}, {}
	for i, word in ipairs({ "Nobody goes there now", "Others go there" }) do
		heads[i] = L.Text(c, "sub", "off", "LEFT", "medium")
		heads[i]:SetText(word)
	end
	s.none = Screens.para(c, "body", "muted", INNER - 8)
	s.none:SetPoint("TOPLEFT", c, "TOPLEFT", PAD + 4, -106)
	local seg = T.Segmented(c, { { value = 0, label = "Now" }, { value = 24, label = "24 hours" }, { value = 168, label = "7 days" } }, 0,
		function(v) s.hours = v s.update() end, INNER, 32)
	seg:SetPoint("TOPLEFT", c, "TOPLEFT", PAD, -6)
	s.hours, s.seg = 0, seg
	local function draw() s.update() end
	s.best = L.Text(c, "body", "accent", "LEFT", "medium")
	s.best:SetPoint("TOPLEFT", c, "TOPLEFT", PAD + 4, -54)
	s.best:SetWidth(INNER - 8)
	s.why = L.Text(c, "sub", "muted")
	s.why:SetPoint("TOPLEFT", c, "TOPLEFT", PAD + 4, -75)
	s.why:SetWidth(INNER - 8)
	s.update = function()
		s.best:SetShown(s.hours == 0) s.why:SetShown(s.hours == 0)
		if s.hours > 0 then
			s.traffic = s.traffic or L.TrafficPage(c, draw)
			for _, r in ipairs(rows) do r:Hide() end
			heads[1]:Hide() heads[2]:Hide() s.none:Hide()
			s.scroll:SetContentHeight(s.traffic.Draw(s.hours, 52))
			s.scroll:Snap()
			return
		end
		if s.traffic then s.traffic:Hide() end
		local best, why, at = L.BestNow()
		s.best:SetText(best) s.why:SetText(why .. (at and amHere(at) and ". You stand there." or ""))
		s.best:SetTextColor(T.RGB(at and "accent" or "white"))
		local free, taken = {}, {}
		for _, e in ipairs(Demand.PlaceList()) do
			local to = e.drivers == 0 and free or taken
			if e.drivers > 0 or asks(e) > 0 then to[#to + 1] = e end
		end
		local y, n = 104, 0
		for i, list in ipairs({ free, taken }) do
			table.sort(list, function(a, b)
				if asks(a) ~= asks(b) then return asks(a) > asks(b) end
				return a.place < b.place
			end)
			heads[i]:SetShown(#list > 0)
			if #list > 0 then
				heads[i]:ClearAllPoints()
				heads[i]:SetPoint("TOPLEFT", c, "TOPLEFT", PAD + 4, -y)
				y = y + 20
			end
			for k = 1, math.min(#list, MOST) do
				local e = list[k]
				n = n + 1
				local r = rows[n] or placeRow(c)
				rows[n] = r
				r.what = e.place
				r.place:SetText(W.PlaceLabel(e.place) .. (e.mine and " (you)" or ""))
				r.sub:SetText(line(e))
				local go = not e.mine and amHere(e.place)
				r.serve:SetShown(go)
				r.price:SetText(not go and e.lo and (e.lo == e.hi and money(e.lo) or money(e.lo) .. " to " .. money(e.hi)) or "")
				r:ClearAllPoints()
				r:SetPoint("TOPLEFT", c, "TOPLEFT", PAD, -y)
				r:Show()
				y = y + ROW
			end
			if #list > 0 then y = y + 12 end
		end
		for i = n + 1, #rows do rows[i]:Hide() end
		s.none:SetShown(n == 0)
		if n == 0 then s.none:SetText("No questions heard yet. Places show here when people ask for a summon.") y = 178 end
		s.rows, s.count = rows, n
		s.scroll:SetContentHeight(y)
		s.scroll:Snap()
	end
	return s
end

---------------------------------------------------------------------------
-- What the others at my place ask, under the big button on the page Queue
---------------------------------------------------------------------------

-- Wuber's button treats fares close to the lowest as the same (Net.DriverList, closeTo): those Warlocks share the riders
local function close(low, price)
	local step = low < 10000 and 1000 or 2500
	local from = ceil(low / step) * step
	return price - from <= W.DriverList.CLOSE_FARE and price * 2 <= from * 3
end
function L.PriceLine(place, price)
	local lo, _, hi, n = W.DriverList.PriceRange(place)
	local label = W.PlaceLabel(place)
	if not lo then return ("No other open Warlock heard for %s."):format(label) end
	local others = ("%d other%s to %s: %s."):format(n, n == 1 and "" or "s", label, lo == hi and money(lo) or money(lo) .. " to " .. money(hi))
	if lo < W.MIN_PRICE and price >= W.MIN_PRICE then return others .. " Fares under 1g come last or are hidden for riders with the newest Wuber." end -- (Wuber 3.0.0, Net.DriverList: DL.Quiet)
	if price < lo and close(price, lo) then return others .. " You are the cheapest, but close: you share the riders." end
	if price < lo then return others .. " You are the cheapest." end
	if price == lo or close(lo, price) then return others .. " Your price is close enough to share the riders." end
	return others .. " The cheapest are asked before you."
end

local drawBusy = Demand.drawBusy
function Demand.drawBusy(v, y)
	local b = v.bylundPrice
	local place, price = State.Dest(), N(State.LivePrice())
	if not Demand.IsEligible() or State.RidersHere() or not place or place == "" or place == "Unknown" or not price then
		if b then b:Hide() end
		return drawBusy(v, y)
	end
	if not b then
		b = Screens.para(v.scroll.content, "sub", "muted", INNER - 8)
		v.bylundPrice = b
	end
	local text = L.PriceLine(place, price)
	if b.said ~= text then b.said = text b:SetText(text) end
	b:ClearAllPoints()
	b:SetPoint("TOPLEFT", v.scroll.content, "TOPLEFT", PAD + 4, -y)
	b:Show()
	return drawBusy(v, y + max(18, b.paraH or 18) + 6)
end

-- Open and Pause share the row under the status, half each; raid summons have Warlocks as a third (UI.Driver.Draw).
function L.PillRow(v, raid)
	local w = v.rowW
	if not w or v.rowRaid == raid then return end
	v.rowRaid = raid
	local half = math.floor((w[1] - 6) / 2)
	v.open:SetWidth((raid or v.rowExtra) and w[2] or half)
	v.pause:SetWidth(raid and w[3] or v.rowExtra and w[1] or half)
end

-- (Wuber 3.0.0) The click on the big button while it says Closed or Paused: the same as Open and Resume in the window.
function D.CardClicked(what)
	if what == "open" then D.SetOnline(true) elseif what == "resume" then D.SetPaused(false) else return end
	D.Refresh(true)
end
