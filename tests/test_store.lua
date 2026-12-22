-- Store permissions, migration, retention and sync.

local ns = LoadAddon()
local DAY = 86400

-- Migration of a save from the early blacklist-only build
Boot({ entries = { ["oldguy moss"] = {
  name = "Oldguy Moss", class = "", guild = "", reasons = { grief = true }, severity = "avoid", status = "active",
  addedBy = "Officerguy Steele", added = NOW - 100, updated = NOW - 100, updatedBy = "Officerguy Steele", reports = {},
} } })
RunTimers()
local TLN, Store, AN = ns.TLN, ns.Store, ns.TLN.Announcements
check(TLN_DB.entries == nil, "old blacklist table is removed")
check(TLN.Blacklist.Find("Oldguy Moss") and Store.Get("blacklist", "oldguy moss").severity == "avoid", "early-build blacklist entries carried over")

-- Announcements: officers only
local a = AN.Save(nil, "Raid times", "Thursday 8pm\nSunday 7pm", true)
check(a and a.pinned and a.body:find("\n"), "officer posts a pinned announcement with line breaks")
SetMe("Memberlass Hart", 4)
check(AN.Save(nil, "Hi", "x") == nil, "member can't post locally")
Receive(ns, "announcements", "fake1", { title = "Fake", body = "", posted = NOW, author = "Memberlass Hart", updated = NOW, updatedBy = "Memberlass Hart" }, "GUILD", "Memberlass Hart-")
check(AN.Get("fake1") == nil, "member's announcement is ignored by others")
Receive(ns, "announcements", "real1", { title = "Welcome", body = "Hello", posted = NOW + 5, author = "Otherofficer Quayle", updated = NOW + 5, updatedBy = "Otherofficer Quayle" }, "GUILD", "Otherofficer Quayle-")
check(AN.Get("real1") ~= nil, "officer's announcement is accepted")
check(Printed("New announcement"), "new announcement is mentioned in chat")
check(AN.List()[1].id == a.id, "pinned announcements come first")
check(AN.UnreadCount() == 1, "the received one is unread")
Receive(ns, "announcements", "old1", { title = "Ancient", posted = NOW - 400 * DAY, updated = NOW - 400 * DAY, updatedBy = "Otherofficer Quayle" }, "WHISPER", "Otherofficer Quayle-")
check(AN.Get("old1") == nil, "expired announcements aren't accepted")

-- Profiles: owners (and officers) only
local function profile(owner, fields)
  local p = { owner = owner, name = owner, main = "", role = "", spec = "", availability = "", about = "", class = "Priest", level = 60, profs = {}, updated = NOW, updatedBy = owner }
  for k, v in pairs(fields or {}) do p[k] = v end
  return p
end
Receive(ns, "profiles", "altylass hart", profile("Altylass Hart", { main = "Memberlass Hart", role = "healer", updated = NOW + 10, updatedBy = "Altylass Hart" }), "GUILD", "Altylass Hart-")
check(Store.Get("profiles", "altylass hart") and Store.Get("profiles", "altylass hart").role == "healer", "owner's profile is accepted")
Receive(ns, "profiles", "altylass hart", profile("Altylass Hart", { role = "tank", updated = NOW + 20, updatedBy = "Memberlass Hart" }), "GUILD", "Memberlass Hart-")
check(Store.Get("profiles", "altylass hart").role == "healer", "someone else can't edit your profile")
Receive(ns, "profiles", "altylass hart", profile("Altylass Hart", { role = "dps", updated = NOW + 30, updatedBy = "Otherofficer Quayle" }), "WHISPER", "Altylass Hart-")
check(Store.Get("profiles", "altylass hart").role == "dps", "officers can tidy up a profile")
Receive(ns, "profiles", "bob", profile("Altylass Hart", { updatedBy = "Altylass Hart" }), "GUILD", "Altylass Hart-")
check(Store.Get("profiles", "bob") == nil, "profile filed under someone else's name is rejected")
check(TLN.Profiles.MainKey("Altylass Hart") == "altylass hart", "alt link cleared when an officer edit removed it")

