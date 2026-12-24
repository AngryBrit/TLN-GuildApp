-- Raid leaders: the guild's raid leader rank (TLN.RAID_LEADER_RANK) runs events, not loot or anything else.
-- Officers' copies mirror the rank in the raidleaders collection, for 2.23.0 copies and for when someone
-- stepped down.

ROSTER[#ROSTER + 1] = { "Raidlead Morrow-", 2, true }
ROSTER[#ROSTER + 1] = { "Spareguy Penrose-", 3, true }
local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, EV, RL, Store = ns.TLN, ns.TLN.Events, ns.TLN.RaidLeaders, ns.Store
local DAY = 86400

local function event(title, by, extra)
  local r = { title = title, kind = "raid", start = NOW + 2 * DAY, duration = 180, need = {}, updated = NOW, updatedBy = by }
  for k, v in pairs(extra or {}) do r[k] = v end
  return r
end

-- Changes someone's rank in the game, and the roster update that follows.
local function setRank(name, rank)
  for _, r in ipairs(ROSTER) do if r[1] == name .. "-" then r[2] = rank end end
  FireEvent("GUILD_ROSTER_UPDATE")
end

-- Who counts
check(TLN.RAID_LEADER_RANK == 2, "the third rank down is the raid leader rank")
check(TLN.IsRaidLeader("Raidlead Morrow") and not TLN.IsOfficer("Raidlead Morrow"), "the raid leader rank counts")
check(TLN.IsRaidLeader("Officerguy Steele") and TLN.IsRaidLeader("Otherofficer Quayle"), "and officers do too")
check(not TLN.IsRaidLeader("Spareguy Penrose") and not TLN.IsRaidLeader("Memberlass Hart"), "lower ranks don't")
check(not TLN.IsRaidLeader("Nobody Here"), "nor does anyone outside the guild")
check(TLN.RankIndex("Raidlead Morrow") == 2 and TLN.RankIndex("Nobody Here") == nil, "rank numbers from the roster")
local list = RL.List()
check(#list == 1 and list[1].name == "Raidlead Morrow", "the list is the raid leader rank, without officers")

-- An officer's copy mirrors the rank, for copies on 2.23.0
local rl = Store.Get("raidleaders", "raidlead morrow")
check(rl and rl.name == "Raidlead Morrow" and rl.updatedBy == "Officerguy Steele", "an officer's copy records the raid leader rank")
check(Store.Get("raidleaders", "officerguy steele") == nil and Store.Get("raidleaders", "spareguy penrose") == nil,
  "and no one else: officers count anyway, and lower ranks don't")
check(ns.Sync.RequestKind(Store.Def("raidleaders")) == "U", "asked for in U (Q is frozen)")
ClearSent()
check(RL.Mirror() == 0, "mirroring again changes nothing")
RunTimers()
check(#SentRecords(ns) == 0, "and sends nothing")

-- A raid leader runs events
SetMe("Raidlead Morrow", 2)
check(TLN.IAmRaidLeader() and not TLN.IAmOfficer(), "I'm a raid leader, not an officer")
check(RL.Mirror() == 0, "a raid leader's copy doesn't mirror anything")
local e = EV.Save(nil, { title = "Hyjal Summit", kind = "raid", start = NOW + 2 * DAY, duration = 180, need = { tank = 2 } })
check(e and e.author == "Raidlead Morrow", "a raid leader creates an event")
check(EV.Save(e.id, { title = "Hyjal Summit (moved)", kind = "raid", start = NOW + 3 * DAY, duration = 180 }), "and changes it")
local s = EV.SaveSeries(nil, { title = "Weekly Onyxia", kind = "raid", start = NOW + DAY, duration = 120, every = 7 })
check(s and #Store.List("events", function(x) return x.series ~= "" and x.series ~= nil end) > 0,
  "and creates a repeating event, with its dates")
GROUP, IN_RAID = { "Memberlass Hart" }, true
check(EV.TakeAttendance(e.id) and #EV.Get(e.id).attended == 2, "takes attendance")
GROUP, IN_RAID = {}, false
check(EV.SetStandby(e.id, "Memberlass Hart", true), "puts people on standby")
EV.SetCancelled(e.id, true)
check(EV.Get(e.id).cancelled, "cancels it")
EV.SetCancelled(e.id, false)

-- ...and nothing else
check(select(2, TLN.Loot.Save(nil, { item = "Ashjre'thul", player = "Memberlass Hart" })) == "Only officers can record loot.",
  "a raid leader doesn't record loot by hand")
check(select(2, TLN.Announcements.Save(nil, "Hi", "There")) == "Only officers can post announcements.",
  "nor post announcements")
check(select(2, TLN.Recruitment.Save({ name = "Newbie Fairweather" })) == "Only officers can use recruitment.",
  "nor use recruitment")

-- A lower rank can't
SetMe("Spareguy Penrose", 3)
check(not TLN.IAmRaidLeader(), "a member below the raid leader rank isn't a raid leader")
check(select(2, EV.Save(nil, { title = "Mine", start = NOW + DAY })) == "Only officers and raid leaders can create events.",
  "so they can't create events")
check(Store.HeldCount() == 0, "and their own refused event isn't held")

-- Everyone else takes a raid leader's events
SetMe("Officerguy Steele", 1)
Receive(ns, "events", "rl-live", event("Live raid", "Raidlead Morrow"), "GUILD", "Raidlead Morrow-")
check(EV.Get("rl-live") ~= nil, "a raid leader's live event is taken")
Receive(ns, "events", "rl-relay", event("Relayed raid", "Raidlead Morrow"), "WHISPER", "Memberlass Hart-")
check(EV.Get("rl-relay") ~= nil, "and one relayed in a catch-up")
Receive(ns, "events", "out-live", event("Outsider raid", "Nobody Here"), "GUILD", "Nobody Here-")
check(EV.Get("out-live") == nil and Store.HeldCount() == 0, "someone outside the guild is refused outright")
Receive(ns, "events", "low-relay", event("Low relayed", "Spareguy Penrose"), "WHISPER", "Memberlass Hart-")
check(EV.Get("low-relay") == nil and Store.HeldCount() == 1, "a lower rank's relayed event is held back")

-- Promoted, but our roster hasn't caught up: their event is held, not lost
Receive(ns, "events", "promo", event("Promotion raid", "Spareguy Penrose"), "GUILD", "Spareguy Penrose-")
check(EV.Get("promo") == nil and Store.HeldCount() == 2, "and so is a live one")
FireEvent("GUILD_ROSTER_UPDATE")
check(EV.Get("promo") == nil and Store.HeldCount() == 2, "still a lower rank: still held")
local guildName = GUILD_NAME
GUILD_NAME = nil -- a loading screen: out of the guild for a moment, and the roster's empty
FireEvent("GUILD_ROSTER_UPDATE")
check(not TLN.RosterLoaded() and Store.HeldCount() == 2, "an empty roster doesn't throw them away")
Receive(ns, "events", "loading", event("Loading raid", "Raidlead Morrow"), "GUILD", "Raidlead Morrow-")
check(Store.HeldCount() == 3, "and what arrives meanwhile is held, not refused")
GUILD_NAME = guildName
FireEvent("GUILD_ROSTER_UPDATE")
check(EV.Get("loading") ~= nil and Store.HeldCount() == 2, "once the roster's back, it's taken")
setRank("Spareguy Penrose", 2)
check(EV.Get("promo") ~= nil and EV.Get("low-relay") ~= nil and Store.HeldCount() == 0,
  "once the roster shows the promotion, both are taken")
RunTimers()
check(Store.Get("raidleaders", "spareguy penrose") ~= nil, "and an officer's copy records the new raid leader")
setRank("Spareguy Penrose", 3)
RunTimers()

-- Held records don't stay for ever, and the roster's asked for while they wait (every 30 seconds at most)
local asked = 0
local realRoster = C_GuildInfo.GuildRoster
C_GuildInfo.GuildRoster = function() asked = asked + 1 end
SetNow(NOW + 60)
Receive(ns, "events", "stale", event("Stale raid", "Spareguy Penrose"), "GUILD", "Spareguy Penrose-")
check(Store.HeldCount() == 1 and asked == 1, "held, and a fresh roster asked for")
FireEvent("GUILD_ROSTER_UPDATE")
check(asked == 1, "still held after the roster: not asked again straight away")
RunTimers()
check(asked == 2, "but asked again once the 30 seconds are up")
C_GuildInfo.GuildRoster = realRoster
SetNow(NOW + Store.HOLD_SECONDS + 1)
FireEvent("GUILD_ROSTER_UPDATE")
check(Store.HeldCount() == 0 and EV.Get("stale") == nil, "and dropped after a while")
RunTimers()

-- A record alone never lets anyone in: the rank decides
SetMe("Memberlass Hart", 4)
Receive(ns, "raidleaders", "spareguy penrose", { name = "Spareguy Penrose", updated = NOW, updatedBy = "Otherofficer Quayle" },
  "GUILD", "Otherofficer Quayle-")
check(Store.Get("raidleaders", "spareguy penrose") ~= nil and not TLN.IsRaidLeader("Spareguy Penrose"),
  "a raid leader named by hand (by a 2.23.0 officer) without the rank isn't one")
Receive(ns, "events", "named", event("Named raid", "Spareguy Penrose"), "GUILD", "Spareguy Penrose-")
check(EV.Get("named") == nil, "so their events are refused")
RunTimers()
check(Store.Get("raidleaders", "spareguy penrose") ~= nil, "a member's copy doesn't undo an officer's record")
SetNow(NOW + Store.HOLD_SECONDS + 1)
FireEvent("GUILD_ROSTER_UPDATE")
RunTimers()

-- An officer's copy undoes it, once its roster is newer than the record
SetMe("Officerguy Steele", 1)
ClearSent()
FireEvent("GUILD_ROSTER_UPDATE")
RunTimers()
check(Store.Get("raidleaders", "spareguy penrose") == nil, "an officer's copy undoes it")
local sent = SentRecords(ns)
check(#sent == 1 and sent[1].code == "rl" and sent[1].rec.deleted and sent[1].channel == "GUILD", "and tells the guild")
SetNow(NOW + 5)
Receive(ns, "raidleaders", "memberlass hart", { name = "Memberlass Hart", updated = NOW, updatedBy = "Otherofficer Quayle" },
  "GUILD", "Otherofficer Quayle-")
check(RL.Mirror() == 0 and Store.Get("raidleaders", "memberlass hart") ~= nil,
  "but not one another officer made after our last roster: theirs may be newer")
SetNow(NOW + 60)
FireEvent("GUILD_ROSTER_UPDATE", true)
RunTimers()
check(Store.Get("raidleaders", "memberlass hart") ~= nil, "a roster update that only says ours is out of date doesn't count")
SetNow(NOW + 60)
TLN.AskRosterNow()
FireEvent("GUILD_ROSTER_UPDATE", true)
RunTimers()
check(Store.All("raidleaders")["memberlass hart"].deleted, "unless it answers a request of ours")
Receive(ns, "raidleaders", "memberlass hart", { name = "Memberlass Hart", updated = NOW + 1, updatedBy = "Otherofficer Quayle" },
  "GUILD", "Otherofficer Quayle-")
SetNow(NOW + 5)
FireEvent("GUILD_ROSTER_UPDATE")
RunTimers()
local hand =Store.All("raidleaders")["memberlass hart"]
check(hand.deleted and hand.till == 0, "with a fresh roster it does; they never had the rank")
Receive(ns, "events", "hand-relay", event("Hand raid", "Memberlass Hart"), "WHISPER", "Otherofficer Quayle-")
check(EV.Get("hand-relay") == nil, "and their relayed events are refused")

-- Officers with different officer rank settings still agree
TLN_DB.settings.officerRank = 0
SetMe("Otherofficer Quayle", 0)
check(RL.Mirror() == 1 and Store.Get("raidleaders", "officerguy steele") ~= nil,
  "an officer whose setting makes a rank-1 member a raid leader records them")
TLN_DB.settings.officerRank = 1
SetMe("Officerguy Steele", 1)
check(RL.Mirror() == 0 and Store.Get("raidleaders", "officerguy steele") ~= nil,
  "and an officer with the usual setting leaves that alone: they have the rank either way")

-- Held records are capped per author
local heldBeforeSpam = Store.HeldCount()
for i = 1, 25 do
  Receive(ns, "events", "spam" .. i, event("Spam " .. i, "Spareguy Penrose"), "GUILD", "Spareguy Penrose-")
end
check(Store.HeldCount() == heldBeforeSpam + Store.HOLD_PER_AUTHOR, "one author can't fill the hold")
SetNow(NOW + Store.HOLD_SECONDS + 1)
FireEvent("GUILD_ROSTER_UPDATE")
RunTimers()
check(Store.HeldCount() == 0, "and they're dropped after a while")

-- Demoted: what they did before still comes through a catch-up, nothing after
FireEvent("GUILD_ROSTER_UPDATE") -- a sighting at the rank right now
local lastSeen = NOW
local before = NOW - 300
SetNow(NOW + 2 * DAY)
setRank("Raidlead Morrow", 3)
RunTimers()
local tomb = Store.All("raidleaders")["raidlead morrow"]
check(tomb and tomb.deleted and tomb.updated > NOW - 60 and tomb.till == lastSeen,
  "an officer's copy records until when they had the rank")
check(not TLN.IsRaidLeader("Raidlead Morrow") and #RL.List() == 0, "they're a member again")
Receive(ns, "events", "late-live", event("Late raid", "Raidlead Morrow", { updated = NOW }), "GUILD", "Raidlead Morrow-")
check(EV.Get("late-live") == nil, "their live events are refused now")
Receive(ns, "events", "old-relay", event("Old raid", "Raidlead Morrow", { updated = before }), "WHISPER", "Memberlass Hart-")
check(EV.Get("old-relay") ~= nil, "one they made while they were a raid leader still comes through a catch-up")
local heldBefore = Store.HeldCount()
Receive(ns, "events", "new-relay", event("New raid", "Raidlead Morrow", { updated = NOW }), "WHISPER", "Memberlass Hart-")
check(EV.Get("new-relay") == nil, "one made after they stepped down doesn't")
Receive(ns, "events", "slack-in", event("Just after", "Raidlead Morrow", { updated = lastSeen + 1800 }), "WHISPER", "Memberlass Hart-")
Receive(ns, "events", "slack-out", event("Hours after", "Raidlead Morrow", { updated = lastSeen + 7200 }), "WHISPER", "Memberlass Hart-")
check(EV.Get("slack-in") ~= nil and EV.Get("slack-out") == nil, "an hour's grace after they were last seen at the rank, no more")
SetMe("Raidlead Morrow", 3)
check(EV.Save(nil, { title = "Mine", start = NOW + DAY }) == nil, "and they can't create events any more")
SetMe("Officerguy Steele", 1)
setRank("Raidlead Morrow", 2)
RunTimers()
local again = Store.Get("raidleaders", "raidlead morrow")
check(again and again.seen > NOW - 60, "promoted again: recorded again, with when an officer saw them at the rank")
local logged = #TLN.Audit.List("raidlead morrow")
SetNow(NOW + RL.REFRESH + 1)
FireEvent("GUILD_ROSTER_UPDATE")
RunTimers()
check(Store.Get("raidleaders", "raidlead morrow").seen > NOW - 60, "an officer's copy brings that up to date daily")
check(#TLN.Audit.List("raidlead morrow") == logged, "without filling the officer log")
ClearSent()
FireEvent("GUILD_ROSTER_UPDATE")
RunTimers()
check(#SentRecords(ns) == 0, "and not more often")

-- Catch-up sends raid leaders before events, so their events aren't refused for arriving first
ClearSent()
ns.Sync.OnAddonMessage("TLN", "Qbl:0", "GUILD", "Memberlass Hart-")
RunTimers()
local firstRl, firstEv
for i, rec in ipairs(SentRecords(ns)) do
  if rec.code == "rl" and not firstRl then firstRl = i end
  if rec.code == "ev" and not firstEv then firstEv = i end
end
check(firstRl and firstEv and firstRl < firstEv, "catch-up sends raid leaders first")

-- A copy that never saw them at the rank goes by an officer's tombstone
local ns2 = LoadAddon()
local tombCopy = {}
for k, v in pairs(tomb) do tombCopy[k] = v end
setRank("Raidlead Morrow", 3)
local liveSeen = NOW - DAY
local db2 = { data = { raidleaders = { ["raidlead morrow"] = tombCopy,
  ["spareguy penrose"] = { id = "spareguy penrose", name = "Spareguy Penrose", seen = liveSeen, updated = liveSeen,
    updatedBy = "Otherofficer Quayle" } } } }
Boot(db2)
RunTimers()
local sp = db2.data.raidleaders["spareguy penrose"]
check(sp.deleted and sp.till == liveSeen,
  "an officer's tombstone keeps when another officer saw them at the rank, though this one never did")
check(db2.raidLeaderSeen["raidlead morrow"] == nil, "this copy never saw them at the rank")
Receive(ns2, "events", "old-relay", event("Old raid", "Raidlead Morrow", { updated = before }), "WHISPER", "Memberlass Hart-")
check(ns2.TLN.Events.Get("old-relay") ~= nil, "but takes what they did then from the officer's tombstone")
Receive(ns2, "events", "new-relay", event("New raid", "Raidlead Morrow", { updated = NOW }), "WHISPER", "Memberlass Hart-")
check(ns2.TLN.Events.Get("new-relay") == nil, "and not what came after")
db2.data.raidleaders["raidlead morrow"].till = nil
Receive(ns2, "events", "old-relay2", event("Old raid 2", "Raidlead Morrow", { updated = before }), "WHISPER", "Memberlass Hart-")
check(ns2.TLN.Events.Get("old-relay2") == nil, "a tombstone without till (passed on by 2.23.0) proves nothing")
db2.data.raidleaders["raidlead morrow"] = { id = "raidlead morrow", name = "Raidlead Morrow", updated = NOW,
  updatedBy = "Otherofficer Quayle" }
Receive(ns2, "events", "old-relay3", event("Old raid 3", "Raidlead Morrow", { updated = before }), "WHISPER", "Memberlass Hart-")
check(ns2.TLN.Events.Get("old-relay3") == nil, "nor does a live record without seen (named by hand on 2.23.0)")
setRank("Raidlead Morrow", 2)

-- Updating from an older version asks for events again from when raid leaders came in
SetNow(RL.RELEASED + 30 * DAY)
local ns3 = LoadAddon()
local db = { raidLeadersRewound = true, rewind = { marks = { ev = RL.RELEASED, es = RL.RELEASED }, version = "2.23.0" },
  data = { events = { newest = event("Newest", "Officerguy Steele", { updated = NOW, id = "newest" }) } } }
local bootedAt = NOW
Boot(db)
RunTimers()
check(db.raidLeaderRankRewound and db.rewind and db.rewind.marks.ev == RL.RELEASED and db.rewind.marks.es == RL.RELEASED
  and db.rewind.marks.lo == nil and db.rewind.version == "2.24.0" and db.rewind.set == bootedAt,
  "an update from 2.23.0 asks for events again too")
check(db.raidLeadersRewound == nil, "and forgets 2.23.0's flag")
ClearSent()
ns3.Sync.Request(false)
RunTimers()
check(SENT[1].msg:find("ev:" .. RL.RELEASED, 1, true) ~= nil, "from when raid leaders came in, not the newest event held")
ns3.Sync.OnAddonMessage("TLN", "V2.23.0", "GUILD", "Memberlass Hart-")
ns3.Sync.OnAddonMessage("TLN", "Sofficerguy steele", "GUILD", "Memberlass Hart-")
RunTimers()
check(db.rewind ~= nil, "an answer from 2.23.0 doesn't count: it refused some of them too")
ClearSent()
ns3.Sync.Request(false)
RunTimers()
ns3.Sync.OnAddonMessage("TLN", "V2.24.0", "GUILD", "Otherofficer Quayle-")
ns3.Sync.OnAddonMessage("TLN", "Sofficerguy steele", "GUILD", "Otherofficer Quayle-")
RunTimers()
check(db.rewind ~= nil, "nor does one on the new version straight away: it may still be catching up itself")
SetNow(NOW + ns3.Sync.REWIND_HOLD)
ClearSent()
ns3.Sync.Request(false)
RunTimers()
check(SENT[1].msg:find("ev:" .. RL.RELEASED, 1, true) ~= nil, "so it keeps asking")
ns3.Sync.OnAddonMessage("TLN", "V2.24.0", "GUILD", "Otherofficer Quayle-")
ns3.Sync.OnAddonMessage("TLN", "Sofficerguy steele", "GUILD", "Otherofficer Quayle-")
RunTimers()
check(db.rewind == nil, "a few days on, an answer from the new version ends it")
ClearSent()
ns3.Sync.Request(false)
RunTimers()
check(SENT[1].msg:find("ev:" .. (RL.RELEASED + 30 * DAY), 1, true) ~= nil, "after that, catch-up carries on from the newest event")
Boot(db)
check(db.rewind == nil and db.raidLeaderRankRewound, "and it's only asked once")
