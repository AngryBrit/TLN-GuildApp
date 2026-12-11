-- Profiles: auto-fill from the game, only sharing real changes, alts.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, PR, Store = ns.TLN, ns.TLN.Profiles, ns.Store

local mine = PR.Mine()
check(mine and mine.class == "Warrior" and mine.level == 60, "profile created from the game at login")
check(PR.ProfsText(mine) == "Mining 150, Blacksmithing 150", "professions read from the game")

ClearSent()
PR.RefreshFromGame()
RunTimers()
check(#SentRecords(ns) == 0, "nothing is sent when nothing changed")

PROFS[2] = "Engineering"
PR.RefreshFromGame()
RunTimers()
local sent = SentRecords(ns)
check(#sent == 1 and sent[1].code == "pr", "a profession change is shared")
check(PR.ProfsText(PR.Mine()) == "Mining 150, Engineering 150", "new profession saved")

local p = PR.SaveMine({ main = "officerguy", role = "tank", spec = "Protection", availability = "Evenings" })
check(p.main == "" and p.role == "tank", "naming yourself as your own main is ignored")
PR.SaveMine({ role = "wizard" })
check(PR.Mine().role == "", "unknown role is cleared")

-- Alts
Receive(ns, "profiles", "altylass", {
  owner = "Altylass", name = "Altylass", main = "Officerguy", role = "healer", spec = "", availability = "", about = "",
  class = "Priest", level = 20, profs = {}, updated = NOW + 1, updatedBy = "Altylass",
}, "GUILD", "Altylass-")
check(PR.MainKey("Altylass") == "officerguy", "alt points at its main")
local alts = PR.AltsOf("Officerguy")
check(#alts == 1 and alts[1] == "Altylass", "main lists its alts")

-- Roster comes from the guild
check(#TLN.rosterList == 4 and TLN.OnlineCount() == 2, "guild roster loaded")
check(TLN.IsOfficer("Otherofficer") and not TLN.IsOfficer("Memberlass"), "officer ranks recognised")

-- Surnames: the roster says "Collingwud Ashford", the game calls me "Collingwud"
ROSTER[#ROSTER + 1] = { "Collingwud Ashford-", 1, true }
SetMe("Collingwud", 1)
FireEvent("GUILD_ROSTER_UPDATE")
check(TLN.IsGuildMember(TLN.Me()) and TLN.IAmOfficer(), "I'm found in the roster, and my rank counts")
local entry = TLN.RosterEntry(TLN.Me())
check(entry and entry.name == "Collingwud Ashford", "with my full name for display")
PR.SaveMine({ role = "healer" })
local mine = PR.Get(entry.name)
check(mine and mine.role == "healer", "my roster row finds the profile I saved")
check(TLN.MyKey() == "collingwud ashford" and TLN.Me() == "Collingwud Ashford", "my key is my full name")
check(TLN.Key("Collingwud") == "collingwud ashford", "a first name on its own finds the one member with it")
-- Left over from a build that filed me under my first name: tidied away
Store.All("profiles").collingwud = { id = "collingwud", owner = "collingwud", name = "Collingwud", role = "tank", profs = {}, updated = NOW - 10 }
Store.All("recipes")["collingwud:mining"] = { id = "collingwud:mining", owner = "collingwud", name = "Collingwud", prof = "Mining", ids = "1", updated = NOW - 10 }
PR.RefreshFromGame()
check(PR.Get("collingwud ashford") and Store.Get("profiles", "collingwud") == nil and Store.Get("recipes", "collingwud:mining") == nil,
  "records under my first name alone are removed")
check(Store.Get("profiles", "otherofficer") ~= nil or Store.Get("profiles", "officerguy") ~= nil, "nobody else's are touched")

-- Two members with the same first name
ROSTER[#ROSTER + 1] = { "Pellew Stone-", 4, true, "Player-2" }
ROSTER[#ROSTER + 1] = { "Pellew Brightwater-", 1, true, "Player-3" }
FireEvent("GUILD_ROSTER_UPDATE")
check(TLN.Key("Pellew Stone") ~= TLN.Key("Pellew Brightwater"), "full names keep them apart")
check(TLN.Key("Pellew") == "pellew" and not TLN.IsGuildMember("Pellew"), "the first name alone can't say which")
SetMe("Pellew", 1)
MY_GUID = "Player-3"
FireEvent("GUILD_ROSTER_UPDATE")
check(TLN.Me() == "Pellew Brightwater" and TLN.MyKey() == "pellew brightwater", "but my character ID finds me")
ROSTER[#ROSTER + 1] = { "Pellew-", 4, false }
FireEvent("GUILD_ROSTER_UPDATE")
check(TLN.Key("Pellew") == "pellew", "a member with no surname keeps their own first name")
Store.All("profiles").pellew = { id = "pellew", owner = "pellew", name = "Pellew", role = "dps", profs = {}, updated = NOW - 10 }
PR.TidyFirstName()
check(Store.Get("profiles", "pellew") ~= nil, "a guildie called just my first name keeps their profile")