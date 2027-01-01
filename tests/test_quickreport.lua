-- Quick ways to report a player: the right-click menu, /tln add <offence> and the list of recent players.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, BL = ns.TLN, ns.TLN.Blacklist
local OPENED, SHOWN
ns.UI = { Show = function(...) OPENED = { ... } end }
ns.ShowReport = function(who) SHOWN = who end
UnitClass = function(u) return u == "player" and "Warrior" or "Rogue", "X" end
local myGuild = GetGuildInfo
GetGuildInfo = function(u) if u == "target" then return "Bad Company" end return myGuild(u) end

local function Target(name, player) TARGET = name and { guid = "Player-1", name = name, player = player ~= false } or nil end
local function Pick(which, context, label)
  local root = RightClick(which, context)
  local sub = root and root:Find("Report to blacklist")
  local item = sub and sub:Find(label)
  if item then item.fn() end
  return item ~= nil
end
local function Slash(text) OPENED = nil SlashCmdList.THELORDNELSON(text) end

-- From a unit frame, as an officer
ZONE = "Westfall"
Target("Sneakyloot Fenn")
ClearSent()
ClearPrints()
check(Pick("TARGET", { unit = "target" }, "Ninja looting"), "a player's menu has the offences")
local e = BL.Find("Sneakyloot Fenn")
check(e and e.reasons.ninja and not BL.Find("Sneakyloot"), "picking one reports them by first name and surname")
check(e.class == "Rogue" and e.guild == "Bad Company", "with their class and guild")
check(#e.reports == 1 and e.reports[1].text == "Westfall - no details given" and e.reports[1].r == "ninja", "and where it happened")
check(e.status == "active" and e.severity == "watch", "an officer's goes straight on the list, to watch")
check(Printed("Report on Sneakyloot Fenn saved"), "and it says so")
RunTimers()
local sent
for _, s in ipairs(SentRecords(ns)) do if s.code == "bl" and s.id == "sneakyloot fenn" then sent = s end end
check(sent and sent.channel == "GUILD", "the report's shared with the guild")

-- Twice
ClearPrints()
Pick("TARGET", { unit = "target" }, "Ninja looting")
check(#BL.Find("Sneakyloot Fenn").reports == 1 and Printed("You've just reported"), "a second click doesn't report them again")
Pick("TARGET", { unit = "target" }, "Griefing")
check(#BL.Find("Sneakyloot Fenn").reports == 2, "another offence does")
Advance(1)
check(BL.QuickReport({ name = "Sneakyloot Fenn" }, { ninja = true }, "Took the staff"), "and so does the same one with details")
check(BL.Find("Sneakyloot Fenn").reports[3].text == "Westfall - Took the staff", "which are kept")
Advance(700)
Pick("TARGET", { unit = "target" }, "Ninja looting")
check(#BL.Find("Sneakyloot Fenn").reports == 4, "and so does the same one later on")
BL.SetSeverity("sneakyloot fenn", "kos")
Pick("TARGET", { unit = "target" }, "Scamming")
check(BL.Find("Sneakyloot Fenn").severity == "kos", "a quick report leaves the severity as it was")

-- The small window
Pick("TARGET", { unit = "target" }, "Add details...")
check(SHOWN and SHOWN.name == "Sneakyloot Fenn" and SHOWN.class == "Rogue" and SHOWN.guild == "Bad Company", "Add details opens the window for them")
local r, err = BL.QuickReport(SHOWN, {}, "")
check(not r and err == "Tick at least one offence.", "which needs an offence")
r, err = BL.Submit({ name = "Someone Else", reasons = { ninja = true }, text = "" })
check(not r and err == "Say briefly what happened.", "the full form still needs a note")

-- Names in chat
local GUIDS = { ["Player-7"] = { "Grabby", "Thornwood" } }
function GetPlayerInfoByGUID(guid) local g = GUIDS[guid] if g then return "Mage", "MAGE", "", "", 2, g[1], g[2] end end
C_ChatInfo.GetChatLineSenderGUID = function(line) if line == 42 then return "Player-7" end end
check(Pick("FRIEND", { name = "Grabby Thornwood", lineID = "42" }, "Spam / gold selling"), "a name in chat has it too")
check(BL.Find("Grabby Thornwood").class == "Mage", "and the chat line gives their class")
check(Pick("FRIEND", { name = "Grabby", lineID = "42" }, "Other") and BL.Find("Grabby Thornwood").reasons.other, "a first name alone gets its surname from the line")
check(Pick("FRIEND", { name = "Whispy-Vale" }, "Other") and BL.Find("Whispy Vale"), "a hyphen before the surname is read")
check(Pick("PARTY", { name = "Parted", surname = "Lowe" }, "Other") and BL.Find("Parted Lowe"), "and a surname given separately")

-- Who it isn't shown for
check(not RightClick("FRIEND", { name = "Memberlass Hart" }), "not for a guildie")
check(not RightClick("FRIEND", { name = "Officerguy Steele" }), "nor me")
check(not RightClick("FRIEND", { name = "|Kq1|k" }) and not RightClick("FRIEND", {}) and not RightClick("FRIEND", nil), "nor a name we can't read")
SECRETS["Hidden Name"] = true
check(not RightClick("FRIEND", { name = "Hidden Name" }), "nor a hidden one")
SECRETS["Hidden Name"], SECRETS.Fenn = nil, true
check(not RightClick("TARGET", { unit = "target" }), "nor a unit whose surname's hidden")
SECRETS.Fenn = nil
local isPlayer = UnitIsPlayer
UnitIsPlayer = function() return false end
check(not RightClick("TARGET", { unit = "target" }), "nor an NPC")
UnitIsPlayer = isPlayer
check(not RightClick("SELF", { unit = "player" }), "nor my own menu")
r, err = BL.QuickReport({ name = "Memberlass Hart" }, { other = true })
check(not r and err:find("is in the guild", 1, true), "a guildie needs the full form")

-- The command
Target("Runaway Pike")
Slash("add ninja took the staff")
e = BL.Find("Runaway Pike")
check(e and e.reasons.ninja and e.reports[1].text == "Westfall - took the staff" and not OPENED, "/tln add ninja reports my target with the note")
Slash("add grief")
check(BL.Find("Runaway Pike").reasons.grief and not OPENED, "a note isn't needed")
Slash("add Spam Fenn")
check(OPENED and OPENED[3] == "Spam Fenn", "a name that starts with an offence still opens the form")
Slash("add ninjaman fang")
check(OPENED and OPENED[3] == "ninjaman fang", "as does one that only starts like it")
Slash("add")
check(OPENED and OPENED[2] == "form" and OPENED[3] == nil, "and so does /tln add on its own")
Target(nil)
ClearPrints()
Slash("add ninja")
check(Printed("Target a player first") and not OPENED, "with no target it asks for one")

-- A member's report waits for an officer
SetMe("Memberlass Hart", 4)
Target("Shifty Marlow")
Pick("TARGET", { unit = "target" }, "Griefing")
check(BL.Find("Shifty Marlow").status == "review", "a member's report waits for an officer")
SetMe("Officerguy Steele", 1)

-- Recent players
TLN_DB.recentPlayers = nil
RunTimers()
ClearSent()
FireEvent("CHAT_MSG_WHISPER", "hi", "Grabby Thornwood", "", "", "", "", 0, 0, "", 0, 43, "Player-7")
Advance(300)
FireEvent("DUEL_REQUESTED", "Duelly-Marsh")
FireEvent("CHAT_MSG_WHISPER", "hi", "Memberlass Hart-")
Advance(60)
GROUP = { "Partyman Rook", "Altylass Hart" }
FireEvent("GROUP_ROSTER_UPDATE")
local list = BL.Recent()
check(#list == 3 and list[1].name == "Partyman Rook" and list[2].name == "Duelly Marsh" and list[3].name == "Grabby Thornwood",
  "people I've met are listed newest first, by full name, without guildies")
check(list[1].class == "Rogue" and list[3].class == "Mage", "with their class if it's known")
check(BL.RecentText(list[3]) == "Grabby Thornwood (whispered you, 6 min ago)" and BL.RecentText(list[1]) == "Partyman Rook (grouped, just now)", "and how and when")
FireEvent("DUEL_REQUESTED", "Grabby-Thornwood")
list = BL.Recent()
check(#list == 3 and list[1].name == "Grabby Thornwood" and list[1].how == "duel" and list[1].class == "Mage", "meeting them again moves them to the top")
RunTimers()
check(#SentRecords(ns) == 0, "the list is never sent")
GROUP = {}
for i = 1, 60 do BL.NoteMet("Crowd " .. string.char(65 + i % 26) .. "a" .. i, "group") end
check(#BL.Recent() == BL.RECENT_MAX and #TLN_DB.recentPlayers == BL.RECENT_MAX, "it only keeps so many")
Advance(86401)
check(#BL.Recent() == 0, "for a day")

-- A refused save isn't reported as saved
do
  local loaded = TLN.RosterLoaded
  TLN.RosterLoaded = function() return false end
  ClearPrints()
  r, err = BL.QuickReport({ name = "Early Bird" }, { ninja = true })
  check(not r and err:find("Still loading", 1, true) and not Printed("saved") and not BL.Find("Early Bird"), "a report that can't be saved says why")
  TLN.RosterLoaded = loaded
end

-- On a character outside the guild
GUILD_NAME = "Another Guild"
FireEvent("PLAYER_GUILD_UPDATE")
Advance(30)
check(not TLN.Active(), "outside the guild")
Target("Sneakyloot Fenn")
check(not RightClick("TARGET", { unit = "target" }), "the menu isn't added to")
r = BL.QuickReport({ name = "Late Comer" }, { ninja = true })
check(not r and not BL.All()["late comer"], "and nothing's reported")
