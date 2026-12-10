-- Appearance: themes and the minimap button's setting and placement.
-- UI files aren't normally loaded in tests; this one loads the two whose logic can run without frames.

local dir = ADDON_FILES[1]:gsub("Core/Init%.lua$", "")
ADDON_FILES[#ADDON_FILES + 1] = dir .. "UI/Widgets.lua"
ADDON_FILES[#ADDON_FILES + 1] = dir .. "UI/MinimapButton.lua"
StaticPopupDialogs = {}

local ns = LoadAddon()
local TLN, W, MB = ns.TLN, ns.W, ns.MinimapButton

-- New players get the guild's own look and the minimap button
Boot({})
RunTimers()
check(TLN_DB.settings.theme == "nelson" and TLN_DB.settings.minimap == true, "defaults: guild theme, minimap button on")
check(W.theme == "nelson" and TLN.TECH == "|cff32a0b1", "guild theme uses tech blue")
local tech, dark = W.TECH, W.DARK
check(math.abs(tech[1] - 50 / 255) < 1e-6 and math.abs(dark[1] - 29 / 255) < 1e-6, "guild colours")

-- The game's look, chosen before the window is built
W.ApplyTheme("game")
check(W.theme == "game" and W.GameLook(), "game theme applied")
check(W.TECH == tech and tech[1] == 1 and math.abs(tech[2] - 0.82) < 1e-6, "accent is gold, changed in place")
check(TLN.TECH == "|cffffd100" and TLN.TAG:find("|cffffd100", 1, true), "chat colour follows the theme")
W.ApplyTheme("nonsense")
check(W.theme == "nelson" and TLN.TECH == "|cff32a0b1", "an unknown theme falls back to the guild's")

-- A saved choice is applied when the addon loads
ns = LoadAddon()
TLN, W, MB = ns.TLN, ns.W, ns.MinimapButton
Boot({ settings = { theme = "game", minimap = false } })
RunTimers()
check(W.theme == "game" and TLN_DB.settings.minimap == false, "saved theme and minimap choice are kept")

-- Switching while playing saves the choice and applies it straight away
W.SwitchTheme("nelson")
check(TLN_DB.settings.theme == "nelson" and W.theme == "nelson" and TLN.TECH == "|cff32a0b1", "switching applies at once")
RunTimers() -- the rebuild is skipped when the window hasn't been built (and isn't loaded in tests)
ClearPrints()
SlashCmdList.THELORDNELSON("theme")
check(W.theme == "game" and TLN_DB.settings.theme == "game" and Printed("Theme: Game default"), "/tln theme swaps themes")
SlashCmdList.THELORDNELSON("theme guild")
check(W.theme == "nelson" and Printed("Theme: The Lord Nelson"), "/tln theme guild picks the guild's look")
SlashCmdList.THELORDNELSON("theme purple")
check(W.theme == "nelson" and Printed("Usage: /tln theme"), "an unknown theme name explains the choices")
RunTimers()

-- /tln minimap toggles the setting
ClearPrints()
SlashCmdList.THELORDNELSON("minimap")
check(TLN_DB.settings.minimap == true and Printed("Minimap button shown"), "/tln minimap shows it")
SlashCmdList.THELORDNELSON("minimap")
check(TLN_DB.settings.minimap == false and Printed("Minimap button hidden"), "and hides it again")

-- Placement round the minimap's edge
local x, y = MB.Offset(0, 80)
check(math.abs(x - 80) < 1e-6 and math.abs(y) < 1e-6, "0 degrees is the right-hand edge")
x, y = MB.Offset(90, 80)
check(math.abs(x) < 1e-6 and math.abs(y - 80) < 1e-6, "90 degrees is the top")
check(math.abs(MB.AngleTo(-10, 0) - 180) < 1e-6 and math.abs(MB.AngleTo(0, -10) - 270) < 1e-6,
  "dragging works out the angle, always 0 to 360")
x, y = MB.Offset(MB.AngleTo(3, 4), 5)
check(math.abs(x - 3) < 1e-6 and math.abs(y - 4) < 1e-6, "angle and position agree")
