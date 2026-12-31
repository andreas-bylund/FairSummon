if select(2, ...).bylundOff then return end -- After Bylund.Seller. Where the summons go: how many people wanted which place, hour by hour, as this
-- client heard it while the Warlock was playing. Everything is read from what the network already told (Net.Beacons, Net.Bounty,
-- Net.Requests). Nothing is sent, and no player's name is saved: only a place, an hour and a number.
--
-- One customer is counted once:
--   another Warlock's customers: a rise of "in line + seats taken by riders" in that Warlock's own words, never the line itself
--   my own customers and requests, and wishes for a place: by player, once an hour for a place
--   a wish that ended just before a Warlock there got one more customer is the same person
-- What was already going on when I began to listen is not counted, and the time I listened is saved beside the numbers: places and
-- hours are compared per hour of listening.
--
-- Beside the customers each hour keeps how many others sold at a place and what they asked, for the gold an hour (Tr.Gold):
--   customers an hour / (those who sell there + me) x the price, never more rides than one crew can make in an hour.
local _, W = ...
local L = W.Bylund
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min

local Tr = { HOURS = 168, TICK = 5, AGAIN = 3600, SILENT = 330, JUMP = 4, MOVED = 300, EVEN = 0.5, ENOUGH = 3600, FEW = 3, SELLERS = 1800 }
L.Traffic = Tr

local heard = {}   -- Warlock -> { load, seats, dest, at }
local people = {}  -- player .. place -> when last counted
local mine = {}    -- my customers seen
local wishes = {}  -- place -> { player -> when the wish ended, or false while it stands }
local since, lastTick, dirty, first = nil, nil, true, true
local selling = {}  -- place -> { n = others who sell there now, price = the middle price of those with a price }

local canon, canonN = {}, 0
local function placeOf(raw)
	raw = W.Str(raw)
	if not raw or raw == "" then return nil end
	if canon[raw] == nil then
		if canonN >= 300 then canon, canonN = {}, 0 end
		canonN = canonN + 1
		local d = W.CleanDest(raw)
		local name, ok = nil, nil
		if d and d ~= "" then name, ok = W.ValidDest(d) end
		local p = ok and W.ExactPlace(name)
		canon[raw] = p and p.name or false
	end
	return canon[raw] or nil
end

-- the saved hours of this world and faction
local function book()
	if not W.db then return nil end
	W.db.bylundTraffic = type(W.db.bylundTraffic) == "table" and W.db.bylundTraffic or {}
	local world = (W.Ruleset() or "?") .. " " .. W.Faction()
	local b = W.db.bylundTraffic[world]
	if type(b) ~= "table" then
		b = {}
		W.db.bylundTraffic[world] = b
	end
	return b
end
local function hourNow() return floor(time() / 3600) end
local function cell()
	local b = book()
	if not b then return nil end
	local h = hourNow()
	if not b[h] then
		for k, c in pairs(b) do
			if type(k) ~= "number" or type(c) ~= "table" or type(c.p) ~= "table" or type(c.s) ~= "number" or k <= h - Tr.HOURS or k > h then b[k] = nil end
		end
		b[h] = { s = 0, p = {} }
	end
	return b[h]
end

local function count(place, n)
	local c = since and cell()
	if not c then return end
	c.p[place] = (c.p[place] or 0) + n
	Tr.rev = (Tr.rev or 0) + 1
end

-- what a wish would pay, for a place where nobody sells. One silly offer is not to set the price: at most three times my own
local function myPrice() return W.Num(W.Mod("UI.Driver.State").LivePrice()) end
local function offered(place, copper)
	local c, mine = cell(), myPrice()
	copper = W.Num(copper)
	if not (c and copper and copper > 0) then return end
	if mine and mine > 0 then copper = min(copper, mine * 3) end
	c.q, c.qn = c.q or {}, c.qn or {}
	c.q[place], c.qn[place] = (c.q[place] or 0) + copper, (c.qn[place] or 0) + 1
end

