-- The update notice: who counts as having a newer version, when the window's due, and what's remembered.

local DAY = 86400
local OFFICER, MEMBER, OTHER = "Otherofficer Quayle-", "Memberlass Hart-", "Altylass Hart-"
SetNow(1765022400) -- midday, so a few minutes either way is the same day

-- Logs in on `version` with the given saved data; returns the addon and whether the window's opened (n is 1).
-- Showing it again while it's open only refreshes it.
local function Login(db, version)
  EndSession()
  ClearPrints()
  local shown = { n = 0 }
  local ns = LoadAddon()
  ns.TLN.VERSION = version or "2.24.0"
  ns.ShowUpdateNotice = function() shown.n = 1 end
  Boot(db)
  return ns, shown
end
local function Says(ns, who, v) ns.Sync.OnAddonMessage("TLN", "V" .. v, "GUILD", who) end
local function Tells(ns, who, v) ns.Sync.OnAddonMessage("TLN", "H" .. v, "WHISPER", who) end

-- How far behind
local ns, shown = Login({})
local UP = ns.TLN.Updates
local function behind(v, mine) local n, major = UP.Behind(v, mine) return n .. (major and " major" or "") end
check(behind("2.28.0", "2.24.0") == "4", "the middle number counts")
check(behind("2.24.1", "2.24.0") == "1", "a fix release on its own is one")
check(behind("2.25.3", "2.24.9") == "1", "fix numbers don't add to it")
check(behind("3.0.0", "2.24.0") == "1 major", "a new first number is a big one")
check(behind("2.24.0", "2.24.0") == "0" and behind("2.9.0", "2.10.0") == "0", "the same or older isn't behind")
check(behind("nonsense", "2.24.0") == "0" and behind(nil, "2.24.0") == "0", "nonsense isn't either")

-- Up to date: nothing
Says(ns, MEMBER, "2.24.0") Says(ns, OFFICER, "2.20.0")
Advance(60)
check(shown.n == 0 and UP.Newest() == nil and UP.Short() == nil and TLN_DB.update == nil, "nothing to say when nobody's newer")
check(not Printed("is out"), "not in chat either")

-- One member isn't enough; they get today's chat line and no more
local db = {}
ns, shown = Login(db)
Says(ns, MEMBER, "99.0.0") Says(ns, MEMBER, "99.0.0")
Advance(60)
check(Printed("Version 99.0.0 is out") and shown.n == 0 and db.update == nil, "one member saying so is only a chat line")
Says(ns, OTHER, "2.28.0")
Advance(60)
check(db.update.v == "2.28.0" and shown.n == 1, "a second member confirms the version they both have or beat")

