-- Raid leaders: officers name them, the list syncs, and they run events (not loot or anything else).

ROSTER[#ROSTER + 1] = { "Raidlead Morrow-", 3, true }
ROSTER[#ROSTER + 1] = { "Spareguy Penrose-", 4, true }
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

-- Not a raid leader yet: a member like any other
SetMe("Raidlead Morrow", 3)
check(not TLN.IAmRaidLeader(), "a member isn't a raid leader until an officer says so")
check(select(2, EV.Save(nil, { title = "Hyjal Summit", start = NOW + DAY })) == "Only officers and raid leaders can create events.",
  "so they can't create events")
SetMe("Officerguy Steele", 1)
Receive(ns, "events", "early", event("Early raid", "Raidlead Morrow"), "GUILD", "Raidlead Morrow-")
check(EV.Get("early") == nil, "and others refuse their events")

-- Only officers choose raid leaders
SetMe("Memberlass Hart", 4)
check(select(2, RL.Set("Raidlead Morrow", true)) == "Only officers can choose raid leaders.", "a member can't make a raid leader")
SetMe("Officerguy Steele", 1)
Receive(ns, "raidleaders", "memberlass hart", { name = "Memberlass Hart", updated = NOW, updatedBy = "Memberlass Hart" },
  "GUILD", "Memberlass Hart-")
check(not TLN.IsRaidLeader("Memberlass Hart"), "a member's own say-so is refused")
check(select(2, RL.Set("Otherofficer Quayle", true)) == "Otherofficer Quayle is an officer, so they can run raids already.",
  "officers aren't named: they count anyway")
check(select(2, RL.Set("Nobody Here", true)) == "There's no one called Nobody Here in the guild.", "only guild members")

ClearSent()
local r = RL.Set("Raidlead Morrow", true)
check(r and r.id == "raidlead morrow" and r.name == "Raidlead Morrow", "an officer makes a member a raid leader")
RunTimers()
local sent = SentRecords(ns)
check(#sent == 1 and sent[1].code == "rl" and sent[1].channel == "GUILD", "the whole guild is told")
check(TLN.IsRaidLeader("Raidlead Morrow") and TLN.IsRaidLeader("Officerguy Steele"), "raid leaders, and officers, count")
check(not TLN.IsRaidLeader("Memberlass Hart"), "other members don't")
check(RL.Set("Raidlead Morrow", true) == r, "making them one again changes nothing")
check(#RL.List() == 1 and RL.IsNamed("raidlead") and not RL.IsNamed("Officerguy Steele"), "the list, by first name too")
check(ns.Sync.RequestKind(Store.Def("raidleaders")) == "U", "asked for in U (Q is frozen)")

-- A raid leader runs events
SetMe("Raidlead Morrow", 3)
check(TLN.IAmRaidLeader() and not TLN.IAmOfficer(), "I'm a raid leader, not an officer")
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
check(select(2, RL.Set("Spareguy Penrose", true)) == "Only officers can choose raid leaders.", "nor choose raid leaders")

-- Everyone else takes a raid leader's events
SetMe("Officerguy Steele", 1)
Receive(ns, "events", "rl-live", event("Live raid", "Raidlead Morrow"), "GUILD", "Raidlead Morrow-")
check(EV.Get("rl-live") ~= nil, "a raid leader's live event is taken")
Receive(ns, "events", "early", event("Early raid", "Raidlead Morrow", { updated = NOW + 1 }), "GUILD", "Raidlead Morrow-")
check(EV.Get("early") ~= nil, "including one sent again after it was refused")

-- Stepping down
SetNow(NOW + 600)
local before = NOW - 300
check(RL.Set("Raidlead Morrow", false), "an officer stops someone being a raid leader")
check(not TLN.IsRaidLeader("Raidlead Morrow") and not RL.IsNamed("Raidlead Morrow") and #RL.List() == 0, "they're a member again")
check(select(2, RL.Set("Raidlead Morrow", false)) == "Raidlead Morrow isn't a raid leader.", "removing them twice says so")
Receive(ns, "events", "late-live", event("Late raid", "Raidlead Morrow", { updated = NOW }), "GUILD", "Raidlead Morrow-")
check(EV.Get("late-live") == nil, "their live events are refused now")
Receive(ns, "events", "old-relay", event("Old raid", "Raidlead Morrow", { updated = before }), "WHISPER", "Memberlass Hart-")
check(EV.Get("old-relay") ~= nil, "one they made while they were a raid leader still comes through a catch-up")
Receive(ns, "events", "new-relay", event("New raid", "Raidlead Morrow", { updated = NOW }), "WHISPER", "Memberlass Hart-")
check(EV.Get("new-relay") == nil, "one made after they stepped down doesn't")
SetMe("Raidlead Morrow", 3)
check(EV.Save(nil, { title = "Mine", start = NOW + DAY }) == nil, "and they can't create events any more")
SetMe("Officerguy Steele", 1)
check(RL.Set("Raidlead Morrow", true) and TLN.IsRaidLeader("Raidlead Morrow"), "they can be made one again")

-- Catch-up sends raid leaders before events, so their events aren't refused for arriving first
RunTimers()
ClearSent()
ns.Sync.OnAddonMessage("TLN", "Qbl:0", "GUILD", "Memberlass Hart-")
RunTimers()
local firstRl, firstEv
for i, rec in ipairs(SentRecords(ns)) do
  if rec.code == "rl" and not firstRl then firstRl = i end
  if rec.code == "ev" and not firstEv then firstEv = i end
end
check(firstRl and firstEv and firstRl < firstEv, "catch-up sends raid leaders first")

-- A fresh copy that's behind: learns the raid leader from the catch-up, then takes their events
local ns2 = LoadAddon()
Boot({})
RunTimers()
check(ns2.TLN.Events.Get("rl-live") == nil, "a new copy starts empty")
for _, rec in ipairs(SentRecords(ns)) do
  Receive(ns2, ns2.Store.DefByCode(rec.code).name, rec.id, rec.rec, "WHISPER", "Otherofficer Quayle-")
end
check(ns2.TLN.IsRaidLeader("Raidlead Morrow") and ns2.TLN.Events.Get("rl-live") ~= nil, "and gets the raid leader's events")

-- Updating from an older version asks for events again from when raid leaders came in
SetNow(RL.RELEASED + 30 * DAY)
local ns3 = LoadAddon()
local db = { data = { events = { newest = event("Newest", "Officerguy Steele", { updated = NOW, id = "newest" }) } } }
Boot(db)
RunTimers()
check(db.raidLeadersRewound and db.rewind and db.rewind.marks.ev == RL.RELEASED and db.rewind.marks.es == RL.RELEASED
  and db.rewind.marks.lo == nil, "an update from an older version asks for events again")
ClearSent()
ns3.Sync.Request(false)
RunTimers()
check(SENT[1].msg:find("ev:" .. RL.RELEASED, 1, true) ~= nil, "from when raid leaders came in, not the newest event held")
ns3.Sync.OnAddonMessage("TLN", "V2.22.0", "GUILD", "Memberlass Hart-")
ns3.Sync.OnAddonMessage("TLN", "Sofficerguy steele", "GUILD", "Memberlass Hart-")
RunTimers()
check(db.rewind ~= nil, "an answer from an older version doesn't count: it hasn't got them either")
ClearSent()
ns3.Sync.Request(false)
RunTimers()
ns3.Sync.OnAddonMessage("TLN", "V2.23.0", "GUILD", "Otherofficer Quayle-")
ns3.Sync.OnAddonMessage("TLN", "Sofficerguy steele", "GUILD", "Otherofficer Quayle-")
RunTimers()
check(db.rewind == nil, "an answer from someone with raid leaders does")
ClearSent()
ns3.Sync.Request(false)
RunTimers()
check(SENT[1].msg:find("ev:" .. NOW, 1, true) ~= nil, "after that, catch-up carries on from the newest event")
Boot(db)
check(db.rewind == nil, "and it's only asked once")
