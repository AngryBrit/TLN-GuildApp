-- Guild bank: officers' addons copy the vault's tabs as they look at them; officers choose which
-- tabs members see.

-- The vault, as the game would give it while it's open.
VAULT = {
  { name = "Mats", icon = 133971, viewable = true, items = {
    [1] = { "|cffffffff|Hitem:14047::::::::60:::::|h[Runecloth]|h|r", 20 },
    [8] = { "|cffffffff|Hitem:14047::::::::60:::::|h[Runecloth]|h|r", 15 },
    [9] = { "|cff1eff00|Hitem:10249:0:0:0:0:0:1018:::60:::::|h[Mercurial Bracers of the Monkey]|h|r", 1 },
  } },
  { name = "Officers", icon = 134400, viewable = true, items = {
    [3] = { "|cffa335ee|Hitem:16309::::::::60:::::|h[Drakefire Amulet]|h|r", 1 },
  } },
  { name = "Locked", icon = 0, viewable = false, items = {} },
}
VAULT_GOLD, CURRENT_TAB = 12345678, 1
function GetNumGuildBankTabs() return #VAULT end
function GetCurrentGuildBankTab() return CURRENT_TAB end
function GetGuildBankMoney() return VAULT_GOLD end
function GetGuildBankTabInfo(tab)
  local t = VAULT[tab]
  if t then return t.name, t.icon, t.viewable, true, 0, 0 end
end
function GetGuildBankItemLink(tab, slot) local i = VAULT[tab] and VAULT[tab].items[slot] return i and i[1] end
function GetGuildBankItemInfo(tab, slot) local i = VAULT[tab] and VAULT[tab].items[slot] if i then return 1, i[2] end end

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, GB, Store = ns.TLN, ns.TLN.GuildBank, ns.Store
local BANKER = 10

