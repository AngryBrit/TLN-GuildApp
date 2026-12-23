-- Officer log: a local list of changes seen, kept only while you're an officer.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, AU, AN, EV, Store = ns.TLN, ns.TLN.Audit, ns.TLN.Announcements, ns.TLN.Events, ns.Store
local DAY = 86400

-- Old records brought in by the first catch-up aren't logged
SetMe("Officerguy Steele", 1)
SetNow(NOW + 10)
Receive(ns, "announcements", "old", { title = "Welcome", body = "", posted = NOW - DAY, author = "Otherofficer Quayle",
  updated = NOW - DAY, updatedBy = "Otherofficer Quayle" }, "GUILD", "Otherofficer Quayle-")
AN.Save(nil, "First", "", false) -- starts the log
check(#AU.List() == 1 and AU.Text(AU.List()[1]) == "Added announcement: First", "my own change is logged")
check(AN.Get("old") and #AU.List("welcome") == 0, "older records from catch-up aren't")

-- Added, changed and removed, from anyone
SetNow(NOW + 20)
Receive(ns, "announcements", "a2", { title = "Raid times", body = "", posted = NOW, author = "Otherofficer Quayle",
  updated = NOW, updatedBy = "Otherofficer Quayle" }, "GUILD", "Otherofficer Quayle-")
local e = AU.List()[1]
check(e.who == "Otherofficer Quayle" and e.action == "added" and e.at == NOW, "an incoming change is logged with who and when")
Receive(ns, "announcements", "a2", { title = "Raid times (new)", body = "", posted = NOW, author = "Otherofficer Quayle",
  updated = NOW + 1, updatedBy = "Otherofficer Quayle" }, "GUILD", "Otherofficer Quayle-")
check(AU.Text(AU.List()[1]) == "Changed announcement: Raid times (new)", "an edit shows as changed")
SetNow(NOW + 5)
AN.Delete("a2")
check(AU.Text(AU.List()[1]) == "Removed announcement: Raid times (new)" and AU.List()[1].who == "Officerguy Steele",
  "a removal shows as removed")
local n = #AU.List()
Receive(ns, "announcements", "a2", { title = "Raid times (new)", deleted = true, updated = NOW + 9, updatedBy = "Otherofficer Quayle" },
  "GUILD", "Otherofficer Quayle-")
check(#AU.List() == n, "removing something already removed isn't logged again")

-- Refused changes aren't logged
Receive(ns, "announcements", "fake", { title = "Free gold", body = "", updated = NOW, updatedBy = "Memberlass Hart" },
  "GUILD", "Memberlass Hart-")
check(#AU.List() == n, "a refused change isn't logged")

-- Sign-ups and events are described
SetNow(NOW + 60)
local ev = EV.Save(nil, { title = "Molten Core", kind = "raid", start = NOW + DAY, duration = 120, need = {} })
Receive(ns, "signups", ev.id .. ":memberlass hart", { owner = "Memberlass Hart", name = "Memberlass Hart", event = ev.id, status = "accept",
  role = "healer", start = ev.start, updated = NOW, updatedBy = "Memberlass Hart" }, "GUILD", "Memberlass Hart-")
check(AU.Text(AU.List()[1]) == "Added sign-up: Memberlass Hart for Molten Core (Coming)", "sign-ups name the event")
check(AU.Text(AU.List()[2]):find("^Added event: Molten Core, "), "events show their date")

-- The blacklist's own merge is logged too
Receive(ns, "blacklist", "ninjaman fang", { name = "Ninjaman Fang", severity = "avoid", status = "active", reasons = {},
  reports = {}, updated = NOW, updatedBy = "Otherofficer Quayle" }, "GUILD", "Otherofficer Quayle-")
check(AU.Text(AU.List()[1]) == "Added blacklist entry: Ninjaman Fang", "blacklist entries are logged")

-- Things filled in by the game aren't
n = #AU.List()
Receive(ns, "profiles", "memberlass hart", { owner = "Memberlass Hart", name = "Memberlass Hart", updated = NOW, updatedBy = "Memberlass Hart" },
  "GUILD", "Memberlass Hart-")
Receive(ns, "groups", "g1", { owner = "Memberlass Hart", name = "Memberlass Hart", activity = "Deadmines", kind = "dungeon",
  expires = NOW + 3600, updated = NOW, updatedBy = "Memberlass Hart" }, "GUILD", "Memberlass Hart-")
check(#AU.List() == n, "profiles and groups aren't logged")

-- Search
check(#AU.List("ninja") == 1 and #AU.List("otherofficer quayle") >= 3 and #AU.List("nothing like this") == 0, "search by who or what")

-- Export
local text = TLN.Export.Log("sheet")
check(text:find("^When\tWho\tWhat\n") and text:find("Added blacklist entry: Ninjaman Fang"), "export the log")

-- Members don't keep a log
SetMe("Memberlass Hart", 4)
n = #AU.List()
SetNow(NOW + 60)
Receive(ns, "announcements", "a3", { title = "Members see this", body = "", updated = NOW, updatedBy = "Otherofficer Quayle" },
  "GUILD", "Otherofficer Quayle-")
check(#AU.List() == n, "nothing is logged while you're not an officer")
check(TLN.Export.Log("sheet") == "When\tWho\tWhat", "members export an empty log")

-- Playing an alt below officer rank keeps it: the data is the account's, and the log is never synced
FireEvent("GUILD_ROSTER_UPDATE")
check(#AU.List() > 0, "an officer's alt doesn't wipe the officer log")

-- An officer alt the roster shows has lost the rank no longer keeps it for the account
TLN_DB.officerChars["otherofficer quayle"] = true
ROSTER[3][2] = 4
FireEvent("GUILD_ROSTER_UPDATE")
check(TLN_DB.officerChars["otherofficer quayle"] == nil, "an alt that's been demoted is dropped from the account's officers")
ROSTER[3][2] = 0
TLN_DB.officerChars["someone gone"] = true
FireEvent("GUILD_ROSTER_UPDATE")
check(TLN_DB.officerChars["someone gone"] and #AU.List() > 0, "one that isn't on the roster is kept, in case it hasn't loaded")
-- ...but not for good: older versions could save an officer of another guild, who'll never be on ours.
local T = NOW
SetNow(T + (ns.TLN.Recruitment.OFFICER_CHAR_DAYS - 1) * 86400)
FireEvent("GUILD_ROSTER_UPDATE")
check(TLN_DB.officerChars["someone gone"], "one missing from the roster for a while is still kept")
SetNow(T + (ns.TLN.Recruitment.OFFICER_CHAR_DAYS + 1) * 86400)
FireEvent("GUILD_ROSTER_UPDATE")
check(TLN_DB.officerChars["someone gone"] == nil and #AU.List() > 0,
  "one missing from the roster for a month is dropped, and the alt still doesn't wipe the log")
SetNow(T)

-- Losing officer rank wipes it
SetMe("Officerguy Steele", 4)
FireEvent("GUILD_ROSTER_UPDATE")
check(#AU.List() == 0 and TLN_DB.auditSince == nil, "the log is wiped when you're no longer an officer")

-- The cap and the age limit
SetMe("Officerguy Steele", 1)
TLN_DB.auditSince = 0
local log = AU.Log()
for i = 1, AU.MAX + 60 do
  AU.Record("announcements", "x" .. i, { title = "Note " .. i, updated = NOW - (AU.MAX + 60 - i) * 60, updatedBy = "Officerguy Steele" })
end
check(#AU.Log() <= AU.MAX + 50, "the log is trimmed as it grows")
AU.OnLoad()
check(#AU.Log() == AU.MAX, "and kept to " .. AU.MAX .. " entries")
check(AU.List()[1].label == "Note " .. (AU.MAX + 60), "keeping the newest")
AU.Record("announcements", "ancient", { title = "Ancient", updated = NOW - 100 * DAY, updatedBy = "Officerguy Steele" })
AU.OnLoad()
check(#AU.List("ancient") == 0, "entries older than " .. AU.KEEP_DAYS .. " days go")
