-- Profiles: auto-fill from the game, only sharing real changes, alts.

local ns = LoadAddon()
Boot({})
CatchUp(ns) -- until then, changes stay in this copy (test_catchup.lua)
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

local p = PR.SaveMine({ main = "officerguy steele", role = "tank", spec = "Protection", availability = "Evenings" })
check(p.main == "" and p.role == "tank", "naming yourself as your own main is ignored")
PR.SaveMine({ role = "wizard" })
check(PR.Mine().role == "", "unknown role is cleared")

-- Alts
Receive(ns, "profiles", "altylass hart", {
  owner = "Altylass Hart", name = "Altylass Hart", main = "Officerguy Steele", role = "healer", spec = "", availability = "", about = "",
  class = "Priest", level = 20, profs = {}, updated = NOW + 1, updatedBy = "Altylass Hart",
}, "GUILD", "Altylass Hart-")
check(PR.MainKey("Altylass Hart") == "officerguy steele", "alt points at its main")
local alts = PR.AltsOf("Officerguy Steele")
check(#alts == 1 and alts[1] == "Altylass Hart", "main lists its alts")

-- Roster comes from the guild
check(#TLN.rosterList == 4 and TLN.OnlineCount() == 2, "guild roster loaded")
check(TLN.IsOfficer("Otherofficer Quayle") and not TLN.IsOfficer("Memberlass Hart"), "officer ranks recognised")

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
check(Store.Get("profiles", "otherofficer quayle") ~= nil or Store.Get("profiles", "officerguy steele") ~= nil, "nobody else's are touched")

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

-- The roster shows primary professions as icons
local old = { profs = { { n = "Cooking", s = 300 }, { n = "Tailoring", s = 280, m = 300 }, { n = "First Aid", s = 225 },
  { n = "Fishing", s = 150 }, { n = "Mining", s = 75 } } }
local primary = PR.PrimaryProfs(old)
check(#primary == 2 and primary[1].n == "Tailoring" and primary[2].n == "Mining",
  "only primary professions: no cooking, first aid or fishing")
check(PR.ProfIcon(primary[1]) == "Interface\\Icons\\Trade_Tailoring", "a name-only profession gets the usual icon")
local secondary = PR.SecondaryProfs(old)
check(#secondary == 3 and secondary[1].n == "Cooking" and secondary[2].n == "First Aid" and secondary[3].n == "Fishing",
  "the secondary ones are kept for the tooltip")
check(PR.ProfIcon(secondary[3]) == "Interface\\Icons\\Trade_Fishing", "with their usual icons too")
check(PR.ProfIcons(old) == "|TInterface\\Icons\\Trade_Tailoring:18:18|t |TInterface\\Icons\\Trade_Mining:18:18|t",
  "shown as icons")
local foreign = { profs = { { n = "Schneiderei", k = 197, i = 136249 }, { n = "Kochkunst", k = 185, i = 133971 } } }
primary = PR.PrimaryProfs(foreign)
check(#primary == 1 and PR.ProfIcon(primary[1]) == 136249, "the skill line decides, in any language, with the game's own icon")
check(PR.ProfIcons({ profs = { { n = "Basketweaving" } } }) == "Basketweaving", "a profession with no icon shows its name")
check(PR.ProfIcons(nil) == "" and #PR.PrimaryProfs(nil) == 0, "no profile, nothing shown")

-- The game's icon and skill line are shared with the profile, and checked when received
local realInfo = GetProfessionInfo
GetProfessionInfo = function(i)
  if i == 1 then return "Mining", 4620680, 150, 300, 0, 0, 186 end
  return "Engineering", 4620673, 150, 300, 0, 0, 202
end
RunTimers()
ClearSent()
PR.RefreshFromGame()
RunTimers()
local profs = PR.Mine().profs
check(profs[1].i == 4620680 and profs[1].k == 186 and profs[2].k == 202, "icon and skill line read from the game")
check(#SentRecords(ns) == 1, "and shared once")
GetProfessionInfo = realInfo
Receive(ns, "profiles", "altylass hart", {
  owner = "Altylass Hart", name = "Altylass Hart", main = "", role = "", spec = "", availability = "", about = "",
  class = "Priest", level = 21, updated = NOW + 50, updatedBy = "Altylass Hart",
  profs = { { n = "Herbalism", s = 1, m = 75, i = "|Tbad|t", k = 182.5 }, { n = "Alchemy", s = 1, i = -4, k = 171 } },
}, "GUILD", "Altylass Hart-")
local got = PR.Get("Altylass Hart").profs
check(got[1].i == nil and got[1].k == nil and got[2].i == nil and got[2].k == 171, "bad icons and skill lines are dropped")

-- Copies of records filed under a first name before the change to full names, kept by other players:
-- dropped from this copy once the roster has loaded, or filed under the full name if still good
local Store_ = ns.Store
check(TLN.Key("collingwud") == "collingwud ashford", "the first name finds the full name")
Store_.All("recipes")["collingwud:tailoring"] = { id = "collingwud:tailoring", owner = "collingwud", name = "Collingwud",
  prof = "Tailoring", ids = "1", updated = NOW - 100, updatedBy = "Collingwud" }
Store_.All("profiles").collingwud = { id = "collingwud", owner = "collingwud", name = "Collingwud", role = "tank", profs = {},
  updated = NOW - 100, updatedBy = "Collingwud" }
Store_.All("requests")["old-req"] = { id = "old-req", owner = "collingwud", name = "Collingwud", item = "Flask of Titans",
  status = "claimed", crafter = "pellew brightwater", crafterName = "Pellew Brightwater", updated = NOW - 100, updatedBy = "Collingwud" }
Store_.All("requests")["old-req2"] = { id = "old-req2", owner = "pellew brightwater", name = "Pellew Brightwater", item = "Bolt of Silk",
  status = "claimed", crafter = "collingwud", crafterName = "Collingwud", updated = NOW - 100, updatedBy = "Collingwud" }
Store_.All("profiles").pellew.updatedBy = "Pellew"
local sentBefore = #SENT
local n = Store_.TidyFirstNames()
check(Store_.All("recipes")["collingwud:tailoring"] == nil and Store_.All("profiles").collingwud == nil,
  "a recipe list and profile under the old first name are dropped, so the crafter shows once")
check(Store_.Get("requests", "old-req").owner == "collingwud ashford", "a request is kept, filed under the full name")
check(Store_.Get("requests", "old-req2").crafter == "collingwud ashford", "and so is one they're crafting")
check(Store_.Get("profiles", "pellew") ~= nil, "a guildie whose whole name is that first name is left alone")
-- five: these four, and the deletion marker the first-name tidy-up above left under the old name
check(n == 5 and #SENT == sentBefore, "only this copy changes: nothing is sent")
check(Store_.TidyFirstNames() == 0, "and there's nothing left to do the second time")