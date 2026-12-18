-- Guild time: dates every copy of the addon agrees on, whatever the player's own time zone.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, EV, Loot = ns.TLN, ns.TLN.Events, ns.TLN.Loot

-- The clocks change at 01:00 GMT on the last Sunday in March and October
local spring = 1774746000 -- 2026-03-29 01:00:00 UTC
local autumn = 1792890000 -- 2026-10-25 01:00:00 UTC
check(date("!%Y-%m-%d %H:%M", spring) == "2026-03-29 01:00" and date("!%Y-%m-%d %H:%M", autumn) == "2026-10-25 01:00", "test dates are right")
check(TLN.GuildOffset(spring - 1) == 0 and TLN.GuildOffset(spring) == 3600, "summer time starts on the last Sunday in March")
check(TLN.GuildOffset(autumn - 1) == 3600 and TLN.GuildOffset(autumn) == 0, "and ends on the last Sunday in October")
check(TLN.GuildOffset(1765000000) == 0, "December is GMT")
check(TLN.GuildDate("%Y-%m-%d %H:%M", spring) == "2026-03-29 02:00", "guild time is an hour ahead in summer")
check(TLN.GuildDate("%H:%M", 1765000000) == date("!%H:%M", 1765000000), "and the same as GMT in winter")

-- Going there and back
for _, t in ipairs({ 1765000000, spring + 7200, autumn + 7200, 1780000000 }) do
  check(TLN.GuildTime(TLN.GuildDate("*t", t)) == t, "a guild date and time turns back into the same server time (" .. t .. ")")
end
check(TLN.GuildTime({ year = 2026, month = 1, day = 31 + 29, hour = 20, min = 0 }) ==
  TLN.GuildTime({ year = 2026, month = 3, day = 1, hour = 20, min = 0 }), "days past the month's end roll on")

-- A weekly raid stays at 20:00 guild time across the clocks changing
local s = { first = TLN.GuildTime({ year = 2026, month = 3, day = 15, hour = 20, min = 0 }), every = 7 }
for n = 0, 3 do
  check(TLN.GuildDate("%H:%M", EV.SeriesStart(s, n)) == "20:00", "date " .. n .. " of the series is at 20:00 guild time")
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
check(seriesId == "weekly:20260329", "series ids are the guild's date (" .. seriesId .. ")")