local function Sent(code)
  local out = {}
  for _, s in ipairs(SentRecords(ns)) do if s.code == code then out[#out + 1] = s end end
  return out
end

-- An officer opens the vault on its first tab
ClearSent()
FireEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", BANKER)
RunTimers()
local all = Store.Get("bankall", "1")
check(all and all.name == "Mats" and all.items == "1:14047:20,8:14047:15,9:10249:1:0:1018", "the open tab is copied, with stack sizes and suffixes")
check(Store.Get("bank", "1") == nil, "a tab isn't shown to members until an officer says so")
check(GB.Gold() == 12345678, "the guild's gold is shared")
local officerSent, guildSent = Sent("ga"), Sent("gb")
check(#officerSent == 1 and officerSent[1].channel == "OFFICER", "the tab goes to officers only")
check(#guildSent == 1 and guildSent[1].id == "gold" and guildSent[1].channel == "GUILD", "the gold goes to the guild")
check(GB.MoneyText(12345678) == "1,234g 56s 78c", "gold reads as gold, silver and copper")

-- Clicking to another tab copies that one too; a tab I can't see isn't touched
CURRENT_TAB = 2
FireEvent("GUILDBANKBAGSLOTS_CHANGED")
CURRENT_TAB = 3
FireEvent("GUILDBANKBAGSLOTS_CHANGED")
FireEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", BANKER)
RunTimers()
check(Store.Get("bankall", "2") and Store.Get("bankall", "2").items == "3:16309:1", "each tab looked at is copied")
check(Store.Get("bankall", "3") == nil, "a tab my rank can't open isn't copied")

-- Nothing's sent again when nothing's changed
ClearSent()
FireEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", BANKER)
CURRENT_TAB = 1
FireEvent("GUILDBANKBAGSLOTS_CHANGED")
FireEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", BANKER)
RunTimers()
check(#SentRecords(ns) == 0, "an unchanged vault isn't shared again")

-- A tab that's still loading is replaced by the full reading before it's shared
local saved = VAULT[1].items
VAULT[1].items = {}
FireEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", BANKER)
FireEvent("GUILDBANKBAGSLOTS_CHANGED")
VAULT[1].items = saved
VAULT[1].items[2] = { "|cffffffff|Hitem:14047::::::::60:::::|h[Runecloth]|h|r", 5 }
FireEvent("GUILDBANKBAGSLOTS_CHANGED")
FireEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", BANKER)
RunTimers()
check(Store.Get("bankall", "1").items == "1:14047:20,2:14047:5,8:14047:15,9:10249:1:0:1018", "the latest reading of a tab wins")

-- Officers see every tab; showing one to members copies it to the guild
check(#GB.Tabs() == 2 and not GB.Tabs()[1].shared, "officers see every tab they've copied")
ClearSent()
GB.SetShared("1", true)
RunTimers()
local shown = Store.Get("bank", "1")
check(shown and shown.items == Store.Get("bankall", "1").items and Sent("gb")[1].channel == "GUILD", "a shown tab goes to the guild")
check(GB.Tabs()[1].shared, "and is marked as shown")
local log = ns.TLN.Audit.List()
check(log[1] and log[1].col == "bank" and log[1].action == "added" and log[1].label == "Mats", "showing a tab is in the officer log")

-- Later looks update the members' copy of a shown tab, without filling the officer log
local logSize = #ns.TLN.Audit.List()
VAULT[1].items[2] = nil
FireEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", BANKER)
CURRENT_TAB = 1
FireEvent("GUILDBANKBAGSLOTS_CHANGED")
FireEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", BANKER)
RunTimers()
check(Store.Get("bank", "1").items == "1:14047:20,8:14047:15,9:10249:1:0:1018", "a shown tab stays up to date for members")
check(#ns.TLN.Audit.List() == logSize, "new looks at the vault aren't logged")

-- Hiding it again
GB.SetShared("1", false)
check(Store.Get("bank", "1") == nil and Store.All("bank")["1"].deleted, "hiding a tab removes the members' copy")
check(ns.TLN.Audit.List()[1].action == "removed", "and that's logged")
GB.SetShared("1", true)

-- A tab the guild no longer has is forgotten
table.remove(VAULT, 3)
table.remove(VAULT, 2)
FireEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", BANKER)
RunTimers()
FireEvent("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", BANKER)
check(Store.Get("bankall", "2") == nil and Store.Get("bankall", "1") ~= nil, "a tab that's gone is removed")

-- Checking what arrives
check(GB.CleanItems("9:1:1, 1:14047:20,1:5:5,99:1:1,2:abc:1,3:0:1,4:1:0,5:10249:1:0:-1018,6:7:1:0:0") ==
  "1:14047:20,5:10249:1:0:-1018,6:7:1,9:1:1", "unknown slots, junk, empty stacks and repeats are dropped")
Receive(ns, "bank", "4", { name = "Fake", items = "1:14047:200", updated = NOW + 10, updatedBy = "Memberlass Hart" }, "GUILD", "Memberlass Hart-")
check(Store.Get("bank", "4") == nil, "only officers can share the bank")
Receive(ns, "bank", "9", { name = "Too far", items = "", updated = NOW + 10, updatedBy = "Otherofficer Quayle" }, "GUILD", "Otherofficer Quayle-")
check(Store.Get("bank", "9") == nil, "there are only 8 tabs")
Receive(ns, "bank", "gold", { money = 500, updated = NOW + 10, updatedBy = "Otherofficer Quayle" }, "GUILD", "Otherofficer Quayle-")
check(GB.Gold() == 500, "an officer's gold arrives")

-- Members only see the tabs shown to them, and never get the officers' copy
local items = GB.Items(Store.Get("bank", "1"))
check(#items == 3 and items[3].suffix == 1018 and GB.ItemString(items[3]) == "item:10249:0:0:0:0:0:1018", "items rebuild their links")
SetMe("Officerguy Steele", 4)
FireEvent("GUILD_ROSTER_UPDATE")
check(next(Store.All("bankall")) == nil, "a character who stops being an officer forgets the officers' copy")
SetMe("Memberlass Hart", 4)
local tabs = GB.Tabs()
check(#tabs == 1 and tabs[1].name == "Mats", "members see only the tabs shown to them")
Receive(ns, "bankall", "2", { name = "Officers", items = "3:16309:1", updated = NOW + 20, updatedBy = "Otherofficer Quayle" }, "OFFICER", "Otherofficer Quayle-")
check(Store.Get("bankall", "2") == nil, "members don't keep the officers' copy")
ClearSent()
FireEvent("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", BANKER)
FireEvent("GUILDBANKBAGSLOTS_CHANGED")
RunTimers()
check(#SentRecords(ns) == 0, "a member opening the vault shares nothing")
