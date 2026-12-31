-- Blacklist rules, carried over from the early blacklist-only build.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, BL, Store = ns.TLN, ns.TLN.Blacklist, ns.Store
local function copy(t) return ns.Codec.Deserialize(ns.Codec.Serialize(t)) end

-- Names
check(TLN.Key("Éowyn-Realm") == TLN.Key("éowyn"), "accented capital matches lower case")
check(TLN.Key("  Bob Tanner-Somerealm ") == "bob tanner", "realm and spaces stripped")
check(TLN.Key("Collingwud  Ashford-Realm") == "collingwud ashford", "a surname is part of the key")
check(TLN.Pretty("Collingwud Ashford-Realm") == "Collingwud Ashford", "and of the display name")
check(TLN.Pretty("sneaky|cff") == "Sneakycff", "pipes removed from display names")
check(TLN.Pretty("  collingwud ashford-Realm ") == "Collingwud Ashford", "first name and surname are both capitalised")

-- Officer report
ClearSent()
local e = BL.Submit({
  name = "Ninjaman Fang", class = "Rogue", guild = "Bad Guys~|x", reasons = { ninja = true, camp = true },
  where = "Deadmines", text = "Rolled need on everything ~ | test\nnewline", severity = "kos",
})
check(e and e.status == "active" and e.severity == "kos", "officer report goes straight onto the list as Kill on sight")
RunTimers()
local sent = SentRecords(ns)
check(#sent == 1 and sent[1].code == "bl" and sent[1].channel == "GUILD", "change is broadcast to the guild")
for _, s in ipairs(SENT) do check(#s.msg <= 255, "message fits (" .. #s.msg .. " bytes)") end
check(sent[1].rec.reports[1].text == e.reports[1].text, "report text survives the round trip")

-- Member-created entry arrives in chunks, out of order
local big = {
  name = "Spammer Quill", class = "", guild = "", reasons = { spam = true }, severity = "kos", status = "active",
  addedBy = "Memberlass Hart", added = NOW, updated = NOW, updatedBy = "Memberlass Hart", reports = {},
}
for i = 1, 8 do
  big.reports[i] = { id = "Memberlass Hart:" .. i, by = "Memberlass Hart", at = NOW + i, text = string.rep("long report text ", 10), r = "spam" }
end
local chunks = ns.Sync.Chunks(ns.Sync.Encode(Store.Def("blacklist"), "spammer quill", big))
check(#chunks > 1, "large entry needs several chunks")
for i = #chunks, 1, -1 do ns.Sync.OnAddonMessage("TLN", chunks[i], "GUILD", "Memberlass Hart-") end
local got = Store.All("blacklist")["spammer quill"]
check(got and #got.reports == 8, "chunks reassembled out of order")
check(got.status == "review", "member-created entry is forced to Reported even if it claims Blacklisted")

-- Members can't delete
local tamper = copy(got)
tamper.deleted, tamper.updated, tamper.updatedBy = true, NOW + 100, "Memberlass Hart"
Receive(ns, "blacklist", "spammer quill", tamper, "GUILD", "Memberlass Hart-")
check(not Store.All("blacklist")["spammer quill"].deleted, "member's delete is ignored")

-- Officer's confirm arrives via a sync relay
local conf = copy(got)
conf.status, conf.updated, conf.updatedBy = "active", NOW + 200, "Otherofficer Quayle"
Receive(ns, "blacklist", "spammer quill", conf, "WHISPER", "Memberlass Hart-")
check(Store.All("blacklist")["spammer quill"].status == "active", "officer's confirm is applied")

-- Live change must come from its author
local spoof = copy(got)
spoof.status, spoof.updated, spoof.updatedBy = "cleared", NOW + 300, "Otherofficer Quayle"
Receive(ns, "blacklist", "spammer quill", spoof, "GUILD", "Memberlass Hart-")
check(Store.All("blacklist")["spammer quill"].status == "active", "live change claiming to be from someone else is ignored")

-- Older change doesn't win
local stale = copy(got)
stale.status, stale.updated, stale.updatedBy = "cleared", NOW + 50, "Otherofficer Quayle"
Receive(ns, "blacklist", "spammer quill", stale, "WHISPER", "Memberlass Hart-")
check(Store.All("blacklist")["spammer quill"].status == "active", "older change doesn't overwrite a newer one")

-- Outsiders
local outsider = copy(big)
outsider.name = "Newguy Penn"
Receive(ns, "blacklist", "newguy penn", outsider, "WHISPER", "Randomstranger Ash-")
check(Store.All("blacklist")["newguy penn"] == nil, "whispers from outside the guild are ignored")

-- Key must match the name
Receive(ns, "blacklist", "someoneelse", copy(big), "GUILD", "Memberlass Hart-")
check(Store.All("blacklist").someoneelse == nil, "entry filed under the wrong key is rejected")

-- Member actions
SetMe("Memberlass Hart", 4)
Store.All("blacklist")["spammer quill"].status = "cleared"
local e2 = BL.Submit({ name = "Spammer Quill", reasons = { harass = true }, where = "", text = "Back at it" })
check(e2.status == "review", "member re-report of a cleared player flags it for review")
check(BL.Submit({ name = "Memberlass Hart", reasons = { other = true }, text = "x" }) == nil, "you can't report yourself")
check(select(2, BL.Submit({ name = "Bob Tanner", reasons = {}, text = "x" })) == "Tick at least one offence.", "an offence is required")
BL.SetStatus("spammer quill", "active")
check(Store.All("blacklist")["spammer quill"].status == "review", "members can't confirm")
check(Printed("Only officers"), "member is told why")

-- Alerts
BL.Alert("Ninjaman Fang", "is nearby")
check(Printed("Ninjaman Fang.*is nearby"), "alert printed for a listed player")
local before = #PRINTS
BL.Alert("Ninjaman Fang", "is nearby")
check(#PRINTS == before, "repeat alert is held back by the cooldown")
BL.Alert("Friendlybob Meadows", "is nearby")
check(#PRINTS == before, "no alert for someone who isn't listed")

-- Guilds
SetMe("Officerguy Steele", 1)
local UNIT_GUILD = {}
local baseGuildInfo = GetGuildInfo
function GetGuildInfo(u)
  if UNIT_GUILD[u] then return UNIT_GUILD[u], "Member", 3 end
  return baseGuildInfo(u)
end

check(select(2, BL.Submit({ kind = "guild", name = " <> ", reasons = { grief = true }, text = "x" }))
  == "Enter a guild name.", "a guild report needs a guild name")
check(select(2, BL.Submit({ kind = "guild", name = "the lord nelson", reasons = { grief = true }, text = "x" }))
  == "You can't report your own guild.", "you can't report your own guild")

RunTimers()
ClearSent()
local g, gk = BL.Submit({
  kind = "guild", name = "<Bad  Guys>", class = "Rogue", guild = "Other", reasons = { grief = true },
  where = "Crossroads", text = "Camped the flight master all evening", severity = "avoid",
})
check(gk == "g:bad guys" and g.name == "Bad Guys" and g.kind == "guild", "a guild is filed under g: with a tidy name")
check(g.status == "active" and g.severity == "avoid", "an officer's guild report goes straight on the list")
check(g.class == "" and g.guild == "", "a guild has no class or guild of its own")
check(BL.FindGuild("BAD GUYS") == g and BL.FindGuild("<bad guys>") == g, "found by guild name, any case, with or without brackets")
check(BL.Find("Bad Guys") == nil and BL.Find("g:bad guys") == nil, "a guild isn't found as a player")
check(BL.Label(g) == "<Bad Guys>" and BL.Label(Store.All("blacklist")["ninjaman fang"]) == "Ninjaman Fang", "guilds show in angle brackets")
RunTimers()
local gsent = SentRecords(ns)
check(#gsent == 1 and gsent[1].rec.kind == "guild" and gsent[1].id == "g:bad guys", "the guild entry is shared with its kind")

-- Guild entries from someone else
local crew = {
  name = "Rotten Crew", kind = "guild", class = "x", guild = "y", reasons = { harass = true }, severity = "kos",
  status = "active", addedBy = "Memberlass Hart", added = NOW, updated = NOW, updatedBy = "Memberlass Hart",
  reports = { { id = "Memberlass Hart:1", by = "Memberlass Hart", at = NOW, text = "Whisper abuse", r = "harass" } },
}
Receive(ns, "blacklist", "rotten crew", copy(crew), "GUILD", "Memberlass Hart-")
check(Store.All("blacklist")["rotten crew"] == nil, "a guild filed under a player's key is rejected")
local asPlayer = copy(crew)
asPlayer.kind = nil
asPlayer.name = "g:rotten crew"
Receive(ns, "blacklist", "g:rotten crew", asPlayer, "GUILD", "Memberlass Hart-")
check(Store.All("blacklist")["g:rotten crew"] == nil, "a player can't be filed under a guild's key")
Receive(ns, "blacklist", "g:rotten crew", copy(crew), "GUILD", "Memberlass Hart-")
local rc = Store.All("blacklist")["g:rotten crew"]
check(rc and rc.kind == "guild" and rc.status == "review", "a member's guild report arrives as Reported")
check(rc and rc.class == "" and rc.guild == "", "class and guild are dropped from a received guild")

-- Members of a listed guild
BL.Submit({ name = "Grunthor Krag", guild = "bad guys", reasons = { grief = true }, text = "Joined in" })
local members = BL.Members(g)
check(#members == 1 and members[1] == "Grunthor Krag", "players recorded in a listed guild are counted as its members")

-- Alerts for guild members
UNIT_GUILD.nameplate1, UNIT_GUILD.nameplate2 = "Bad Guys", "Bad Guys"
ClearPrints()
BL.Alert("Stranger Marsh", "is nearby", false, "nameplate1")
check(Printed("Stranger Marsh.*of <Bad Guys> is nearby"), "a member of a listed guild raises an alert")
check(Printed("Their guild is on the blacklist: Avoid"), "and says it's their guild that's listed")
local n = #PRINTS
BL.Alert("Otherstranger Lowe", "is nearby", false, "nameplate2")
check(#PRINTS == n, "one nearby alert per guild, not one per member")
BL.Alert("Stranger Marsh", "is your target", true)
check(#PRINTS == n, "without a unit, the guild can't be checked")
BL.SetStatus(gk, "cleared")
BL.Alert("Stranger Marsh", "is in your group", true, "nameplate1")
check(#PRINTS == n, "no alert once the guild is cleared")
BL.Alert("Grunthor Krag", "is in your group", true, "nameplate1")
check(Printed("Grunthor Krag|r is in your group"), "a listed player is still matched on their own entry")

-- The game gives a unit's first name and surname separately: both are needed to find them on the list
do
  local BL, TLN = ns.TLN.Blacklist, ns.TLN
  SetMe("Officerguy Steele", 1)
  TARGET = { guid = "Player-9", name = "Grabby Thornwood", player = true }
  check(TLN.SafeUnitName("target") == "Grabby Thornwood", "a target's name includes their surname")
  check(BL.Submit({ name = TLN.SafeUnitName("target"), reasons = { ninja = true }, text = "Took the lot" }), "reported from my target")
  check(BL.Find("Grabby Thornwood") and not BL.Find("Grabby"), "they're listed under their full name")
  ClearPrints()
  FireEvent("PLAYER_TARGET_CHANGED")
  check(Printed("Grabby Thornwood|r is your target"), "targeting them warns me")
  ClearPrints()
  TARGET = { guid = "Player-10", name = "Grabby Mossford", player = true }
  FireEvent("PLAYER_TARGET_CHANGED")
  check(not Printed("is your target"), "someone else with the same first name doesn't")
  GROUP = { "Grabby Thornwood" }
  FireEvent("GROUP_ROSTER_UPDATE")
  check(Printed("Grabby Thornwood|r is in your group"), "nor does joining my group go unnoticed")
  GROUP = {}
  FireEvent("GROUP_ROSTER_UPDATE")
  TARGET = { guid = "Player-11", name = "Solo", player = true }
  check(TLN.SafeUnitName("target") == "Solo", "a player with no surname keeps the one name")
  local real = UnitName
  UnitName = function() return "Grabby Thornwood", "Thornwood" end
  check(TLN.SafeUnitName("target") == "Grabby Thornwood", "a surname already in the name isn't added twice")
  UnitName = function() return "Grabby", "Hidden" end
  SECRETS.Hidden = true
  check(TLN.SafeUnitName("target") == nil, "a hidden surname means no name, not half of one")
  UnitName, SECRETS.Hidden, TARGET = real, nil, nil
end
