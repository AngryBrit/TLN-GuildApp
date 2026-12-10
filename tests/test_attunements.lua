-- Raid attunements: each client checks its own character and shares the result on its profile.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, AT, PR, EV, Store = ns.TLN, ns.TLN.Attunements, ns.TLN.Profiles, ns.TLN.Events, ns.Store
local DAY = 86400

-- Built in
check(#AT.List() == 4 and AT.List()[1].name == "Molten Core" and AT.Get("std-naxx").short == "Naxx",
  "the four Classic raids are built in")

-- Checking my own character, by quest or item
SetMe("Memberlass", 4)
QUESTS_DONE[7848] = true
ITEMS_HELD[16309] = 1
check(AT.MineText() == "std-mc,std-ony", "attuned by a quest, and by holding an item")
PR.RefreshFromGame()
check(PR.Mine().att == "std-mc,std-ony", "the result is shared on my profile")
check(AT.Status("Memberlass", "std-mc") == true and AT.Status("Memberlass", "std-bwl") == false, "status read from the profile")
check(AT.ShortText("Memberlass") == "MC, Ony", "short names for the roster")
ITEMS_HELD[16309] = nil
QUESTS_DONE[6602] = true
check(AT.Check(AT.Get("std-ony")) == "quest", "the Horde quest counts as well as the Alliance one")
QUESTS_DONE[6602] = nil
ITEMS_HELD[16309] = 1