-- a player by name, once an hour for a place. old: heard, but from before I listened
local function person(key, place, old)
	local tag, t = key .. "\0" .. place, GetTime()
	local at = people[tag]
	people[tag] = t
	if wishes[place] and wishes[place][key] ~= nil and at then wishes[place][key] = nil end
	if old or at and t - at < Tr.AGAIN then return false end
	count(place, 1)
	return true
end

function Tr.Listening()
	return W.loggedIn == true and W.db ~= nil and W.IsWarlock() and W.OnNetwork() and true or false
end

local function isCrew(key) return W.Drive ~= nil and W.Drive.IsCrewKey ~= nil and W.Drive.IsCrewKey(key) == true end

-- n more customers with the Warlocks at this place: less those whose wish for it was counted and has just ended
local function more(place, n)
	local t = GetTime()
	for key, ended in pairs(wishes[place] or {}) do
		if n > 0 and ended and t - ended <= Tr.MOVED then
			wishes[place][key] = nil
			n = n - 1
		end
	end
	if n > 0 then count(place, n) end
end

local function lookWishes()
	local t = GetTime()
	for place, list in pairs(W.bounties or {}) do
		local p = placeOf(place)
		if p then
			wishes[p] = wishes[p] or {}
			for key, e in pairs(list) do
				if wishes[p][key] == nil and not isCrew(key) then
					-- (a wish lasts 30 minutes and says how many are left)
					local age = 1800 - ((e.untilAt or 0) - (e.at or 0))
					if person(key, p, (e.at or t) - age < since - 60) then offered(p, e.copper) end
				end
				wishes[p][key] = false
			end
		end
	end
	for p, list in pairs(wishes) do
		for key, ended in pairs(list) do
			local here = false
			for place, l in pairs(W.bounties or {}) do if l[key] and placeOf(place) == p then here = true end end
			if not here then
				if not ended then list[key] = t elseif t - ended > Tr.MOVED then list[key] = nil end
			end
		end
		if next(list) == nil then wishes[p] = nil end
	end
end

local function lookMine()
	local DR = W.Drive
	local now = {}
	for key, c in pairs(DR and DR.customers or {}) do
		if type(c) == "table" and c.state ~= "lead" and c.state ~= "done" then
			now[key] = true
			if not mine[key] then
				local p = placeOf(c.station) or placeOf(c.forPlace) or placeOf(c.dest) or placeOf(W.Mod("UI.Driver.State").Dest())
				if p then person(key, p, first) else now[key] = nil end
			end
		end
	end
	mine = now
end

local function lookOthers()
	for key, d in pairs(W.drivers or {}) do
		local p = placeOf(d.dest)
		if p and not d.told and d.eats ~= true and (not d.faction or d.faction == W.Faction()) and d.queue and d.seats and not isCrew(key) then
			local was = heard[key]
			if not was or was.at ~= d.heard then
				local load = d.queue + (5 - d.seats) - (d.team or 1)
				local same = was and was.dest == p and d.heard - was.at <= Tr.SILENT and math.abs(d.seats - was.seats) <= Tr.JUMP
				if same and load > was.load then more(p, load - was.load) end
				heard[key] = { load = load, seats = d.seats, dest = p, at = d.heard }
			end
		end
	end
	local t = GetTime()
	for key, was in pairs(heard) do if t - was.at > Tr.SILENT then heard[key] = nil end end
end

