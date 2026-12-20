-- The realm's clock through the year: dates in ids and repeating events' dates every copy of the addon
-- agrees on, whatever the player's own time zone.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, EV, Loot = ns.TLN, ns.TLN.Events, ns.TLN.Loot
local HOUR = 3600

local function Realm(lead, changes)
  REALM_LEAD, REALM_API = lead, "local"
  TLN.REALM_CLOCK.changes = changes or "eu"
  TLN.ResetRealmClock()
end

-- A realm on UK time (the guild's own): the clocks change at 01:00 GMT on the last Sunday in March and October
Realm(0)
local spring = 1774746000 -- 2026-03-29 01:00:00 UTC
local autumn = 1792890000 -- 2026-10-25 01:00:00 UTC
check(date("!%Y-%m-%d %H:%M", spring) == "2026-03-29 01:00" and date("!%Y-%m-%d %H:%M", autumn) == "2026-10-25 01:00", "test dates are right")
check(TLN.RealmOffset(spring - 1) == 0 and TLN.RealmOffset(spring) == HOUR, "summer time starts on the last Sunday in March")
check(TLN.RealmOffset(autumn - 1) == HOUR and TLN.RealmOffset(autumn) == 0, "and ends on the last Sunday in October")
check(TLN.RealmOffset(1765000000) == 0, "December is GMT")
check(TLN.ServerDate("%Y-%m-%d %H:%M", spring) == "2026-03-29 02:00", "server time is an hour ahead in summer")
check(TLN.ServerDate("%H:%M", 1765000000) == date("!%H:%M", 1765000000), "and the same as GMT in winter")

-- Read in summer, the realm's clock still knows its winter time
SetNow(1780000000)
Realm(HOUR)
check(TLN.RealmOffset(1765000000) == 0 and TLN.RealmOffset(1780000000) == HOUR, "a clock read in summer gives the winter time too")
SetNow(1765000000)

-- With no clock from the game, TLN.REALM_CLOCK's standard time
Realm(nil)
TLN.REALM_CLOCK.standard = 1
TLN.ResetRealmClock()
check(TLN.RealmOffset(1765000000) == HOUR and TLN.RealmOffset(spring) == 2 * HOUR, "with no clock from the game, the guild's setting")
TLN.REALM_CLOCK.standard = 0
Realm(0)

-- Going there and back
for _, t in ipairs({ 1765000000, spring + 7200, autumn + 7200, 1780000000 }) do
  check(TLN.ServerTime(TLN.ServerDate("*t", t)) == t, "a server date and time turns back into the same time (" .. t .. ")")
end
check(TLN.ServerTime({ year = 2026, month = 1, day = 31 + 29, hour = 20, min = 0 }) ==
  TLN.ServerTime({ year = 2026, month = 3, day = 1, hour = 20, min = 0 }), "days past the month's end roll on")

-- A weekly raid stays at 20:00 server time across the clocks changing
local s = { first = TLN.ServerTime({ year = 2026, month = 3, day = 15, hour = 20, min = 0 }), every = 7 }
for n = 0, 3 do
  check(TLN.ServerDate("%H:%M", EV.SeriesStart(s, n)) == "20:00", "date " .. n .. " of the series is at 20:00 server time")
end
check(EV.SeriesStart(s, 2) - EV.SeriesStart(s, 1) == 7 * 86400 - 3600, "the week the clocks go forward is an hour short")

-- Officers in another time zone work out the same ids
local realDate = date
local first = EV.SeriesStart(s, 2)
local seriesId = EV.SeriesEventId("weekly", first)
local lootId = Loot.AutoId(16309, "Memberlass Hart", first + 3 * 3600, 1) -- 23:00, the same raid night
local lateId = Loot.AutoId(16309, "Memberlass Hart", first + 5 * 3600 + 1800, 1) -- 01:30, still that night
date = function(f, t) -- pretend the player's clock is ten hours ahead
  if type(f) == "string" and f:sub(1, 1) == "!" then return realDate(f, t) end
  return realDate("!" .. (f or "%c"), (t or NOW) + 36000)
end
local ok, err = pcall(function()
  check(EV.SeriesStart(s, 2) == first, "a series date is the same wherever the officer is")
  check(EV.SeriesEventId("weekly", first) == seriesId, "and so is its id")
  check(Loot.AutoId(16309, "Memberlass Hart", first + 3 * 3600, 1) == lootId, "an automatic loot record's id too")
end)
date = realDate
assert(ok, err)
check(lootId == lateId, "loot after midnight belongs to the raid night before")
check(seriesId == "weekly:20260329", "series ids are the server's date (" .. seriesId .. ")")

-- A realm in America: five hours behind GMT in winter, changing its clocks on the second Sunday in
-- March and the first in November (8 March and 1 November in 2026), at 02:00 its own time
Realm(-5 * HOUR, "us")
local usSpring = 1772953200 -- 2026-03-08 07:00 UTC
local usAutumn = 1793512800 -- 2026-11-01 06:00 UTC
check(date("!%Y-%m-%d %H:%M", usSpring) == "2026-03-08 07:00" and date("!%Y-%m-%d %H:%M", usAutumn) == "2026-11-01 06:00", "US test dates are right")
check(TLN.RealmOffset(usSpring - 1) == -5 * HOUR and TLN.RealmOffset(usSpring) == -4 * HOUR, "its summer time starts on the second Sunday in March")
check(TLN.RealmOffset(usAutumn - 1) == -4 * HOUR and TLN.RealmOffset(usAutumn) == -5 * HOUR, "and ends on the first Sunday in November")
check(TLN.RealmOffset(spring) == -4 * HOUR, "so it's four hours behind when the UK's clocks change")

-- Its raids are at its own 20:00 and its days are its own, even when it's tomorrow in the UK
local us = { first = TLN.ServerTime({ year = 2026, month = 3, day = 1, hour = 20, min = 0 }), every = 7 }
for n = 0, 4 do
  check(TLN.ServerDate("%H:%M", EV.SeriesStart(us, n)) == "20:00", "US date " .. n .. " is at 20:00 server time")
end
check(EV.SeriesStart(us, 1) - EV.SeriesStart(us, 0) == 7 * 86400 - 3600, "the week its clocks go forward is an hour short")
check(EV.SeriesEventId("weekly", EV.SeriesStart(us, 1)) == "weekly:20260308", "and the id has the realm's day, not the UK's")
local usNight = Loot.AutoId(16309, "Memberlass Hart", EV.SeriesStart(us, 1) + 5 * 3600 + 1800, 1) -- 01:30 there
check(usNight:find("%-20260308%-1$"), "loot at 01:30 on its clock belongs to its night before (" .. usNight .. ")")

-- A realm that never changes its clocks
Realm(9 * HOUR, "none")
check(TLN.RealmOffset(spring) == 9 * HOUR and TLN.RealmOffset(1765000000) == 9 * HOUR, "a realm with no summer time keeps one time")

Realm(nil)
