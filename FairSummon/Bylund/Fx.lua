if select(2, ...).bylundOff then return end -- After FX.Moments: no pictures over the screen, no moving effects and no sounds of theirs.
local _, W = ...
local FX = W.FX
local function none() end
function FX.Mode() return "off" end
for _, n in ipairs({ "Fullscreen", "Play", "PlayThanks", "PlayBeam", "OnVig", "OnBaller", "OnGlow" }) do FX[n] = none end
FX.Flipbook = none -- (no wisps, no hourglass)
