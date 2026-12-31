if select(2, ...).bylundOff then return end -- Module: Net.Update
-- Purpose: reads and compares version numbers, and says Happy Christmas once a year.

local _, W = ...
local Mod = W.Module("Net.Update", {})

local U = {
	KEEP = 86400,  -- a player's report counts for 24 h
	MAX = 50,      -- at most 50 players remembered (a new one pushes out the oldest report)
	NEED = 2,      -- different players needed (the founder alone is enough) ...
	SHARE = 1 / 3, -- ... and this share of those who said a newer version than ours
	FIRST = 20,    -- seconds after login before a saved notice may show
	SOON = 5,      -- seconds after a newer version is first trusted
	FORGET = 14 * 86400, -- a saved version nobody repeated for 14 days is dropped (a forged one dies out)
	DAY = 86400,   -- the line comes at most once in this long, on all of the account's characters
	RETRY = 15,    -- while in combat, on a ride or summoning: look again this often
	AHEAD = 1,     -- a version is believed up to this many above ours in its first number
	URL = "curseforge.com/wow/addons/wuber",
}
Mod.U = U
W.UPDATE_URL = U.URL

-- "2.3.1" -> "2.3.1", 20301. Only three parts of digits, each 0..99 ("2.10.0" > "2.9.0");
-- anything else (letters, two or four parts, "100.0.0", spaces) -> nil.
local function parse(v)
	v = W.Str(v)
	if type(v) ~= "string" or #v > 8 then return nil end
	local a, b, c = v:match("^(%d%d?)%.(%d%d?)%.(%d%d?)$")
	if not a then return nil end
	a, b, c = tonumber(a), tonumber(b), tonumber(c)
	return a .. "." .. b .. "." .. c, a * 10000 + b * 100 + c
end

function W.ParseVersion(v) return parse(v) end

-- Parse "a.b.c" or "a.b.c-pre" (each numeric part 0..99) for W.CompareVersions.
local function parseCompare(v)
	v = W.Str(v)
	if type(v) ~= "string" or #v > 32 then return nil end
	local a, b, c, pre = v:match("^(%d%d?)%.(%d%d?)%.(%d%d?)%-(%a[%w%.]*)$")
	if not a then
		a, b, c = v:match("^(%d%d?)%.(%d%d?)%.(%d%d?)$")
	elseif pre:find("..", 1, true) or pre:sub(-1) == "." then
		return nil
	end
	if not a then return nil end
	return tonumber(a) * 10000 + tonumber(b) * 100 + tonumber(c), pre
end

local function splitChunks(s)
	local out = {}
	local i, len = 1, #s
	while i <= len do
		local j = s:find("%d", i)
		if j == i then
			local _, e = s:find("^%d+", i)
			out[#out + 1] = tonumber(s:sub(i, e))
			i = e + 1
		else
			local e = j and (j - 1) or len
			out[#out + 1] = s:sub(i, e)
			i = e + 1
		end
	end
	return out
end

local function comparePre(pa, pb)
	if pa == pb then return 0 end
	if pa == nil then return 1 end
	if pb == nil then return -1 end
	local aParts, bParts = {}, {}
	for part in (pa .. "."):gmatch("([^.]*)%.") do aParts[#aParts + 1] = part end
	for part in (pb .. "."):gmatch("([^.]*)%.") do bParts[#bParts + 1] = part end
	for i = 1, math.max(#aParts, #bParts) do
		local sa, sb = aParts[i], bParts[i]
		if sa == nil then return -1 end
		if sb == nil then return 1 end
		local ca, cb = splitChunks(sa), splitChunks(sb)
		for j = 1, math.max(#ca, #cb) do
			local xa, xb = ca[j], cb[j]
			if xa == nil then return -1 end
			if xb == nil then return 1 end
			if type(xa) == type(xb) then
				if xa ~= xb then return xa > xb and 1 or -1 end
			else
				return type(xa) == "string" and 1 or -1
			end
		end
	end
	return 0
end

-- -1, 0 or 1 (a older, the same, newer than b); nil when either isn't a version.
-- Handles optional prerelease suffixes ("2.9.10" > "2.9.10-rc10" > "2.9.10-rc2" > "2.9.10-rc1" > "2.9.9").
function W.CompareVersions(a, b)
	local x, pa = parseCompare(a)
	local y, pb = parseCompare(b)
	if not (x and y) then return nil end
	if x ~= y then return x > y and 1 or -1 end
	return comparePre(pa, pb)
end

-- (Bylund) What others' versions say about a newer Wuber is not used, saved or told.
function W.HeardVersion() return false end
function W.NewerVersion() return nil end
W.OnLogin(function()
	if type(W.db) == "table" then W.db.newer, W.db.updateNotes, W.db.directory = nil, nil, nil end
	W.After(8, function() W.Safe("christmas", Mod.Christmas) end)
end)

-- (2.9.10) one line in the player's own chat window on 24 or 25 December, once a year: no card, no sound, nothing is sent
function Mod.Christmas()
	local d, ok, t = W.db, pcall(GetServerTime) -- (the clock W.IsXmasDay goes by)
	t = ok and W.Num(t)
	if type(d) ~= "table" or not t or not W.IsXmasDay() then return end
	local last = W.Num(d.xmasSaid)
	if last and math.abs(t - last) < 30 * 86400 then return end
	d.xmasSaid = t
	W.Print(W.L["Happy Christmas from Wuber! Thank you for every ride."])
end

