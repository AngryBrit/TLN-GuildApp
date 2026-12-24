-- Catching up at login, by the clock: what's asked for, who answers, and when my own profile is shared.
-- Each part loads the addon afresh: one player logging in.

local DAY = 86400
local ME_KEY = "officerguy steele"

local function Login(db)
  EndSession()
  ClearSent()
  local ns = LoadAddon()
  Boot(db or {})
  return ns
end

-- The time the latest request asked for a collection from, in days ago (nil: not asked yet).
local function AskedFrom(code, kind)
  local at
  for _, m in ipairs(SENT) do
    if m.msg:sub(1, 1) == (kind or "Q") then at = tonumber(m.msg:sub(2):match("%f[%w]" .. code .. ":(%d+)")) end
  end
  return at and math.floor((NOW - at) / DAY + 0.5)
end

local function Requests()
  local n = 0
  for _, m in ipairs(SENT) do if m.msg:sub(1, 1) == "Q" then n = n + 1 end end
  return n
end

local function AnsweredAt(key) -- how many answers I've given them
  local n = 0
  for _, m in ipairs(SENT) do if m.msg == "S" .. key then n = n + 1 end end
  return n
end

local function Says(ns, who, msg, channel) ns.Sync.OnAddonMessage("TLN", msg, channel or "GUILD", who .. "-") end

local function Profile(name, updated, fields)
  local key = name:lower()
  local r = { id = key, owner = key, name = name, main = "", role = "", spec = "", availability = "", about = "",
    class = "Warrior", level = 60, profs = {}, att = "", updated = updated, updatedBy = name, createdBy = name }
  for k, v in pairs(fields or {}) do r[k] = v end
  return r
end