local function lookSellers()
	local by = {}
	for key, d in pairs(W.drivers or {}) do
		local p = (d.state == "open" or d.state == "busy") and d.eats ~= true and (not d.faction or d.faction == W.Faction())
			and not (W.IsHidden and W.IsHidden(key)) and not isCrew(key) and placeOf(d.dest)
		if p then
			local e = by[p] or { n = 0, prices = {} }
			by[p] = e
			e.n = e.n + 1
			local price = W.OrderPrice(d)
			if price > 0 then e.prices[#e.prices + 1] = price end
		end
	end
	for _, e in pairs(by) do
		table.sort(e.prices)
		e.price = e.prices[ceil(#e.prices / 2)]
		e.prices = nil
	end
	selling = by
end

-- the time that went by, for those who sold meanwhile
local function sold(c, secs)
	c.w, c.d, c.g = c.w or {}, c.d or {}, c.g or {}
	c.ws = (c.ws or 0) + secs
	for p, e in pairs(selling) do
		c.w[p] = (c.w[p] or 0) + e.n * secs
		if e.price then c.d[p], c.g[p] = (c.d[p] or 0) + secs, (c.g[p] or 0) + e.price * secs end
	end
end

function Tr.Tick()
	local t = GetTime()
	if not Tr.Listening() then
		since, lastTick, heard, first, selling = nil, nil, {}, true, {}
		return
	end
	if not since then since, lastTick, dirty = t, t, true end
	local c = cell()
	if not c then return end
	local secs = min(max(0, t - lastTick), Tr.TICK * 3) -- (a loading screen is not listening)
	c.s = c.s + secs
	sold(c, secs)
	lastTick = t
	if dirty then lookWishes() end
	lookMine()
	if not dirty then return end
	dirty = false
	lookSellers()
	lookOthers()
	first = false
	for tag, at in pairs(people) do if t - at >= Tr.AGAIN then people[tag] = nil end end
end

-- A request to me, by the place it names
local hear = W.BusyZones.Heard
function W.BusyZones.Heard(key, place, ...)
	if place and since and W.Str(key) and key ~= W.myKey and not isCrew(key) then
		local p = placeOf(place)
		if p then person(key, p) end
	end
	return hear(key, place, ...)
end

---------------------------------------------------------------------------
-- Reading it
---------------------------------------------------------------------------

-- how long one ride takes my crew, in seconds: the usual one of the last twenty, or a guess before there are three
function Tr.RideTime()
	local usual = W.Drive.SummonAvg and W.Num((W.Drive.SummonAvg()))
	return max(60, usual or 120)
end
-- copper an hour for one crew: the customers shared evenly with the others, and no more than there is time for
function Tr.Gold(rate, others, price, ride) return min(rate / (others + 1), 3600 / ride) * price end

-- The best place to stand at this moment: the customers of this hour of the day (the last seven days), with those who sell there now
-- and what they ask now. nil and why not, while too little is heard. e = { place, gold, rate, others, price, here }
function Tr.Now()
	local all = Tr.Read(168)
	if all.secs < Tr.ENOUGH then return nil, all.secs end
	local h, ride, best = tonumber(date("%H")) or 0, Tr.RideTime(), nil
	for _, e in ipairs(all.places) do
		local live = selling[e.place]
		local price = live and live.price or e.price
		if e.n >= Tr.FEW and price then
			local rate, others = e.rates[h] or e.rate, live and live.n or 0
			local gold = Tr.Gold(rate, others, price, ride)
			if not best or gold > best.gold then best = { place = e.place, gold = gold, rate = rate, others = others, price = price } end
		end
	end
	return best, all.secs
end

-- hours: 24 or 168. { secs, total, places = { { place, n, rate }, ... } most wanted first, clock = { [0..23] = { secs, n, rate } } }
-- rate: customers an hour, each hour of the day that was heard counting the same, so a place asked for in the evening is not put
-- first only because I play in the evening. An hour heard for a short time leans on the average (Tr.EVEN hours of it).
-- only: the clock for this place alone.
function Tr.Read(hours, only)
	local b, from = book() or {}, hourNow() - hours
	local out = { secs = 0, total = 0, places = {}, clock = {}, heardSellers = 0 }
	for h = 0, 23 do out.clock[h] = { secs = 0, n = 0, p = {}, ws = 0, w = {} } end
	local sums, w, d, g, q, qn = {}, {}, {}, {}, {}, {}
	local function add(to, from)
		if type(from) ~= "table" then return end
		for place, n in pairs(from) do to[place] = (to[place] or 0) + (W.Num(n) or 0) end
	end
	for id, c in pairs(b) do
		if type(id) == "number" and id > from and type(c) == "table" and type(c.p) == "table" then
			local s = W.Num(c.s) or 0
			local k = out.clock[tonumber(date("%H", id * 3600)) or 0]
			out.secs, k.secs = out.secs + s, k.secs + s
			local ws = W.Num(c.ws) or 0
			out.heardSellers, k.ws = out.heardSellers + ws, k.ws + ws
			add(w, c.w) add(k.w, c.w) add(d, c.d) add(g, c.g) add(q, c.q) add(qn, c.qn)
			for place, n in pairs(c.p) do
				n = W.Num(n) or 0
				sums[place], k.p[place] = (sums[place] or 0) + n, (k.p[place] or 0) + n
				out.total = out.total + n
			end
		end
	end
	local all = out.secs / 3600
	if all <= 0 then return out end
	local function rateAt(k, n, mean) return (n + Tr.EVEN * mean) / (k.secs / 3600 + Tr.EVEN) end
	local ride, mine = Tr.RideTime(), myPrice()
	for place, n in pairs(sums) do
		local sum, cnt, gold = 0, 0, 0
		local others = out.heardSellers >= Tr.SELLERS and (w[place] or 0) / out.heardSellers or nil -- (on average, me not counted)
		local price = (d[place] or 0) > 0 and g[place] / d[place] or (qn[place] or 0) > 0 and q[place] / qn[place] or mine
		local rates = {}
		for h = 0, 23 do
			local k = out.clock[h]
			if k.secs > 0 then
				local r = rateAt(k, k.p[place] or 0, n / all)
				rates[h] = r
				sum, cnt = sum + r, cnt + 1
				if others and price then
					local there = ((k.w[place] or 0) / 3600 + Tr.EVEN * others) / (k.ws / 3600 + Tr.EVEN)
					gold = gold + Tr.Gold(r, there, price, ride)
				end
			end
		end
		out.places[#out.places + 1] = { place = place, n = n, rate = sum / max(1, cnt), rates = rates, others = others, price = price,
			gold = others and price and gold / max(1, cnt) or nil }
	end
	table.sort(out.places, function(x, y)
		if x.rate ~= y.rate then return x.rate > y.rate end
		return x.place < y.place
	end)
	local mean = (only and (sums[only] or 0) or out.total) / all
	for h = 0, 23 do
		local k = out.clock[h]
		if only then k.n = k.p[only] or 0 else for _, n in pairs(k.p) do k.n = k.n + n end end
		if k.secs > 0 then k.rate = rateAt(k, k.n, mean) end
	end
	return out
end

for _, ev in ipairs({ "DRIVERS", "BOUNTY" }) do W.Listen(ev, function() dirty = true end) end
W.OnLogin(function() W.Every(Tr.TICK, Tr.Tick) end)

---------------------------------------------------------------------------
-- The page Places, "24 hours" and "7 days" (Bylund.Seller has the page itself)
---------------------------------------------------------------------------

local T, Screens = W.Theme, W.Mod("UI.Driver.Screens")
local PAD, INNER = Screens.PAD, Screens.INNER
local ROW, MOST, TALL = 46, 10, 56
local SURE = { [24] = 900, [168] = 1800 } -- an hour of the day heard for less than this is never called the busiest

local function span(secs)
	local m = floor(secs / 60)
	if m < 60 then return ("%d min"):format(m) end
	return m % 60 == 0 and ("%d h"):format(m / 60) or ("%d h %d min"):format(floor(m / 60), m % 60)
end
local function rate(r) return r < 0.1 and "under 0.1" or r < 9.95 and ("%.1f"):format(r) or ("%d"):format(floor(r + 0.5)) end
local function coins(copper) -- (an estimate: whole gold from ten up, else tens of silver)
	local step = copper >= 100000 and 10000 or 1000
	return W.Money(max(step, floor(copper / step + 0.5) * step))
end
local function facts(e)
	local others = floor(e.others * 10 + 0.5) / 10
	return ("%s customers an hour, %s, %s each"):format(rate(e.rate), others == 0 and "nobody else sells" or (others == 1 and "%s other sells" or "%s others sell"):format(others), W.Money(floor(e.price / 100 + 0.5) * 100))
end
function L.BestNow()
	local e, secs = Tr.Now()
	if not e then
		return "Best place to stand: too early to say", secs < Tr.ENOUGH and ("Heard for %s so far, at least an hour is needed."):format(span(secs)) or "Too few customers heard yet."
	end
	return ("Best now: %s, about %s an hour"):format(W.PlaceLabel(e.place), coins(e.gold)), facts(e), e.place
end
local function clock(h) return ("%d:00 to %d:00"):format(h, h + 1) end

local kept = {}
local function read(hours, only)
	local tag, t = hours .. (only or ""), GetTime()
	local k = kept[tag]
	if not k or k.rev ~= Tr.rev or t - k.at > 30 then
		k = { rev = Tr.rev, at = t, out = Tr.Read(hours, only) }
		kept[tag] = k
	end
	return k.out
end

function L.TrafficPage(c, redraw)
	local f = CreateFrame("Frame", nil, c)
	f:SetWidth(INNER)
	f:Hide()
	local function words(kind, colour, align, weight) return L.Text(f, kind, colour, align, weight) end
	f.when = words("body", "white", "LEFT", "medium")
	f.when:SetPoint("TOPLEFT", f, "TOPLEFT", 4, 0)
	f.when:SetPoint("RIGHT", f, "RIGHT", -4, 0)
	f.what = words("sub", "muted")
	f.what:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -22)
	f.what:SetPoint("RIGHT", f, "RIGHT", -4, 0)
	f.bars = {}
	local w = floor((INNER - 8) / 24)
	for h = 0, 23 do
		local b = CreateFrame("Frame", nil, f)
		b:SetSize(w, TALL)
		b:SetPoint("TOPLEFT", f, "TOPLEFT", 4 + h * w, -46)
		b.line = T.Line(b, "muted", 1, "BORDER")
		b.fill = T.Line(b, "accent", 1, "ARTWORK")
		for _, t in ipairs({ b.line, b.fill }) do
			t:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
			t:SetWidth(w - 2)
			t:SetHeight(2)
		end
		b:EnableMouse(true)
		T.Tip(b, clock(h), function() return b.said or "" end)
		f.bars[h] = b
	end
	f.axis = {}
	for i, h in ipairs({ 0, 6, 12, 18 }) do
		f.axis[i] = words("sub", "off")
		f.axis[i]:SetPoint("TOPLEFT", f, "TOPLEFT", 4 + h * w, -(46 + TALL + 4))
		f.axis[i]:SetText(("%d:00"):format(h))
	end
	f.sort = T.Segmented(f, { { value = "gold", label = "Best paid", tip = "What one crew could earn in an hour: the customers shared evenly with the others who sell there, times the price." },
		{ value = "rate", label = "Most customers", tip = "Customers an hour, for everybody who sells there together." } },
		W.db.bylundBy == "rate" and "rate" or "gold", function(v) W.db.bylundBy = v W.Safe("traffic", redraw) end, INNER, 30)
	f.sort:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -134)
	f.rows = {}
	f.foot = Screens.para(f, "sub", "muted", INNER - 8)

	local function row(i)
		local r = f.rows[i]
		if r then return r end
		r = CreateFrame("Button", nil, f)
		r:SetSize(INNER, ROW)
		r.sub = L.Text(r, "sub", "muted")
		r.sub:SetPoint("TOPLEFT", r, "TOPLEFT", 4, -26)
		r.sub:SetPoint("RIGHT", r, "RIGHT", -4, 0)
		r:RegisterForClicks("LeftButtonUp")
		r.rate = L.Text(r, "body", "white", "RIGHT", "medium")
		r.rate:SetPoint("TOPRIGHT", r, "TOPRIGHT", -4, -6)
		r.place = L.Text(r, "body", "white", "LEFT", "medium")
		r.place:SetPoint("TOPLEFT", r, "TOPLEFT", 4, -6)
		r.place:SetPoint("RIGHT", r.rate, "LEFT", -8, 0)
		r.back = T.Line(r, "hover", 1, "BORDER")
		r.bar = T.Line(r, "accent", 1, "ARTWORK")
		for _, t in ipairs({ r.back, r.bar }) do
			t:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 4, 10)
			t:SetWidth(INNER - 8)
			t:SetHeight(3)
		end
		r:SetScript("OnClick", function(self)
			f.only = f.only ~= self.what and self.what or nil
			W.Safe("traffic", redraw)
		end)
		T.Tip(r, function() return W.PlaceLabel(r.what) end, function() return r.said or "" end)
		f.rows[i] = r
		return r
	end

	-- draws it from y down and says where it ends
	function f.Draw(hours, y)
		local all = read(hours)
		if f.only then
			local still = false
			for _, e in ipairs(all.places) do if e.place == f.only then still = true end end
			if not still then f.only = nil end
		end
		local one = f.only and read(hours, f.only) or all
		local top, best, sure, sum = 0, nil, 0, 0
		for h = 0, 23 do
			local k = one.clock[h]
			if k.rate then
				top = max(top, k.rate)
				if k.secs >= SURE[hours] then
					sure, sum = sure + 1, sum + k.rate
					if k.n > 0 and (not best or k.rate > one.clock[best].rate) then best = h end
				end
			end
		end
		local even = best and sure >= 3 and one.clock[best].rate < 1.1 * sum / sure
		if sure < 3 or even then best = nil end -- (one hour alone is not the busiest of anything)
		f.when:SetText(even and "About the same at every hour heard" or best and ("Busiest %s"):format(clock(best)) or "Too early to say when it is busiest")
		f.what:SetText((f.only and W.PlaceLabel(f.only) or "All places") .. ", customers by hour of the day")
		for h = 0, 23 do
			local k, b = one.clock[h], f.bars[h]
			local shown = k.rate and top > 0 and k.n > 0
			b.fill:SetShown(shown or false)
			if shown then b.fill:SetHeight(max(3, floor(k.rate / top * TALL + 0.5))) end
			b.fill:SetAlpha(h == best and 1 or 0.55)
			b.line:SetAlpha(k.secs > 0 and 0.6 or 0.12)
			b.said = k.secs <= 0 and "Not heard: you were not playing then." or ("About %s an hour. Heard for %s."):format(rate(k.rate), span(k.secs))
		end
		local gold = W.db.bylundBy ~= "rate"
		local list, high = {}, 0
		for i, e in ipairs(all.places) do if e.gold or not gold then list[#list + 1] = e end end
		if gold then table.sort(list, function(x, y)
			if x.gold ~= y.gold then return x.gold > y.gold end
			return x.place < y.place
		end) end
		local n, tall = min(#list, MOST), gold and ROW + 18 or ROW
		if n > 0 then high = gold and list[1].gold or list[1].rate end
		for i = 1, n do
			local e, r = list[i], row(i)
			r:SetHeight(tall)
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -(172 + (i - 1) * tall))
			r.sub:SetText(gold and facts(e) or "")
			r.what = e.place
			r.place:SetText(("%d. %s"):format(i, W.PlaceLabel(e.place)))
			r.place:SetTextColor(T.RGB(f.only == e.place and "accent" or "white"))
			r.rate:SetText(gold and coins(e.gold) .. " an hour" or rate(e.rate) .. " an hour")
			r.rate:SetTextColor(T.RGB(gold and "gold" or "white"))
			r.bar:SetWidth(max(2, (INNER - 8) * (gold and e.gold or e.rate) / max(high, 0.001)))
			r.said = ("%d customer%s counted. Click to see only this place in the chart."):format(e.n, e.n == 1 and "" or "s")
			r:Show()
		end
		for i = n + 1, #f.rows do f.rows[i]:Hide() end
		f.sort:SetShown(#all.places > 0)
		local h = n > 0 and 172 + n * tall + 6 or #all.places > 0 and 178 or 136
		f.foot:SetText((#all.places == 0 and "No customers heard yet. " or n == 0 and "Who sells where has not been heard for long enough yet. " or "") .. ("Counted for %s of play. An estimate: only what Warlocks and customers with this addon or Wuber say is heard."):format(span(all.secs))
			.. (n > 0 and gold and " Gold is for a whole crew, before you share it." or ""))
		f.foot:ClearAllPoints()
		f.foot:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -h)
		h = h + max(32, f.foot.paraH or 32) + 10
		f:SetHeight(h)
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", c, "TOPLEFT", PAD, -y)
		f:Show()
		return y + h
	end
	return f
end
