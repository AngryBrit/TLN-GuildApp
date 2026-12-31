-- Full names everywhere: the game gives a character's name in several ways, and each has to end up as
-- first name and surname. A duel request, and sometimes a raid list, joins the two with a hyphen.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, BL, EV, Loot = ns.TLN, ns.TLN.Blacklist, ns.TLN.Events, ns.TLN.Loot

-- A hyphen before a surname, and before a realm
check(TLN.Key("Sneakyloot-Fenn") == "sneakyloot fenn", "a surname after a hyphen is kept in the key")
check(TLN.Pretty("sneakyloot-fenn") == "Sneakyloot Fenn", "and in the display name")
check(TLN.Key("Sneakyloot-Fenn-SomeRealm") == "sneakyloot fenn", "a realm after that is dropped")
check(TLN.Key("Sneakyloot Fenn-SomeRealm") == "sneakyloot fenn", "a realm after a full name is dropped")
check(TLN.Key("Solo-Realm") == "solo" and TLN.Pretty("Solo-Realm") == "Solo", "our own realm isn't taken for a surname")
check(TLN.Key("Solo-") == "solo" and TLN.Pretty("Officerguy Steele-") == "Officerguy Steele", "a hyphen with nothing after it is dropped")
do
  local real = GetNormalizedRealmName
  GetNormalizedRealmName = nil
  GetRealmName = function() return "Classic Beta-PvE 2" end
  check(TLN.Key("Solo-ClassicBetaPvE2") == "solo", "the realm's name is known with or without its spaces")
  GetNormalizedRealmName, GetRealmName = real, nil
  check(TLN.Key("Sneakyloot-Fenn") == "sneakyloot fenn", "a surname is kept when the realm's known again")
end
check(TLN.IsOfficer("Otherofficer-Quayle") and TLN.RosterEntry("Memberlass-Hart").name == "Memberlass Hart",
  "a guildie is found in the roster by either form")

-- Blacklist warnings
SetMe("Officerguy Steele", 1)
check(BL.Submit({ name = "Grabby Thornwood", reasons = { ninja = true }, text = "Took the lot" }), "a player is reported")
ClearPrints()
FireEvent("DUEL_REQUESTED", "Grabby-Thornwood")
check(Printed("Grabby Thornwood|r challenged you to a duel"), "a duel with them warns me")
ClearPrints()
FireEvent("DUEL_REQUESTED", "Grabby-Mossford")
check(not Printed("challenged you"), "a duel with someone who shares their first name doesn't")

-- Group invites: whatever form the name comes in, and by character ID if it's only the first name
local GUIDS = { ["Player-1"] = { "Grabby", "Thornwood" }, ["Player-2"] = { "Grabby", "Mossford" } }
function GetPlayerInfoByGUID(guid)
  local g = GUIDS[guid]
  if g then return "Rogue", "ROGUE", "Human", "Human", 2, g[1], g[2] end
end
local DECLINED = 0
function DeclineGroup() DECLINED = DECLINED + 1 end
function StaticPopup_Hide() end
TLN_DB.settings.autoDecline = true
local function Invite(name, guid)
  DECLINED = 0
  FireEvent("PARTY_INVITE_REQUEST", name, false, false, true, true, false, false, guid, false)
  return DECLINED == 1
end
check(Invite("Grabby Thornwood", "Player-1") and Invite("Grabby-Thornwood", "Player-1"), "their invite is declined")
check(Invite("Grabby", "Player-1"), "and when the game gives only their first name")
check(not Invite("Grabby", "Player-2"), "someone who shares their first name isn't declined")
check(not Invite("Grabby", nil) and not Invite("Grabby", "Player-99"), "nor someone we can't tell")
SECRETS.Thornwood = true
check(not Invite("Grabby", "Player-1"), "a hidden surname is left alone")
SECRETS.Thornwood = nil
TLN_DB.settings.autoDecline = false

-- Attendance in a raid, where the list can use the hyphen
do
  local e = EV.Save(nil, { title = "Raid night", kind = "raid", start = NOW, duration = 120, need = {} })
  GROUP, IN_RAID = { "Memberlass-Hart", "Altylass Hart", "Grabby-Mossford" }, true
  EV.TakeAttendance(e.id)
  local names = table.concat(EV.Get(e.id).attended, ",")
  check(#EV.Get(e.id).attended == 4 and names:find("Memberlass Hart", 1, true) and names:find("Grabby Mossford", 1, true),
    "a raid's attendance has everyone once, by full name: " .. names)

  -- Loot: the message has the full name even if the name beside it hasn't
  ZONE = "Molten Core"
  local item = "|cffa335ee|Hitem:16901::::::::60:::::|h[Stormrage Legguards]|h|r"
  local function Got(text, arg)
    local seen
    local real = Loot.AutoRecord
    Loot.AutoRecord = function(_, who) seen = TLN.Pretty(who) end
    TLN_DB.settings.lootAuto = true
    FireEvent("CHAT_MSG_LOOT", text .. " receives loot: " .. item .. ".", arg)
    Loot.AutoRecord = real
    return seen
  end
  check(Got("Memberlass Hart", "Memberlass-Hart") == "Memberlass Hart", "loot is recorded to a full name")
  check(Got("Grabby Mossford", "Grabby") == "Grabby Mossford", "a first name beside the message doesn't replace the full one")
  check(Got("Grabby", "Grabby Mossford") == "Grabby Mossford", "and the full one is used when it's the message that's short")
  GROUP, IN_RAID, ZONE = {}, false, nil
end

-- My own name, before and after the roster loads
do
  local real, roster = UnitName, ROSTER
  UnitName = function(u) if u == "player" then return "Collingwud", "Ashford" end return real(u) end
  ROSTER = {}
  local ns2 = LoadAddon()
  Boot({})
  check(ns2.TLN.Me() == "Collingwud Ashford" and select("#", ns2.TLN.Me()) == 1, "I have my surname before the roster loads")
  check(#ns2.TLN.Events.GroupMembers() == 1, "so I'm one person in my group, not two")
  -- Two members share my first name and the game gives no character ID
  ROSTER = { { "Collingwud Barrow-", 4, true }, { "Collingwud Ashford-", 1, true } }
  ns2.TLN.UpdateRoster()
  check(ns2.TLN.MyKey() == "collingwud ashford", "my surname says which of two members is me")
  UnitName, ROSTER = real, roster
end
