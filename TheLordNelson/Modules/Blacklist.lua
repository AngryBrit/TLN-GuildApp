-- The Lord Nelson – guild addon
-- Blacklist: ninja looters, griefers, harassers, PvP campers and scammers, and whole guilds of them.
-- Members report; officers confirm, clear, remove and set severity.

local ADDON, ns = ...
local TLN = ns.TLN
local Store = ns.Store

local BL = TLN.RegisterModule("Blacklist", {})
local COL = "blacklist"

local function DeepCopy(v)
  if type(v) ~= "table" then return v end
  local c = {}
  for k, x in pairs(v) do c[k] = DeepCopy(x) end
  return c
end

BL.OFFENCES = {
  { key = "ninja",  label = "Ninja looting" },
  { key = "grief",  label = "Griefing" },
  { key = "harass", label = "Harassment" },
  { key = "camp",   label = "PvP camping" },
  { key = "scam",   label = "Scamming" },
  { key = "spam",   label = "Spam / gold selling" },
  { key = "other",  label = "Other" },
}
BL.OFFENCE_LABEL = {}
for _, o in ipairs(BL.OFFENCES) do BL.OFFENCE_LABEL[o.key] = o.label end

BL.SEVERITIES = { "watch", "avoid", "kos" }
BL.SEVERITY_LABEL = { watch = "Watch", avoid = "Avoid", kos = "Kill on sight" }
BL.SEVERITY_RANK = { watch = 1, avoid = 2, kos = 3 }
BL.SEVERITY_ICON = {
  watch = "",
  avoid = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_7:14|t ",
  kos   = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_8:14|t ",
}
BL.STATUS_LABEL = { review = "Reported", active = "Blacklisted", cleared = "Cleared" }
BL.STATUS_ORDER = { review = 1, active = 2, cleared = 3 }

BL.SETTINGS = {
  { key = "alerts",        label = "Show on-screen alerts" },
  { key = "sound",         label = "Play alert sounds (choose them under Sounds)" },
  { key = "nameplates",    label = "Alert when a listed player's nameplate appears" },
  { key = "tooltip",       label = "Show blacklist details on player tooltips" },
  { key = "chatTag",       label = "Tag listed players in chat" },
  { key = "alertReported", label = "Alert for reported (unconfirmed) players too" },
  { key = "autoDecline",   label = "Auto-decline group invites from listed players" },
}

local MAX_REPORTS = 20
local MAX_WIRE_REPORTS = 10

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

