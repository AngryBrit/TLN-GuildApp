-- Quiet hours: no sounds or screen warnings at the chosen times, in combat or in instances.
-- Chat lines still print.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN = ns.TLN
local s = TLN_DB.settings
local function Played() local id = PLAYED[#PLAYED]; for i = #PLAYED, 1, -1 do PLAYED[i] = nil end return id end
local SCREEN = 0
RaidWarningFrame = {}
function RaidNotice_AddMessage() SCREEN = SCREEN + 1 end

-- The hour rule
check(TLN.InQuietHours(23, 23, 8) and TLN.InQuietHours(2, 23, 8) and TLN.InQuietHours(7, 23, 8),
  "quiet hours wrap past midnight")
check(not TLN.InQuietHours(8, 23, 8) and not TLN.InQuietHours(22, 23, 8) and not TLN.InQuietHours(12, 23, 8),
  "outside quiet hours, including the hour they end")
check(TLN.InQuietHours(14, 13, 17) and not TLN.InQuietHours(17, 13, 17), "quiet hours within one day")
check(not TLN.InQuietHours(5, 9, 9), "the same start and end hour means no quiet hours")

-- Off by default
check(s.quietHours == false and s.quietCombat == false and s.quietInstance == false, "quiet hours are off by default")
check(not TLN.Quiet(), "not quiet by default")

-- During quiet hours: the chat line, but no sound or screen warning
local hour = date("*t", GetServerTime()).hour
s.quietHours, s.quietFrom, s.quietTo = true, hour, (hour + 2) % 24
check(TLN.Quiet(), "quiet during the chosen hours")
Played()
ClearPrints()
TLN.Notify("Gankmaster is nearby.", "Blacklist: Gankmaster")
check(Printed("Gankmaster is nearby"), "the chat line still prints in quiet hours")
check(SCREEN == 0 and Played() == nil, "no screen warning or sound in quiet hours")
check(not TLN.PlayAlertSound("group"), "no group sound in quiet hours")
check(TLN.PlaySoundChoice("alarm") and Played() == SOUNDKIT.ALARM_CLOCK_WARNING_3, "trying a sound still works")

s.quietFrom, s.quietTo = (hour + 1) % 24, (hour + 3) % 24
check(not TLN.Quiet(), "not quiet outside the chosen hours")
TLN.Notify("Gankmaster is nearby.", "Blacklist: Gankmaster")
check(SCREEN == 1 and Played() == SOUNDKIT.RAID_WARNING, "screen warning and sound outside quiet hours")
s.quietHours = false

-- In combat
IN_COMBAT = true
check(not TLN.Quiet(), "combat isn't quiet unless ticked")
s.quietCombat = true
check(TLN.Quiet() and not TLN.PlayAlertSound("warning"), "quiet in combat when ticked")
IN_COMBAT = false
check(not TLN.Quiet(), "not quiet once combat ends")

-- In dungeons and raids
ZONE = "Molten Core"
check(not TLN.Quiet(), "an instance isn't quiet unless ticked")
s.quietInstance = true
check(TLN.Quiet(), "quiet in an instance when ticked")
ZONE = nil
check(not TLN.Quiet(), "not quiet outside the instance")
