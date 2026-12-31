if select(2, ...).bylundOff then return end -- After the theme files: one flat look. No choice of themes, no gradients, no round corners.
local _, W = ...
local T = W.Theme

local function c(hex, a)
	return { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, a or 1 }
end
T.THEMES.plain = {
	id = "plain", name = "Plain", desc = "", isLight = false,
	c = {
		black = c("161718"), nightTop = c("161718"), panel = c("1C1E1F"), card = c("1C1E1F"),
		hover = c("26282A"), line = c("34373A"), raised = c("2B2E30"), well = c("0E0F10"),
		white = c("ECECEC"), ink = c("08261D"), muted = c("B4B7BA"),
		accent = c("2FD3A6"), glow = c("2FD3A6"), magenta = c("2FD3A6"), teal = c("5FDCB8"),
		gold = c("F0C65A"), goldLight = c("F5D683"), goldPress = c("D9AE42"), goldDeep = c("A98A3C"), amber = c("F0A35A"),
		off = c("A3A7AB"), offText = c("A3A7AB"), red = c("FF7A7A"), shadow = c("000000", 0.5),
	},
}
T.THEME_ORDER = { "plain" }
function T.ThemeId() return "plain" end
T.ApplyTheme("plain", true)

-- the main button is green: gold is for prices only
T.PILL_STYLES.primary = T.PILL_STYLES.violet
-- the line under the trade window: a dark panel, no button (List.lua, L.Strip)
T.PILL_STYLES.strip = { bg = "black", hover = "black", press = "black", text = "white" }
-- nearly square corners, buttons too
T.CORNER.radius, T.CORNER.small, T.CORNER.round, T.CORNER.window = 2, 4, 0, 2
local nine = T.NineSlice
function T.NineSlice(frame, name, px, ...)
	if name == "rounded" then px = math.min(tonumber(px) or 2, 4) end
	return nine(frame, name, px, ...)
end
-- one step smaller for the largest words
T.SIZE.display, T.SIZE.hero = 22, 28
-- the round buttons (back, close) are bare: the picture, and a grey ground under the pointer
local round = T.RoundButton
function T.RoundButton(parent, glyph, size, colour)
	local b = round(parent, glyph, size, colour == "card" and "black" or colour)
	b.glyph:SetSize(14, 14)
	b.glyph:SetVertexColor(T.RGB("muted"))
	return b
end
-- no glow round things
T.StateGlow = function() return T.NoGlow() end
-- the minimap button carries this addon's own icon
local setIcon = T.SetIcon
function T.SetIcon(tex, name, ...) return setIcon(tex, name == "minimap" and "karta" or name, ...) end

-- windows and pages open and close at once: no zoom, no fade
local A = T.Animate
local function show(frame)
	if not frame then return end
	A.Stop(frame)
	frame:SetAlpha(1)
	frame:Show()
end
A.ZoomIn, A.FadeIn = show, show
function A.ZoomOut(frame, _, _, _, _, onDone)
	if not frame then return end
	A.Stop(frame)
	frame:Hide()
	frame:SetAlpha(1)
	if onDone then W.Safe("animate done", onDone, frame) end
end

-- Wuber 3.0.0 has sound files of its own, which are not in this addon: the game's sounds stand in for them, as Wuber names them.
for k, v in pairs(W.SOUND) do
	if type(v) == "string" then W.SOUND[k] = (W.SOUND_ELSE[k] or {})[1] or 856 end
end
