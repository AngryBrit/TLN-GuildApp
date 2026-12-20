-- Server time: every time is entered and shown in the realm's clock, and event times add the player's
-- own time when it's different.

local dir = ADDON_FILES[1]:gsub("Core/Init%.lua$", "")
ADDON_FILES[#ADDON_FILES + 1] = dir .. "UI/Widgets.lua"
StaticPopupDialogs = {}

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, W = ns.TLN, ns.W

local HOUR = 3600
local spring = 1774746000 -- 2026-03-29 01:00 GMT, UK clocks go forward
local autumn = 1792890000 -- 2026-10-25 01:00 GMT, UK clocks go back
local raid = TLN.ServerTime({ year = 2025, month = 12, day = 6, hour = 20, min = 0 }) -- Sat 6 Dec 2025, 20:00 GMT
check(date("!%a %H:%M", raid) == "Sat 20:00", "the test raid is on a Saturday at 20:00 GMT")

local function Realm(lead, api)
  REALM_LEAD, REALM_API = lead, api or "local"
  TLN.ResetRealmClock()
end

-- With no clock from the game, server time is guild (UK) time
Realm(nil)
check(TLN.RealmOffset(raid) == 0 and TLN.RealmOffset(spring) == HOUR, "with no realm clock, server time is UK time")

-- The realm clock from C_DateAndTime, rounded to 15 minutes
Realm(-5 * HOUR + 37)
check(TLN.RealmOffset(NOW) == -5 * HOUR, "the realm's clock is read from the game and rounded")
check(TLN.ServerDate("%H:%M", raid) == "15:00", "a realm five hours behind GMT shows 15:00")
check(TLN.RealmOffset(spring + 7 * 86400) == -4 * HOUR, "and changes its clocks when the UK does")

-- Or from GetGameTime when that's all there is, even across midnight
Realm(-8 * HOUR, "game")
check(TLN.RealmOffset(NOW) == -8 * HOUR, "the game clock gives the realm's time when there's nothing else")
Realm(HOUR, "game")
check(TLN.RealmOffset(NOW) == HOUR, "for a realm ahead of GMT too")

-- The realm clock is read again after a minute, and a change has to hold before it's used
Realm(0)
check(TLN.RealmOffset(NOW) == 0, "a UK realm in winter is on GMT")
REALM_LEAD = 2 * HOUR
check(TLN.RealmOffset(NOW) == 0, "the realm clock isn't read again straight away")
local start = NOW
SetNow(start + 61)
check(TLN.RealmOffset(NOW) == 0, "a different reading after a minute isn't used straight away")
SetNow(start + 80)
REALM_LEAD = 0
check(TLN.RealmOffset(NOW) == 0, "and one that doesn't hold is forgotten")
REALM_LEAD = 2 * HOUR
SetNow(start + 141)
check(TLN.RealmOffset(NOW) == 0, "a different reading again starts the wait again")
SetNow(start + 165)
check(TLN.RealmOffset(NOW) == 0, "which hasn't finished yet")
SetNow(start + 172)
check(TLN.RealmOffset(NOW) == 2 * HOUR and TLN_DB.realmStandard == 2 * HOUR, "once it's held for 30 seconds it's used and remembered")
SetNow(start)

-- A reading that can't be right is ignored: early in login the game can give 0
Realm(HOUR)
check(TLN.RealmOffset(NOW) == HOUR and TLN_DB.realmStandard == HOUR, "a good reading is used and remembered")
SetNow(start + 61)
REALM_LOCAL_RAW = 0
check(TLN.RealmOffset(NOW) == HOUR, "a reading of 0 is ignored, and the last good one used")
REALM_LOCAL_RAW = NOW + HOUR + 400
check(TLN.RealmOffset(NOW) == HOUR, "so is one that isn't on a quarter hour")
REALM_LOCAL_RAW = NOW + 20 * HOUR
check(TLN.RealmOffset(NOW) == HOUR, "or one more than 14 hours out")
TLN.ResetRealmClock()
REALM_LOCAL_RAW, REALM_API, REALM_LEAD = 0, "both", -5 * HOUR
check(TLN.RealmOffset(NOW) == -5 * HOUR, "the game clock is used when the other reading can't be right")
Realm(nil)
REALM_LOCAL_RAW = 0
check(TLN.RealmOffset(NOW) == 0, "with no good reading at all, the guild's setting")
REALM_LOCAL_RAW, REALM_LEAD = nil, HOUR
check(TLN.RealmOffset(NOW) == HOUR, "and with nothing remembered, a good reading is used as soon as the game gives one")
SetNow(start)

-- At login the game can give the player's own clock for a moment: it isn't read before they're in
-- the world, and a reading that's different from the one remembered has to hold first
Realm(0)
check(TLN.RealmOffset(NOW) == 0, "the realm's clock is remembered")
TLN.ResetRealmClock(true)
TLN_DB.realmStandard = 0
REALM_LEAD = HOUR
check(TLN.RealmOffset(NOW) == 0, "before the player's in the world, the remembered clock is used")
FireEvent("PLAYER_ENTERING_WORLD")
check(TLN.RealmOffset(NOW) == 0 and TLN_DB.realmStandard == 0, "a wrong reading just after isn't used or remembered")
REALM_LEAD = 0
SetNow(start + 31)
check(TLN.RealmOffset(NOW) == 0 and TLN_DB.realmStandard == 0, "and once the game gives the realm's clock, that's used")
SetNow(start)

-- A US realm: in the hour before and after the clocks go back, the clock fits both winter and summer
-- time, and the one known wins
TLN.REALM_CLOCK = { changes = "us", standard = -5 }
local before, after, july = 1793511000, 1793514600, 1782907200 -- 1 Nov 2026 05:30 and 06:30 GMT, 1 Jul 2026
SetNow(after)
Realm(-5 * HOUR)
check(TLN.RealmOffset(after) == -5 * HOUR and TLN.RealmOffset(july) == -4 * HOUR,
  "just after the clocks go back, a US realm is still five hours behind in winter")
Realm(-5 * HOUR)
TLN.REALM_CLOCK.standard = 0
TLN_DB.realmStandard = -5 * HOUR
check(TLN.RealmOffset(after) == -5 * HOUR and TLN_DB.realmStandard == -5 * HOUR, "the remembered clock settles it too")
SetNow(before)
Realm(-4 * HOUR)
TLN.REALM_CLOCK.standard = -5
check(TLN.RealmOffset(before) == -4 * HOUR and TLN.RealmOffset(after) == -5 * HOUR, "and just before, it's summer time")
TLN.REALM_CLOCK = { changes = "eu", standard = 0 }
SetNow(start)

-- Going there and back, across the clocks changing
for _, lead in ipairs({ 0, -5 * HOUR, 9 * HOUR + 1800 }) do
  Realm(lead)
  for _, t in ipairs({ raid, spring + 2 * HOUR, autumn + 2 * HOUR, 1780000000 }) do
    check(TLN.ServerTime(TLN.ServerDate("*t", t)) == t, "a server date and time turns back into the same time (" .. lead .. ", " .. t .. ")")
  end
end

-- An event's time, with the player's own time when it's different
Realm(0)
local realDate = date
local function Local(shift) -- pretend the player's clock is shift seconds ahead of GMT
  date = function(f, t)
    if type(f) == "string" and f:sub(1, 1) == "!" then return realDate(f, t) end
    return realDate("!" .. (f or "%c"), (t or NOW) + shift)
  end
end
local ok, err = pcall(function()
  Local(0)
  check(TLN.FormatEventTime(raid) == "Sat 06 Dec, 20:00", "no brackets when the player's clock is the server's")
  local span, yours = TLN.FormatEventSpan(raid, raid + 3 * HOUR)
  check(span == "Saturday 06 December, 20:00 to 23:00" and not yours, "nor on the event's page")
  Local(HOUR)
  check(TLN.FormatEventTime(raid) == "Sat 06 Dec, 20:00 server time (21:00 your time)", "the player's own time when it's different")
  check(TLN.FormatEventSpan(raid, raid + 3 * HOUR) == "Saturday 06 December, 20:00 to 23:00 server time (21:00 to 00:00 your time)",
    "and on the event's page")
  check(select(2, TLN.FormatEventSpan(raid, raid + 3 * HOUR)) == true, "which then gives the time a line of its own")
  check(TLN.FormatEventTime(raid, "%H:%M") == "20:00 server time (21:00 your time)", "with a shorter format too")
  Local(5 * HOUR)
  check(TLN.FormatEventTime(raid) == "Sat 06 Dec, 20:00 server time (Sun 01:00 your time)", "with the day when that's different")
  Local(-8 * HOUR)
  check(TLN.FormatEventTime(raid) == "Sat 06 Dec, 20:00 server time (12:00 your time)", "behind the server too")
  Realm(-8 * HOUR)
  check(TLN.FormatEventTime(raid) == "Sat 06 Dec, 12:00", "and nothing extra when the realm is in the player's time zone")
  check(TLN.FormatEventTime(0) == "unknown date", "no time is an unknown date")

  -- Every other time is in server time too, with nothing added
  Realm(-5 * HOUR)
  Local(9 * HOUR)
  check(TLN.FormatDateTime(raid) == "Sat 06 Dec, 15:00", "other times are shown in server time")
  check(TLN.FormatDate(raid - 16 * HOUR) == "05 Dec 2025", "and so are dates")
  check(TLN.FormatDate(0) == "unknown date" and TLN.FormatDateTime(nil) == "unknown date", "no time is an unknown date there too")

  -- The day picker on the server's clock keeps the server's time of day
  Realm(-5 * HOUR)
  Local(9 * HOUR)
  local moved = TLN.ServerDate("*t", W.OnDay(raid, 2025, 12, 20, W.SERVER_CLOCK))
  check(moved.day == 20 and moved.hour == 15 and moved.min == 0, "a picked day keeps the server's start time")
end)
date = realDate
Realm(nil)
assert(ok, err)
