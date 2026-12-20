-- Fixes to the modules: late replies, repeating events at login, ex-members' recipes, old news, wishlists
-- that are left alone, and blacklist reports from the future.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, Store, EV, PROF, WL, BL = ns.TLN, ns.Store, ns.TLN.Events, ns.TLN.Professions, ns.TLN.Wishlist, ns.TLN.Blacklist
local DAY, HOUR = 86400, 3600

-- Changing only your role or note after sign-ups close doesn't make your reply late --------------
local e = EV.Save(nil, { title = "Onyxia's Lair", kind = "raid", start = NOW + DAY, duration = 90, need = {}, closes = 60 })
local mine = EV.SignUp(e.id, "accept", "tank")
check(mine.statusAt == NOW and not EV.IsLate(e, mine), "a reply before the cut-off isn't late")
local t0 = NOW
SetNow(e.start - 30 * 60)
ClearPrints()
mine = EV.SignUp(e.id, "accept", "dps", "bringing flasks")
check(mine.statusAt == t0 and not EV.IsLate(e, mine) and not Printed("marked late"), "changing role and note after it isn't late")
mine = EV.SignUp(e.id, "tentative")
check(EV.IsLate(e, mine) and Printed("marked late"), "changing the reply itself after it is")
-- the same from someone on an older version, which doesn't send the time
local su = { owner = "Memberlass Hart", name = "Memberlass Hart", event = e.id, status = "accept", role = "healer", note = "",
  start = e.start, updated = t0, updatedBy = "Memberlass Hart" }
SetNow(t0)
Store.Apply("signups", e.id .. ":memberlass hart", su)
SetNow(e.start - 20 * 60)
local changed = {}
for k, v in pairs(su) do changed[k] = v end
changed.note, changed.updated = "late again", NOW
Store.Apply("signups", e.id .. ":memberlass hart", changed)
local theirs = Store.Get("signups", e.id .. ":memberlass hart")
check(theirs.statusAt == t0 and not EV.IsLate(e, theirs), "an older version's note change keeps the time of the reply we had")
SetNow(t0)

-- Repeating events wait for the login catch-up before making dates ------------------------------
local series = EV.SaveSeries(nil, { title = "Molten Core", kind = "raid", start = NOW + 2 * DAY, duration = 180, need = {},
  every = 7 })
for _, x in ipairs(Store.List("events", function(x) return x.series == series.id and x.id ~= series.id .. ":" .. TLN.ServerDate("%Y%m%d", NOW + 2 * DAY) end)) do
  Store.All("events")[x.id] = nil -- as if only the first date had been made
end
local before = #Store.List("events", function(x) return x.series == series.id end)
EV.OnLogin()
EV.Check()
check(#Store.List("events", function(x) return x.series == series.id end) == before, "no dates are made straight after login")
SetNow(NOW + EV.TOPUP_WAIT + 1)
EV.Check()
check(#Store.List("events", function(x) return x.series == series.id end) > before, "they're made once the catch-up's had time to arrive")

-- Ex-members' recipes leave the directory ------------------------------------------------------
SetNow(t0 + 10)
Receive(ns, "recipes", "altylass hart:mining", { owner = "Altylass Hart", name = "Altylass Hart", prof = "Mining", ids = "2657",
  updated = NOW, updatedBy = "Altylass Hart" }, "GUILD", "Altylass Hart-")
local function Listed(owner)
  for _, c in ipairs(PROF.Crafters()) do if c.owner == owner then return true end end
  return false
end
check(Listed("altylass hart"), "a member's recipes are listed")
local saved = ROSTER[4]
table.remove(ROSTER, 4)
FireEvent("GUILD_ROSTER_UPDATE")
check(not Listed("altylass hart") and #PROF.WhoCanMake(2657) == 0, "once they've left the guild, they aren't")
table.insert(ROSTER, 4, saved)
FireEvent("GUILD_ROSTER_UPDATE")

-- My lists for professions I've dropped are removed
Store.Put("recipes", "officerguy steele:alchemy", { owner = "officerguy steele", name = "Officerguy Steele", prof = "Alchemy", ids = "2330" })
Store.Put("recipes", "officerguy steele:mining", { owner = "officerguy steele", name = "Officerguy Steele", prof = "Mining", ids = "2657" })
check(PROF.ForgetDropped({ { n = "Mining" }, { n = "Blacksmithing" } }) == 1, "a list for a profession I no longer have is removed")
check(PROF.GetList("officerguy steele:alchemy") == nil and PROF.GetList("officerguy steele:mining") ~= nil, "and only that one")
check(PROF.ForgetDropped({}) == 0, "nothing is removed when the game hasn't said what I have")

-- Old records arriving at a reinstall don't set off "new" alerts -------------------------------
ClearPrints()
Receive(ns, "announcements", "ancient", { title = "Raid rules", posted = NOW - 30 * DAY, author = "Otherofficer Quayle",
  updated = NOW - 30 * DAY, updatedBy = "Otherofficer Quayle" }, "WHISPER", "Otherofficer Quayle-")
check(Store.Get("announcements", "ancient") and not Printed("New announcement"), "an old announcement is stored quietly")
Receive(ns, "announcements", "fresh", { title = "Tonight", posted = NOW, author = "Otherofficer Quayle",
  updated = NOW, updatedBy = "Otherofficer Quayle" }, "GUILD", "Otherofficer Quayle-")
check(Printed("New announcement: |cffffffffTonight"), "a new one is mentioned")
FireEvent("PLAYER_LOGOUT")
check(TLN_DB.lastSeen == NOW, "the time I was last on is saved")
SetNow(NOW + 60)
check(TLN.LastOnSince() == TLN.since, "a /reload keeps the time from before it")
SetNow(NOW + DAY)
check(TLN.LastOnSince() == TLN_DB.lastSeen, "logging back in later starts from when I left")

-- A wishlist that's left alone is shared again before it would expire --------------------------
WL.Add("|cffa335ee|Hitem:16309::::::::60:::::|h[Drakefire Amulet]|h|r")
check(WL.KeepAlive() == nil, "a recent wishlist is left as it is")
SetNow(NOW + 160 * DAY)
local kept = WL.KeepAlive()
check(kept and kept.updated == NOW and #kept.items == 1, "an old one is shared again, unchanged")

-- Blacklist reports dated in the future are dropped ---------------------------------------------
Receive(ns, "blacklist", "ninjaman fang", { name = "Ninjaman Fang", severity = "watch", status = "review", reasons = { ninja = true },
  addedBy = "Memberlass Hart", added = NOW, updated = NOW, updatedBy = "Memberlass Hart",
  reports = { { id = "Memberlass Hart:" .. NOW, by = "Memberlass Hart", at = NOW, text = "Took the bag", r = "ninja" },
    { id = "Memberlass Hart:9", by = "Memberlass Hart", at = NOW + 50 * DAY, text = "From the future", r = "ninja" } } },
  "GUILD", "Memberlass Hart-")
local entry = Store.Get("blacklist", "ninjaman fang")
check(entry and #entry.reports == 1 and entry.reports[1].text == "Took the bag", "a report dated in the future is dropped")

-- A refused change leaves the stored record as it was ------------------------------------------
SetMe("Memberlass Hart", 4)
local ev = EV.Get(e.id)
EV.SetCancelled(e.id, true)
check(not EV.Get(e.id).cancelled and EV.Get(e.id) == ev, "a member trying to cancel an event changes nothing")
BL.SetSeverity("ninjaman fang", "kos")
check(Store.Get("blacklist", "ninjaman fang").severity == "watch", "or a blacklist entry's severity")
SetMe("Officerguy Steele", 1)
