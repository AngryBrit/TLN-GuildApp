-- The Lord Nelson – guild addon
-- Events: officers post raids, dungeons, PvP and social nights; members sign up with a role.
-- Officers invite everyone who's coming and take attendance; members get a reminder before the start.

local ADDON, ns = ...
local TLN = ns.TLN
local Store = ns.Store

local EV = TLN.RegisterModule("Events", {})
local EVENTS, SIGNUPS = "events", "signups"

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
  local start = tonumber(r.start)
  if title == "" or not start or start <= 0 then return nil end
  local need = type(r.need) == "table" and r.need or {}
  return {
    id = r.id, title = title, kind = EV.KIND_LABEL[r.kind] and r.kind or "raid", start = start,
    duration = math.max(15, math.min(720, tonumber(r.duration) or 180)),
    desc = TLN.CleanBlock(r.desc, 500), cancelled = r.cancelled == true,
    need = { tank = Count(need.tank), healer = Count(need.healer), dps = Count(need.dps) },
    attended = NameList(r.attended), attendanceAt = tonumber(r.attendanceAt), attendanceBy = TLN.Clean(r.attendanceBy, 48),
    author = TLN.Clean(r.author, 48),
    updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy, deleted = r.deleted,
  }
end

local function SanitizeSignup(r)
  local owner, event = TLN.Key(r.owner), TLN.Clean(r.event, 80)
  if not owner or event == "" or r.id ~= event .. ":" .. owner then return nil end
  return {
    id = r.id, owner = owner, name = TLN.Pretty(TLN.Clean(r.name, 48)), event = event,
    status = EV.STATUS_LABEL[r.status] and r.status or "tentative",
    role = EV.ROLE_PLURAL[r.role] and r.role or "dps", note = TLN.Clean(r.note, 60),
    start = tonumber(r.start) or 0,
    updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy, deleted = r.deleted,
  }
end

local function Old(t, now) return (t or 0) < now - KEEP_DAYS * DAY end

Store.Register(EVENTS, { code = "ev", write = "officer", sanitize = SanitizeEvent,
  expired = function(r, now) return Old(r.start or r.updated, now) end })
Store.Register(SIGNUPS, { code = "su", write = "owner", sanitize = SanitizeSignup,
  expired = function(r, now) return Old((r.start and r.start > 0) and r.start or r.updated, now) end })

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

-- { accept = n, tentative = n, decline = n, roles = { tank = n, … }, byStatus = { accept = {signups} … } }
function EV.Summary(eventId)
  local s = { accept = 0, tentative = 0, decline = 0, roles = { tank = 0, healer = 0, dps = 0 },
    byStatus = { accept = {}, tentative = {}, decline = {} } }
  for _, su in ipairs(EV.SignUps(eventId)) do
    s[su.status] = s[su.status] + 1
    table.insert(s.byStatus[su.status], su)
    if su.status == "accept" then s.roles[su.role] = s.roles[su.role] + 1 end
  end
  for _, list in pairs(s.byStatus) do
    table.sort(list, function(a, b) return a.owner < b.owner end)
  end
  return s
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
-- Alts count towards their main.
function EV.AttendanceFor(name, days)
  local keys = TLN.Profiles.PersonKeys(name)
  local since, now = GetServerTime() - (days or EV.ATTENDANCE_DAYS) * DAY, GetServerTime()
  local attended, total = 0, 0
  for _, e in ipairs(Store.List(EVENTS)) do
    if not e.cancelled and e.attendanceAt and e.start >= since and e.start <= now then
      total = total + 1
      for _, n in ipairs(e.attended or {}) do
        if keys[TLN.Key(n)] then attended = attended + 1 break end
      end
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
      local name = TLN.Safe(GetRaidRosterInfo, i)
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

-- Officers: record who's in the group now. Adds to anyone already recorded.
function EV.TakeAttendance(id)
  local e = EV.Get(id)
  if not e then return nil end
  if not TLN.IAmOfficer() then TLN.Print("Only officers can take attendance.") return nil end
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