-- Local permission check
SetMe("Memberlass Hart", 4)
check(Store.Put("profiles", "altylass hart", profile("Altylass Hart")) == nil, "a member can't save someone else's profile")

-- Delta sync: answer a request with only newer records
SetMe("Officerguy Steele", 1)
RunTimers() -- let earlier changes finish sending
ClearSent()
ns.Sync.OnAddonMessage("TLN", "Qbl:" .. (NOW + 10 * DAY) .. ",an:0,pr:0", "GUILD", "Memberlass Hart-")
RunTimers()
check(SENT[1] and SENT[1].msg == "Smemberlass hart" and SENT[1].channel == "GUILD", "responder tells the guild it's answering")
local recs = SentRecords(ns)
local codes = {}
for _, r in ipairs(recs) do
  codes[r.code] = (codes[r.code] or 0) + 1
  check(r.channel == "WHISPER" and r.target == "Memberlass Hart-", "sync reply is whispered to the requester")
end
check(codes.bl == nil, "records the requester already has aren't resent")
check((codes.an or 0) >= 2 and (codes.pr or 0) >= 1, "newer announcements and profiles are sent")

-- Stand down when someone else answers first
ClearSent()
ns.Sync.OnAddonMessage("TLN", "Qbl:0", "GUILD", "Memberlass Hart-")
ns.Sync.OnAddonMessage("TLN", "Smemberlass hart", "GUILD", "Otherofficer Quayle-")
RunTimers()
check(#SENT == 0, "stands down when another member answers first")

-- When someone answers us, we send back what we've changed since our last sync
ClearSent()
ns.Sync.Request(false)
RunTimers()
local asksR = false
for _, s in ipairs(SENT) do if s.msg:sub(1, 1) == "R" and s.channel == "OFFICER" then asksR = true end end
check(SENT[1].msg:sub(1, 1) == "Q" and asksR, "officers ask on both guild and officer channels")
ClearSent()
ns.Sync.OnAddonMessage("TLN", "Sofficerguy steele", "GUILD", "Memberlass Hart-")
RunTimers()
local pushed = SentRecords(ns)
check(#pushed > 0 and pushed[1].target == "Memberlass Hart-", "our changes are pushed to whoever answered")

-- Officer-scope requests from members are ignored
ClearSent()
ns.Sync.OnAddonMessage("TLN", "Rbl:0", "OFFICER", "Memberlass Hart-")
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
ns.Sync.OnAddonMessage("TLN", "V0.1.0", "GUILD", "Altylass Hart-")
ns.Sync.OnAddonMessage("TLN", "V0.1.0", "GUILD", "Memberlass Hart-")
RunTimers()
check(#ToGuild() == 1 and ToGuild()[1].msg == "V" .. TLN.VERSION,
  "someone on an older version is told ours, once")
check(not Printed("is out"), "an older version doesn't make us think we're behind")
ClearSent()
ns.Sync.OnAddonMessage("TLN", "V0.1.0", "GUILD", "Otherofficer Quayle-")
ns.Sync.OnAddonMessage("TLN", "V" .. TLN.VERSION, "GUILD", "Memberlass Hart-")
RunTimers()
check(#ToGuild() == 0, "no reply again within a minute, or once someone else has replied")
SetNow(NOW + 120)
ns.Sync.OnAddonMessage("TLN", "V0.1.0", "GUILD", "Otherofficer Quayle-")
ns.Sync.OnAddonMessage("TLN", "V" .. TLN.VERSION, "GUILD", "Memberlass Hart-")
RunTimers()
check(#ToGuild() == 0, "someone else on our version answering first means we stay quiet")
ns.Sync.OnAddonMessage("TLN", "V9.9.9", "WHISPER", "Memberlass Hart-")
check(not Printed("is out"), "version notices only count from the guild channel")
ns.Sync.OnAddonMessage("TLN", "V9.9.9", "GUILD", "Memberlass Hart-")
check(Printed("Version 9.9.9 is out") and Printed("CurseForge app") and Printed("curseforge.com/wow/addons/the%-lord%-nelson") and TLN.newerVersion == "9.9.9",
  "told when the guild is on a newer version, and where to get it")
ClearPrints()
ns.Sync.OnAddonMessage("TLN", "V9.9.10", "GUILD", "Altylass Hart-")
check(not Printed("is out"), "told only once a session")
SetNow(NOW - 120)

-- Who's running the addon
SetNow(NOW + 1000)
ClearSent()
local Sync = ns.Sync
ns.Sync.OnAddonMessage("TLN", "V0.1.0", "GUILD", "Otherofficer Quayle-")
RunTimers()
local hello
for _, s in ipairs(SENT) do if s.channel == "WHISPER" then hello = s end end
check(hello and hello.msg == "H" .. TLN.VERSION and hello.target == "Otherofficer Quayle-", "someone saying V is whispered our version")
local v, older = Sync.UserVersion("Otherofficer Quayle")
check(v == "0.1.0" and older == true, "and we know they're running an older version")
check(Sync.UserVersion("Officerguy Steele") == TLN.VERSION, "we're always running it")
ClearSent()
ns.Sync.OnAddonMessage("TLN", "V0.1.0", "GUILD", "Otherofficer Quayle-")
RunTimers()
local again = 0
for _, s in ipairs(SENT) do if s.channel == "WHISPER" then again = again + 1 end end
check(again == 0, "but not again within five minutes")
ClearPrints()
ns.Sync.OnAddonMessage("TLN", "H99.0.0", "WHISPER", "Memberlass Hart-")
v, older = Sync.UserVersion("Memberlass Hart")
check(v == "99.0.0" and older == false and not Printed("is out"), "a whispered H is noted, without an update notice")
ns.Sync.OnAddonMessage("TLN", "H1.0.0", "GUILD", "Memberlass Hart-")
check(Sync.UserVersion("Memberlass Hart") == "99.0.0", "H only counts whispered")
ns.Sync.OnAddonMessage("TLN", "Hrubbish", "WHISPER", "Memberlass Hart-")
check(Sync.UserVersion("Memberlass Hart") == "99.0.0", "something that isn't a version is ignored")
SetNow(NOW + 120)
ROSTER[3][3] = false -- Otherofficer Quayle offline
FireEvent("GUILD_ROSTER_UPDATE")
check(Sync.UserVersion("Otherofficer Quayle") == nil and Sync.UserVersion("Memberlass Hart") ~= nil, "forgotten when they go offline")
SetNow(NOW - 1120)

-- Retention
Store.All("announcements").stale = { id = "stale", title = "Stale", pinned = false, updated = NOW - 200 * DAY }
Store.All("announcements").pinnedold = { id = "pinnedold", title = "Rules", pinned = true, updated = NOW - 400 * DAY }
Store.Prune()
check(Store.All("announcements").stale == nil, "old announcements are pruned")
check(Store.All("announcements").pinnedold ~= nil, "pinned announcements are kept")

-- The catch-up request lists the guild collections' latest changes in one addon message, which the
-- game limits to 255 bytes. Q is frozen at the 17 collections it had in 2.20.0; newer guild
-- collections go in U. Check both still fit with every collection at its longest.
local Store = ns.Store
local guildCols, qCodes = 0, 0
for _ in pairs(ns.Sync.Q_CODES) do qCodes = qCodes + 1 end
check(qCodes == 17, "Q lists exactly the 17 collections it always has (never add to Sync.Q_CODES)")
for name, def in pairs(Store.defs) do
  if def.channel == "GUILD" then
    check(ns.Sync.RequestKind(def) == (ns.Sync.Q_CODES[def.code] and "Q" or "U"), "each guild collection is in Q or U")
    guildCols = guildCols + 1
    -- Ten digits, like every server time until 2286. (A bigger number would print as "….0" in the
    -- test's Lua, which the game doesn't do, and overstate the size.)
    Store.All(name).sizecheck = { id = "sizecheck", updated = 2147483647 }
  end
end
RunTimers()
ClearSent()
ns.Sync.Request(false)
RunTimers()
local q, u
for _, m in ipairs(SENT) do
  if m.msg:sub(1, 1) == "Q" then q = m.msg end
  if m.msg:sub(1, 1) == "U" then u = m.msg end
end
check(q and #q <= 255, "the catch-up request fits in one message (" .. (q and #q or 0) .. " bytes, "
  .. guildCols .. " collections)")
check(not u or #u <= 255, "and so do the newer collections' (" .. (u and #u or 0) .. " bytes)")
for name in pairs(Store.defs) do Store.All(name).sizecheck = nil end

-- Whispers to someone who's logged off: dropped, and the game's "isn't playing" line hidden
local Sync = ns.Sync
SetNow(NOW + 600) -- long enough that nobody has been heard from lately
RunTimers()
ClearSent()
local function SentTo(name)
  local n = 0
  for _, m in ipairs(SENT) do if m.channel == "WHISPER" and ns.TLN.Key(m.target) == ns.TLN.Key(name) then n = n + 1 end end
  return n
end
local NOT_FOUND = "No player named 'Memberlass Hart' is currently playing."

Sync.Whisper("Jtank", "Altylass Hart")
RunTimers()
check(SentTo("Altylass Hart") == 0, "a whisper to someone the roster shows offline isn't sent")
ns.Sync.OnAddonMessage("TLN", "V1.0.0", "GUILD", "Altylass Hart-")
RunTimers()
ClearSent()
Sync.Whisper("Jtank", "Altylass Hart")
RunTimers()
check(SentTo("Altylass Hart") == 1, "someone we've just heard from gets it, though the roster hasn't caught up")

check(Sync.OnNotFound(NOT_FOUND) == false, "the line shows when we haven't whispered them")
Sync.Whisper("Jtank", "Memberlass Hart")
RunTimers()
check(SentTo("Memberlass Hart") == 1, "a whisper to someone online is sent")
ClearSent()
for i = 1, 5 do Sync.Whisper("Ga" .. i, "Memberlass Hart") end -- say, the rest of a catch-up reply
FireEvent("CHAT_MSG_SYSTEM", NOT_FOUND)
check(Sync.OnNotFound(NOT_FOUND) == true, "the game's line is hidden when our whisper caused it")
RunTimers()
check(SentTo("Memberlass Hart") == 0, "once they've logged off, nothing else waiting for them is sent")
Sync.Whisper("Jtank", "Memberlass Hart")
RunTimers()
check(SentTo("Memberlass Hart") == 0, "and later whispers to them are skipped for a while")
ns.Sync.OnAddonMessage("TLN", "V1.0.0", "GUILD", "Memberlass Hart-")
RunTimers()
ClearSent()
Sync.Whisper("Jtank", "Memberlass Hart")
RunTimers()
check(SentTo("Memberlass Hart") == 1, "until they're back")
SECRETS["secret line"] = true
check(Sync.OnNotFound("secret line") == false and Sync.OnNotFound("Someone has gone offline.") == false,
  "secret and other system lines are left alone")
SECRETS["secret line"] = nil

-- "Synced N update(s)" only after a sync someone asked for
local function Relay(id)
  Receive(ns, "announcements", id, { title = "Relayed " .. id, posted = NOW, updated = NOW, updatedBy = "Otherofficer Quayle" },
    "WHISPER", "Otherofficer Quayle-")
end
RunTimers()
ClearPrints()
Relay("sync1")
RunTimers()
check(AN.Get("sync1") and not Printed("Synced"), "catch-up at login is applied quietly")
ns.Sync.Request(true)
Relay("sync2")
RunTimers()
check(Printed("Synced 1 update%(s%) from the guild"), "after Sync now, it says how many arrived")
SetNow(NOW + 600)
ClearPrints()
Relay("sync3")
RunTimers()
check(AN.Get("sync3") and not Printed("Synced"), "and goes quiet again a while later")
