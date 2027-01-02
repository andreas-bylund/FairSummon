if select(2, ...).bylundOff then return end -- After Core.Base: this addon starts quiet. Everything here can be switched on again in the settings.
local _, W = ...

local QUIET = {
	fx = "off", reduceMotion = true, plates = false, mapPins = false,
	birdTip = false, flightOffers = false, flightMapCard = false, nextStop = false, suggestions = false,
	tipsOn = false, weeklyRecap = false, newsCard = false, midFlight = false, mageTip = false, eatsOffers = false,
	glowOthers = false, ballerOthers = false, xmasHat = false, bylundSound = true, bylundListen = true,
}
for k, v in pairs(QUIET) do W.DEFAULTS[k] = v end

-- Settings of parts that are not in this addon: their rows are left out, and they stay off.
local GONE = {
	fx = "off", reduceMotion = true, plates = false, emblems = false, xmasHat = false, glowOthers = false, ballerOthers = false,
	tipsOn = false, weeklyRecap = false, newsCard = false, suggestions = false, flightMapCard = false, favOnline = false,
	heardSellers = false, acceptSeller = false, thankSellers = false, clickersBoard = false, streamMark = false, advertOnline = false,
}
W.BylundDrop = { tips = true, flightOffers = true, showDriverNotes = true, listButtons = true, ballerShades = true, myEmblem = true, showEnglish = true, ["drive.adEvery"] = true }
for k in pairs(GONE) do W.BylundDrop[k] = true end

-- The list is kept ready while the window is closed: the player stays in the hidden channel and only listens (Net.ChannelSlots, Mod.role:
-- as Wuber does for a player who waits for a driver to a place). Nothing is asked or sent for it.
-- The game refuses some of the channel names. Then the next ones are tried for LOOK seconds, and one that lets the player in is kept; with
-- none found it rests for REST seconds. A refused name takes a place in the player's channel list until they log out, so after MOST of them
-- nothing more is tried. (Wuber's own quiet listeners give up for the whole session at the first refusal.)
local LOOK, REST, MOST = 90, 900, 4
local lookFrom
function W.BylundListens(refused, held)
	if W.db == nil or W.db.bylundListen == false then return false end
	local no = refused and refused() or 0
	if no == 0 then lookFrom = nil return true end
	local t = GetTime()
	if held() then lookFrom = t return true end
	if no >= MOST then return false end
	if not lookFrom or t - lookFrom >= LOOK + REST then lookFrom = t end
	return t - lookFrom < LOOK
end
-- Who has said nothing for this long is not shown: an open driver is heard every few minutes, at most five and a half in the tests.
W.BYLUND_FRESH = 360
function W.BylundStale(d)
	local heard = type(d) == "table" and tonumber(d.heard)
	if not heard or GetTime() - heard <= W.BYLUND_FRESH then return false end
	local r = W.ride
	return not (type(r) == "table" and r.driverKey ~= nil and r.driverKey == d.key)
end

local init = W.InitDB
-- This addon was called Bylund Summons before. What was saved under that name is taken over once, when nothing is saved under the
-- new one yet (the old folder is then only a TOC that names its saved data).
local function takeOver()
	local new, old = "FairSummonDB", "BylundSummonsDB"
	if new == old or type(rawget(_G, new)) == "table" or type(rawget(_G, old)) ~= "table" then return end
	local function copy(v)
		if type(v) ~= "table" then return v end
		local o = {}
		for k, x in pairs(v) do o[k] = copy(x) end
		return o
	end
	_G[new] = copy(_G[old])
end
function W.InitDB()
	takeOver()
	local db = init()
	if type(db) ~= "table" then return db end
	if db.bylund ~= 1 then
		db.bylund = 1
		for k, v in pairs(QUIET) do db[k] = v end
		db.heardSellers = false -- (the list of sellers without Wuber is not in this addon: no reading of public chat for it)
	end
	for k, v in pairs(GONE) do db[k] = v end
	db.simpleNote = nil
	db.coach, db.holdTip = false, true
	return db
end

-- The player's favourite places: names as in W.PLACES, saved for the whole account.
local Fav = {}
W.BylundFav = Fav
local function name(dest)
	local p = W.Str(dest) and W.ExactPlace(dest)
	return p and p.name or W.Str(dest)
end
Fav.Name = name
function Fav.All() return W.db and W.db.bylundPlaces or {} end
function Fav.Has(dest) return Fav.All()[name(dest) or ""] == true end
function Fav.Toggle(dest)
	local n = name(dest)
	if not (n and W.db) then return end
	W.db.bylundPlaces = W.db.bylundPlaces or {}
	W.db.bylundPlaces[n] = not W.db.bylundPlaces[n] or nil
	W.Fire("SETTINGS", "bylundPlaces")
end

-- Keys the player chose for Bylund Summons in the game's Key Bindings: its folder still names them (Bindings.xml), under Wuber's
-- names. They are moved to this addon's own names. Never without that folder: then the keys are Wuber's.
local MOVE = { { "WUBER" .. "_TOGGLE", "FAIRSUMMON_TOGGLE", "opens FairSummon" }, { "CLICK Wuber" .. "DriveButton:LeftButton", "CLICK FairSummonDriveButton:LeftButton", "presses the big button" } }
local loaded = type(C_AddOns) == "table" and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
if "FairSummon" ~= "BylundSummons" and type(loaded) == "function" and loaded("BylundSummons") then
	local f = CreateFrame("Frame")
	f:RegisterEvent("PLAYER_ENTERING_WORLD")
	f:SetScript("OnEvent", function()
		f:UnregisterAllEvents()
		W.AfterCombat(function()
			if not (GetBindingKey and SetBinding and SaveBindings and GetCurrentBindingSet) then return end
			local moved = false
			for _, m in ipairs(MOVE) do
				for _, key in ipairs({ GetBindingKey(m[1]) }) do
					if SetBinding(key, m[2]) then
						moved = true
						W.Print("Your key " .. key .. " now " .. m[3] .. ".")
					end
				end
			end
			if moved then SaveBindings(GetCurrentBindingSet()) end
		end)
	end)
end
