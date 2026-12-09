-- The Lord Nelson – guild addon
-- Group finder: members post what they're doing and who they need. Posts expire on their own.
-- Others can whisper the poster or ask to join; the poster gets a popup to invite them.

local ADDON, ns = ...
local TLN = ns.TLN
local Store = ns.Store

local GF = TLN.RegisterModule("Groups", {})
local COL = "groups"

local MAX_MINUTES = 120
local ASK_COOLDOWN = 60

GF.KINDS = { "dungeon", "raid", "pvp", "quest", "other" }
GF.KIND_LABEL = { dungeon = "Dungeon", raid = "Raid", pvp = "PvP", quest = "Questing", other = "Other" }
GF.LENGTHS = { 30, 60, 120 }
GF.LENGTH_LABEL = { [30] = "30 minutes", [60] = "1 hour", [120] = "2 hours" }
GF.ROLES = { "tank", "healer", "dps" }
GF.ROLE_LABEL = { tank = "Tank", healer = "Healer", dps = "DPS" }

---------------------------------------------------------------------------
-- Collection (one post per character; the id is the poster's key)
---------------------------------------------------------------------------

local function Sanitize(r)
  local owner = TLN.Key(r.owner)
  local activity = TLN.Clean(r.activity, 50)
  if not owner or owner ~= r.id or (activity == "" and not r.deleted) then return nil end
  local need = type(r.need) == "table" and r.need or {}
  local updated = tonumber(r.updated) or 0
  return {
    id = r.id, owner = owner, name = TLN.Pretty(TLN.Clean(r.name, 48)), activity = activity,
    kind = GF.KIND_LABEL[r.kind] and r.kind or "other",
    need = { tank = need.tank == true, healer = need.healer == true, dps = need.dps == true },
    note = TLN.Clean(r.note, 100), level = math.floor(tonumber(r.level) or 0), class = TLN.Clean(r.class, 30),
    size = math.max(1, math.min(40, math.floor(tonumber(r.size) or 1))),
    -- A post can't claim to last longer than the longest listing.
    expires = math.min(tonumber(r.expires) or 0, updated + MAX_MINUTES * 60 + 60),
    updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy, deleted = r.deleted,
  }
end

local function IsOpen(r, now)
  return not r.deleted and (r.expires or 0) > (now or GetServerTime())
end
GF.IsOpen = IsOpen

local function OnChange(id, rec, isNew, previous)
  if not TLN_DB.settings.groupAlerts or rec.owner == TLN.MyKey() or not IsOpen(rec) then return end
  if not isNew and previous and IsOpen(previous) then return end -- just an edit
  local needs = GF.NeedsText(rec)
  TLN.Print("|cffffffff" .. rec.name .. "|r is looking for people: " .. TLN.TECH .. rec.activity .. "|r"
    .. (needs ~= "Anyone" and (" (needs " .. strlower(needs) .. ")") or "") .. ". Type " .. TLN.TECH .. "/tln groups|r to see it.")
end

Store.Register(COL, { code = "gf", write = "owner", sanitize = Sanitize, onChange = OnChange,
  expired = function(r, now) return (r.expires or 0) < now end })

---------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------

function GF.Get(id) return Store.Get(COL, id) end

function GF.Mine()
  local r = GF.Get(TLN.MyKey())
  return r and IsOpen(r) and r or nil
end

-- Open posts, newest first.
function GF.List()
  local now = GetServerTime()
  local list = Store.List(COL, function(r) return IsOpen(r, now) end)
  table.sort(list, function(a, b) return (a.updated or 0) > (b.updated or 0) end)
  return list
end

-- Open posts by other people (shown as a count on the tab).
function GF.OthersCount()
  local n, me = 0, TLN.MyKey()
  for _, r in ipairs(GF.List()) do
    if r.owner ~= me then n = n + 1 end
  end
  return n
end

function GF.NeedsText(r)
  local t = {}
  for _, role in ipairs(GF.ROLES) do
    if r.need and r.need[role] then t[#t + 1] = GF.ROLE_LABEL[role] end
  end
  return #t > 0 and table.concat(t, ", ") or "Anyone"
end

function GF.TimeLeft(r)
  local mins = math.max(0, math.ceil(((r.expires or 0) - GetServerTime()) / 60))
  if mins >= 60 then
    local h, m = math.floor(mins / 60), mins % 60
    return h .. "h" .. (m > 0 and (" " .. m .. "m") or "") .. " left"
  end
  return mins .. " min left"
end

---------------------------------------------------------------------------
-- Changes
---------------------------------------------------------------------------

local function GroupSize()
  if IsInGroup() then return math.max(1, GetNumGroupMembers()) end
  return 1
end

-- Posts (or replaces) my group. fields: activity, kind, need = { tank, healer, dps }, note, minutes.
function GF.Post(fields)
  local me = TLN.MyKey()
  if not me then return nil, "Not ready yet." end
  local activity = TLN.Clean(fields.activity, 50)
  if activity == "" then return nil, "Say what you're doing, for example Deadmines." end
  local minutes = GF.LENGTH_LABEL[fields.minutes] and fields.minutes or 60
  local need = fields.need or {}
  return Store.Put(COL, me, {
    owner = me, name = TLN.Me(), activity = activity, kind = GF.KIND_LABEL[fields.kind] and fields.kind or "dungeon",
    need = { tank = need.tank and true or false, healer = need.healer and true or false, dps = need.dps and true or false },
    note = TLN.Clean(fields.note, 100),
    level = TLN.Safe(UnitLevel, "player") or 0, class = TLN.Safe(UnitClass, "player") or "",
    size = GroupSize(), expires = GetServerTime() + minutes * 60,
  })
end

-- Closes a post: mine, or anyone's if I'm an officer.
function GF.Close(id)
  id = id or TLN.MyKey()
  local r = GF.Get(id)
  if not r then return nil end
  return Store.Delete(COL, id)
end

---------------------------------------------------------------------------
-- Asking to join
---------------------------------------------------------------------------

local asked = {}

function GF.AskToJoin(id)
  local r = GF.Get(id)
  if not r or not IsOpen(r) then TLN.Print("That group isn't listed any more.") return false end
  if r.owner == TLN.MyKey() then return false end
  local now = GetServerTime()
  if asked[id] and now - asked[id] < ASK_COOLDOWN then
    TLN.Print("You've already asked " .. r.name .. ". Give them a moment.")
    return false
  end
  asked[id] = now
  local p = TLN.Profiles and TLN.Profiles.Mine()
  ns.Sync.Whisper("J" .. ((p and p.role) or ""), r.name)
  TLN.Print("Asked " .. r.name .. " to invite you to " .. r.activity .. ".")
  return true
end

local lastAsk = {}

function GF.OnJoinRequest(body, channel, sender)
  if channel ~= "WHISPER" then return end
  local mine = GF.Mine()
  if not mine then return end
  local k = TLN.Key(sender)
  local now = GetServerTime()
  if lastAsk[k] and now - lastAsk[k] < ASK_COOLDOWN then return end
  lastAsk[k] = now

  local who = TLN.Pretty(sender)
  local m = TLN.RosterEntry(sender)
  local role = GF.ROLE_LABEL[body] and strlower(GF.ROLE_LABEL[body]) or nil
  local detail = {}
  if m and m.level > 0 then detail[#detail + 1] = "level " .. m.level .. " " .. m.class end
  if role then detail[#detail + 1] = role end
  local about = #detail > 0 and (" (" .. table.concat(detail, ", ") .. ")") or ""
  local question = who .. about .. " would like to join your group for " .. mine.activity .. ". Invite them?"
  TLN.Print(who .. about .. " would like to join your group for " .. mine.activity .. ".")
  if PlaySound and SOUNDKIT and SOUNDKIT.READY_CHECK and TLN_DB.settings.sound then PlaySound(SOUNDKIT.READY_CHECK, "Master") end
  if ns.W and ns.W.Confirm then
    ns.W.Confirm(question, function() TLN.Invite(sender) end)
  end
end

ns.Sync.Handle("J", GF.OnJoinRequest)

---------------------------------------------------------------------------
-- Housekeeping and commands
---------------------------------------------------------------------------

function GF.OnLogin()
  if C_Timer.NewTicker then
    C_Timer.NewTicker(60, function()
      -- Refresh the "time left" text and drop posts that have run out.
      if #Store.List(COL) > 0 then
        Store.Prune()
        TLN.Changed()
      end
    end)
  end
end

TLN.AddCommand({ "groups" }, "groups", "list guild groups looking for people", function()
  local list = GF.List()
  if #list == 0 then TLN.Print("Nobody's looking for a group right now. Post one with /tln lfg <what you're doing>.") return end
  for _, r in ipairs(list) do
    TLN.Print("|cffffffff" .. r.name .. "|r: " .. r.activity .. "  ·  needs " .. strlower(GF.NeedsText(r))
      .. (r.note ~= "" and ("  ·  " .. r.note) or "") .. "  ·  " .. GF.TimeLeft(r))
  end
end)

TLN.AddCommand({ "lfg" }, "lfg <activity> | off", "post a group for an hour, or close yours", function(rest)
  if rest == "" then
    local mine = GF.Mine()
    TLN.Print(mine and ("Your post: " .. mine.activity .. ", " .. GF.TimeLeft(mine) .. ". Type /tln lfg off to close it.")
      or "Usage: /tln lfg Deadmines, need a healer")
  elseif strlower(rest) == "off" then
    if GF.Close() then TLN.Print("Your group post is closed.") else TLN.Print("You don't have a group posted.") end
  else
    local r, err = GF.Post({ activity = rest, kind = "other", minutes = 60 })
    TLN.Print(r and ("Posted: " .. r.activity .. ". Guildies can ask to join for the next hour.") or err)
  end
end)
