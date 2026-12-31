-- The Lord Nelson – guild addon
-- Init: namespace, settings, secret-value safety, names, guild roster and events.

local ADDON, ns = ...

local TLN = {}
ns.TLN = TLN
TheLordNelson = TLN

TLN.VERSION = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")) or "2.25.0"
TLN.GUILD = "The Lord Nelson"
-- The realm's clock (see "Server time" below). changes: when it changes for summer time, "eu" (an hour
-- forward from 01:00 GMT on the last Sunday in March to 01:00 GMT on the last Sunday in October), "us"
-- (from 02:00 on the second Sunday in March to 02:00 on the first Sunday in November) or "none".
-- standard: its hours ahead of GMT in winter, used only if the game doesn't give its clock. A guild
-- on another realm sets these for its own.
TLN.REALM_CLOCK = { changes = "eu", standard = 0 }
-- The guild rank number (0 = Guild Master) its raid leaders have: they, and every rank above, can create
-- and run events (Modules/RaidLeaders.lua). Fixed for the guild, not a setting, so every copy of the
-- addon agrees who can. A guild with another rank list sets its own.
TLN.RAID_LEADER_RANK = 2
TLN.DOWNLOAD = "curseforge.com/wow/addons/the-lord-nelson" -- where to get updates, for the update notice
TLN.TAG = "|cff32a0b1The Lord Nelson:|r "
TLN.TECH = "|cff32a0b1"
TLN.MUTED = "|cffb8c4ce" -- quieter text; the window's theme sets both

