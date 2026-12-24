-- Raid attunements: each client checks its own character and shares the result on its profile.

local ns = LoadAddon()
Boot({})
CatchUp(ns) -- until then, changes stay in this copy (test_catchup.lua)
RunTimers()
local TLN, AT, PR, EV, Store = ns.TLN, ns.TLN.Attunements, ns.TLN.Profiles, ns.TLN.Events, ns.Store
local DAY = 86400
local AMULET = 16309

-- Built in: only Onyxia's Lair needs an attunement in WoW Forever: the chain's last quest (Alliance or
-- Horde) or the Drakefire Amulet in your bags
check(#AT.List() == 1 and AT.Get("std-ony").items == "16309" and AT.Get("std-ony").quests == "6502,6602",
  "Onyxia's Lair is built in, checked by the quest or the amulet")

-- Checking my own character
SetMe("Memberlass Hart", 4)
ITEMS_HELD[AMULET] = 1
check(AT.MineText() == "std-ony", "attuned by carrying the amulet")
PR.RefreshFromGame()
check(PR.Mine().att == "std-ony" and AT.Status("Memberlass Hart", "std-ony") == true, "the result is shared on my profile")
check(AT.ShortText("Memberlass Hart") == "Ony", "short names for the roster")

-- In the bank doesn't count: the entrance looks in your bags
ITEMS_HELD[AMULET], ITEMS_BANKED[AMULET] = nil, 1
check(AT.Check(AT.Get("std-ony")) == nil and AT.InBank(AT.Get("std-ony")) == AMULET, "an amulet in the bank doesn't count")
ClearPrints()
SlashCmdList.THELORDNELSON("attune")
check(Printed("Onyxia's Lair.*no%. Item 16309 is in your bank"), "/tln attune says it's in the bank")

-- The finished quest counts too, for either faction; the amulet's bank warning still shows
QUESTS_DONE[6602] = true
check(AT.MineText() == "std-ony" and select(2, AT.Check(AT.Get("std-ony"))) == 6602, "attuned by the Horde quest")
ClearPrints()
SlashCmdList.THELORDNELSON("attune")
check(Printed("Onyxia's Lair.*yes %(quest 6602%)%. Item 16309 is in your bank"),
  "/tln attune says yes, and that the amulet is in the bank")
QUESTS_DONE[6602], QUESTS_DONE[6502] = nil, true
check(select(2, AT.Check(AT.Get("std-ony"))) == 6502, "attuned by the Alliance quest")
QUESTS_DONE[6502] = nil
ITEMS_HELD[AMULET], ITEMS_BANKED[AMULET] = 1, nil

-- Members can't change what's checked
local r, err = AT.Save("std-ony", { name = "Onyxia's Lair", items = "1" })
check(r == nil and err:find("officers"), "members can't edit attunements")
Receive(ns, "attunements", "std-ony", { name = "Onyxia's Lair", items = "1", updated = NOW, updatedBy = "Memberlass Hart" },
  "GUILD", "Memberlass Hart-")
check(AT.Get("std-ony").items == "16309", "an attunement from a member is refused")

