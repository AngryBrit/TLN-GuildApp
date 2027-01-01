-- The Lord Nelson – guild addon
-- Events: officers and raid leaders (Modules/RaidLeaders.lua) post raids, dungeons, PvP and social
-- nights; members sign up with a role. Officers and raid leaders invite everyone who's coming and take
-- attendance; members get a reminder before the start.

local ADDON, ns = ...
local TLN = ns.TLN
local Store = ns.Store

local EV = TLN.RegisterModule("Events", {})
local EVENTS, SIGNUPS, SERIES = "events", "signups", "series"

local DAY = 86400
local KEEP_DAYS = 120
EV.ATTENDANCE_DAYS = 60
EV.REMIND_MINUTES = 15
EV.PROMPT_AFTER_MINUTES = 15

EV.KINDS = { "raid", "dungeon", "pvp", "social" }
EV.KIND_LABEL = { raid = "Raid", dungeon = "Dungeon", pvp = "PvP", social = "Social" }
EV.STATUSES = { "accept", "tentative", "decline" }
EV.STATUS_LABEL = { accept = "Coming", tentative = "Maybe", decline = "Can't come" }
EV.DURATIONS = { 60, 90, 120, 180, 240 }
EV.ROLES = { "tank", "healer", "dps" }
EV.ROLE_PLURAL = { tank = "Tanks", healer = "Healers", dps = "DPS" }
-- When sign-ups close: minutes before the start (0 = they don't). Later replies still count but show as late.
EV.CLOSES = { 0, 60, 120, 240, 1440 }
EV.CLOSES_LABEL = { [0] = "No cut-off", [60] = "1 hour before", [120] = "2 hours before", [240] = "4 hours before",
  [1440] = "1 day before" }
-- Repeating events: days between dates (0 = doesn't repeat), and how far ahead dates are created.
EV.REPEATS = { 0, 7, 14 }
EV.REPEAT_LABEL = { [0] = "Doesn't repeat", [7] = "Weekly", [14] = "Every 2 weeks" }
EV.SERIES_AHEAD_DAYS = 28

-- Raids with a picture: a Raid event whose title names one of these (or that needs its attunement)
-- shows its picture in lists and on its page. Patterns are matched against the lower-case title;
-- %f[%w] starts a word, so "ony" doesn't match "pony" or "money". The art is in Media/raids, made
-- from docs/images/raids by tools/make_icon.py. size is how many it takes, and
-- need the usual split, which the event form fills in. Add WoW Forever's next raids here.
EV.RAIDS = {
  { id = "ony", name = "Onyxia's Lair", size = 40, need = { tank = 2, healer = 8, dps = 30 },
    patterns = { "%f[%w]onyxia", "%f[%w]ony%f[%W]" }, attune = "std-ony" },
  { id = "hyjal", name = "Hyjal Summit", size = 20, need = { tank = 2, healer = 4, dps = 14 },
    patterns = { "%f[%w]hyjal" } },
  { id = "barrow", name = "The Barrow Deeps", size = 10, need = { tank = 2, healer = 2, dps = 6 },
    patterns = { "%f[%w]barrow" } },
}

-- The raid some text names (an event's title, or the instance loot dropped in), or nil.
function EV.RaidNamed(text)
  local t = " " .. TLN.Lower(text or "") .. " "
  for _, raid in ipairs(EV.RAIDS) do
    for _, p in ipairs(raid.patterns) do
      if t:find(p) then return raid end
    end
  end
  return nil
end

-- The raid an event is, or nil: only for Raid events, by its title first, then its attunement.
function EV.RaidOf(e)
  if not e or e.kind ~= "raid" then return nil end
  local named = EV.RaidNamed(e.title)
  if named then return named end
  for _, raid in ipairs(EV.RAIDS) do
    if raid.attune and e.attune == raid.attune then return raid end
  end
  return nil
end

-- How many of each role the event form should show when a raid or dungeon is picked (nil for
-- "Something else"), or nil to leave the numbers alone. current is what's in the form: numbers an
-- officer typed stay, but another raid's are replaced, or cleared if the new pick has none.
function EV.NeedFor(picked, current)
  local function Same(need)
    return need.tank == current.tank and need.healer == current.healer and need.dps == current.dps
  end
  local aRaids = false
  for _, raid in ipairs(EV.RAIDS) do aRaids = aRaids or Same(raid.need) end
  local none = { tank = 0, healer = 0, dps = 0 }
  if not aRaids and not Same(none) then return nil end
  return picked and picked.need or none
end

-- The texture path of a raid's picture (small for lists), or nil for no raid.
function EV.RaidPicture(raid, small)
  return raid and ("Interface\\AddOns\\" .. ADDON .. "\\Media\\raids\\" .. raid.id .. (small and "-small" or "")) or nil
end

-- The texture path of an event's raid picture (small for lists), or nil.
function EV.RaidArt(e, small) return EV.RaidPicture(EV.RaidOf(e), small) end

-- WoW Forever's dungeons, for the event form's Dungeon picker and an event's page: its new ones
-- first, then the classic ones, each by level.
EV.DUNGEONS = {
  { name = "Hall of Thanes", levels = "13–18/20", zone = "Ironforge" },
  { name = "Ruins of Lordaeron", levels = "15–20/22", zone = "Tirisfal Glades" },
  { name = "Excavation Site: Wetlands", levels = "24–33", zone = "Wetlands" },
  { name = "City of Dalaran", levels = "28–35", zone = "Alterac Mountains" },
  { name = "The Drowned City", levels = "35–40", zone = "Stranglethorn Vale" },
  { name = "Krol'dok Stronghold", levels = "40–45", zone = "Riverglades" },
  { name = "Alcaz Prison", levels = "48–53", zone = "Dustwallow Marsh" },
  { name = "Blackmaw Hold", levels = "55–60", zone = "Azshara" },
  { name = "Shaper's Terrace", levels = "58–60", zone = "Un'Goro Crater" },
  { name = "Ragefire Chasm", levels = "13–18", zone = "Orgrimmar" },
  { name = "Wailing Caverns", levels = "15–25", zone = "The Barrens" },
  { name = "The Deadmines", levels = "17–26", zone = "Westfall" },
  { name = "Shadowfang Keep", levels = "20–30", zone = "Silverpine Forest" },
  { name = "The Stockade", levels = "22–32", zone = "Stormwind" },
  { name = "Blackfathom Deeps", levels = "24–32", zone = "Ashenvale" },
  { name = "Scarlet Monastery – Graveyard", levels = "28–38", zone = "Tirisfal Glades" },
  { name = "Gnomeregan", levels = "29–38", zone = "Dun Morogh" },
  { name = "Razorfen Kraul", levels = "29–40", zone = "The Barrens" },
  { name = "Scarlet Monastery – Library", levels = "29–41", zone = "Tirisfal Glades" },
  { name = "Scarlet Monastery – Armory", levels = "32–44", zone = "Tirisfal Glades" },
  { name = "Scarlet Monastery – Cathedral", levels = "35–46", zone = "Tirisfal Glades" },
  { name = "Razorfen Downs", levels = "37–50", zone = "The Barrens" },
  { name = "Uldaman", levels = "41–52", zone = "Badlands" },
  { name = "Zul'Farrak", levels = "44–54", zone = "Tanaris" },
  { name = "Maraudon", levels = "46–55", zone = "Desolace" },
  { name = "Sunken Temple", levels = "50–60", zone = "Swamp of Sorrows" },
  { name = "Blackrock Depths", levels = "52–60", zone = "Blackrock Mountain" },
  { name = "Dire Maul (East)", levels = "54–60", zone = "Feralas" },
  { name = "Lower Blackrock Spire", levels = "55–60", zone = "Blackrock Mountain" },
  { name = "Dire Maul (West)", levels = "56–60", zone = "Feralas" },
  { name = "Dire Maul (North)", levels = "56–60", zone = "Feralas" },
  { name = "Scholomance", levels = "58–60", zone = "Western Plaguelands" },
  { name = "Stratholme (Main Gate)", levels = "58–60", zone = "Eastern Plaguelands" },
  { name = "Stratholme (Service Gate)", levels = "58–60", zone = "Eastern Plaguelands" },
  { name = "Upper Blackrock Spire", levels = "59–60", zone = "Blackrock Mountain" },
}
for i, d in ipairs(EV.DUNGEONS) do d.id = "d" .. i end

-- The dungeon a Dungeon event is, or nil: the longest dungeon name its title contains, with or
-- without a leading "The" ("Deadmines for the new folk" is The Deadmines).
function EV.DungeonOf(e)
  if not e or e.kind ~= "dungeon" then return nil end
  local title = TLN.Lower(e.title or "")
  local best
  for _, d in ipairs(EV.DUNGEONS) do
    local name = TLN.Lower(d.name):gsub("^the ", "")
    if title:find(name, 1, true) and (not best or #d.name > #best.name) then best = d end
  end
  return best
end

-- The event's title for a list, after its raid's icon if it has one.
function EV.TitleText(e, size)
  local art = EV.RaidArt(e, true)
  local s = size or 16
  return art and ("|T" .. art .. ":" .. s .. ":" .. s .. "|t  " .. e.title) or e.title
end

---------------------------------------------------------------------------
-- Collections
---------------------------------------------------------------------------

local function Count(n) return math.max(0, math.min(40, math.floor(tonumber(n) or 0))) end

local function NameList(list, max)
  local out, seen = {}, {}
  if type(list) == "table" then
    for _, n in ipairs(list) do
      local k = TLN.Key(n)
      if k and not seen[k] and #out < (max or 80) then
        seen[k] = true
        out[#out + 1] = TLN.Pretty(TLN.Clean(n, 48))
      end
    end
  end
  return out
end

local function SanitizeEvent(r)
  local title = TLN.Clean(r.title, 60)
  local start = TLN.Time(r.start)
  if title == "" or not start or start <= 0 then return nil end
  local need = type(r.need) == "table" and r.need or {}
  return {
    id = r.id, title = title, kind = EV.KIND_LABEL[r.kind] and r.kind or "raid", start = start,
    duration = math.max(15, math.min(720, tonumber(r.duration) or 180)),
    desc = TLN.CleanBlock(r.desc, 500), cancelled = r.cancelled == true,
    need = { tank = Count(need.tank), healer = Count(need.healer), dps = Count(need.dps) },
    attended = NameList(r.attended), attendanceAt = TLN.Time(r.attendanceAt), attendanceBy = TLN.Clean(r.attendanceBy, 48),
    bench = NameList(r.bench, 40), closes = EV.CLOSES_LABEL[tonumber(r.closes)] and tonumber(r.closes) or 0,
    series = TLN.Clean(r.series, 60), attune = TLN.Clean(r.attune, 48),
    author = TLN.Clean(r.author, 48),
    updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy, deleted = r.deleted,
  }
end

-- When someone took their place in the line-up: their first reply, or when they came back after saying
-- they couldn't come. Optional (added after 2.18.1): a sign-up from an older version has only the time
-- of its latest change.
function EV.FirstReply(su) return su.first or su.updated or 0 end

local function SanitizeSignup(r)
  local owner, event = TLN.Key(r.owner), TLN.Clean(r.event, 80)
  if not owner or event == "" or r.id ~= event .. ":" .. owner then return nil end
  local first = TLN.Time(r.first)
  if first and not (first >= 1 and first <= (r.updated or 0)) then first = nil end
  local statusAt = TLN.Time(r.statusAt)
  if statusAt and not (statusAt >= 1 and statusAt <= (r.updated or 0)) then statusAt = nil end
  return {
    id = r.id, owner = owner, name = TLN.Pretty(TLN.Clean(r.name, 48)), event = event,
    status = EV.STATUS_LABEL[r.status] and r.status or "tentative",
    role = EV.ROLE_PLURAL[r.role] and r.role or "dps", note = TLN.Clean(r.note, 60),
    start = TLN.Time(r.start) or 0, first = first, statusAt = statusAt,
    updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy, deleted = r.deleted,
  }
end

-- True if this is someone coming back after saying they couldn't come: they go to the end.
local function CameBack(previous, status)
  return previous.status == "decline" and status ~= "decline"
end

-- When the reply itself (coming, maybe, can't come) last changed, so changing only a note or role
-- after sign-ups close doesn't make it late. Optional (added in 2.21.0): older versions have only
-- the time of the latest change.
function EV.StatusAt(su) return su.statusAt or su.updated or 0 end

-- A changed reply keeps its place. Newer versions send the time; older ones drop it, so for those it's
-- taken from the copy we had. The same goes for when the reply last changed.
local function KeepFirstReply(_, rec, _, previous)
  if not previous or previous.deleted then return end
  if not rec.statusAt and previous.status == rec.status then rec.statusAt = EV.StatusAt(previous) end
  if rec.first or CameBack(previous, rec.status) then return end
  rec.first = EV.FirstReply(previous)
end

local function Old(t, now) return (t or 0) < now - KEEP_DAYS * DAY end

-- A repeating event: the details every date gets, the first date, and the days between dates.
local function SanitizeSeries(r)
  local title = TLN.Clean(r.title, 60)
  local first, every = TLN.Time(r.first), tonumber(r.every)
  if title == "" or not first or first <= 0 or not (every == 7 or every == 14) then return nil end
  local need = type(r.need) == "table" and r.need or {}
  return {
    id = r.id, title = title, kind = EV.KIND_LABEL[r.kind] and r.kind or "raid", first = first, every = every,
    duration = math.max(15, math.min(720, tonumber(r.duration) or 180)), desc = TLN.CleanBlock(r.desc, 500),
    need = { tank = Count(need.tank), healer = Count(need.healer), dps = Count(need.dps) },
    closes = EV.CLOSES_LABEL[tonumber(r.closes)] and tonumber(r.closes) or 0, attune = TLN.Clean(r.attune, 48),
    ended = r.ended == true, author = TLN.Clean(r.author, 48),
    updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy, deleted = r.deleted,
  }
end

-- An event I said I'd come to (or might) has been cancelled or moved by whoever runs it: tell me, and
-- move its reminder. Only for changes made since I was last on, so a catch-up doesn't repeat old news.
local function OnEventChange(id, rec, isNew, previous)
  if isNew or not previous or previous.deleted or not TLN_DB.settings.eventAlerts or not TLN.IsNews(rec) then return end
  local mine = EV.MySignUp(id)
  if not mine or mine.status == "decline" or (previous.start or 0) < GetServerTime() then return end
  local title = previous.title or "An event"
  if rec.deleted or (rec.cancelled and not previous.cancelled) then
    TLN.Notify(TLN.TECH .. title .. "|r on " .. TLN.FormatEventTime(previous.start) .. " has been cancelled.",
      TLN.TECH .. title .. "|r has been cancelled", "reminder")
  elseif previous.cancelled and not rec.cancelled then
    if TLN_DB.reminded then TLN_DB.reminded[id] = nil end
    TLN.Notify(TLN.TECH .. title .. "|r is back on, " .. TLN.FormatEventTime(rec.start) .. ". You're down as "
      .. strlower(EV.STATUS_LABEL[mine.status]) .. ".", TLN.TECH .. title .. "|r is back on", "reminder")
  elseif rec.start ~= previous.start and not rec.cancelled then
    if TLN_DB.reminded then TLN_DB.reminded[id] = nil end -- remind me at the new time
    TLN.Notify(TLN.TECH .. title .. "|r has moved from " .. TLN.FormatEventTime(previous.start) .. " to "
      .. TLN.FormatEventTime(rec.start) .. ". You're still down as " .. strlower(EV.STATUS_LABEL[mine.status]) .. ".",
      TLN.TECH .. title .. "|r has moved to " .. TLN.FormatEventTime(rec.start), "reminder")
  end
end

Store.Register(EVENTS, { code = "ev", write = TLN.RaidLeaders.CanWrite, sanitize = SanitizeEvent, onChange = OnEventChange,
  expired = function(r, now) return Old(r.start or r.updated, now) end })
Store.Register(SIGNUPS, { code = "su", write = "owner", sanitize = SanitizeSignup, onChange = KeepFirstReply,
  expired = function(r, now) return Old((r.start and r.start > 0) and r.start or r.updated, now) end })
Store.Register(SERIES, { code = "es", write = TLN.RaidLeaders.CanWrite, sanitize = SanitizeSeries,
  expired = function(r, now) return (r.ended or r.deleted) and Old(r.updated, now) end })

---------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------

function EV.Get(id) return Store.Get(EVENTS, id) end

function EV.Ends(e) return e.start + e.duration * 60 end

-- Events that haven't finished yet, soonest first.
function EV.Upcoming()
  local now = GetServerTime()
  local list = Store.List(EVENTS, function(e) return EV.Ends(e) >= now end)
  table.sort(list, function(a, b) return a.start < b.start end)
  return list
end

-- Finished events, most recent first.
function EV.Past()
  local now = GetServerTime()
  local list = Store.List(EVENTS, function(e) return EV.Ends(e) < now end)
  table.sort(list, function(a, b) return a.start > b.start end)
  return list
end

function EV.IsNow(e)
  local now = GetServerTime()
  return not e.cancelled and e.start <= now and EV.Ends(e) >= now
end

function EV.SignUps(eventId)
  return Store.List(SIGNUPS, function(s) return s.event == eventId end)
end

function EV.MySignUp(eventId)
  local me = TLN.MyKey()
  return me and Store.Get(SIGNUPS, eventId .. ":" .. me)
end

-- When sign-ups close for an event, or nil if they don't.
function EV.ClosesAt(e)
  if not e or not e.closes or e.closes == 0 then return nil end
  return e.start - e.closes * 60
end

-- True if a reply came in, or changed between coming, maybe and can't come, after sign-ups closed.
function EV.IsLate(e, su)
  local closes = EV.ClosesAt(e)
  return closes ~= nil and EV.StatusAt(su) > closes
end

-- True if an officer or raid leader has put this person on standby for the event.
function EV.OnStandby(e, name)
  local k = TLN.Key(name)
  for _, n in ipairs(e and e.bench or {}) do
    if TLN.Key(n) == k then return true end
  end
  return false
end

-- True if the event needs an attunement and this character's shared profile says they don't have it.
-- (No profile, or one from before attunements were checked, counts as unknown, not "no".)
function EV.NotAttuned(e, name)
  local AT = TLN.Attunements
  if not e or (e.attune or "") == "" or not AT or not AT.Get(e.attune) then return false end
  return AT.Status(name, e.attune) == false
end

-- Short notes on a sign-up for the line-up and exports: "Standby", "Late", "Not attuned".
function EV.LineUpFlags(e, su)
  local flags = {}
  if EV.OnStandby(e, su.name) then flags[#flags + 1] = "Standby" end
  if EV.IsLate(e, su) then flags[#flags + 1] = "Late" end
  if su.status ~= "decline" and EV.NotAttuned(e, su.name) then flags[#flags + 1] = "Not attuned" end
  return table.concat(flags, ", ")
end

-- { accept = n, tentative = n, decline = n, roles = { tank = n, … }, byStatus = { accept = {signups} … },
--   standby = {signups}, late = {signups}, notAttuned = {signups} }. Counts and roles leave out anyone on standby.
function EV.Summary(eventId)
  local e = EV.Get(eventId)
  local s = { accept = 0, tentative = 0, decline = 0, roles = { tank = 0, healer = 0, dps = 0 },
    byStatus = { accept = {}, tentative = {}, decline = {} }, standby = {}, late = {}, notAttuned = {} }
  for _, su in ipairs(EV.SignUps(eventId)) do
    if su.status ~= "decline" and EV.OnStandby(e, su.name) then
      table.insert(s.standby, su)
    else
      s[su.status] = s[su.status] + 1
      table.insert(s.byStatus[su.status], su)
      if su.status == "accept" then s.roles[su.role] = s.roles[su.role] + 1 end
    end
    if EV.IsLate(e, su) then table.insert(s.late, su) end
    if su.status ~= "decline" and EV.NotAttuned(e, su.name) then table.insert(s.notAttuned, su) end
  end
  local function ByName(a, b) return a.owner < b.owner end
  for _, list in pairs(s.byStatus) do table.sort(list, ByName) end
  table.sort(s.standby, ByName)
  table.sort(s.late, ByName)
  table.sort(s.notAttuned, ByName)
  return s
end

-- The line-up as blocks to lay out: tanks, healers, then the DPS by class.
--   blocks = { { title, icon, count = "1 of 2", people = { signups } }, ... }
--   flex = { tank = { signups }, healer = { ... }, dps = { ... } }: people coming as something else who
--     have a spec for that role, so could switch to it if needed.
--   number = { [owner] = n }: everyone who replied, in the order they took their place (EV.FirstReply).
-- summary is EV.Summary's answer, if it's already been worked out.
function EV.LineUp(eventId, summary)
  local SP, e = TLN.Specs, EV.Get(eventId)
  local s = summary or EV.Summary(eventId)
  local number, replies = {}, EV.SignUps(eventId)
  table.sort(replies, function(a, b)
    local x, y = EV.FirstReply(a), EV.FirstReply(b)
    if x ~= y then return x < y end
    return a.owner < b.owner
  end)
  for i, su in ipairs(replies) do number[su.owner] = i end
  local function InOrder(list)
    table.sort(list, function(a, b) return number[a.owner] < number[b.owner] end)
    return list
  end

  local byRole, byClass, classes = { tank = {}, healer = {} }, {}, {}
  for _, su in ipairs(s.byStatus.accept) do
    if byRole[su.role] then
      table.insert(byRole[su.role], su)
    else
      local class, file = SP.Class(su.name)
      local key = file or ""
      if not byClass[key] then
        byClass[key] = { title = file and class or "Class not known", icon = SP.ClassIcon(file), file = file, people = {} }
        classes[#classes + 1] = byClass[key]
      end
      table.insert(byClass[key].people, su)
    end
  end
  -- classes by name, with anyone whose class isn't known last
  table.sort(classes, function(a, b)
    if (a.file == nil) ~= (b.file == nil) then return a.file ~= nil end
    return a.title < b.title
  end)

  local blocks = {}
  for _, role in ipairs({ "tank", "healer" }) do
    local need = e and e.need[role] or 0
    blocks[#blocks + 1] = { title = EV.ROLE_PLURAL[role], icon = SP.ROLE_ICON[role], people = InOrder(byRole[role]),
      count = #byRole[role] .. (need > 0 and (" of " .. need) or "") }
  end
  for _, b in ipairs(classes) do
    b.count = tostring(#b.people)
    InOrder(b.people)
    blocks[#blocks + 1] = b
  end
  local flex = {}
  for _, role in ipairs(EV.ROLES) do
    flex[role] = {}
    for _, su in ipairs(s.byStatus.accept) do
      if su.role ~= role and SP.CanPlay(su.name, role) then table.insert(flex[role], su) end
    end
    InOrder(flex[role])
  end
  return { blocks = blocks, number = number, flex = flex }
end

function EV.SummaryText(eventId)
  local s = EV.Summary(eventId)
  if s.accept + s.tentative + s.decline == 0 then return "No replies yet" end
  local t = s.accept .. " coming"
  if s.tentative > 0 then t = t .. ", " .. s.tentative .. " maybe" end
  return t
end

-- Upcoming events in the next week that I haven't replied to.
function EV.UnansweredCount()
  local now, n = GetServerTime(), 0
  for _, e in ipairs(EV.Upcoming()) do
    if not e.cancelled and e.start <= now + 7 * DAY and not EV.MySignUp(e.id) then n = n + 1 end
  end
  return n
end

---------------------------------------------------------------------------
-- Attendance
---------------------------------------------------------------------------

-- Returns attended, total for events with attendance taken in the last `days` days.
-- Alts count towards their main, and being on standby counts as attending.
-- Kept until the next change or the next minute: sorting the roster by attendance asks for every
-- member many times over.
local attCache = {}

function EV.AttendanceFor(name, days)
  local stamp = TLN.changeSerial .. ":" .. math.floor(GetServerTime() / 60)
  if attCache.stamp ~= stamp then attCache = { stamp = stamp } end
  local ck = (TLN.Key(name) or "?") .. ":" .. (days or "")
  local hit = attCache[ck]
  if hit then return hit[1], hit[2] end
  local attended, total = EV.CountAttendance(name, days)
  attCache[ck] = { attended, total }
  return attended, total
end

function EV.CountAttendance(name, days)
  local keys = TLN.Profiles.PersonKeys(name)
  local since, now = GetServerTime() - (days or EV.ATTENDANCE_DAYS) * DAY, GetServerTime()
  local attended, total = 0, 0
  for _, e in ipairs(Store.List(EVENTS)) do
    if not e.cancelled and e.attendanceAt and e.start >= since and e.start <= now then
      total = total + 1
      local was = false
      for _, n in ipairs(e.attended or {}) do
        if keys[TLN.Key(n)] then was = true break end
      end
      for _, n in ipairs(e.bench or {}) do
        if not was and keys[TLN.Key(n)] then was = true end
      end
      if was then attended = attended + 1 end
    end
  end
  return attended, total
end

function EV.AttendanceText(name, days)
  local a, t = EV.AttendanceFor(name, days)
  if t == 0 then return "" end
  return math.floor(a / t * 100 + 0.5) .. "%"
end

-- The event happening right now, if any (for tagging loot).
function EV.Current()
  for _, e in ipairs(EV.Upcoming()) do
    if EV.IsNow(e) then return e end
  end
end

-- Names of everyone in my group, including me.
function EV.GroupMembers()
  local out = { TLN.Me() }
  if IsInRaid() then
    for i = 1, GetNumGroupMembers() do
      local name -- I'm in the list too, and already counted
      if not TLN.Safe(UnitIsUnit, "raid" .. i, "player") then
        name = TLN.SafeUnitName("raid" .. i) or TLN.Safe(GetRaidRosterInfo, i)
      end
      if type(name) == "string" and name ~= "" then out[#out + 1] = name end
    end
  elseif IsInGroup() then
    for i = 1, GetNumSubgroupMembers() do
      local name = TLN.SafeUnitName("party" .. i)
      if name then out[#out + 1] = name end
    end
  end
  return out
end

-- Officers and raid leaders: record who's in the group now. Adds to anyone already recorded.
function EV.TakeAttendance(id)
  local e = Store.Copy(EV.Get(id))
  if not e then return nil end
  if not TLN.IAmRaidLeader() then TLN.Print("Only officers and raid leaders can take attendance.") return nil end
  if not IsInGroup() then TLN.Print("Join the group for this event first, then take attendance.") return nil end
  local names = {}
  for _, n in ipairs(e.attended or {}) do names[#names + 1] = n end
  for _, n in ipairs(EV.GroupMembers()) do names[#names + 1] = n end
  e.attended = NameList(names)
  e.attendanceAt = GetServerTime()
  e.attendanceBy = TLN.Me()
  if Store.Put(EVENTS, id, e) then
    TLN.Print("Attendance taken for " .. e.title .. ": " .. #e.attended .. " people.")
  end
  return e
end

---------------------------------------------------------------------------
-- Changes
---------------------------------------------------------------------------

-- Officers and raid leaders create (id nil) or edit an event. fields: title, kind, start, duration, desc, need, closes,
-- attune (an attunement id, or "" for none).
function EV.Save(id, fields)
  if not TLN.IAmRaidLeader() then return nil, "Only officers and raid leaders can create events." end
  local title = TLN.Clean(fields.title, 60)
  if title == "" then return nil, "Give the event a title." end
  if not fields.start or fields.start < GetServerTime() - DAY then return nil, "Pick a start time that hasn't passed." end
  local e = {}
  local existing = id and EV.Get(id)
  for k, v in pairs(existing or {}) do e[k] = v end
  e.title, e.kind, e.start = title, EV.KIND_LABEL[fields.kind] and fields.kind or "raid", fields.start
  e.duration = fields.duration or 180
  e.desc = TLN.CleanBlock(fields.desc, 500)
  e.need = { tank = Count(fields.need and fields.need.tank), healer = Count(fields.need and fields.need.healer),
    dps = Count(fields.need and fields.need.dps) }
  e.closes = EV.CLOSES_LABEL[tonumber(fields.closes)] and tonumber(fields.closes) or 0
  e.attune = TLN.Clean(fields.attune, 48)
  e.author = e.author or TLN.Me()
  e.attended = e.attended or {}
  e.bench = e.bench or {}
  local saved = Store.Put(EVENTS, id or Store.NewId(), e)
  -- Moved: my own reminder should go off at the new time.
  if saved and existing and existing.start ~= saved.start and TLN_DB.reminded then TLN_DB.reminded[saved.id] = nil end
  return saved
end

-- Officers and raid leaders: put someone who signed up on standby for an event, or take them off it.
function EV.SetStandby(id, name, on)
  local e = EV.Get(id)
  if not e then return nil end
  if not TLN.IAmRaidLeader() then TLN.Print("Only officers and raid leaders can put people on standby.") return nil end
  local copy = {}
  for k, v in pairs(e) do copy[k] = v end
  local names, k = {}, TLN.Key(name)
  for _, n in ipairs(e.bench or {}) do
    if TLN.Key(n) ~= k then names[#names + 1] = n end
  end
  if on then names[#names + 1] = name end
  copy.bench = NameList(names, 40)
  return Store.Put(EVENTS, id, copy)
end

function EV.SetCancelled(id, cancelled)
  local e = Store.Copy(EV.Get(id))
  if not e then return end
  if not TLN.IAmRaidLeader() then TLN.Print("Only officers and raid leaders can cancel events.") return end
  e.cancelled = cancelled and true or false
  Store.Put(EVENTS, id, e)
end

function EV.Delete(id)
  if not TLN.IAmRaidLeader() then TLN.Print("Only officers and raid leaders can remove events.") return end
  Store.Delete(EVENTS, id)
end

---------------------------------------------------------------------------
-- Repeating events: a series holds the details, and officers' and raid leaders' clients create its
-- dates as ordinary events a few weeks ahead. Each date's id comes from the series and the day, so two
-- of them creating the same date make the same event, and a removed date stays removed.
---------------------------------------------------------------------------

function EV.Series(id) return id and id ~= "" and Store.Get(SERIES, id) or nil end

-- Start of a series' nth date (0 is the first): the same time of day as the first, in server time, so
-- a 20:00 raid stays at 20:00 when the clocks change, and every officer works out the same dates
-- whatever their own time zone.
function EV.SeriesStart(s, n)
  local f = TLN.ServerDate("*t", s.first)
  return TLN.ServerTime({ year = f.year, month = f.month, day = f.day + n * s.every, hour = f.hour, min = f.min, sec = 0 })
end

-- A date's id: the series and the server's day. Before 2.22 the day was the UK's (and before 2.21 the
-- officer's own), so an older date can have another day in its id: TopUpSeries and SaveSeries match
-- dates by their start too.
function EV.SeriesEventId(seriesId, start) return seriesId .. ":" .. TLN.ServerDate("%Y%m%d", start) end

-- The dates of a series from `from` up to `to`: { [eventId] = start }.
local function SeriesDates(sid, s, from, to)
  local out = {}
  local n = math.max(0, math.floor((from - s.first) / (s.every * DAY)) - 1)
  local start = EV.SeriesStart(s, n)
  while start <= to do
    if start >= from then out[EV.SeriesEventId(sid, start)] = start end
    n = n + 1
    start = EV.SeriesStart(s, n)
  end
  return out
end

local function DateFields(s, start, sid)
  return { title = s.title, kind = s.kind, start = start, duration = s.duration, desc = s.desc,
    need = { tank = s.need.tank, healer = s.need.healer, dps = s.need.dps }, closes = s.closes, series = sid,
    attune = s.attune or "" }
end

-- Officers and raid leaders: creates the missing upcoming dates of every running series. Returns how many it made.
function EV.TopUpSeries()
  if not TLN_DB or not TLN.Active() or not TLN.IAmRaidLeader() then return 0 end
  local now, made = GetServerTime(), 0
  local all = Store.All(EVENTS) -- includes removed dates, so they aren't made again
  -- Dates already made, by their start too: an older date can have another day in its id (see
  -- EV.SeriesEventId).
  local have = {}
  for _, e in pairs(all) do
    if e.series then have[e.series .. "@" .. tostring(e.start)] = true end
  end
  for _, s in ipairs(Store.List(SERIES, function(s) return not s.ended end)) do
    for id, start in pairs(SeriesDates(s.id, s, now, now + EV.SERIES_AHEAD_DAYS * DAY)) do
      if not all[id] and not have[s.id .. "@" .. tostring(start)] then
        local e = DateFields(s, start, s.id)
        e.author, e.attended, e.bench = s.author, {}, {}
        if Store.Put(EVENTS, id, e) then made = made + 1 end
      end
    end
  end
  return made
end

-- Officers and raid leaders create a repeating event (id nil), or change one from a date onwards (fromStart: the
-- start of the date being edited). fields as EV.Save, plus every (7 or 14 days).
-- Returns the series and the id of its first date.
function EV.SaveSeries(id, fields, fromStart)
  if not TLN.IAmRaidLeader() then return nil, "Only officers and raid leaders can create events." end
  local title = TLN.Clean(fields.title, 60)
  if title == "" then return nil, "Give the event a title." end
  if not fields.start or fields.start < GetServerTime() - DAY then return nil, "Pick a start time that hasn't passed." end
  local existing = EV.Series(id)
  local s = {}
  for k, v in pairs(existing or {}) do s[k] = v end
  s.title, s.kind, s.first = title, EV.KIND_LABEL[fields.kind] and fields.kind or "raid", fields.start
  s.every = (fields.every == 7 or fields.every == 14) and fields.every or s.every or 7
  s.duration = fields.duration or 180
  s.desc = TLN.CleanBlock(fields.desc, 500)
  s.need = { tank = Count(fields.need and fields.need.tank), healer = Count(fields.need and fields.need.healer),
    dps = Count(fields.need and fields.need.dps) }
  s.closes = EV.CLOSES_LABEL[tonumber(fields.closes)] and tonumber(fields.closes) or 0
  s.attune = TLN.Clean(fields.attune, 48)
  s.ended = false
  s.author = s.author or TLN.Me()
  local sid = existing and id or Store.NewId()
  if not Store.Put(SERIES, sid, s) then return nil, "You don't have permission to do that." end

  if existing then
    -- Dates already made from this one on: move the ones still in the schedule, remove the rest.
    local from = math.min(fromStart or GetServerTime(), fields.start)
    local dates = SeriesDates(sid, s, from, GetServerTime() + EV.SERIES_AHEAD_DAYS * DAY)
    local all, taken = Store.All(EVENTS), {}
    for _, e in ipairs(Store.List(EVENTS, function(e) return e.series == sid and e.start >= from end)) do
      local start = dates[e.id]
      -- An older date can have another day in its id (see EV.SeriesEventId): match it by the server's day.
      local alt = EV.SeriesEventId(sid, e.start)
      if not start and alt ~= e.id and dates[alt] and not all[alt] and not taken[alt] then
        start, taken[alt] = dates[alt], true
      end
      if start then
        local copy = {}
        for k, v in pairs(e) do copy[k] = v end
        for k, v in pairs(DateFields(s, start, sid)) do copy[k] = v end
        Store.Put(EVENTS, e.id, copy)
      else
        Store.Delete(EVENTS, e.id)
      end
    end
  end
  EV.TopUpSeries()
  return s, EV.SeriesEventId(sid, fields.start)
end

-- Officers and raid leaders: stops a series repeating and removes its dates that haven't started yet.
function EV.StopSeries(sid)
  local s = EV.Series(sid)
  if not s then return nil end
  if not TLN.IAmRaidLeader() then TLN.Print("Only officers and raid leaders can change events.") return nil end
  local copy = {}
  for k, v in pairs(s) do copy[k] = v end
  copy.ended = true
  if not Store.Put(SERIES, sid, copy) then return nil end
  local now, removed = GetServerTime(), 0
  for _, e in ipairs(Store.List(EVENTS, function(e) return e.series == sid and e.start > now end)) do
    if Store.Delete(EVENTS, e.id) then removed = removed + 1 end
  end
  TLN.Print(s.title .. " won't repeat any more. " .. removed .. " upcoming date(s) removed.")
  return removed
end

-- Sign up (or change my reply). role defaults to my profile's role.
function EV.SignUp(eventId, status, role, note)
  local e = EV.Get(eventId)
  if not e then return nil, "That event no longer exists." end
  if e.cancelled then return nil, "That event has been cancelled." end
  local me = TLN.MyKey()
  local current = EV.MySignUp(eventId)
  if not role then
    local p = TLN.Profiles and TLN.Profiles.Mine()
    role = (current and current.role) or (p and p.role ~= "" and p.role) or "dps"
  end
  status = EV.STATUS_LABEL[status] and status or "accept"
  local keepsPlace = current and not CameBack(current, status)
  local sameReply = current and current.status == status
  local closes = EV.ClosesAt(e)
  local r = Store.Put(SIGNUPS, eventId .. ":" .. me, {
    owner = me, name = TLN.Me(), event = eventId, start = e.start,
    status = status, role = EV.ROLE_PLURAL[role] and role or "dps",
    note = TLN.Clean(note or (current and current.note) or "", 60),
    first = keepsPlace and EV.FirstReply(current) or GetServerTime(),
    statusAt = sameReply and EV.StatusAt(current) or GetServerTime(),
  })
  if r and closes and EV.IsLate(e, r) and not (sameReply and EV.IsLate(e, current)) then
    TLN.Print("Sign-ups for " .. e.title .. " closed at " .. TLN.FormatEventTime(closes, "%H:%M") .. ", so your reply is marked late.")
  end
  local AT = TLN.Attunements
  local a = r and r.status ~= "decline" and (e.attune or "") ~= "" and AT and AT.Get(e.attune)
  if a and not AT.Check(a) then
    TLN.Print("You're not attuned to " .. a.name .. " yet. Type " .. TLN.TECH .. "/tln attune|r to see what's needed.")
  end
  return r
end

-- Officers and raid leaders: invite everyone who said they're coming (and maybe, if asked). Standby isn't invited.
function EV.InviteSignedUp(eventId, includeMaybe)
  if not TLN.IAmRaidLeader() then TLN.Print("Only officers and raid leaders can send event invites.") return 0 end
  local names = {}
  for _, su in ipairs(EV.SignUps(eventId)) do
    if (su.status == "accept" or (includeMaybe and su.status == "tentative")) and not EV.OnStandby(EV.Get(eventId), su.name) then
      names[#names + 1] = su.name
    end
  end
  return EV.InviteNames(names, "Everyone who's coming is already in your group.")
end

-- Invites people who aren't in my group yet, turning a party into a raid if they won't fit. Says `nobody`
-- if there's no one left to invite. Returns how many were invited.
function EV.InviteNames(list, nobody)
  local names, inGroup = {}, {}
  for _, n in ipairs(EV.GroupMembers()) do inGroup[TLN.Key(n)] = true end
  for _, n in ipairs(list) do
    if not inGroup[TLN.Key(n)] then names[#names + 1] = n end
  end
  if #names == 0 then TLN.Print(nobody) return 0 end

  local room = #names
  if not IsInRaid() and #names + #EV.GroupMembers() > 5 then
    if IsInGroup() and C_PartyInfo and C_PartyInfo.ConvertToRaid then
      pcall(C_PartyInfo.ConvertToRaid)
    else
      room = 5 - #EV.GroupMembers()
      TLN.Print("A party only holds 5. Invite again once the first people join and it'll switch to a raid.")
    end
  end
  for i = 1, math.min(room, #names) do TLN.Invite(names[i]) end
  TLN.Print("Invited " .. math.min(room, #names) .. " people.")
  return math.min(room, #names)
end

---------------------------------------------------------------------------
-- Reminders and attendance prompts (checked every minute)
---------------------------------------------------------------------------

-- A nudge about an event I haven't replied to, when it's this many hours away.
EV.NUDGE_FROM_HOURS, EV.NUDGE_TO_HOURS = 12, 36

local lastTopUp = 0
local topUpFrom = 0 -- not before this: an officer who's been away should catch up first
EV.TOPUP_WAIT = 90

function EV.Check()
  if not TLN_DB or not TLN.Active() then return end
  local now = GetServerTime()
  -- Officers and raid leaders make the next dates of repeating events, at most once an hour. Not until the login
  -- catch-up is in, or an officer who's been away could bring back a date someone removed, or
  -- write old details over a newer change.
  local catchingUp = ns.Sync and ns.Sync.CatchingUp and ns.Sync.CatchingUp()
  if now - lastTopUp >= 3600 and now >= topUpFrom and not catchingUp then
    lastTopUp = now
    EV.TopUpSeries()
  end
  TLN_DB.reminded = TLN_DB.reminded or {}
  for _, e in ipairs(EV.Upcoming()) do
    if not e.cancelled then
      local mine = EV.MySignUp(e.id)
      local untilStart = e.start - now
      if mine and mine.status ~= "decline" and untilStart > 0 and untilStart <= EV.REMIND_MINUTES * 60
        and not TLN_DB.reminded[e.id] then
        TLN_DB.reminded[e.id] = true
        local mins = math.max(1, math.floor(untilStart / 60 + 0.5))
        local where = TLN.RaidPlans.WhereText(TLN.RaidPlans.Published(e.id), TLN.Me())
        TLN.Notify(TLN.TECH .. e.title .. "|r starts in " .. mins .. " minutes. You're down as "
          .. strlower(EV.STATUS_LABEL[mine.status]) .. " (" .. EV.ROLE_PLURAL[mine.role] .. ")"
          .. (where and (", in " .. where) or "") .. ".",
          TLN.TECH .. e.title .. "|r starts in " .. mins .. " minutes", "reminder")
      end
      -- The day before, a nudge about an event I haven't replied to. Kept for each character, as
      -- TLN_DB is the whole account's and each character replies for themselves.
      local nudged = "nudge:" .. (TLN.MyKey() or "") .. ":" .. e.id
      if TLN_DB.settings.eventAlerts and not mine and not TLN_DB.reminded[nudged]
        and untilStart >= EV.NUDGE_FROM_HOURS * 3600 and untilStart <= EV.NUDGE_TO_HOURS * 3600 then
        TLN_DB.reminded[nudged] = true
        TLN.Print(TLN.TECH .. e.title .. "|r is on " .. TLN.FormatEventTime(e.start) .. " and you haven't replied yet. Open "
          .. TLN.TECH .. "Events|r to say if you're coming.")
      end
      local prompted = "prompt:" .. e.id
      if TLN.IAmRaidLeader() and IsInGroup() and not e.attendanceAt and not TLN_DB.reminded[prompted]
        and now >= e.start + EV.PROMPT_AFTER_MINUTES * 60 and now <= EV.Ends(e) then
        TLN_DB.reminded[prompted] = true
        local question = "Take attendance for " .. e.title .. " now?"
        if ns.W and ns.W.Confirm then
          ns.W.Confirm(question, function() EV.TakeAttendance(e.id) end)
        else
          TLN.Print(question)
        end
      end
    end
  end
  -- Forget reminders for events that have gone.
  for k in pairs(TLN_DB.reminded) do
    if not EV.Get((k:gsub("^prompt:", ""):gsub("^nudge:[^:]*:", ""))) then TLN_DB.reminded[k] = nil end
  end
end

function EV.OnLogin()
  topUpFrom = GetServerTime() + EV.TOPUP_WAIT
  C_Timer.After(20, EV.Check)
  if C_Timer.NewTicker then C_Timer.NewTicker(60, EV.Check) end
end

TLN.AddCommand({ "events" }, "events", "list upcoming guild events", function()
  local list = EV.Upcoming()
  if #list == 0 then TLN.Print("No upcoming events.") return end
  for _, e in ipairs(list) do
    local mine = EV.MySignUp(e.id)
    TLN.Print(TLN.FormatEventTime(e.start) .. "  |cffffffff" .. e.title .. "|r  (" .. EV.KIND_LABEL[e.kind] .. ")  "
      .. (e.cancelled and "Cancelled" or EV.SummaryText(e.id))
      .. (mine and ("  ·  you: " .. EV.STATUS_LABEL[mine.status]) or ""))
  end
end)
