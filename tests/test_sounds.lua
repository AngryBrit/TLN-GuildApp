-- Alert sounds: a choice of the game's sounds for each kind of alert.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN = ns.TLN
local s = TLN_DB.settings
local function Played() local id = PLAYED[#PLAYED]; for i = #PLAYED, 1, -1 do PLAYED[i] = nil end return id end

-- Choices
local choices = TLN.SoundChoices()
check(choices[1] == "raidwarning" and choices[#choices] == "none", "choices start with raid warning and end with no sound")
local has = {}
for _, k in ipairs(choices) do has[k] = true end
check(has.alarm and has.whisper and not has.ping, "sounds this client doesn't have aren't offered")
check(s.soundWarning == "raidwarning" and s.soundReminder == "raidwarning" and s.soundGroup == "readycheck",
  "defaults keep the sounds the addon has always used")

-- Each kind plays its own choice
Played()
check(TLN.PlayAlertSound("warning") and Played() == SOUNDKIT.RAID_WARNING, "blacklist warning plays its sound")
s.soundReminder = "alarm"
TLN.Notify("Molten Core starts in 15 minutes.", "Molten Core starts soon", "reminder")
check(Played() == SOUNDKIT.ALARM_CLOCK_WARNING_3, "a reminder plays the sound chosen for reminders")
s.soundWarning = "bossemote"
TLN.Notify("Gankmaster is nearby.", "Blacklist: Gankmaster")
check(Played() == SOUNDKIT.UI_RAID_BOSS_WHISPER_WARNING, "an alert without a kind is a blacklist warning")
s.soundGroup = "whisper"
check(TLN.PlayAlertSound("group") and Played() == SOUNDKIT.TELL_MESSAGE, "group requests play their own sound")

-- Turning sounds off
s.soundGroup = "none"
check(not TLN.PlayAlertSound("group") and Played() == nil, "no sound for a kind set to none")
s.sound = false
check(not TLN.PlayAlertSound("warning") and Played() == nil, "the main switch turns every sound off")
check(TLN.PlaySoundChoice("alarm") and Played() == SOUNDKIT.ALARM_CLOCK_WARNING_3, "trying a sound works even with sounds off")
s.sound = true

-- A choice this client can't play falls back to that kind's default
s.soundWarning = "ping"
check(TLN.PlayAlertSound("warning") and Played() == SOUNDKIT.RAID_WARNING, "a missing sound falls back to the default")
s.soundWarning = "nonsense"
check(TLN.PlayAlertSound("warning") and Played() == SOUNDKIT.RAID_WARNING, "an unknown choice falls back to the default")
check(not TLN.PlayAlertSound("unknownkind"), "an unknown kind of alert plays nothing")