-- Officers add a raid as WoW Forever releases it: Alliance and Horde quests side by side
SetMe("Officerguy Steele", 1)
check(select(2, AT.Save(nil, { name = "Nothing" })) == "Add a quest, an item or an achievement to check.", "something to check is needed")
local raid = AT.Save(nil, { name = "Spring Raid", short = "SR", quests = "90001, 90002 90001 x", items = "", achievement = "" })
check(raid and raid.quests == "90001,90002" and #AT.List() == 2 and AT.List()[2].id == raid.id, "a new raid goes at the end")
check(AT.ChecksText(raid) == "quest 90001, or quest 90002", "what's checked, in words")

-- Only shared when it changes, and checked again after a quest
SetMe("Memberlass Hart", 4)
RunTimers()
ClearSent()
PR.RefreshFromGame()
RunTimers()
check(#SentRecords(ns) == 0, "nothing sent when nothing changed")
QUESTS_DONE[90002] = true
FireEvent("QUEST_TURNED_IN", 90002)
RunTimers()
local sent = SentRecords(ns)
check(AT.Status("Memberlass Hart", raid.id) == true and #sent == 1 and sent[1].code == "pr",
  "a turned-in quest is checked and shared (the Horde quest counts as well as the Alliance one)")

-- Officers override the built-in one, hide it and bring it back
SetMe("Officerguy Steele", 1)
r = AT.Save("std-ony", { name = "Onyxia's Lair", short = "Ony", items = "16309, 99999", quests = "", achievement = "" })
check(r and AT.Get("std-ony").items == "16309,99999" and AT.Get("std-ony").order == 10 and #AT.List() == 2,
  "an officer's version replaces the built-in one and keeps its place")
AT.Remove("std-ony")
check(#AT.List() == 1 and AT.Get("std-ony") == nil and #AT.Hidden() == 1, "removing a built-in one hides it")
check(AT.RestoreBuiltIn() == 1 and #AT.List() == 2 and AT.Get("std-ony").items == "16309", "and it can be brought back")

-- Initials as the short name
r = AT.Save(nil, { name = "Ruby's Sanctum Hall", short = "", achievement = "5000" })
check(r and r.short == "RSH", "the raid's initials when no short name is given")

-- A new definition from another officer is checked straight away
SetMe("Memberlass Hart", 4)
ACHIEVEMENTS_DONE[5001] = true
RunTimers()
Receive(ns, "attunements", "fresh", { name = "Summer Raid", short = "SuR", quests = "", items = "", achievement = 5001, order = 60,
  updated = NOW + 5, updatedBy = "Otherofficer Quayle" }, "GUILD", "Otherofficer Quayle-")
RunTimers()
check(AT.Status("Memberlass Hart", "fresh") == true, "attuned by an achievement, checked when the definition arrives")

-- Bad definitions
Receive(ns, "attunements", "bad id!", { name = "Bad", quests = "1", updated = NOW, updatedBy = "Otherofficer Quayle" }, "GUILD", "Otherofficer Quayle-")
check(Store.All("attunements")["bad id!"] == nil, "a strange id is refused")
Receive(ns, "attunements", "nameless", { name = "", quests = "1", updated = NOW, updatedBy = "Otherofficer Quayle" }, "GUILD", "Otherofficer Quayle-")
check(Store.All("attunements").nameless == nil, "a definition needs a name")

-- Other people's profiles
check(AT.Status("Altylass Hart", "std-ony") == nil and AT.ShortText("Altylass Hart") == nil, "no profile means unknown")
Receive(ns, "profiles", "altylass hart", { owner = "Altylass Hart", name = "Altylass Hart", class = "Mage", level = 60,
  updated = NOW, updatedBy = "Altylass Hart" }, "GUILD", "Altylass Hart-")
check(AT.Status("Altylass Hart", "std-ony") == nil, "a profile from before attunements were checked is unknown, not no")
Receive(ns, "profiles", "altylass hart", { owner = "Altylass Hart", name = "Altylass Hart", class = "Mage", level = 60, att = "fresh,,bad id!,fresh",
  updated = NOW + 1, updatedBy = "Altylass Hart" }, "GUILD", "Altylass Hart-")
check(PR.Get("Altylass Hart").att == "fresh" and AT.Status("Altylass Hart", "std-ony") == false, "shared attunements are tidied")

-- Icons for the roster, from the game
local KEY = "Interface\\Icons\\INV_Misc_Key_03"
check(AT.Icon({ items = "", achievement = 0 }) == KEY, "with nothing to take an icon from, a key")
C_Item.GetItemIconByID = function(id) return id == 16309 and 134125 or nil end
check(AT.Icon(AT.DEFAULTS[1]) == 134125, "Onyxia's Lair shows the Drakefire Amulet")
local realAchievement = GetAchievementInfo
GetAchievementInfo = function(id) return id, "Achievement", 10, true, 1, 1, 26, "", 0, 236000 end
check(AT.Icon(AT.Get("fresh")) == 236000, "an achievement attunement shows the achievement's icon")
check(AT.Icons("Altylass Hart") == "|T236000:18:18|t", "the roster shows icons for what they're attuned to")
GetAchievementInfo = function(id) return id, "Achievement", 10, true, 1, 1, 26, "", 0, "|Tbad|t" end
check(AT.Icon(AT.Get("fresh")) == KEY, "an odd icon is never used")
GetAchievementInfo = realAchievement
C_Item.GetItemIconByID = nil
check(AT.Icons("Nobodyhere Gone") == nil, "unknown stays unknown")

-- Events that need an attunement
SetMe("Officerguy Steele", 1)
local e = EV.Save(nil, { title = "Onyxia", kind = "raid", start = NOW + DAY, duration = 90, need = {}, attune = "std-ony" })
check(e and e.attune == "std-ony", "an event can need an attunement")
local function signup(name, status)
  Receive(ns, "signups", e.id .. ":" .. name:lower(), { owner = name, name = name, event = e.id, status = status, role = "dps",
    start = e.start, updated = NOW, updatedBy = name }, "GUILD", name .. "-")
end
signup("Altylass Hart", "accept")
signup("Memberlass Hart", "accept")
signup("Otherofficer Quayle", "accept")
local s = EV.Summary(e.id)
check(#s.notAttuned == 1 and s.notAttuned[1].name == "Altylass Hart", "the line-up flags who isn't attuned (unknown isn't flagged)")
check(EV.LineUpFlags(e, s.notAttuned[1]) == "Not attuned", "shown as a flag")
check(TLN.Export.Event("sheet", e.id):find("Altylass Hart\tComing\tDPS\tNot attuned"), "and in the line-up export")

-- Signing up without it warns you
SetMe("Memberlass Hart", 4)
ITEMS_HELD[AMULET] = nil
ClearPrints()
EV.SignUp(e.id, "accept")
check(Printed("not attuned to Onyxia's Lair yet"), "signing up without the attunement warns you")
ClearPrints()
EV.SignUp(e.id, "decline")
check(not Printed("not attuned"), "but not when you can't come")
ITEMS_HELD[AMULET] = 1

-- Chat commands
ClearPrints()
SlashCmdList.THELORDNELSON("attune")
check(Printed("Onyxia's Lair.*yes %(item 16309%)") and Printed("Ruby's Sanctum Hall.*no%. Checks achievement 5000"),
  "/tln attune shows how each one passes")
QUEST_LOG = { { 8730, "Nefarius's Corruption" } }
ClearPrints()
SlashCmdList.THELORDNELSON("attune quests")
check(Printed("8730.*Nefarius's Corruption"), "/tln attune quests lists quest ids")

-- Roster export
check(TLN.Export.Roster("sheet"):find("\tAttuned\t"), "the roster export has an attuned column")

-- Record ids are one word, even for an officer with a surname
check(not ns.Store.NewId():find(" ", 1, true), "a new record id has no spaces")
-- Officers with surnames made ids with spaces before 2.12.0: those are still accepted and counted
SetMe("Officerguy Steele", 1)
SetNow(NOW + 500)
Receive(ns, "attunements", "otherofficer quayle-6000-1", { name = "Winter Raid", short = "WR", quests = "90002",
  items = "", achievement = 0, order = 9, updated = NOW, updatedBy = "Otherofficer Quayle" }, "GUILD", "Otherofficer Quayle-")
check(AT.Get("otherofficer quayle-6000-1") ~= nil, "an attunement whose id has a space is accepted")
check(PR.CleanAtt("std-ony,otherofficer quayle-6000-1") == "otherofficer quayle-6000-1,std-ony", "and kept on profiles")
