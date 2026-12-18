-- Events: standby, the sign-up cut-off and repeating events.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, EV, Store = ns.TLN, ns.TLN.Events, ns.Store
local DAY, HOUR = 86400, 3600

local function signup(e, owner, status, role, at)
  local was = NOW
  SetNow(math.max(NOW, at or NOW)) -- a reply can't arrive before it's made
  Store.Apply("signups", e.id .. ":" .. owner:lower(), { owner = owner, name = owner, event = e.id, status = status,
    role = role or "dps", note = "", start = e.start, updated = at or NOW, updatedBy = owner })
  SetNow(was)
end

-- Standby --------------------------------------------------------------------------------------------
local e = EV.Save(nil, { title = "Blackwing Lair", kind = "raid", start = NOW + 2 * DAY, duration = 180, need = {},
  closes = 120 })
check(e.closes == 120 and #e.bench == 0, "an event can have a sign-up cut-off")
signup(e, "Pellew Thorne", "accept", "tank")
signup(e, "Fremantle Rook", "accept", "healer")
signup(e, "Berryy Marsh", "tentative")
check(EV.SetStandby(e.id, "Fremantle Rook", true), "officer puts someone on standby")
local s = EV.Summary(e.id)
check(s.accept == 1 and #s.standby == 1 and s.standby[1].name == "Fremantle Rook" and s.roles.healer == 0,
  "standby is listed apart and left out of the role counts")
check(EV.LineUpFlags(EV.Get(e.id), s.standby[1]) == "Standby", "standby shows in the line-up flags")
EV.SetStandby(e.id, "Fremantle Rook", true)
check(#EV.Get(e.id).bench == 1, "putting someone on standby twice doesn't list them twice")

GROUP, IN_RAID, INVITED = {}, true, {}
EV.InviteSignedUp(e.id)
check(#INVITED == 1 and INVITED[1] == "Pellew Thorne", "invites skip anyone on standby")

SetMe("Memberlass Hart", 4)
check(EV.SetStandby(e.id, "Pellew Thorne", true) == nil, "members can't put people on standby")
SetMe("Officerguy Steele", 1)

-- Standby counts as attending
SetNow(e.start + 20 * 60)
GROUP = { "Pellew Thorne" }
EV.TakeAttendance(e.id)
SetNow(NOW + DAY)
check(EV.AttendanceFor("Fremantle Rook") == 1, "being on standby counts as attending")
check(EV.AttendanceFor("Berryy Marsh") == 0, "someone who only said maybe didn't attend")
EV.SetStandby(e.id, "Fremantle Rook", false)
check(EV.AttendanceFor("Fremantle Rook") == 0 and #EV.Summary(e.id).standby == 0, "taking someone off standby")

-- Sign-up cut-off --------------------------------------------------------------------------------------
local e2 = EV.Save(nil, { title = "Zul'Gurub", kind = "raid", start = NOW + DAY, duration = 120, need = {}, closes = 60 })
check(EV.ClosesAt(e2) == e2.start - HOUR, "sign-ups close an hour before the start")
signup(e2, "Pellew Thorne", "accept", "tank", e2.start - 2 * HOUR)
signup(e2, "Duckworth Grey", "decline", "dps", e2.start - 30 * 60)
s = EV.Summary(e2.id)
check(#s.late == 1 and s.late[1].name == "Duckworth Grey", "a reply after the cut-off is late")
check(EV.LineUpFlags(e2, s.byStatus.decline[1]) == "Late", "late shows in the line-up flags")
SetMe("Memberlass Hart", 4)
SetNow(e2.start - 10 * 60)
ClearPrints()
check(EV.SignUp(e2.id, "accept", "healer"), "signing up after the cut-off still works")
check(Printed("closed at") and Printed("marked late"), "but says it's marked late")
SetMe("Officerguy Steele", 1)
local e3 = EV.Save(nil, { title = "No cut-off", start = NOW + DAY, need = {} })
check(EV.ClosesAt(e3) == nil, "no cut-off unless one's chosen")

-- Repeating events --------------------------------------------------------------------------------------
SetNow(NOW + 10 * DAY)
local first = NOW + 2 * DAY
RunTimers()
ClearSent()
local series, firstId = EV.SaveSeries(nil, { title = "Molten Core", kind = "raid", start = first, duration = 180,
  need = { tank = 2 }, closes = 120, every = 7 })
check(series and series.every == 7 and firstId:find(":%d%d%d%d%d%d%d%d$"), "officer creates a weekly event")
check(EV.Get(firstId) and EV.Get(firstId).series == series.id and EV.Get(firstId).closes == 120,
  "its first date is an ordinary event that knows its series")
local function Dates(sid)
  local list = Store.List("events", function(x) return x.series == sid end)
  table.sort(list, function(a, b) return a.start < b.start end)
  return list
end
local dates = Dates(series.id)
check(#dates == 4, "dates are made four weeks ahead (" .. #dates .. ")")
check(date("%H:%M", dates[4].start) == date("%H:%M", first) and date("%w", dates[4].start) == date("%w", first),
  "every date is the same day and time")
RunTimers()
local codes = {}
for _, r in ipairs(SentRecords(ns)) do codes[r.code] = (codes[r.code] or 0) + 1 end
check(codes.es == 1 and codes.ev == 4, "the series and its dates are shared")

-- Topping up again makes nothing new, and a removed date stays removed
check(EV.TopUpSeries() == 0, "topping up again makes nothing new")
EV.Delete(dates[2].id)
check(EV.TopUpSeries() == 0 and EV.Get(dates[2].id) == nil, "a removed date isn't made again")
EV.Save(dates[3].id, { title = "Molten Core (fire resistance)", kind = "raid", start = dates[3].start, need = {} })
SetNow(NOW + 7 * DAY)
check(EV.TopUpSeries() == 1, "a week later, the next date is made")
check(EV.Get(dates[3].id).title == "Molten Core (fire resistance)", "a date edited on its own is left alone")

-- Another officer topping up makes the same dates, not copies
local mine = {}
for _, x in ipairs(Dates(series.id)) do mine[x.id] = true end
Receive(ns, "series", series.id, Store.Get("series", series.id), "GUILD", "Officerguy Steele-")
check(#Dates(series.id) == 4, "the same dates whoever makes them")

-- A date made before 2.21 can have the officer's own day in its id rather than the guild's
local last = Dates(series.id)[4]
local legacy = series.id .. ":19990101"
local allEvents = Store.All("events")
allEvents[legacy] = Store.Copy(last)
allEvents[legacy].id = legacy
allEvents[last.id] = nil
check(EV.TopUpSeries() == 0, "a date with an older id isn't made again")
local d1 = Dates(series.id)[1]
EV.SaveSeries(series.id, { title = "Molten Core", kind = "raid", start = d1.start, duration = 180, need = {}, every = 7 }, d1.start)
check(EV.Get(legacy) and #Dates(series.id) == 4, "changing the series keeps it, rather than removing it and making another")

-- Members can't make a series
SetMe("Memberlass Hart", 4)
check(EV.SaveSeries(nil, { title = "Mine", start = NOW + DAY, every = 7 }) == nil, "members can't create a series")
Receive(ns, "series", "fake", { title = "Fake", first = NOW + DAY, every = 7, kind = "raid", need = {},
  updated = NOW, updatedBy = "Memberlass Hart" }, "GUILD", "Memberlass Hart-")
check(EV.Series("fake") == nil, "a member's series is ignored")
check(EV.TopUpSeries() == 0, "members' clients don't make dates")
SetMe("Officerguy Steele", 1)

-- Changing this and later dates: a new day and time
local upcoming = Dates(series.id)
local from = upcoming[2]
local newStart = from.start + DAY + HOUR
EV.SaveSeries(series.id, { title = "Molten Core", kind = "raid", start = newStart, duration = 180, need = {}, every = 7 },
  from.start)
check(EV.Get(upcoming[1].id) and EV.Get(upcoming[1].id).start == upcoming[1].start, "earlier dates are left alone")
check(EV.Get(from.id) == nil, "later dates on the old day are removed")
local moved = Dates(series.id)
check(moved[2].start == newStart and date("%H:%M", moved[#moved].start) == date("%H:%M", newStart),
  "later dates move to the new day and time")

-- Stopping
ClearPrints()
local removed = EV.StopSeries(series.id)
check(removed >= 1 and Printed("won't repeat"), "stopping a series removes its upcoming dates")
check(EV.Series(series.id).ended and EV.TopUpSeries() == 0, "a stopped series makes no more dates")

-- Bad data
Receive(ns, "series", "odd", { title = "Odd", first = NOW, every = 3, kind = "raid", need = {}, updated = NOW,
  updatedBy = "Otherofficer Quayle" }, "GUILD", "Otherofficer Quayle-")
check(EV.Series("odd") == nil, "a series must repeat every 7 or 14 days")