function BL.ReasonsCsv(set)
  local t = {}
  for _, o in ipairs(BL.OFFENCES) do
    if set and set[o.key] then t[#t + 1] = o.key end
  end
  return table.concat(t, ",")
end

function BL.ParseReasons(csv)
  local s = {}
  for k in tostring(csv or ""):gmatch("[^,]+") do
    if BL.OFFENCE_LABEL[k] then s[k] = true end
  end
  return s
end

function BL.ReasonsText(set)
  local t = {}
  for _, o in ipairs(BL.OFFENCES) do
    if set and set[o.key] then t[#t + 1] = o.label end
  end
  return #t > 0 and table.concat(t, ", ") or "No offence given"
end

-- Guilds go on the list too, with kind = "guild". Their keys start "g:", which no character's can.
-- A guild's name as stored: no angle brackets (the game shows guilds as <Name>), single spaces.
function BL.GuildName(guild)
  if type(guild) ~= "string" or TLN.IsSecret(guild) then return "" end
  return TLN.Clean((TLN.Clean(guild, 200):gsub("[<>]", ""):gsub("%s+", " ")), 60)
end

function BL.GuildKey(guild)
  local name = BL.GuildName(guild)
  if name == "" then return nil end
  return "g:" .. TLN.Lower(name)
end

function BL.IsGuild(e)
  return e ~= nil and e.kind == "guild"
end

-- How an entry is shown: a guild in angle brackets, as the game shows guild names.
function BL.Label(e)
  return BL.IsGuild(e) and ("<" .. e.name .. ">") or e.name
end

-- The key an entry belongs under, or nil if its name won't do.
local function EntryKey(r)
  if r.kind == "guild" then return BL.GuildKey(r.name) end
  local k = TLN.Key(r.name)
  if k and not k:find(":", 1, true) then return k end
end

function BL.Describe(e)
  local s = BL.SEVERITY_LABEL[e.severity] or "Watch"
  if e.status == "review" then s = s .. ", reported but not yet confirmed" end
  return s .. ". " .. BL.ReasonsText(e.reasons) .. "."
end

function BL.All()
  return Store.All(COL)
end

-- Returns the live entry for a player's name, and its key.
function BL.Find(name)
  local k = EntryKey({ name = name })
  if not k then return nil end
  local e = Store.Get(COL, k)
  if e then return e, k end
end

-- Returns the live entry for a guild's name, and its key.
function BL.FindGuild(guild)
  local k = BL.GuildKey(guild)
  if not k then return nil end
  local e = Store.Get(COL, k)
  if e then return e, k end
end

-- Players on the list who were recorded as being in this guild.
function BL.Members(g)
  local k, names = BL.GuildKey(g.name), {}
  for _, e in pairs(BL.All()) do
    if not e.deleted and not BL.IsGuild(e) and e.status ~= "cleared" and BL.GuildKey(e.guild) == k then
      names[#names + 1] = e.name
    end
  end
  table.sort(names)
  return names
end

function BL.IsFlagged(e)
  if not e or e.deleted then return false end
  if e.status == "active" then return true end
  return e.status == "review" and TLN_DB.settings.alertReported
end

function BL.Counts()
  local total, reviewing = 0, 0
  for _, e in pairs(BL.All()) do
    if not e.deleted then
      total = total + 1
      if e.status == "review" then reviewing = reviewing + 1 end
    end
  end
  return total, reviewing
end

local function MergeReports(e, reports)
  e.reports = e.reports or {}
  local seen, added = {}, 0
  for _, r in ipairs(e.reports) do seen[r.id] = true end
  for _, r in ipairs(reports or {}) do
    if r.id and r.id ~= "" and not seen[r.id] then
      e.reports[#e.reports + 1] = r
      seen[r.id] = true
      added = added + 1
    end
  end
  table.sort(e.reports, function(a, b) return (a.at or 0) < (b.at or 0) end)
  while #e.reports > MAX_REPORTS do table.remove(e.reports, 1) end
  return added
end

---------------------------------------------------------------------------
-- Collection: incoming records are checked here
---------------------------------------------------------------------------

local function Sanitize(r)
  local guild = r.kind == "guild"
  local name = guild and BL.GuildName(r.name) or TLN.Pretty(TLN.Clean(r.name, 48))
  local kind = guild and "guild" or nil
  if not EntryKey({ kind = kind, name = name }) or not BL.SEVERITY_LABEL[r.severity]
    or not BL.STATUS_LABEL[r.status] then return nil end
  local reasons = {}
  if type(r.reasons) == "table" then
    for k, v in pairs(r.reasons) do
      if v == true and BL.OFFENCE_LABEL[k] then reasons[k] = true end
    end
  end
  local reports = {}
  -- Only the newest reports are kept, so one dated in the future would push out the real ones.
  local latest = GetServerTime() + Store.FUTURE_SLACK
  if type(r.reports) == "table" then
    for _, rep in ipairs(r.reports) do
      if type(rep) == "table" and #reports < MAX_WIRE_REPORTS * 2 and (TLN.Time(rep.at) or 0) <= latest then
        local clean = {
          id = TLN.Clean(rep.id, 80), by = TLN.Clean(rep.by, 48), at = TLN.Time(rep.at) or 0,
          text = TLN.Clean(rep.text, 300), r = BL.ReasonsCsv(BL.ParseReasons(rep.r)),
        }
        if clean.id ~= "" then reports[#reports + 1] = clean end
      end
    end
  end
  return {
    id = r.id, name = name, kind = kind,
    class = guild and "" or TLN.Clean(r.class, 30), guild = guild and "" or TLN.Clean(r.guild, 60),
    reasons = reasons, severity = r.severity, status = r.status,
    addedBy = TLN.Clean(r.addedBy, 48), added = TLN.Time(r.added) or 0,
    updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy,
    deleted = r.deleted, reports = reports,
  }
end

-- Members can add reports and re-flag cleared players; only officers can confirm,
-- clear, delete or change severity.
local function Apply(id, inc)
  local k = EntryKey(inc)
  if not k or k ~= id then return false end
  local fromOfficer = TLN.IsOfficer(inc.updatedBy)
  local all = BL.All()
  local e = all[k]
  if e and e.kind ~= inc.kind then return false end

  if not e then
    if inc.deleted and not fromOfficer then return false end
    if not fromOfficer then inc.status = "review" end
    all[k] = inc
    TLN.Changed()
    return true
  end

  local changed = MergeReports(e, inc.reports) > 0
  e.reasons = e.reasons or {}
  for r in pairs(inc.reasons or {}) do
    if not e.reasons[r] then e.reasons[r] = true; changed = true end
  end
  if (e.class or "") == "" and inc.class ~= "" then e.class = inc.class; changed = true end
  if (e.guild or "") == "" and inc.guild ~= "" then e.guild = inc.guild; changed = true end

  if (inc.updated or 0) > (e.updated or 0) then
    if fromOfficer then
      e.status, e.severity, e.deleted = inc.status, inc.severity, inc.deleted
      if inc.class ~= "" then e.class = inc.class end
      if inc.guild ~= "" then e.guild = inc.guild end
      e.updated, e.updatedBy = inc.updated, inc.updatedBy
      changed = true
    elseif inc.status == "review" and not inc.deleted and (e.deleted or e.status == "cleared") then
      -- A member re-reported someone who'd been cleared: flag for officers to look at again.
      e.deleted, e.status = nil, "review"
      e.updated, e.updatedBy = inc.updated, inc.updatedBy
      changed = true
    end
  end

  if changed then TLN.Changed() end
  return changed
end

local function Wire(e)
  local copy = {}
  for k, v in pairs(e) do copy[k] = v end
  local reports = e.reports or {}
  copy.reports = {}
  for i = math.max(1, #reports - MAX_WIRE_REPORTS + 1), #reports do
    copy.reports[#copy.reports + 1] = reports[i]
  end
  return copy
end

Store.Register(COL, { code = "bl", write = "member", sanitize = Sanitize, apply = Apply, wire = Wire })

---------------------------------------------------------------------------
-- Local actions
---------------------------------------------------------------------------

-- data = { name, class, guild, reasons = {key=true}, where, text, severity, kind, quick }
-- quick = true is a report made in a click or two (BL.QuickReport), which needn't say what happened.
-- kind = "guild" reports a whole guild; name is then the guild's name.
function BL.Submit(data)
  local isGuild = data.kind == "guild"
  local k = EntryKey({ kind = isGuild and "guild" or nil, name = data.name })
  if isGuild then
    if not k then return nil, "Enter a guild name." end
    if k == BL.GuildKey(TLN.GUILD) then return nil, "You can't report your own guild." end
  else
    if not k then return nil, "Enter a character name." end
    if k == TLN.MyKey() then return nil, "You can't report yourself." end
  end
  if not data.reasons or not next(data.reasons) then return nil, "Tick at least one offence." end
  local text = TLN.Clean(data.text, 200)
  if text == "" then
    if not data.quick then return nil, "Say briefly what happened." end
    text = "no details given"
  end

  local me, now, officer = TLN.Me(), GetServerTime(), TLN.IAmOfficer()
  local all = BL.All()
  local e = DeepCopy(all[k]) -- a refused Put leaves the stored entry as it was
  if not e then
    e = {
      name = isGuild and BL.GuildName(data.name) or TLN.Pretty(data.name),
      kind = isGuild and "guild" or nil, class = "", guild = "", reasons = {},
      severity = "watch", status = "review", addedBy = me, added = now, reports = {},
    }
  end
  if e.deleted or e.status == "cleared" then
    e.deleted = nil
    e.status = "review"
  end
  if officer then
    e.status = "active"
    if BL.SEVERITY_LABEL[data.severity] then e.severity = data.severity end
  end
  if not isGuild then
    local class, guild = TLN.Clean(data.class, 30), TLN.Clean(data.guild, 60)
    if class ~= "" then e.class = class end
    if guild ~= "" then e.guild = guild end
  end
  e.reasons = e.reasons or {}
  for key in pairs(data.reasons) do e.reasons[key] = true end

  local where = TLN.Clean(data.where, 60)
  if where ~= "" then text = where .. " - " .. text end
  MergeReports(e, {
    { id = me .. ":" .. now, by = me, at = now, text = text, r = BL.ReasonsCsv(data.reasons) },
  })
  local saved, err = Store.Put(COL, k, e)
  if not saved then return nil, err or "That report couldn't be saved." end
  return e, k
end

---------------------------------------------------------------------------
-- Quick reports: from the right-click menu, its small window (UI/Report.lua) and /tln add <offence>
---------------------------------------------------------------------------

local REPEAT_SECONDS = 600

-- The name, class and guild of the player a unit such as "target" is, or nil if it isn't another player
-- or the game's hiding who it is.
function BL.PlayerFromUnit(unit)
  local name = TLN.SafeUnitName(unit)
  if not name then return nil end
  return TLN.Pretty(name), TLN.Safe(UnitClass, unit), TLN.Safe(GetGuildInfo, unit)
end

local function Plain(v)
  if type(v) == "string" and not TLN.IsSecret(v) and v ~= "" then return v end
end

-- The same for the player a right-click menu is about. context is the game's own: a unit frame's has the
-- unit; a name in chat has the name and the chat line, which gives the character's ID.
function BL.PlayerFromMenu(context)
  if type(context) ~= "table" then return nil end
  if context.unit then return BL.PlayerFromUnit(context.unit) end
  local name = Plain(context.name)
  if not name or name:find("|", 1, true) then return nil end -- "|K...|k" is a Battle.net friend's hidden name
  local surname = Plain(context.surname)
  if surname and not TLN.HasSurname(name) then name = name .. "-" .. surname end
  local guid = Plain(context.guid)
  local line = not TLN.IsSecret(context.lineID) and tonumber(context.lineID)
  if not guid and line and C_ChatInfo then guid = Plain(TLN.Safe(C_ChatInfo.GetChatLineSenderGUID, line)) end
  name = TLN.FullName(name, guid)
  return TLN.Pretty(name), guid and Plain(TLN.Safe(GetPlayerInfoByGUID, guid)) or nil
end

-- True if a player can be reported in a click: not me, and not a guildie (they'd need the full form).
function BL.CanQuickReport(name)
  local k = EntryKey({ name = name })
  return k ~= nil and k ~= TLN.MyKey() and not TLN.RosterEntry(name)
end

-- True if I've just reported them for all of these, so a second click doesn't send it twice.
local function JustReported(name, reasons)
  local e = BL.Find(name)
  if not e or e.status == "cleared" then return false end
  local me, since, done = TLN.MyKey(), GetServerTime() - REPEAT_SECONDS, {}
  for _, r in ipairs(e.reports or {}) do
    if TLN.Key(r.by) == me and (r.at or 0) > since then
      for key in pairs(BL.ParseReasons(r.r)) do done[key] = true end
    end
  end
  for key in pairs(reasons) do if not done[key] then return false end end
  return true
end

-- Reports a player from where I am now, with a note or without. who = { name, class, guild }; reasons is
-- { key = true }. Returns the entry and its key, or nil and why not.
function BL.QuickReport(who, reasons, note)
  if not TLN.Active() then return nil, TLN.InactiveMessage() end
  local name = TLN.Pretty(who.name)
  if EntryKey({ name = name }) == TLN.MyKey() then return nil, "You can't report yourself." end
  if TLN.RosterEntry(name) then return nil, name .. " is in the guild. To report a guildie, use Report a player on the Blacklist tab." end
  if TLN.Clean(note) == "" and next(reasons) and JustReported(name, reasons) then
    return nil, "You've just reported " .. name .. " for that. Add details if there's more to say."
  end
  local e, k = BL.Submit({ name = name, class = who.class, guild = who.guild, reasons = reasons,
    where = TLN.Safe(GetZoneText) or "", text = note, quick = true })
  if e then TLN.Print("Report on " .. BL.Label(e) .. " saved and shared with the guild.") end
  return e, k
end

-- The right-click menus of other players: unit frames, and FRIEND for names in chat and the friends list.
BL.MENUS = { "TARGET", "PLAYER", "ENEMY_PLAYER", "FOCUS", "PARTY", "RAID_PLAYER", "RAID", "FRIEND" }

-- Adds "Report to blacklist" to a player's right-click menu.
function BL.AddToMenu(root, context)
  if not TLN.Active() then return end
  local name, class, guild = BL.PlayerFromMenu(context)
  if not name or not BL.CanQuickReport(name) then return end
  local who = { name = name, class = class, guild = guild }
  root:CreateDivider()
  root:CreateTitle("The Lord Nelson")
  local sub = root:CreateButton("Report to blacklist")
  for _, o in ipairs(BL.OFFENCES) do
    sub:CreateButton(o.label, function()
      local e, err = BL.QuickReport(who, { [o.key] = true })
      if not e then TLN.Print(err) end
    end)
  end
  sub:CreateDivider()
  sub:CreateButton("Add details...", function() if ns.ShowReport then ns.ShowReport(who) end end)
end

---------------------------------------------------------------------------
-- Players I've met lately, so someone who's gone can still be reported. Kept on this computer only.
---------------------------------------------------------------------------

BL.RECENT_MAX = 40 -- a whole raid
BL.RECENT_SECONDS = 86400
BL.MET_LABEL = { group = "grouped", trade = "traded", duel = "duelled", whisper = "whispered you", invite = "invited you" }

-- how: a key of BL.MET_LABEL. class and guild if they're known.
function BL.NoteMet(name, how, class, guild)
  if not Plain(name) or not BL.CanQuickReport(name) then return end
  local k = TLN.Key(name)
  local list = TLN_DB.recentPlayers or {}
  TLN_DB.recentPlayers = list
  local old
  for i = #list, 1, -1 do if TLN.Key(list[i].name) == k then old = table.remove(list, i) end end
  table.insert(list, 1, { name = TLN.Pretty(name), how = how, at = GetServerTime(),
    class = Plain(class) or (old and old.class), guild = Plain(guild) or (old and old.guild) })
  while #list > BL.RECENT_MAX do table.remove(list) end
end

-- Everyone met in the last day, newest first: { name, how, at, class, guild }. Not anyone who's in the guild now.
function BL.Recent()
  local out, since = {}, GetServerTime() - BL.RECENT_SECONDS
  for _, p in ipairs(TLN_DB.recentPlayers or {}) do
    if p.at > since and BL.CanQuickReport(p.name) then out[#out + 1] = p end
  end
  return out
end

-- "Sneakyloot Fenn (traded, 5 min ago)"
function BL.RecentText(p)
  local mins = math.max(0, math.floor((GetServerTime() - p.at) / 60))
  local ago = mins < 1 and "just now" or mins < 60 and (mins .. " min ago")
    or mins < 120 and "1 hour ago" or (math.floor(mins / 60) .. " hours ago")
  return p.name .. " (" .. (BL.MET_LABEL[p.how] or "met") .. ", " .. ago .. ")"
end

-- A copy of an entry to change and Put, so a refused Put leaves the stored one as it was.
local function Editable(k)
  local e = BL.All()[k]
  return e and DeepCopy(e)
end

local function OfficerOnly()
  if TLN.IAmOfficer() then return true end
  TLN.Print("Only officers can do that.")
  return false
end

-- A player who's cleared or taken off the list has any open bounty on them called off.
local function CancelBounties(e)
  if not BL.IsGuild(e) and TLN.Bounties then TLN.Bounties.CancelFor(e.name) end
end

function BL.SetStatus(k, status)
  local e = Editable(k)
  if not e or not BL.STATUS_LABEL[status] or not OfficerOnly() then return end
  e.status = status
  Store.Put(COL, k, e)
  if status == "cleared" then CancelBounties(e) end
end

function BL.SetSeverity(k, severity)
  local e = Editable(k)
  if not e or not BL.SEVERITY_LABEL[severity] or not OfficerOnly() then return end
  e.severity = severity
  Store.Put(COL, k, e)
end

function BL.Delete(k)
  local e = BL.All()[k]
  if not e or not OfficerOnly() then return end
  Store.Delete(COL, k)
  CancelBounties(e)
  TLN.Print(BL.Label(e) .. " has been removed from the blacklist.")
end

---------------------------------------------------------------------------
-- Alerts
---------------------------------------------------------------------------

local lastAlert = {}
local ALERT_COOLDOWN = 300

-- Shows an on-screen and chat alert, with the sound chosen for its kind ("warning" or "reminder").
-- Used by other modules too (e.g. event reminders). In quiet time only the chat line shows.
function TLN.Notify(chatText, screenText, kind)
  if not TLN.Active() then return end
  print(TLN.TAG .. chatText)
  local s = TLN_DB.settings
  if s.alerts and screenText and not TLN.Quiet() and RaidNotice_AddMessage and RaidWarningFrame then
    RaidNotice_AddMessage(RaidWarningFrame, screenText, { r = 1, g = 1, b = 1 })
  end
  TLN.PlayAlertSound(kind or "warning")
end

-- The entry that applies to a player: their own, or else their guild's. A guild can only be
-- matched when there's a unit to read it from (a nameplate, the target, a group member).
function BL.Match(name, unit)
  local e, k = BL.Find(name)
  if BL.IsFlagged(e) then return e, k end
  if not unit then return nil end
  local g, gk = BL.FindGuild(TLN.Safe(GetGuildInfo, unit))
  if BL.IsFlagged(g) then return g, gk end
end

-- what: e.g. "is in your group". force skips the cooldown. unit lets their guild be checked.
-- The cooldown is per entry, so a listed guild walking past raises one alert, not one per member.
function BL.Alert(name, what, force, unit)
  local e, k = BL.Match(name, unit)
  if not e then return end
  local tkey = k .. "|" .. what
  local t = GetTime()
  if not force and lastAlert[tkey] and t - lastAlert[tkey] < ALERT_COOLDOWN then return end
  lastAlert[tkey] = t
  local icon = BL.SEVERITY_ICON[e.severity]
  if BL.IsGuild(e) then
    local who = TLN.Pretty(name)
    TLN.Notify(icon .. "|cffffffff" .. who .. "|r of " .. BL.Label(e) .. " " .. what
      .. ". Their guild is on the blacklist: " .. BL.Describe(e),
      icon .. TLN.TECH .. "Blacklist:|r " .. who .. " " .. BL.Label(e) .. " " .. what)
    return
  end
  local b = TLN.Bounties and TLN.Bounties.ForTarget(e.name)
  local bounty = b and (" Bounty: " .. TLN.Bounties.RewardText(b) .. ".") or ""
  TLN.Notify(icon .. "|cffffffff" .. e.name .. "|r " .. what .. ". " .. BL.Describe(e) .. bounty,
    icon .. TLN.TECH .. "Blacklist:|r " .. e.name .. " " .. what .. (b and (" (bounty: " .. TLN.Bounties.RewardText(b) .. ")") or ""))
end

-- Sends a chat message to the current group. Returns false if not in a group.
function TLN.SendToGroup(msg)
  local channel
  if LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
    channel = "INSTANCE_CHAT"
  elseif IsInRaid() then
    channel = "RAID"
  elseif IsInGroup() then
    channel = "PARTY"
  end
  if not channel then
    TLN.Print("You're not in a group.")
    return false
  end
  local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
  if not pcall(send, msg, channel) then TLN.Print("Couldn't post to group chat right now.") end
  return true
end

function BL.WarnGroup(k)
  local e = BL.All()[k]
  if not e then return end
  TLN.SendToGroup(string.format("Heads up: %s is on The Lord Nelson blacklist (%s - %s).",
    BL.IsGuild(e) and ("the guild " .. BL.Label(e)) or e.name, BL.SEVERITY_LABEL[e.severity],
    BL.ReasonsText(e.reasons)))
end

---------------------------------------------------------------------------
-- Detection
---------------------------------------------------------------------------

local groupSeen = {}

local function ScanGroup()
  if not IsInGroup() then wipe(groupSeen) return end
  local prefix, n = "party", GetNumSubgroupMembers()
  if IsInRaid() then prefix, n = "raid", GetNumGroupMembers() end
  for i = 1, n do
    local name = TLN.SafeUnitName(prefix .. i)
    local k = name and TLN.Key(name)
    if k then BL.NoteMet(name, "group", TLN.Safe(UnitClass, prefix .. i), TLN.Safe(GetGuildInfo, prefix .. i)) end
    if k and not groupSeen[k] then
      groupSeen[k] = true
      BL.Alert(name, "is in your group", true, prefix .. i)
    end
  end
end

local function OnTooltip(tooltip)
  if tooltip ~= GameTooltip or not TLN_DB or not TLN.Active() or not TLN_DB.settings.tooltip then return end
  local ok, _, unit = pcall(tooltip.GetUnit, tooltip)
  if not ok then return end
  local name = TLN.SafeUnitName(unit)
  if not name then return end
  local e = BL.Find(name)
  local head = e and e.status == "review" and "Reported to The Lord Nelson" or "The Lord Nelson blacklist"
  if not e or e.status == "cleared" then
    e = BL.FindGuild(TLN.Safe(GetGuildInfo, unit))
    if not e or e.status == "cleared" then return end
    head = e.status == "review" and "Their guild was reported to The Lord Nelson"
      or "Their guild is on The Lord Nelson blacklist"
  end
  tooltip:AddLine(" ")
  tooltip:AddLine(BL.SEVERITY_ICON[e.severity] .. head .. ": " .. BL.SEVERITY_LABEL[e.severity], 50/255, 160/255, 177/255)
  tooltip:AddLine(BL.ReasonsText(e.reasons), 1, 1, 1, true)
  local b = not BL.IsGuild(e) and TLN.Bounties and TLN.Bounties.ForTarget(e.name)
  if b then tooltip:AddLine("Bounty: " .. TLN.Bounties.RewardText(b), 1, 0.82, 0) end
end

local CHAT_EVENTS = {
  "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_WHISPER", "CHAT_MSG_CHANNEL", "CHAT_MSG_EMOTE",
  "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER",
  "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER",
}

local function ChatFilter(_, _, msg, author, ...)
  if not TLN_DB or not TLN.Active() or not TLN_DB.settings.chatTag then return false end
  if TLN.IsSecret(msg) or TLN.IsSecret(author) or type(msg) ~= "string" then return false end
  local e = BL.Find(author)
  if not e or e.status == "cleared" then return false end
  return false, BL.SEVERITY_ICON[e.severity] .. TLN.TECH .. "[Blacklist]|r " .. msg, author, ...
end

function BL.OnLogin()
  if TooltipDataProcessor and Enum and Enum.TooltipDataType then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, OnTooltip)
  end
  local addFilter = ChatFrame_AddMessageEventFilter
    or (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter)
  if addFilter then
    for _, ev in ipairs(CHAT_EVENTS) do pcall(addFilter, ev, ChatFilter) end
  end
  -- The game's own way for addons to add to its menus, so its protected buttons (Set focus) still work.
  if Menu and Menu.ModifyMenu then
    for _, which in ipairs(BL.MENUS) do
      Menu.ModifyMenu("MENU_UNIT_" .. which, function(_, root, context) pcall(BL.AddToMenu, root, context) end)
    end
  end
end

TLN.On("GROUP_ROSTER_UPDATE", ScanGroup)

TLN.On("NAME_PLATE_UNIT_ADDED", function(unit)
  if not TLN_DB.settings.nameplates then return end
  local name = TLN.SafeUnitName(unit)
  if name then BL.Alert(name, "is nearby", false, unit) end
end)

TLN.On("PLAYER_TARGET_CHANGED", function()
  local name = TLN.SafeUnitName("target")
  if name then BL.Alert(name, "is your target", false, "target") end
end)

TLN.On("CHAT_MSG_WHISPER", function(_, sender, ...)
  if TLN.IsSecret(sender) then return end
  local guid = Plain((select(10, ...))) -- the event's 12th value
  BL.NoteMet(TLN.FullName(sender, guid), "whisper", guid and TLN.Safe(GetPlayerInfoByGUID, guid))
  BL.Alert(sender, "is whispering you")
end)

TLN.On("PARTY_INVITE_REQUEST", function(inviter, _, _, _, _, _, _, guid)
  if TLN.IsSecret(inviter) then return end
  inviter = TLN.FullName(inviter, guid)
  BL.NoteMet(inviter, "invite", Plain(guid) and TLN.Safe(GetPlayerInfoByGUID, guid))
  local e = BL.Find(inviter)
  if not BL.IsFlagged(e) then return end
  if TLN_DB.settings.autoDecline then
    DeclineGroup()
    StaticPopup_Hide("PARTY_INVITE")
    TLN.Print("Declined a group invite from " .. e.name .. ". " .. BL.Describe(e))
  else
    BL.Alert(inviter, "invited you to a group", true)
  end
end)

TLN.On("TRADE_SHOW", function()
  local name, class, guild = BL.PlayerFromUnit("NPC")
  if not name then return end
  BL.NoteMet(name, "trade", class, guild)
  BL.Alert(name, "wants to trade with you", true, "NPC")
end)

TLN.On("DUEL_REQUESTED", function(name)
  if TLN.IsSecret(name) then return end
  BL.NoteMet(name, "duel")
  BL.Alert(name, "challenged you to a duel", true)
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------

local function PrintEntry(e)
  local last = e.reports and e.reports[#e.reports]
  TLN.Print(BL.SEVERITY_ICON[e.severity] .. "|cffffffff" .. BL.Label(e) .. "|r - "
    .. BL.STATUS_LABEL[e.status] .. ", " .. BL.Describe(e))
  if last then
    print(string.format("   %d report(s). Latest by %s on %s: %s",
      #e.reports, last.by or "?", TLN.FormatDate(last.at), last.text or ""))
  end
end

TLN.AddCommand({ "add", "report" }, "add [name]", "report a player to the blacklist (uses your target if no name)", function(rest)
  -- An offence in lower case reports my target straight away; "Spam Fenn" is still someone's name.
  local word, note = rest:match("^(%l+)%s*(.*)$")
  if word and BL.OFFENCE_LABEL[word] and (note == "" or rest:find("^%l+%s")) then
    local name, class, guild = BL.PlayerFromUnit("target")
    if not name then TLN.Print("Target a player first, then type /tln add " .. word .. ".") return end
    local e, err = BL.QuickReport({ name = name, class = class, guild = guild }, { [word] = true }, note)
    if not e then TLN.Print(err) end
    return
  end
  ns.UI.Show("blacklist", "form", rest ~= "" and rest or nil)
end)
TLN.AddCommand({}, "add <offence> [note]", "report your target straight away: ninja, grief, harass, camp, scam, spam or other")

TLN.AddCommand({ "check" }, "check <name>", "look a player or guild up on the blacklist", function(rest)
  local name = rest ~= "" and rest or TLN.SafeUnitName("target")
  if not name then TLN.Print("Usage: /tln check <name>") return end
  local e = BL.Find(name) or BL.FindGuild(name)
  if e then PrintEntry(e) else TLN.Print(TLN.Pretty(name) .. " isn't on the blacklist.") end
end)

TLN.AddCommand({ "list" }, "list", "list every player and guild currently on the blacklist", function()
  local n = 0
  for _, e in pairs(BL.All()) do
    if not e.deleted and e.status ~= "cleared" then PrintEntry(e); n = n + 1 end
  end
  if n == 0 then TLN.Print("Nobody is on the blacklist.") end
end)