local function Shared(ns, code, channel)
  local list = {}
  for _, r in ipairs(SentRecords(ns)) do
    if r.code == code and r.channel == (channel or "GUILD") then list[#list + 1] = r.rec end
  end
  return list
end

-- The test clock ------------------------------------------------------------------------------------
do
  local start, ran = NOW, {}
  C_Timer.After(30, function() ran[#ran + 1] = "late" end)
  C_Timer.After(10, function()
    ran[#ran + 1] = "early@" .. (NOW - start)
    C_Timer.After(5, function() ran[#ran + 1] = "between@" .. (NOW - start) end)
  end)
  Advance(9)
  check(#ran == 0 and NOW == start + 9, "nothing runs before it's due")
  Advance(11)
  check(table.concat(ran, ",") == "early@10,between@15" and NOW == start + 20, "timers run in the order they fall due")
  RunTimers()
  check(ran[3] == "late" and NOW == start + 30, "RunTimers runs what's left, moving the clock on to it")
end

-- What's asked for: my own changes and live ones don't move it on ---------------------------------------
do
  local away = NOW - 21 * DAY
  local ns = Login({ data = { profiles = { ["memberlass hart"] = Profile("Memberlass Hart", away),
    [ME_KEY] = Profile("Officerguy Steele", away, { level = 59 }) } } })
  ns.TLN.Profiles.SaveMine({ about = "Back from my holidays" })
  Receive(ns, "announcements", "live", { title = "Live", posted = NOW, updated = NOW, updatedBy = "Otherofficer Quayle" },
    "GUILD", "Otherofficer Quayle-")
  Advance(16)
  check(AskedFrom("pr") == 21, "saving my own profile before the request doesn't hide three weeks of changes")
  check(AskedFrom("an") > 1000, "nor does a live announcement: I'd never had any")

  -- Nobody answered. When someone turns up, it asks from the same time.
  Advance(100)
  ClearSent()
  Says(ns, "Memberlass Hart", "V" .. ns.TLN.VERSION)
  Advance(10)
  check(AskedFrom("pr") == 21, "asked again later, still from when I was last caught up")

  -- They answer: what comes in moves it on, and only as far as it got.
  Says(ns, "Memberlass Hart", "S" .. ME_KEY)
  DeliverRaw(ns, "profiles", "altylass hart", Profile("Altylass Hart", NOW - 9 * DAY), "WHISPER", "Memberlass Hart-")
  check(TLN_DB.caught.pr == NOW - 9 * DAY, "each record of the answer moves it on")
  -- a live change while the rest is still on its way, then they log off
  Receive(ns, "profiles", "otherofficer quayle", Profile("Otherofficer Quayle", NOW), "GUILD", "Otherofficer Quayle-")
  check(TLN_DB.caught.pr == NOW - 9 * DAY, "a live change doesn't")
  Advance(60)
  local db = TLN_DB
  SetNow(NOW + DAY)
  Login(db)
  Advance(16)
  check(AskedFrom("pr") == 10, "an answer cut short carries on from where it stopped next time")
end

-- Records we refuse aren't counted as had
do
  local ns = Login({ data = { events = {} } })
  Advance(16)
  Says(ns, "Otherofficer Quayle", "S" .. ME_KEY)
  DeliverRaw(ns, "announcements", "no", { title = "No", posted = NOW, updated = NOW - 50, updatedBy = "Memberlass Hart" },
    "WHISPER", "Otherofficer Quayle-")
  check(ns.Store.Get("announcements", "no") == nil and TLN_DB.caught.an == 0, "a refused record is asked for again")
  DeliverRaw(ns, "announcements", "yes", { title = "Yes", posted = NOW, updated = NOW - 40.5, updatedBy = "Otherofficer Quayle" },
    "WHISPER", "Otherofficer Quayle-")
  check(TLN_DB.caught.an == NOW - 41, "one we keep counts, in whole seconds")
  ns.Sync.ForgetCaught(ns.Store.Def("recruits"))
  check(TLN_DB.caught.rr == 0, "wiped officer data is all asked for again")
end

-- Updating from an older version: carries on from the newest record held
do
  Login({ data = { announcements = { a = { id = "a", title = "A", posted = NOW, updated = NOW - 3 * DAY, updatedBy = "Otherofficer Quayle" } } } })
  Advance(16)
  check(AskedFrom("an") == 3, "with nothing noted yet, the newest record held is used")
end

-- Who answers -----------------------------------------------------------------------------------------
do
  -- Two of us log in together, and someone who's up to date is on: they answer, I stay out of it.
  local ns = Login()
  Advance(16)
  Says(ns, "Memberlass Hart", "Qan:0,pr:0")
  Advance(8)
  check(AnsweredAt("memberlass hart") == 0, "still waiting for my own updates, I don't jump in to answer")
  Says(ns, "Otherofficer Quayle", "Smemberlass hart")
  Advance(60)
  check(AnsweredAt("memberlass hart") == 0, "and stand down when someone better does")

  -- Only the two of us: better my copy than nothing.
  Says(ns, "Altylass Hart", "Qan:0,pr:0")
  Advance(8)
  check(AnsweredAt("altylass hart") == 0, "with nobody else on, I give others the chance first")
  Advance(20) -- up to 7 seconds, then up to 16 more
  check(AnsweredAt("altylass hart") == 1, "then answer, as there's nobody better")
end
do
  -- Caught up: answer straight away
  local ns = Login()
  CatchUp(ns)
  ClearSent()
  Says(ns, "Altylass Hart", "Qan:0,pr:0")
  Advance(8)
  check(AnsweredAt("altylass hart") == 1, "once I'm caught up, I answer within a few seconds")
end
do
  -- Still coming in: not yet
  local ns = Login()
  Advance(16)
  Says(ns, "Memberlass Hart", "S" .. ME_KEY)
  Advance(15)
  DeliverRaw(ns, "profiles", "memberlass hart", Profile("Memberlass Hart", NOW), "WHISPER", "Memberlass Hart-")
  Says(ns, "Altylass Hart", "Qan:0,pr:0")
  Advance(8)
  check(not ns.Sync.CaughtUp() and AnsweredAt("altylass hart") == 0, "nor do I answer while my own updates are still arriving")
end

-- Answered by someone who's only just logged in themselves (an older version doesn't hang back)
do
  local ns = Login({ data = { profiles = { ["memberlass hart"] = Profile("Memberlass Hart", NOW - 21 * DAY) } } })
  Advance(16)
  Says(ns, "Memberlass Hart", "Qan:0,pr:0")
  Says(ns, "Memberlass Hart", "S" .. ME_KEY)
  DeliverRaw(ns, "profiles", "altylass hart", Profile("Altylass Hart", NOW), "WHISPER", "Memberlass Hart-")
  check(ns.TLN.Profiles.Get("Altylass Hart") ~= nil, "what they have is taken")
  check(TLN_DB.caught.pr < NOW - 20 * DAY, "but they may be missing plenty, so I'm not caught up")
  Advance(30)
  check(not ns.Sync.CaughtUp() and TLN_DB.sync.Q == nil, "and I'm still looking for an answer")
  ClearSent()
  Advance(50)
  check(Requests() == 1, "so I ask again by myself, a minute later")
  Says(ns, "Memberlass Hart", "S" .. ME_KEY)
  Advance(30)
  check(ns.Sync.CaughtUp(), "by then nobody better is on, so their answer will do")
  ClearSent()
  Advance(600)
  check(Requests() == 0, "and the asking stops")
end

-- My profile on a second computer ----------------------------------------------------------------------
do
  local old = NOW - 30 * DAY
  local ns = Login({ data = { profiles = { [ME_KEY] = Profile("Officerguy Steele", old, { role = "tank", level = 58 }) } } })
  local PR = ns.TLN.Profiles
  Advance(14)
  check(PR.Mine().level == 60, "my own copy shows my level now")
  check(#Shared(ns, "pr") == 0 and PR.Mine().updated == old, "but an old profile isn't shared as new before we've caught up")
  PR.RefreshFromGame() -- opening my profile does this
  FireEvent("PLAYER_LEVEL_UP")
  Advance(70)
  check(#Shared(ns, "pr") == 0, "whatever sets off the refresh")
  -- the guild has the one I saved on my other computer yesterday
  Says(ns, "Memberlass Hart", "V" .. ns.TLN.VERSION)
  Advance(10)
  Says(ns, "Memberlass Hart", "S" .. ME_KEY)
  DeliverRaw(ns, "profiles", ME_KEY, Profile("Officerguy Steele", NOW - DAY, { role = "healer", availability = "Weekends", level = 59 }),
    "WHISPER", "Memberlass Hart-")
  check(PR.Mine().role == "healer", "the newer one replaces mine")
  Advance(40)
  local sent = Shared(ns, "pr")
  check(#sent == 1 and sent[1].role == "healer" and sent[1].availability == "Weekends" and sent[1].level == 60,
    "then it's shared once, with my newer role and what the game says now")
end

-- Nobody on all session: the change is still shared next time
do
  local ns = Login({ data = { profiles = { [ME_KEY] = Profile("Officerguy Steele", NOW - DAY, { role = "tank", level = 58 }) } } })
  Advance(600)
  local db = TLN_DB
  check(db.profileUnshared[ME_KEY], "a change nobody's been told about is noted")
  ns = Login(db)
  CatchUp(ns)
  local sent = Shared(ns, "pr")
  check(#sent == 1 and sent[1].level == 60 and sent[1].role == "tank" and not db.profileUnshared[ME_KEY],
    "and shared once someone answers, though the game says nothing new")
end

-- A new install: my profile is there to see, and the guild's copy of it still wins
do
  local ns = Login()
  Advance(14)
  check(ns.TLN.Profiles.Mine() and #Shared(ns, "pr") == 0, "a new profile shows here before it's shared")
  Receive(ns, "profiles", ME_KEY, Profile("Officerguy Steele", NOW - 90 * DAY, { role = "healer" }), "WHISPER", "Memberlass Hart-")
  check(ns.TLN.Profiles.Mine().role == "healer", "and gives way to the one the guild kept")
end