-- Officers create (id nil) or edit an event. fields: title, kind, start, duration, desc, need.
function EV.Save(id, fields)
  if not TLN.IAmOfficer() then return nil, "Only officers can create events." end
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
  e.author = e.author or TLN.Me()
  e.attended = e.attended or {}
  return Store.Put(EVENTS, id or Store.NewId(), e)
end

function EV.SetCancelled(id, cancelled)
  local e = EV.Get(id)
  if not e then return end
  if not TLN.IAmOfficer() then TLN.Print("Only officers can cancel events.") return end
  e.cancelled = cancelled and true or false
  Store.Put(EVENTS, id, e)
end

function EV.Delete(id)
  if not TLN.IAmOfficer() then TLN.Print("Only officers can remove events.") return end
  Store.Delete(EVENTS, id)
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
  return Store.Put(SIGNUPS, eventId .. ":" .. me, {
    owner = me, name = TLN.Me(), event = eventId, start = e.start,
    status = EV.STATUS_LABEL[status] and status or "accept", role = EV.ROLE_PLURAL[role] and role or "dps",
    note = TLN.Clean(note or (current and current.note) or "", 60),
  })
end

-- Officers: invite everyone who said they're coming (and maybe, if asked).
function EV.InviteSignedUp(eventId, includeMaybe)
  if not TLN.IAmOfficer() then TLN.Print("Only officers can send event invites.") return 0 end
  local names = {}
  local inGroup = {}
  for _, n in ipairs(EV.GroupMembers()) do inGroup[TLN.Key(n)] = true end
  for _, su in ipairs(EV.SignUps(eventId)) do
    if (su.status == "accept" or (includeMaybe and su.status == "tentative")) and not inGroup[su.owner] then
      names[#names + 1] = su.name
    end
  end
  if #names == 0 then TLN.Print("Everyone who's coming is already in your group.") return 0 end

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

function EV.Check()
  if not TLN_DB or not TLN.Active() then return end
  local now = GetServerTime()
  TLN_DB.reminded = TLN_DB.reminded or {}
  for _, e in ipairs(EV.Upcoming()) do
    if not e.cancelled then
      local mine = EV.MySignUp(e.id)
      local untilStart = e.start - now
      if mine and mine.status ~= "decline" and untilStart > 0 and untilStart <= EV.REMIND_MINUTES * 60
        and not TLN_DB.reminded[e.id] then
        TLN_DB.reminded[e.id] = true
        local mins = math.max(1, math.floor(untilStart / 60 + 0.5))
        TLN.Notify(TLN.TECH .. e.title .. "|r starts in " .. mins .. " minutes. You're down as "
          .. strlower(EV.STATUS_LABEL[mine.status]) .. " (" .. EV.ROLE_PLURAL[mine.role] .. ").",
          TLN.TECH .. e.title .. "|r starts in " .. mins .. " minutes", "reminder")
      end
      local prompted = "prompt:" .. e.id
      if TLN.IAmOfficer() and IsInGroup() and not e.attendanceAt and not TLN_DB.reminded[prompted]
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
    if not EV.Get((k:gsub("^prompt:", ""))) then TLN_DB.reminded[k] = nil end
  end
end

function EV.OnLogin()
  C_Timer.After(20, EV.Check)
  if C_Timer.NewTicker then C_Timer.NewTicker(60, EV.Check) end
end

TLN.AddCommand({ "events" }, "events", "list upcoming guild events", function()
  local list = EV.Upcoming()
  if #list == 0 then TLN.Print("No upcoming events.") return end
  for _, e in ipairs(list) do
    local mine = EV.MySignUp(e.id)
    TLN.Print(TLN.FormatDateTime(e.start) .. "  |cffffffff" .. e.title .. "|r  (" .. EV.KIND_LABEL[e.kind] .. ")  "
      .. (e.cancelled and "Cancelled" or EV.SummaryText(e.id))
      .. (mine and ("  ·  you: " .. EV.STATUS_LABEL[mine.status]) or ""))
  end
end)