TLN.DEFAULTS = {
  -- blacklist
  alerts = true, sound = true, nameplates = true, tooltip = true, chatTag = true,
  alertReported = true, autoDecline = false,
  -- general
  loginAnnouncements = true, groupAlerts = true, craftAlerts = true,
  eventAlerts = true, -- an event I'm going to is cancelled or moved; one I haven't replied to is tomorrow
  -- appearance
  rosterSort = "seen", rosterSortDesc = false, -- the roster's sort column (see SORTS in UI/Tabs/Roster.lua)
  theme = "game", minimap = true, -- "game" (the game's own look), "nelson" (the guild's colours) or "ellesmere" (EllesmereUI's)
  -- which sound each kind of alert plays (keys of TLN.SOUNDS); "sound" above turns them all off
  soundWarning = "raidwarning", soundReminder = "raidwarning", soundGroup = "readycheck", soundGame = "invite",
  gameSounds = true, -- the games' own sounds: moves, hits, wins (TLN.PlayGameSound)
  -- quiet hours: no sounds or screen alerts between these hours (local time), in combat or instances
  quietHours = false, quietFrom = 23, quietTo = 8, quietCombat = false, quietInstance = false,
  -- loot (officers)
  lootCapture = true, lootQuality = 4, -- 3 rare, 4 epic, 5 legendary
  lootAuto = true, -- record them straight away; false keeps them in Waiting to check first
  officerRank = 1, -- guild rank index 0 = Guild Master; ranks <= this count as officers
}

---------------------------------------------------------------------------
-- Alert sounds: the game's own, chosen per kind of alert in Settings
---------------------------------------------------------------------------

-- kit: the SOUNDKIT name. A sound the client doesn't have is left out of the choices.
TLN.SOUNDS = {
  { key = "raidwarning", label = "Raid warning", kit = "RAID_WARNING" },
  { key = "readycheck",  label = "Ready check",  kit = "READY_CHECK" },
  { key = "alarm",       label = "Alarm clock",  kit = "ALARM_CLOCK_WARNING_3" },
  { key = "bossemote",   label = "Boss emote",   kit = "UI_RAID_BOSS_WHISPER_WARNING" },
  { key = "whisper",     label = "Whisper",      kit = "TELL_MESSAGE" },
  { key = "invite",      label = "Group invite", kit = "IG_PLAYER_INVITE" },
  { key = "ping",        label = "Map ping",     kit = "MAP_PING" },
  { key = "none",        label = "No sound" },
}
TLN.SOUND_LABEL = {}
for _, s in ipairs(TLN.SOUNDS) do TLN.SOUND_LABEL[s.key] = s.label end

-- setting: where the choice is kept
TLN.SOUND_KINDS = {
  { key = "warning",  setting = "soundWarning",  label = "Blacklist warnings" },
  { key = "reminder", setting = "soundReminder", label = "Event reminders and finished crafts" },
  { key = "group",    setting = "soundGroup",    label = "Someone asks to join your group" },
  { key = "game",     setting = "soundGame",     label = "Someone challenges you to a game" },
}

local function SoundId(key)
  for _, s in ipairs(TLN.SOUNDS) do
    if s.key == key then return s.kit and SOUNDKIT and SOUNDKIT[s.kit] end
  end
end

-- The sound keys this client can play, in order, ending with "none".
function TLN.SoundChoices()
  local list = {}
  for _, s in ipairs(TLN.SOUNDS) do
    if not s.kit or SoundId(s.key) then list[#list + 1] = s.key end
  end
  return list
end

-- Plays a sound by key, whatever the settings (for trying one out). Returns true if it played.
function TLN.PlaySoundChoice(key)
  local id = SoundId(key)
  if not id or not PlaySound then return false end
  PlaySound(id, "Master")
  return true
end

-- True when the hour h (0-23) falls in quiet hours running from `from` up to `to`, wrapping
-- past midnight. The same hour for both means no quiet hours.
function TLN.InQuietHours(h, from, to)
  if from == to then return false end
  if from < to then return h >= from and h < to end
  return h >= from or h < to
end

-- True while alerts should be silent: quiet hours, or in combat or an instance if those are ticked.
-- Chat lines still print; only sounds and on-screen warnings stop.
function TLN.Quiet()
  local s = TLN_DB and TLN_DB.settings
  if not s then return false end
  if s.quietCombat and InCombatLockdown and InCombatLockdown() then return true end
  if s.quietInstance and IsInInstance and IsInInstance() then return true end
  if s.quietHours then
    local t = date("*t", GetServerTime())
    if t and TLN.InQuietHours(t.hour, tonumber(s.quietFrom) or 23, tonumber(s.quietTo) or 8) then return true end
  end
  return false
end

-- Plays the chosen sound for a kind of alert ("warning", "reminder", "group" or "game"), if sounds are on
-- and it isn't quiet time.
function TLN.PlayAlertSound(kind)
  local s = TLN_DB and TLN_DB.settings
  if not s or not s.sound or TLN.Quiet() then return false end
  for _, k in ipairs(TLN.SOUND_KINDS) do
    if k.key == kind then
      -- a choice this client doesn't have falls back to the default for that kind
      return TLN.PlaySoundChoice(s[k.setting]) or (s[k.setting] ~= "none" and TLN.PlaySoundChoice(TLN.DEFAULTS[k.setting]))
    end
  end
  return false
end

-- The games' own sounds, in Media/sounds, made by tools/make_sounds.py.
TLN.GAME_SOUNDS = { "move", "turn", "miss", "hit", "sunk", "win", "lose", "draw", "accepted", "declined" }
local GAME_SOUND = {}
for _, name in ipairs(TLN.GAME_SOUNDS) do GAME_SOUND[name] = true end
local gameSoundAt = {}

-- Plays one of the games' sounds, if sounds and game sounds are on. Quiet hours silence them, except
-- while the Games tab is open: you're playing. The same sound won't play twice within 0.3 seconds, so
-- moves resent after a /reload don't stutter. Returns true if it played.
function TLN.PlayGameSound(name)
  local s = TLN_DB and TLN_DB.settings
  if not s or not s.sound or not s.gameSounds or not GAME_SOUND[name] or not PlaySoundFile then return false end
  local UI = ns.UI
  local looking = UI and UI.frame and UI.frame:IsShown() and UI.current == "games"
  if TLN.Quiet() and not looking then return false end
  local now = GetTime()
  if gameSoundAt[name] and now - gameSoundAt[name] < 0.3 then return false end
  gameSoundAt[name] = now
  PlaySoundFile("Interface\\AddOns\\TheLordNelson\\Media\\sounds\\" .. name .. ".ogg", "Master")
  return true
end

function TLN.Print(msg)
  print(TLN.TAG .. msg)
end

---------------------------------------------------------------------------
-- Modules
---------------------------------------------------------------------------

TLN.modules = {}

function TLN.RegisterModule(name, mod)
  mod.name = name
  TLN.modules[#TLN.modules + 1] = mod
  TLN[name] = mod
  return mod
end

---------------------------------------------------------------------------
-- Secret-value safety (the Midnight client hides some unit and chat data
-- from addons in combat and instances; touching it raises errors)
---------------------------------------------------------------------------

local function IsSecret(v)
  return issecretvalue ~= nil and issecretvalue(v) == true
end
TLN.IsSecret = IsSecret

-- Calls fn safely and returns its results, or nil if it errored or the first result is secret.
local function Safe(fn, ...)
  if not fn then return nil end
  local ok, a, b, c, d = pcall(fn, ...)
  if not ok or IsSecret(a) then return nil end
  return a, b, c, d
end
TLN.Safe = Safe

-- UnitName gives the first name and surname separately in WoW Forever: this puts them together.
local function JoinName(name, surname)
  if type(name) ~= "string" or IsSecret(name) or name == "" then return nil end
  if type(surname) ~= "string" or IsSecret(surname) or surname == "" or name:find(" ", 1, true) then return name end
  return name .. " " .. surname
end

-- Another player's full name, "Sneakyloot Fenn", from a unit such as "target"; nil if it isn't a player,
-- it's me, or it can't be read.
function TLN.SafeUnitName(unit)
  if not unit or IsSecret(unit) then return nil end
  if not Safe(UnitExists, unit) then return nil end
  if not Safe(UnitIsPlayer, unit) then return nil end
  if Safe(UnitIsUnit, unit, "player") then return nil end
  local name, surname = Safe(UnitName, unit)
  if type(name) ~= "string" or name == "" or name == UNKNOWNOBJECT then return nil end
  if IsSecret(surname) then return nil end -- half a name could be someone else's
  return JoinName(name, surname)
end

---------------------------------------------------------------------------
-- Names and text
---------------------------------------------------------------------------

-- Lower-cases ASCII and the common accented capitals (À–Þ) in UTF-8.
local function Lower(s)
  s = strlower(s)
  return (s:gsub("\195([\128-\158])", function(c)
    local b = c:byte()
    if b == 151 then return nil end -- ×
    return "\195" .. string.char(b + 32)
  end))
end
TLN.Lower = Lower

-- Characters can have surnames, and it's the first and last name together that's unique. The guild
-- roster gives the full name ("Collingwud Ashford") but someone may type, or an old record may have,
-- only the first ("Collingwud"). firstNames maps a first name to the full key of the
-- one guild member with it; it's false when two members share it, as the first name alone can't
-- say which. Filled in by TLN.UpdateRoster.
local firstNames = {}

-- A realm's name for comparing: the game gives it with and without its spaces and hyphens.
local function PlainRealm(realm)
  return type(realm) == "string" and Lower((realm:gsub("[%s%-]", ""))) or nil
end

local function IsMyRealm(realm)
  realm = PlainRealm(realm)
  return realm ~= nil and (realm == PlainRealm(Safe(GetNormalizedRealmName)) or realm == PlainRealm(Safe(GetRealmName)))
end

-- What's after a hyphen in a name is a surname or a realm. A duel request, and sometimes a raid list, gives
-- "Sneakyloot-Fenn" for Sneakyloot Fenn, so after a first name on its own it's the surname, unless it's our
-- own realm. After a full name ("Sneakyloot Fenn-Realm") it's a realm, and dropped.
local function WholeName(name)
  local before, after = name:match("^([^%-]+)%-(.*)$")
  if not before then return name end
  before = before:match("^%s*(.-)%s*$")
  local surname = after:match("^%s*([^%-]-)%s*%-") or after:match("^%s*(.-)%s*$")
  if surname == "" or before:find(" ", 1, true) or IsMyRealm(after) then return before end
  return before .. " " .. surname
end

-- A name as a key without looking anything up: realm stripped, spaces tidied, lower case.
local function RawKey(name)
  if type(name) ~= "string" or IsSecret(name) then return nil end
  name = name:match("^%s*(.-)%s*$")
  name = WholeName(name):gsub("%s+", " "):match("^%s*(.-)%s*$")
  if name == "" then return nil end
  return Lower(name)
end

-- Lookup key for a character: the full name (WoW Forever doesn't expose realms reliably), lower case.
-- A first name on its own becomes the full name of the guild member it belongs to, if only one has it.
function TLN.Key(name)
  local k = RawKey(name)
  if k and not k:find(" ", 1, true) and firstNames[k] then return firstNames[k] end
  return k
end

-- Display form: realm stripped, each name (first and surname) capitalised, no escape codes.
function TLN.Pretty(name)
  name = tostring(name or ""):gsub("|", "")
  name = name:match("^%s*(.-)%s*$")
  name = WholeName(name):match("^(.-)%s*$")
  return ((" " .. name):gsub("(%s)(%l)", function(s, c) return s .. c:upper() end):sub(2))
end

-- True if a name has a surname as well as a first name, in any form the game gives it.
function TLN.HasSurname(name)
  local k = RawKey(name)
  return k ~= nil and k:find(" ", 1, true) ~= nil
end

-- A name from an event that also gives the character's ID: if it's only a first name, the ID gives the
-- surname. The name as it was if that can't be read, or the ID is for someone else.
function TLN.FullName(name, guid)
  if IsSecret(name) or IsSecret(guid) or type(guid) ~= "string" or not GetPlayerInfoByGUID or TLN.HasSurname(name) then return name end
  local ok, _, _, _, _, _, first, surname = pcall(GetPlayerInfoByGUID, guid)
  local full = ok and JoinName(first, surname)
  if not full or RawKey(first) ~= RawKey(name) or IsMyRealm(surname) then return name end
  return full
end

-- Single-line text with escape codes removed, trimmed and clipped.
function TLN.Clean(s, max)
  s = tostring(s or ""):gsub("|", ""):gsub("[\r\n\t]", " ")
  s = s:match("^%s*(.-)%s*$")
  return s:sub(1, max or 200)
end

-- A number from received data, or nil. tonumber alone isn't enough: the game reads "nan" and "inf"
-- as numbers, and NaN fails every comparison, so it would slip past the write rules' checks.
function TLN.Num(v)
  v = tonumber(v)
  if not v or v ~= v or v == math.huge or v == -math.huge then return nil end
  return v
end

-- A time from received data, or nil: from 1970 to the start of 2100. Times outside that make date()
-- fail, which would raise errors wherever they're shown or turned into dates.
TLN.MAX_TIME = 4102444800
function TLN.Time(v)
  v = TLN.Num(v)
  if not v or v < 0 or v > TLN.MAX_TIME then return nil end
  return v
end

-- Multi-line text: keeps line breaks, removes escape codes.
function TLN.CleanBlock(s, max)
  s = tostring(s or ""):gsub("|", ""):gsub("\r", ""):gsub("\t", " ")
  s = s:match("^%s*(.-)%s*$")
  return s:sub(1, max or 1000)
end

local myFullName -- my name as the guild roster has it, surname included (see TLN.UpdateRoster)

-- My name as the game gives it, for until the roster loads.
local function MyUnitName()
  return JoinName(Safe(UnitName, "player"))
end

function TLN.Me()
  return myFullName or MyUnitName()
end

function TLN.MyKey()
  return TLN.Key(TLN.Me())
end

function TLN.Invite(name)
  local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
  if invite and name then pcall(invite, name) end
end

-- Dates and times are shown in server time, the realm's clock (TLN.ServerDate, below). Event times
-- also give the player's own time when it's different (TLN.FormatEventTime).
function TLN.FormatDate(t)
  if not t or t == 0 then return "unknown date" end
  return TLN.ServerDate("%d %b %Y", t)
end

function TLN.FormatDateTime(t)
  if not t or t == 0 then return "unknown date" end
  return TLN.ServerDate("%a %d %b, %H:%M", t)
end

---------------------------------------------------------------------------
-- Server time: the realm's own clock, the one the game shows in server mode. Everything uses it: the
-- times the window shows and asks for, the dates in record ids and repeating events' dates. Server
-- time is the same for everyone, so every copy of the addon works out the same ids and dates whatever
-- the player's own time zone. Event times also give the player's own time when that's different.
-- Quiet hours are the one thing on the player's own clock: they're about when the player is asleep.
-- The game gives the realm's clock now but not when it changes, which TLN.REALM_CLOCK says.
---------------------------------------------------------------------------

-- Days since 1 January 1970 for a calendar date (the day may run past the month's end).
local function DaysFromCivil(y, m, d)
  if m <= 2 then y = y - 1 end
  local era = math.floor(y / 400)
  local yoe = y - era * 400
  local doy = math.floor((153 * (m + (m > 2 and -3 or 9)) + 2) / 5) + d - 1
  local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
  return era * 146097 + doe - 719468
end

local function UtcTime(y, mo, d, h, mi, s)
  y = y + math.floor((mo - 1) / 12)
  mo = (mo - 1) % 12 + 1
  return DaysFromCivil(y, mo, d) * 86400 + (h or 0) * 3600 + (mi or 0) * 60 + (s or 0)
end

-- Days of the week count from Sunday (0); 1 January 1970 was a Thursday.
local function Weekday(days) return (days + 4) % 7 end

-- Day of the month of the last Sunday in March or October (both have 31 days).
local function LastSunday(y, m)
  return 31 - Weekday(DaysFromCivil(y, m, 31))
end

-- Day of the month of the first Sunday in a month.
local function FirstSunday(y, m)
  return 1 + (7 - Weekday(DaysFromCivil(y, m, 1))) % 7
end

-- Seconds of summer time on the realm's clock at time t, given its winter lead on GMT.
local function SummerTime(t, standard)
  local rule = TLN.REALM_CLOCK.changes
  local y = tonumber(date("!%Y", t))
  local from, to
  if rule == "eu" then
    from, to = UtcTime(y, 3, LastSunday(y, 3), 1), UtcTime(y, 10, LastSunday(y, 10), 1)
  elseif rule == "us" then
    from = UtcTime(y, 3, FirstSunday(y, 3) + 7, 2) - standard
    to = UtcTime(y, 11, FirstSunday(y, 11), 2) - standard - 3600
  else
    return 0
  end
  return (t >= from and t < to) and 3600 or 0
end

-- A lead on GMT the game gave, rounded to 15 minutes, or nil if it can't be right: more than 14 hours
-- either way, or not within two minutes of a quarter hour (early in login the game can give 0, or
-- its clock before it has the realm's).
local function Plausible(lead)
  if type(lead) ~= "number" or lead ~= lead then return nil end
  local rounded = math.floor(lead / 900 + 0.5) * 900
  if math.abs(rounded) > 14 * 3600 or math.abs(lead - rounded) > 120 then return nil end
  return rounded
end

-- The realm clock's lead on GMT right now, rounded to 15 minutes, or nil if the game won't say.
local function RealmNow()
  local now = GetServerTime()
  local api = C_DateAndTime and C_DateAndTime.GetServerTimeLocal
  local here = api and Safe(api)
  local lead = type(here) == "number" and Plausible(here - now)
  if lead then return lead end
  local h, m = Safe(GetGameTime)
  if type(h) ~= "number" or type(m) ~= "number" then return nil end
  local g = date("!*t", now)
  return Plausible(((h * 60 + m - g.hour * 60 - g.min + 720) % 1440 - 720) * 60)
end

local standard, standardAt -- the realm's winter lead on GMT, in seconds, and when the clock was read
local pending, pendingAt -- a new reading that isn't the remembered one yet, and when it was first seen
local inWorld = false -- the game's clocks aren't read until the player is in the world (see TLN.On below)
local CONFIRM_SECONDS = 30 -- a reading that changes the remembered one has to hold this long

-- The realm's winter lead on GMT, given its clock's lead now. In the hour after US clocks go back,
-- and the hour before, the lead fits both winter and summer time, so the one we know wins.
local function PickStandard(lead, now, known)
  local fits = {}
  for _, std in ipairs({ lead - 3600, lead }) do
    if std + SummerTime(now, std) == lead then fits[#fits + 1] = std end
  end
  if #fits == 2 and (fits[2] == known) then return fits[2] end
  return fits[1] or lead
end

-- The realm's winter lead on GMT: its clock now, less an hour if it's summer time there. A good
-- reading is kept for a minute and remembered for next time. Without one, the last good reading,
-- or TLN.REALM_CLOCK.standard. A reading that's different from the one remembered has to hold for
-- CONFIRM_SECONDS first, so a wrong one the game gives for a moment (at login, say) isn't taken.
local function Standard()
  local now = GetServerTime()
  if standardAt and math.abs(now - standardAt) < 60 then return standard end
  local configured = math.floor((tonumber(TLN.REALM_CLOCK.standard) or 0) * 3600 + 0.5)
  local known = TLN_DB and tonumber(TLN_DB.realmStandard)
  local lead = inWorld and RealmNow()
  if not lead then return known or configured end
  local std = PickStandard(lead, now, known or configured)
  if known and std ~= known then
    if pending ~= std then pending, pendingAt = std, now end
    if now - pendingAt < CONFIRM_SECONDS then return known end
  end
  pending, pendingAt = nil, nil
  standard, standardAt = std, now
  if TLN_DB then TLN_DB.realmStandard = std end
  return std
end

-- Seconds the realm's clock is ahead of GMT at time t (now by default).
function TLN.RealmOffset(t)
  local lead = Standard()
  return lead + SummerTime(t or GetServerTime(), lead)
end

-- Forget the realm clock read last and the one remembered, so the next call reads it again (tests).
-- atLogin: as if the player weren't in the world yet.
function TLN.ResetRealmClock(atLogin)
  standard, standardAt, pending, pendingAt = nil, nil, nil, nil
  if TLN_DB then TLN_DB.realmStandard = nil end
  if atLogin then inWorld = false end
end

-- date(), in server time.
function TLN.ServerDate(fmt, t)
  t = t or GetServerTime()
  return date("!" .. fmt, t + TLN.RealmOffset(t))
end

-- The time of a server-clock date and time, given time()'s fields (the day may run past the month's end).
function TLN.ServerTime(f)
  local wall = UtcTime(f.year, f.month, f.day, f.hour or 12, f.min or 0, f.sec or 0)
  local t = wall - TLN.RealmOffset(wall)
  local off = TLN.RealmOffset(t)
  if off ~= TLN.RealmOffset(wall) then t = wall - off end
  return t
end

-- The player's own time of t in brackets, if it's different from the server's: " (19:00 your time)",
-- with the day when that's different too (" (Sun 03:00 your time)"). "" when they match.
local function YourTime(t, ends)
  local server, mine = TLN.ServerDate("%a %H:%M", t), date("%a %H:%M", t)
  if server == mine then return "" end
  local text = (server:sub(1, 3) ~= mine:sub(1, 3)) and mine or mine:sub(5)
  if ends then text = text .. " to " .. date("%H:%M", ends) end
  return " server time (" .. text .. " your time)"
end

-- An event's time in server time: "Sat 21 Dec, 20:00", with the player's own time after it when
-- it's different ("Sat 21 Dec, 20:00 server time (19:00 your time)").
function TLN.FormatEventTime(t, fmt)
  if not t or t == 0 then return "unknown date" end
  return TLN.ServerDate(fmt or "%a %d %b, %H:%M", t) .. YourTime(t)
end

-- An event's start and end, for its page: "Saturday 21 December, 20:00 to 23:00", with the player's
-- own times after them when they're different. Also returns true if it added the player's times.
function TLN.FormatEventSpan(start, ends)
  local yours = YourTime(start, ends)
  return TLN.ServerDate("%A %d %B, %H:%M", start) .. " to " .. TLN.ServerDate("%H:%M", ends) .. yours, yours ~= ""
end

---------------------------------------------------------------------------
-- Guild roster and officer checks
---------------------------------------------------------------------------

local roster, rosterList = {}, {}
TLN.rosterList = rosterList

local function LastOnlineText(i, online)
  if online then return "Online", 0 end
  local y, m, d, h = Safe(GetGuildRosterLastOnline, i)
  if not y then return "", 0 end
  local hours = ((y or 0) * 365 + (m or 0) * 30 + (d or 0)) * 24 + (h or 0)
  if (y or 0) > 0 then return y .. "y ago", hours end
  if (m or 0) > 0 then return m .. "mo ago", hours end
  if (d or 0) > 0 then return d .. "d ago", hours end
  return (h and h > 0) and (h .. "h ago") or "Just now", hours
end

local rosterByKey = {}

-- Rebuilds the roster from the game. Returns true if anything shown about it changed.
function TLN.UpdateRoster()
  local before = TLN.rosterSig
  wipe(roster)
  wipe(rosterList)
  wipe(rosterByKey)
  if not IsInGuild() then
    TLN.rosterSig = nil -- so the roster coming back redraws, even if it's the same as before
    return before ~= nil
  end
  local myGuid = Safe(UnitGUID, "player")
  local first = {}
  for i = 1, GetNumGuildMembers() do
    local name, rankName, rankIndex, level, classDisplay, zone, _, _, online, _, classFile,
      _, _, _, _, _, guid = GetGuildRosterInfo(i)
    local k = name and RawKey(name)
    if k then
      roster[k] = rankIndex
      local seen, hours = LastOnlineText(i, online)
      local entry = {
        key = k, name = TLN.Pretty(name), full = name, rank = rankName or "", rankIndex = rankIndex,
        level = level or 0, class = classDisplay or "", classFile = classFile, zone = zone or "",
        online = online and true or false, seen = seen, hours = hours,
      }
      rosterList[#rosterList + 1] = entry
      rosterByKey[k] = entry
      -- My own entry, by character ID, gives my full name even if someone shares my first name.
      if myGuid and guid == myGuid then myFullName = TLN.Pretty(name) end
      local f = k:match("^(%S+) ")
      if f then first[f] = (first[f] == nil or first[f] == k) and k or false end
    end
  end
  -- A first name that's also someone's whole name (no surname) belongs to them.
  for f in pairs(first) do if roster[f] then first[f] = false end end
  wipe(firstNames)
  for f, k in pairs(first) do firstNames[f] = k end
  -- No character ID to go on, and the game gave only my first name: if only one member has it, that's me.
  if not myFullName or not roster[RawKey(myFullName)] then
    local mine = firstNames[RawKey(MyUnitName()) or ""]
    if mine then
      for _, m in ipairs(rosterList) do if m.key == mine then myFullName = m.name end end
    end
  end
  -- What the window shows of the roster, so an update that changes none of it needn't redraw.
  local sig = {}
  for i, m in ipairs(rosterList) do
    sig[i] = m.key .. "|" .. tostring(m.rankIndex) .. "|" .. m.level .. "|" .. m.zone .. "|" .. tostring(m.online) .. "|" .. m.seen
  end
  TLN.rosterSig = table.concat(sig, "\n") .. "|" .. tostring(myFullName)
  return TLN.rosterSig ~= before
end

function TLN.RosterLoaded()
  return next(roster) ~= nil
end

-- Roster entry for a name (or nil if they're not in the guild).
function TLN.RosterEntry(name)
  local k = TLN.Key(name)
  if not k then return nil end
  return rosterByKey[k]
end

function TLN.IsGuildMember(name)
  local k = TLN.Key(name)
  return k ~= nil and roster[k] ~= nil
end

function TLN.OnlineCount()
  local n = 0
  for _, m in ipairs(rosterList) do if m.online then n = n + 1 end end
  return n
end

-- A member's guild rank number (0 = Guild Master), or nil if they're not in the guild. Mine comes from
-- the game straight away, before the roster has loaded.
function TLN.RankIndex(name)
  local k = TLN.Key(name)
  if not k then return nil end
  if k == TLN.MyKey() then
    local _, _, rankIndex = GetGuildInfo("player")
    if type(rankIndex) == "number" then return rankIndex end
    return nil
  end
  return roster[k]
end

function TLN.IsOfficer(name)
  local r = TLN.RankIndex(name)
  return r ~= nil and r <= TLN_DB.settings.officerRank
end

function TLN.IAmOfficer()
  return TLN.IsOfficer(TLN.Me())
end

-- Asks the game for a fresh guild roster (GUILD_ROSTER_UPDATE follows), at most every 30 seconds: asked
-- again sooner, it asks once the 30 seconds are up instead. Every request goes through here (or
-- TLN.AskRosterNow), so the game's own limit on them never swallows one of ours.
local ROSTER_EVERY = 30
local rosterAsked, rosterDue = -math.huge, false
function TLN.AskRosterNow()
  if not IsInGuild() or not (C_GuildInfo and C_GuildInfo.GuildRoster) then return end
  rosterAsked = GetTime()
  C_GuildInfo.GuildRoster()
end
local function AskRoster()
  rosterDue = false
  if TLN.Active() then TLN.AskRosterNow() end
end
-- GetTime() of our last request.
function TLN.RosterAskedAt() return rosterAsked end
function TLN.RequestRoster()
  local wait = rosterAsked + ROSTER_EVERY - GetTime()
  if wait <= 0 then AskRoster() return end
  if rosterDue then return end
  rosterDue = true
  C_Timer.After(wait, AskRoster)
end

-- True if name is at the raid leader rank (TLN.RAID_LEADER_RANK) or above. TLN.IsRaidLeader
-- (Modules/RaidLeaders.lua) is the full check.
function TLN.HasRaidLeaderRank(name)
  local r = TLN.RankIndex(name)
  return r ~= nil and r <= TLN.RAID_LEADER_RANK
end

---------------------------------------------------------------------------
-- Refresh the UI after data changes (debounced)
---------------------------------------------------------------------------

local refreshPending = false
TLN.changeSerial = 0 -- goes up with every change, so costly counts can be kept until the next one
function TLN.Changed()
  TLN.changeSerial = TLN.changeSerial + 1
  if refreshPending then return end
  refreshPending = true
  C_Timer.After(0.1, function()
    refreshPending = false
    if ns.UI and ns.UI.Refresh then ns.UI.Refresh() end
  end)
end

---------------------------------------------------------------------------
-- Events: modules subscribe with TLN.On(event, fn)
---------------------------------------------------------------------------

local frame = CreateFrame("Frame")
local handlers = {}

function TLN.On(event, fn)
  if not handlers[event] then
    handlers[event] = {}
    frame:RegisterEvent(event)
  end
  local list = handlers[event]
  list[#list + 1] = fn
end

-- Events that run whatever the guild: loading, and working out which guild we're in.
-- Everything else only runs for members of The Lord Nelson (see TLN.Active below).
local ALWAYS = { ADDON_LOADED = true, PLAYER_LOGIN = true, PLAYER_GUILD_UPDATE = true, GUILD_ROSTER_UPDATE = true }

frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:SetScript("OnEvent", function(_, event, ...)
  if event == "PLAYER_ENTERING_WORLD" then inWorld = true end -- the realm clock can be read now
  if not ALWAYS[event] and not TLN.Active() then return end
  for _, fn in ipairs(handlers[event] or {}) do
    local ok, err = pcall(fn, ...)
    if not ok and geterrorhandler then geterrorhandler()(err) end
  end
end)

---------------------------------------------------------------------------
-- Since you were last on: the time the addon was last running on a guild character, so old records
-- that catch-up brings in (after a reinstall, say) don't set off "new" alerts, and Home can say what's
-- new. A /reload isn't being away, so it keeps the time from before it. With nothing saved, a day ago.
---------------------------------------------------------------------------

local RELOAD_SECONDS = 120

function TLN.LastOnSince()
  local now, seen = GetServerTime(), TLN_DB.lastSeen
  if seen and now - seen < RELOAD_SECONDS and TLN_DB.lastSince then return TLN_DB.lastSince end
  return seen or (TLN_DB.sync and TLN_DB.sync.Q) or now - 86400
end

-- True if a record changed since I was last on, so it's worth telling me about.
function TLN.IsNews(rec)
  return type(rec) == "table" and (rec.updated or 0) > (TLN.since or 0) - 300
end

TLN.On("PLAYER_LOGOUT", function()
  if not TLN_DB then return end
  TLN_DB.lastSeen, TLN_DB.lastSince = GetServerTime(), TLN.since
end)

TLN.On("ADDON_LOADED", function(name)
  if name ~= ADDON then return end
  TLN_DB = TLN_DB or {}
  TLN_DB.data = TLN_DB.data or {}
  TLN_DB.settings = TLN_DB.settings or {}
  TLN_DB.seen = TLN_DB.seen or {}
  TLN_DB.sync = TLN_DB.sync or { lastSync = 0 }
  TLN_DB.games = TLN_DB.games or {} -- [my key] = { [game id] = game } (Modules/Games.lua)
  for k, v in pairs(TLN.DEFAULTS) do
    if TLN_DB.settings[k] == nil then TLN_DB.settings[k] = v end
  end
  TLN.since = TLN.LastOnSince()
  ns.Store.Init()
  ns.Sync.OnLoad() -- before a module writes anything
  for _, mod in ipairs(TLN.modules) do
    if mod.OnLoad then mod.OnLoad() end
  end
end)

---------------------------------------------------------------------------
-- Guild only: the addon runs on characters in The Lord Nelson and stays dormant on any other
-- (no window, nothing sent or answered, no alerts). Saved data belongs to the whole account, so
-- it's kept for when you're back on a guild character.
---------------------------------------------------------------------------

local active, activatedOnce = false, false

local function Trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

-- "member", "outsider", or "unknown" while the game is still loading the guild's name after login.
function TLN.GuildStatus()
  if not IsInGuild() then return "outsider" end
  local name = TLN.Safe(GetGuildInfo, "player")
  if type(name) ~= "string" or name == "" then return "unknown" end
  return strlower(Trim(name)) == strlower(TLN.GUILD) and "member" or "outsider"
end

function TLN.Active() return active end

-- The message for anything tried while the addon is dormant.
function TLN.InactiveMessage()
  if TLN.GuildStatus() == "unknown" then return "Still checking your guild. Try again in a moment." end
  return "This addon only works for members of " .. TLN.GUILD .. "."
end

-- Starts everything up: syncing, each module's login work, the minimap button.
local function Activate()
  active = true
  if activatedOnce then
    -- Back in the guild after leaving it this session: catch up again.
    TLN.Print("Welcome back to " .. TLN.GUILD .. ". The guild addon is running again.")
    ns.Sync.Request(false)
  else
    activatedOnce = true
    ns.Sync.Init()
    for _, mod in ipairs(TLN.modules) do
      if mod.OnLogin then mod.OnLogin() end
    end
    TLN.Print("Loaded. Type " .. TLN.TECH .. "/tln|r to open the guild window.")
  end
  if ns.MinimapButton then ns.MinimapButton.Update() end
  TLN.Changed()
end

local function Deactivate()
  active = false
  if ns.UI and ns.UI.frame then ns.UI.frame:Hide() end
  if ns.MinimapButton then ns.MinimapButton.Update() end
  TLN.Print("You're no longer in " .. TLN.GUILD .. ", so the guild addon has stopped.")
end

-- Loading screens (zoning into an instance, say) can briefly report that you're not in a guild.
-- So when the guild seems to vanish, wait this long and look again before stopping.
TLN.LEAVE_GRACE = 10
local leaveCheck

-- Checks the guild and turns the addon on or off to match.
function TLN.UpdateGuildStatus()
  local status = TLN.GuildStatus()
  if status == "member" then
    if leaveCheck then leaveCheck:Cancel() leaveCheck = nil end
    if not active then Activate() end
  elseif status == "outsider" and active and not leaveCheck then
    leaveCheck = C_Timer.NewTimer(TLN.LEAVE_GRACE, function()
      leaveCheck = nil
      if active and TLN.GuildStatus() == "outsider" then Deactivate() end
    end)
  end
end

TLN.On("PLAYER_LOGIN", function()
  TLN.AskRosterNow()
  TLN.UpdateGuildStatus()
end)

TLN.On("PLAYER_GUILD_UPDATE", function()
  TLN.UpdateGuildStatus()
end)

TLN.On("GUILD_ROSTER_UPDATE", function()
  local changed = TLN.UpdateRoster()
  TLN.UpdateGuildStatus()
  if changed then TLN.Changed() end
end)