-- Only shared when it changes, and checked again after a quest
RunTimers()
ClearSent()
PR.RefreshFromGame()
RunTimers()
check(#SentRecords(ns) == 0, "nothing sent when nothing changed")
QUESTS_DONE[7761] = true
FireEvent("QUEST_TURNED_IN", 7761)
RunTimers()
local sent = SentRecords(ns)
check(PR.Mine().att == "std-bwl,std-mc,std-ony" and #sent == 1 and sent[1].code == "pr", "a turned-in quest is checked and shared")

-- Members can't change what's checked
local r, err = AT.Save("std-mc", { name = "Molten Core", quests = "1" })
check(r == nil and err:find("officers"), "members can't edit attunements")
Receive(ns, "attunements", "std-mc", { name = "Molten Core", quests = "1", updated = NOW, updatedBy = "Memberlass" },
  "GUILD", "Memberlass-")
check(AT.Get("std-mc").quests == "7848", "an attunement from a member is refused")

-- Officers override a built-in one
SetMe("Officerguy", 1)
check(select(2, AT.Save(nil, { name = "Nothing" })) == "Add a quest, an item or an achievement to check.", "something to check is needed")
r = AT.Save("std-mc", { name = "Molten Core", short = "MC", quests = "99999, 7848 99999 x", items = "", achievement = "" })
check(r and AT.Get("std-mc").quests == "99999,7848" and #AT.List() == 4, "an officer's version replaces the built-in one")
check(AT.Get("std-mc").order == 10, "and keeps its place")

-- And hide one, then bring it back
AT.Remove("std-naxx")
check(#AT.List() == 3 and AT.Get("std-naxx") == nil and #AT.Hidden() == 1, "removing a built-in one hides it")
check(AT.RestoreBuiltIn() == 1 and #AT.List() == 4, "and it can be brought back")

-- A raid of WoW Forever's own
r = AT.Save(nil, { name = "Onyxia's Lair (Forever)", short = "", quests = "", items = "", achievement = "5000" })
check(r and r.short == "OLF" and AT.List()[5].id == r.id, "a new raid goes at the end, with its initials as the short name")
check(AT.ChecksText(AT.Get("std-ony")) == "quest 6502, or quest 6602, or item 16309", "what's checked, in words")

-- A new definition from another officer is checked straight away
SetMe("Memberlass", 4)
ACHIEVEMENTS_DONE[5001] = true
RunTimers()
ClearSent()
Receive(ns, "attunements", "fresh", { name = "Ruby Sanctum", short = "RS", quests = "", items = "", achievement = 5001, order = 60,
  updated = NOW + 5, updatedBy = "Otherofficer" }, "GUILD", "Otherofficer-")
RunTimers()
check(AT.Status("Memberlass", "fresh") == true, "attuned by an achievement, checked when the definition arrives")

-- Bad definitions
Receive(ns, "attunements", "bad id!", { name = "Bad", quests = "1", updated = NOW, updatedBy = "Otherofficer" }, "GUILD", "Otherofficer-")
check(Store.All("attunements")["bad id!"] == nil, "a strange id is refused")
Receive(ns, "attunements", "nameless", { name = "", quests = "1", updated = NOW, updatedBy = "Otherofficer" }, "GUILD", "Otherofficer-")
check(Store.All("attunements").nameless == nil, "a definition needs a name")

-- Other people's profiles
check(AT.Status("Altylass", "std-mc") == nil and AT.ShortText("Altylass") == nil, "no profile means unknown")
Receive(ns, "profiles", "altylass", { owner = "Altylass", name = "Altylass", class = "Mage", level = 60,
  updated = NOW, updatedBy = "Altylass" }, "GUILD", "Altylass-")
check(AT.Status("Altylass", "std-mc") == nil, "a profile from before attunements were checked is unknown, not no")
Receive(ns, "profiles", "altylass", { owner = "Altylass", name = "Altylass", class = "Mage", level = 60, att = "std-mc,,bad id!,std-mc",
  updated = NOW + 1, updatedBy = "Altylass" }, "GUILD", "Altylass-")
check(PR.Get("Altylass").att == "std-mc" and AT.Status("Altylass", "std-bwl") == false, "shared attunements are tidied")

-- Events that need an attunement
SetMe("Officerguy", 1)
local e = EV.Save(nil, { title = "Blackwing Lair", kind = "raid", start = NOW + DAY, duration = 180, need = {}, attune = "std-bwl" })
check(e and e.attune == "std-bwl", "an event can need an attunement")
local function signup(name, status)
  Receive(ns, "signups", e.id .. ":" .. name:lower(), { owner = name, name = name, event = e.id, status = status, role = "dps",
    start = e.start, updated = NOW, updatedBy = name }, "GUILD", name .. "-")
end
signup("Altylass", "accept")
signup("Memberlass", "accept")
signup("Otherofficer", "accept")
local s = EV.Summary(e.id)
check(#s.notAttuned == 1 and s.notAttuned[1].name == "Altylass", "the line-up flags who isn't attuned (unknown isn't flagged)")
check(EV.LineUpFlags(e, s.notAttuned[1]) == "Not attuned", "shown as a flag")
check(TLN.Export.Event("sheet", e.id):find("Altylass\tComing\tDPS\tNot attuned"), "and in the line-up export")

-- Signing up without it warns you
SetMe("Memberlass", 4)
QUESTS_DONE[7761] = nil
ClearPrints()
EV.SignUp(e.id, "accept")
check(Printed("not attuned to Blackwing Lair yet"), "signing up without the attunement warns you")
ClearPrints()
EV.SignUp(e.id, "decline")
check(not Printed("not attuned"), "but not when you can't come")

-- Chat commands
ClearPrints()
SlashCmdList.THELORDNELSON("attune")
check(Printed("Molten Core.*yes %(quest 7848%)") and Printed("Blackwing Lair.*no%. Checks quest 7761"), "/tln attune shows how each one passes")
QUEST_LOG = { { 8730, "Nefarius's Corruption" } }
ClearPrints()
SlashCmdList.THELORDNELSON("attune quests")
check(Printed("8730.*Nefarius's Corruption"), "/tln attune quests lists quest ids")

-- Roster export
check(TLN.Export.Roster("sheet"):find("\tAttuned\t"), "the roster export has an attuned column")
