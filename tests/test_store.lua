-- Store permissions, migration, retention and sync.

local ns = LoadAddon()
local DAY = 86400

-- Migration of a save from the early blacklist-only build
Boot({ entries = { oldguy = {
  name = "Oldguy", class = "", guild = "", reasons = { grief = true }, severity = "avoid", status = "active",
  addedBy = "Officerguy", added = NOW - 100, updated = NOW - 100, updatedBy = "Officerguy", reports = {},
} } })
RunTimers()
local TLN, Store, AN = ns.TLN, ns.Store, ns.TLN.Announcements
check(TLN_DB.entries == nil, "old blacklist table is removed")
check(TLN.Blacklist.Find("Oldguy") and Store.Get("blacklist", "oldguy").severity == "avoid", "early-build blacklist entries carried over")

-- Announcements: officers only
local a = AN.Save(nil, "Raid times", "Thursday 8pm\nSunday 7pm", true)
check(a and a.pinned and a.body:find("\n"), "officer posts a pinned announcement with line breaks")
SetMe("Memberlass", 4)
check(AN.Save(nil, "Hi", "x") == nil, "member can't post locally")
Receive(ns, "announcements", "fake1", { title = "Fake", body = "", posted = NOW, author = "Memberlass", updated = NOW, updatedBy = "Memberlass" }, "GUILD", "Memberlass-")
check(AN.Get("fake1") == nil, "member's announcement is ignored by others")
Receive(ns, "announcements", "real1", { title = "Welcome", body = "Hello", posted = NOW + 5, author = "Otherofficer", updated = NOW + 5, updatedBy = "Otherofficer" }, "GUILD", "Otherofficer-")
check(AN.Get("real1") ~= nil, "officer's announcement is accepted")
check(Printed("New announcement"), "new announcement is mentioned in chat")
check(AN.List()[1].id == a.id, "pinned announcements come first")
check(AN.UnreadCount() == 1, "the received one is unread")
Receive(ns, "announcements", "old1", { title = "Ancient", posted = NOW - 400 * DAY, updated = NOW - 400 * DAY, updatedBy = "Otherofficer" }, "WHISPER", "Otherofficer-")
check(AN.Get("old1") == nil, "expired announcements aren't accepted")

-- Profiles: owners (and officers) only
local function profile(owner, fields)
  local p = { owner = owner, name = owner, main = "", role = "", spec = "", availability = "", about = "", class = "Priest", level = 60, profs = {}, updated = NOW, updatedBy = owner }
  for k, v in pairs(fields or {}) do p[k] = v end
  return p
end
Receive(ns, "profiles", "altylass", profile("Altylass", { main = "Memberlass", role = "healer", updated = NOW + 10, updatedBy = "Altylass" }), "GUILD", "Altylass-")
check(Store.Get("profiles", "altylass") and Store.Get("profiles", "altylass").role == "healer", "owner's profile is accepted")
Receive(ns, "profiles", "altylass", profile("Altylass", { role = "tank", updated = NOW + 20, updatedBy = "Memberlass" }), "GUILD", "Memberlass-")
check(Store.Get("profiles", "altylass").role == "healer", "someone else can't edit your profile")
Receive(ns, "profiles", "altylass", profile("Altylass", { role = "dps", updated = NOW + 30, updatedBy = "Otherofficer" }), "WHISPER", "Altylass-")
check(Store.Get("profiles", "altylass").role == "dps", "officers can tidy up a profile")
Receive(ns, "profiles", "bob", profile("Altylass", { updatedBy = "Altylass" }), "GUILD", "Altylass-")
check(Store.Get("profiles", "bob") == nil, "profile filed under someone else's name is rejected")
check(TLN.Profiles.MainKey("Altylass") == "altylass", "alt link cleared when an officer edit removed it")

-- Local permission check
SetMe("Memberlass", 4)
check(Store.Put("profiles", "altylass", profile("Altylass")) == nil, "a member can't save someone else's profile")

-- Delta sync: answer a request with only newer records
SetMe("Officerguy", 1)
RunTimers() -- let earlier changes finish sending
ClearSent()
ns.Sync.OnAddonMessage("TLN", "Qbl:" .. (NOW + 10 * DAY) .. ",an:0,pr:0", "GUILD", "Memberlass-")
RunTimers()
check(SENT[1] and SENT[1].msg == "Smemberlass" and SENT[1].channel == "GUILD", "responder tells the guild it's answering")
local recs = SentRecords(ns)
local codes = {}
for _, r in ipairs(recs) do
  codes[r.code] = (codes[r.code] or 0) + 1
  check(r.channel == "WHISPER" and r.target == "Memberlass-", "sync reply is whispered to the requester")
end
check(codes.bl == nil, "records the requester already has aren't resent")
check((codes.an or 0) >= 2 and (codes.pr or 0) >= 1, "newer announcements and profiles are sent")

