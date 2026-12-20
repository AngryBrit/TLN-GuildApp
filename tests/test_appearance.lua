-- Appearance: themes and the minimap button's setting and placement.
-- UI files aren't normally loaded in tests; this one loads the two whose logic can run without frames.

local dir = ADDON_FILES[1]:gsub("Core/Init%.lua$", "")
ADDON_FILES[#ADDON_FILES + 1] = dir .. "UI/Widgets.lua"
ADDON_FILES[#ADDON_FILES + 1] = dir .. "UI/MinimapButton.lua"
StaticPopupDialogs = {}

local ns = LoadAddon()
local TLN, W, MB = ns.TLN, ns.W, ns.MinimapButton

-- New players get the game's own look and the minimap button
Boot({})
RunTimers()
check(TLN_DB.settings.theme == "game" and TLN_DB.settings.minimap == true, "defaults: the game's look, minimap button on")
check(W.theme == "game" and W.GameLook() and TLN.TECH == "|cffffd100", "the game's look uses its gold")
local tech, dark = W.TECH, W.DARK
check(tech[1] == 1 and math.abs(tech[2] - 0.82) < 1e-6, "gold accent")
check(W.THEMES[1] == "game", "and it's first in the list")

-- The guild's look, chosen before the window is built
W.ApplyTheme("nelson")
check(W.theme == "nelson" and not W.GameLook(), "guild theme applied")
check(W.TECH == tech and math.abs(tech[1] - 50 / 255) < 1e-6 and math.abs(dark[1] - 29 / 255) < 1e-6,
  "guild colours, changed in place")
check(TLN.TECH == "|cff32a0b1" and TLN.TAG:find("|cff32a0b1", 1, true), "chat colour follows the theme")
W.ApplyTheme("nonsense")
check(W.theme == "game" and TLN.TECH == "|cffffd100", "an unknown theme falls back to the game's look")

-- A saved choice is applied when the addon loads
ns = LoadAddon()
TLN, W, MB = ns.TLN, ns.W, ns.MinimapButton
Boot({ settings = { theme = "nelson", minimap = false } })
RunTimers()
check(W.theme == "nelson" and TLN.TECH == "|cff32a0b1" and TLN_DB.settings.minimap == false,
  "saved theme and minimap choice are kept")

-- Switching while playing saves the choice and applies it straight away
W.SwitchTheme("game")
check(TLN_DB.settings.theme == "game" and W.theme == "game" and TLN.TECH == "|cffffd100", "switching applies at once")
RunTimers() -- the rebuild is skipped when the window hasn't been built (and isn't loaded in tests)
ClearPrints()
SlashCmdList.THELORDNELSON("theme")
check(W.theme == "nelson" and TLN_DB.settings.theme == "nelson" and Printed("Theme: The Lord Nelson"), "/tln theme swaps themes")
ClearPrints()
SlashCmdList.THELORDNELSON("theme blizzard")
check(W.theme == "game" and Printed("Theme: Blizzard UI"), "/tln theme blizzard picks the game's look")
ClearPrints()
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

-- The EllesmereUI theme isn't offered without EllesmereUI
ClearPrints()
SlashCmdList.THELORDNELSON("theme ellesmere")
check(W.theme == "nelson" and Printed("needs EllesmereUI running"), "without EllesmereUI, its theme explains what it needs")
local offered = false
for _, k in ipairs(W.THEMES) do if k == "ellesmere" then offered = true end end
check(not offered and not W.HasTheme("ellesmere") and W.Skin() == nil, "and isn't in the list")

-- With EllesmereUI: it loads first and hands over its skinning when the player logs in
local registered
EllesmereUI = { RegisterSkin = function(name, fn) registered = { name = name, fn = fn } end }
ns = LoadAddon()
TLN, W = ns.TLN, ns.W
local rebuilds = 0
ns.UI = { Rebuild = function() rebuilds = rebuilds + 1 end }
check(registered and registered.name == "TheLordNelson", "registers with EllesmereUI's skinning API")
Boot({ settings = { theme = "ellesmere" } })
RunTimers()
check(W.theme == "game" and TLN_DB.settings.theme == "ellesmere",
  "a saved EllesmereUI choice waits for EllesmereUI, in the game's look, without being forgotten")

local accent, looks, skinned = { 0.9, 0.2, 0.4 }, nil, {}
local S = {
  GetAccentColor = function() return accent[1], accent[2], accent[3] end,
  GetPanelColor = function() return 0.08, 0.08, 0.08, 0.92 end,
  GetFont = function() return "Fonts\\Ellesmere.ttf", "OUTLINE" end,
  OnLooksChanged = function(fn) looks = fn end,
  Button = function(b) skinned[#skinned + 1] = b end,
}
registered.fn(S)
RunTimers()
offered = false
for _, k in ipairs(W.THEMES) do if k == "ellesmere" then offered = true end end
check(offered and W.theme == "ellesmere" and W.Skin() == S, "once it hands over, the saved choice applies")
check(W.TECH[1] == 0.9 and W.DARK[1] == 0.08 and TLN.TECH == "|cffe63366", "colours come from EllesmereUI")
check(W.FONT == "Fonts\\Ellesmere.ttf" and W.FONT_FLAGS == "OUTLINE", "and its font")
check(rebuilds == 1, "the window is rebuilt to match")
W.SkinFrame("Button", "a button")
check(skinned[1] == "a button", "frames are passed to EllesmereUI's skinning")

-- Changing EllesmereUI's accent colour follows along, rebuilding once however many changes come
accent = { 0.1, 0.5, 0.9 }
looks() looks() looks()
RunTimers()
check(W.TECH[1] == 0.1 and rebuilds == 2, "EllesmereUI colour changes are followed, in one rebuild")

-- Other themes still work, and the font goes back to the game's
W.SwitchTheme("nelson")
check(W.theme == "nelson" and W.Skin() == nil and W.FONT ~= "Fonts\\Ellesmere.ttf" and W.FONT_FLAGS == "",
  "switching away restores the guild's look and the game's font")
looks()
RunTimers()
check(W.theme == "nelson" and rebuilds == 3, "and EllesmereUI changes no longer touch it")
ClearPrints()
SlashCmdList.THELORDNELSON("theme ellesmere")
check(W.theme == "ellesmere" and TLN_DB.settings.theme == "ellesmere" and Printed("Theme: EllesmereUI"),
  "/tln theme ellesmere picks it")
SlashCmdList.THELORDNELSON("theme")
check(W.theme == "nelson", "/tln theme on its own goes back to the guild's look")
RunTimers()
EllesmereUI = nil

-- The calendar: six weeks from the Monday of the week of the 1st
local days = W.MonthDays(2026, 12) -- 1 December 2026 is a Tuesday
check(#days == 42, "a calendar shows six weeks")
check(days[1][1] == 2026 and days[1][2] == 11 and days[1][3] == 30, "it starts on the Monday before the 1st")
check(days[2][2] == 12 and days[2][3] == 1, "with the 1st on its weekday")
check(days[42][1] == 2027 and days[42][2] == 1 and days[42][3] == 10, "and runs into the next year")
days = W.MonthDays(2027, 2) -- 1 February 2027 is a Monday
check(days[1][2] == 2 and days[1][3] == 1 and days[29][2] == 3 and days[29][3] == 1, "a month starting on a Monday starts the grid")

-- Picking a day keeps the time of day, even across a clock change (UK clocks go back on 25 October 2026)
local at = time({ year = 2026, month = 10, day = 20, hour = 20, min = 30 })
local moved = date("*t", W.OnDay(at, 2026, 11, 3))
check(moved.year == 2026 and moved.month == 11 and moved.day == 3 and moved.hour == 20 and moved.min == 30,
  "a picked day keeps the start time")
moved = date("*t", W.OnDay(at, 2027, 1, 31))
check(moved.month == 1 and moved.day == 31 and moved.hour == 20, "into another year too")