-- An officer is enough, and so is their whispered hello
db = {}
ns, shown = Login(db)
Tells(ns, OFFICER, "2.28.0")
check(db.update.v == "2.28.0" and db.update.since == db.update.heard, "an officer's version counts on its own")
check(shown.n == 0, "but the window gives the others a moment")
Advance(60)
check(shown.n == 1 and Printed("Version 2.28.0 is out %(you have 2.24.0%)"), "then it opens, and chat says so")
local what = ns.TLN.Updates.Explain()
check(what == "Version 2.28.0 is out. You have 2.24.0, 4 versions behind.", "it says how far behind: " .. what)
check(ns.TLN.Updates.Short() == "Version 2.28.0 is out", "the button's label")
local lines = {}
ns.TLN.AddWaitingLines({ AddLine = function(_, t) lines[#lines + 1] = t end })
check(lines[#lines]:find("Version 2.28.0 is out", 1, true), "the minimap tooltip mentions it")

-- Later: not again today, whoever speaks up or however often I log in; back tomorrow with nobody newer online
ns.TLN.Updates.Later()
shown.n = 0
Says(ns, OFFICER, "2.28.0")
Advance(60)
check(shown.n == 0, "Later lasts the day")
ns, shown = Login(db)
Advance(60)
check(shown.n == 0 and Printed("Version 2.28.0 is out"), "through a new login, though chat still says so")
SetNow(NOW + DAY)
ns, shown = Login(db)
Advance(60)
check(shown.n == 1, "it's back the next day, with nobody newer online")

-- Chat says it once a session, and the newest version is the one kept
ClearPrints()
Says(ns, OFFICER, "2.29.0") Says(ns, MEMBER, "2.27.0")
Advance(60)
check(not Printed("is out"), "chat says it once a session")
check(ns.TLN.newerVersion == "2.29.0" and db.update.v == "2.29.0", "someone in between doesn't bring the version down")

-- Part way: still behind. Updated: all clear
ns = Login(db, "2.28.0")
check(ns.TLN.Updates.Newest() == "2.29.0", "updating part way still leaves one to get")
ns, shown = Login(db, "2.29.0")
Advance(60)
check(ns.TLN.Updates.Newest() == nil and db.update == nil and shown.n == 0 and not Printed("is out"), "updating clears it")

-- One version behind: no window for a week
db = {}
ns, shown = Login(db)
Says(ns, OFFICER, "2.25.0")
Advance(60)
check(shown.n == 0 and ns.TLN.Updates.Short(), "one behind gets the button, not the window")
check(ns.TLN.Updates.Explain():find("one version behind", 1, true), "said in words")
SetNow(NOW + 6 * DAY)
ns, shown = Login(db)
Advance(60)
check(shown.n == 0, "nor six days on")
SetNow(NOW + DAY)
ns, shown = Login(db)
Advance(60)
check(shown.n == 1, "but after a week it does")

-- A big release goes straight to the window
ns, shown = Login({})
Says(ns, OFFICER, "3.0.0")
Advance(60)
check(shown.n == 1, "3.0.0 opens it at once")

-- It waits for a fight, an instance, quiet hours and the welcome
local function Waits(what2, start, stop, settings)
  local d = { settings = settings }
  local n, s = Login(d)
  start(n)
  Says(n, OFFICER, "2.28.0")
  Advance(120)
  check(s.n == 0, "no window " .. what2)
  stop(n, d)
  Advance(10)
  check(s.n == 1, "it opens once that's over: " .. what2)
end
Waits("in a fight", function() IN_COMBAT = true end, function() IN_COMBAT = false end)
Waits("in a dungeon", function() ZONE = "Deadmines" end, function() ZONE = nil end)
Waits("in quiet hours", function() end, function(_, d) d.settings.quietHours = false end,
  { quietHours = true, quietFrom = 0, quietTo = 23 })
Waits("over the welcome", function(n) n.WelcomeShown = function() return true end end,
  function(n) n.WelcomeShown = function() return false end end)

-- Forgotten when nobody's had it for a month, kept while they do
db = { update = { v = "2.28.0", since = NOW - 60 * DAY, heard = NOW - 29 * DAY } }
ns = Login(db)
check(ns.TLN.Updates.Newest() == "2.28.0", "still remembered after 29 days")
db = { update = { v = "2.28.0", since = NOW - 60 * DAY, heard = NOW - 31 * DAY } }
ns, shown = Login(db)
Advance(60)
check(shown.n == 0 and db.update == nil, "forgotten after 30")

-- Saved data that makes no sense
for _, bad in ipairs({ "x", 5, {}, { v = 3, since = NOW, heard = NOW }, { v = "abc", since = NOW, heard = NOW },
  { v = "2.28.0", since = "nan", heard = NOW }, { v = "2.28.0", since = NOW } }) do
  db = { update = bad }
  ns = Login(db)
  check(ns.TLN.Updates.Newest() == nil and db.update == nil, "bad saved data is dropped")
end
db = { update = { v = "2.28.0", since = NOW + 900 * DAY, heard = NOW + 900 * DAY } }
ns = Login(db)
check(ns.TLN.Updates.Newest() and db.update.since <= NOW and db.update.heard <= NOW, "times ahead of now are brought back to it")
ns = Login({})
Says(ns, OFFICER, "lots") Says(ns, OFFICER, "99") Says(ns, OFFICER, "|cffff00002.28.0")
check(ns.TLN.Updates.Newest() == nil, "a version that isn't one is ignored")

-- Outside the guild nothing happens
GUILD_NAME = "Another Guild"
ns, shown = Login({ update = { v = "2.28.0", since = NOW, heard = NOW } })
Says(ns, OFFICER, "2.28.0")
Advance(60)
check(shown.n == 0 and not Printed("is out"), "silent on a character outside the guild")
GUILD_NAME = "The Lord Nelson"