-- Stand down when someone else answers first
ClearSent()
ns.Sync.OnAddonMessage("TLN", "Qbl:0", "GUILD", "Memberlass-")
ns.Sync.OnAddonMessage("TLN", "Smemberlass", "GUILD", "Otherofficer-")
RunTimers()
check(#SENT == 0, "stands down when another member answers first")

-- When someone answers us, we send back what we've changed since our last sync
ClearSent()
ns.Sync.Request(false)
RunTimers()
check(SENT[1].msg:sub(1, 1) == "Q" and SENT[2].msg:sub(1, 1) == "R" and SENT[2].channel == "OFFICER", "officers ask on both guild and officer channels")
ClearSent()
ns.Sync.OnAddonMessage("TLN", "Sofficerguy", "GUILD", "Memberlass-")
RunTimers()
local pushed = SentRecords(ns)
check(#pushed > 0 and pushed[1].target == "Memberlass-", "our changes are pushed to whoever answered")

-- Officer-scope requests from members are ignored
ClearSent()
ns.Sync.OnAddonMessage("TLN", "Rbl:0", "OFFICER", "Memberlass-")
RunTimers()
check(#SENT == 0, "officer-only sync request from a member is ignored")

-- Version notice
local function ToGuild()
  local out = {}
  for _, s in ipairs(SENT) do if s.channel == "GUILD" then out[#out + 1] = s end end
  return out
end
RunTimers()
ClearSent()
ClearPrints()
ns.Sync.OnAddonMessage("TLN", "V0.1.0", "GUILD", "Altylass-")
ns.Sync.OnAddonMessage("TLN", "V0.1.0", "GUILD", "Memberlass-")
RunTimers()
check(#ToGuild() == 1 and ToGuild()[1].msg == "V" .. TLN.VERSION,
  "someone on an older version is told ours, once")
check(not Printed("is out"), "an older version doesn't make us think we're behind")
ClearSent()
ns.Sync.OnAddonMessage("TLN", "V0.1.0", "GUILD", "Otherofficer-")
ns.Sync.OnAddonMessage("TLN", "V" .. TLN.VERSION, "GUILD", "Memberlass-")
RunTimers()
check(#ToGuild() == 0, "no reply again within a minute, or once someone else has replied")
SetNow(NOW + 120)
ns.Sync.OnAddonMessage("TLN", "V0.1.0", "GUILD", "Otherofficer-")
ns.Sync.OnAddonMessage("TLN", "V" .. TLN.VERSION, "GUILD", "Memberlass-")
RunTimers()
check(#ToGuild() == 0, "someone else on our version answering first means we stay quiet")
ns.Sync.OnAddonMessage("TLN", "V9.9.9", "WHISPER", "Memberlass-")
check(not Printed("is out"), "version notices only count from the guild channel")
ns.Sync.OnAddonMessage("TLN", "V9.9.9", "GUILD", "Memberlass-")
check(Printed("Version 9.9.9 is out") and Printed("CurseForge app") and Printed("curseforge.com/wow/addons/the%-lord%-nelson") and TLN.newerVersion == "9.9.9",
  "told when the guild is on a newer version, and where to get it")
ClearPrints()
ns.Sync.OnAddonMessage("TLN", "V9.9.10", "GUILD", "Altylass-")
check(not Printed("is out"), "told only once a session")
SetNow(NOW - 120)

-- Who's running the addon
SetNow(NOW + 1000)
ClearSent()
local Sync = ns.Sync
ns.Sync.OnAddonMessage("TLN", "V0.1.0", "GUILD", "Otherofficer-")
RunTimers()
local hello
for _, s in ipairs(SENT) do if s.channel == "WHISPER" then hello = s end end
check(hello and hello.msg == "H" .. TLN.VERSION and hello.target == "Otherofficer-", "someone saying V is whispered our version")
local v, older = Sync.UserVersion("Otherofficer")
check(v == "0.1.0" and older == true, "and we know they're running an older version")
check(Sync.UserVersion("Officerguy") == TLN.VERSION, "we're always running it")
ClearSent()
ns.Sync.OnAddonMessage("TLN", "V0.1.0", "GUILD", "Otherofficer-")
RunTimers()
local again = 0
for _, s in ipairs(SENT) do if s.channel == "WHISPER" then again = again + 1 end end
check(again == 0, "but not again within five minutes")
ClearPrints()
ns.Sync.OnAddonMessage("TLN", "H99.0.0", "WHISPER", "Memberlass-")
v, older = Sync.UserVersion("Memberlass")
check(v == "99.0.0" and older == false and not Printed("is out"), "a whispered H is noted, without an update notice")
ns.Sync.OnAddonMessage("TLN", "H1.0.0", "GUILD", "Memberlass-")
check(Sync.UserVersion("Memberlass") == "99.0.0", "H only counts whispered")
ns.Sync.OnAddonMessage("TLN", "Hrubbish", "WHISPER", "Memberlass-")
check(Sync.UserVersion("Memberlass") == "99.0.0", "something that isn't a version is ignored")
SetNow(NOW + 120)
ROSTER[3][3] = false -- Otherofficer offline
FireEvent("GUILD_ROSTER_UPDATE")
check(Sync.UserVersion("Otherofficer") == nil and Sync.UserVersion("Memberlass") ~= nil, "forgotten when they go offline")
SetNow(NOW - 1120)

-- Retention
Store.All("announcements").stale = { id = "stale", title = "Stale", pinned = false, updated = NOW - 200 * DAY }
Store.All("announcements").pinnedold = { id = "pinnedold", title = "Rules", pinned = true, updated = NOW - 400 * DAY }
Store.Prune()
check(Store.All("announcements").stale == nil, "old announcements are pruned")
check(Store.All("announcements").pinnedold ~= nil, "pinned announcements are kept")

-- The catch-up request lists every guild collection's latest change in one addon message, which
-- the game limits to 255 bytes. Check it still fits with every collection at its longest.
local Store = ns.Store
local guildCols = 0
for name, def in pairs(Store.defs) do
  if def.channel == "GUILD" then
    guildCols = guildCols + 1
    Store.All(name).sizecheck = { id = "sizecheck", updated = 9999999999 }
  end
end
RunTimers()
ClearSent()
ns.Sync.Request(false)
RunTimers()
local q
for _, m in ipairs(SENT) do if m.msg:sub(1, 1) == "Q" then q = m.msg end end
check(q and #q <= 255, "the catch-up request fits in one message (" .. (q and #q or 0) .. " bytes, "
  .. guildCols .. " collections)")
for name in pairs(Store.defs) do Store.All(name).sizecheck = nil end
