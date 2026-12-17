-- The welcome screen: who sees it, when it waits, and when it stops asking.

-- Logs in with the given saved data and runs the timers; returns the addon and how often it showed.
local function Login(db, before)
  local shown = { n = 0 }
  local ns = LoadAddon()
  ns.ShowWelcome = function() shown.n = shown.n + 1 end
  Boot(db)
  if before then before(ns) end
  RunTimers()
  return ns, shown
end

local db = {}
local ns, shown = Login(db)
local TLN, WE = ns.TLN, ns.TLN.Welcome
check(shown.n == 1, "someone new sees the welcome")
check(TLN.Profiles.Mine() ~= nil and not WE.IsSetUp(TLN.Profiles.Mine()), "a profile filled in from the game isn't set up yet")
check(db.welcomed == nil, "seeing it isn't enough to stop it")
_, shown = Login(db)
check(shown.n == 1, "it asks again next time")

-- Setting up the profile ends it, for alts too
ns, shown = Login(db)
ns.TLN.Profiles.SaveMine({ availability = "Evenings" })
check(not db.welcomed, "saying when you're on isn't a role or spec")
ns.TLN.Profiles.SaveMine({ spec = "Arms" })
check(db.welcomed == true, "setting up the profile ends it")
SetMe("Memberlass Hart", 4)
_, shown = Login(db)
check(shown.n == 0, "so an alt isn't asked")
SetMe("Officerguy Steele", 1)

-- People who set up their profile before there was a welcome
local old = { data = db.data, settings = db.settings }
_, shown = Login(old)
check(shown.n == 0 and old.welcomed == true, "someone already set up never sees it")

-- "Don't show this again"
_, shown = Login({ welcomed = true })
check(shown.n == 0, "asking not to see it is kept")

-- By the clock: timers run in order of when they're due, up to the given second
local realAfter = C_Timer.After
local clock, due
local function RunUntil(t)
  while true do
    local first
    for i, d in ipairs(due) do if d.at <= t and (not first or d.at < due[first].at) then first = i end end
    if not first then clock = t return end
    local d = table.remove(due, first)
    clock = d.at
    d.fn()
  end
end
local function LoginByClock(db2)
  clock, due = 0, {}
  C_Timer.After = function(s, fn) due[#due + 1] = { at = clock + s, fn = fn } end
  local s = { n = 0, hidden = 0 }
  local n = LoadAddon()
  n.ShowWelcome = function() s.n = s.n + 1 end
  n.HideWelcome = function() s.hidden = s.hidden + 1 end
  Boot(db2)
  return n, s
end

local now = {}
ns, shown = LoginByClock(now)
RunUntil(0)
check(shown.n == 1, "it's there as soon as they log in")
RunUntil(120)
check(shown.n == 1 and shown.hidden == 0, "and shows once")
check(ns.TLN.Profiles.Mine() ~= nil, "their profile is still filled in from the game")

-- A reinstall: their old profile comes back from the guild, and isn't replaced by a blank one
local fresh = {}
ns, shown = LoginByClock(fresh)
RunUntil(25)
check(shown.n == 1, "with nothing saved, they look new at first")
check(ns.Store.Apply("profiles", "officerguy steele", { owner = "Officerguy Steele", name = "Officerguy Steele", main = "", role = "tank",
  spec = "Protection", availability = "Evenings", about = "", class = "Warrior", level = 60, profs = {}, updated = NOW - 5000,
  updatedBy = "Officerguy Steele" }), "their old profile is accepted")
check(shown.hidden == 1 and fresh.welcomed == true, "which closes the welcome for good")
RunUntil(120)
local back = ns.TLN.Profiles.Mine()
check(back.spec == "Protection" and back.availability == "Evenings", "and they keep what they'd filled in")
C_Timer.After = realAfter

-- Someone else's profile doesn't count as mine
local mine = {}
ns, shown = Login(mine, function(ns2)
  ns2.Store.Apply("profiles", "altylass hart", { owner = "Altylass Hart", name = "Altylass Hart", main = "", role = "healer",
    spec = "Holy", availability = "", about = "", class = "Priest", level = 60, profs = {}, updated = NOW, updatedBy = "Altylass Hart" })
end)
check(shown.n == 1 and not mine.welcomed, "a guildie's profile doesn't end my welcome")

-- It waits for a fight or a dungeon to end
local waits = {}
C_Timer.After = function(s, fn) waits[#waits + 1] = { s, fn } end
shown.n = 0
IN_COMBAT = true
ns.TLN.Welcome.Check()
check(shown.n == 0 and #waits == 1 and waits[1][2] == ns.TLN.Welcome.Check, "not in combat: it tries again later")
IN_COMBAT = false
ZONE = "Molten Core"
waits[1][2]()
check(shown.n == 0 and #waits == 2, "nor in a raid or dungeon")
ZONE = nil
waits[2][2]()
check(shown.n == 1 and #waits == 2, "then it shows, once")
C_Timer.After = realAfter

SlashCmdList.THELORDNELSON("welcome")
check(shown.n == 2, "/tln welcome shows it again")
