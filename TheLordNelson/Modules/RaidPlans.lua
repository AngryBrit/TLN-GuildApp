-- The Lord Nelson – guild addon
-- Raid groups: officers and raid leaders split a raid event's sign-ups into one or more raids, each in
-- groups of five. They work on a shared draft, then publish it: members then see it and are told where
-- they are. Each raid can be invited on its own, and RP.Check says which buffs it's missing.
--
-- Two records per event, so members keep seeing what was last published while a new draft is worked on:
--   <eventId>         the published groups
--   <eventId>:draft   the draft. It travels on the guild channel, as raid leaders can't use the officer
--                     one, so members' copies hold it too: the window never shows it to them, but it
--                     isn't secret.
-- A record's raids are { name, size, slots }, where slots is the names in order, comma-separated, with
-- nothing between the commas for an empty place: one string, to stay well under the codec's limits.
-- While it's being worked on, a plan is { raids = { { name, size, people = { [slot] = name } } } }.

local ADDON, ns = ...
local TLN = ns.TLN
local Store = ns.Store

local RP = TLN.RegisterModule("RaidPlans", {})
local COL = "raidplans"
RP.COL = COL

RP.SIZES = { 10, 20, 40 }
RP.GROUP = 5
RP.MOST_RAIDS = 6
RP.NAME_LENGTH = 20
local DRAFT = ":draft"
local KEEP_DAYS = 120 -- as sign-ups: the plan goes when its event does

-- What a raid wants, for RP.Check. Change this table when the game changes a buff; nothing else
-- needs to know. class is the class file. spec: only that talent tree gives it. reach "raid" covers
-- everyone, so one person is enough; "group" covers only their own five, and wants says which role it's for.
-- Taken from two fan guides in December 2026, as there's no official list. They agree Battle Shout,
-- Trueshot Aura, Leader of the Pack, Moonkin Aura and the Windfury, Strength of Earth and Grace of Air
-- totems reach the whole raid (Classic's only reached the group). They disagree on exactly what Leader of
-- the Pack and Moonkin Aura give, which doesn't matter here.
RP.BUFFS = {
  { name = "Fortitude", class = "PRIEST", reach = "raid" },
  { name = "Mark of the Wild", class = "DRUID", reach = "raid" },
  { name = "a battle res", class = "DRUID", reach = "raid" },
  { name = "Leader of the Pack", class = "DRUID", spec = "Feral", reach = "raid" },
  { name = "Moonkin Aura", class = "DRUID", spec = "Balance", reach = "raid" },
  { name = "Arcane Intellect", class = "MAGE", reach = "raid" },
  { name = "Blessings", class = "PALADIN", reach = "raid" },
  { name = "Battle Shout", class = "WARRIOR", reach = "raid" },
  { name = "Sunder Armor", class = "WARRIOR", reach = "raid" },
  { name = "Windfury, Strength of Earth and Grace of Air totems", class = "SHAMAN", reach = "raid" },
  { name = "Curse of the Elements", class = "WARLOCK", reach = "raid" },
  { name = "Trueshot Aura", class = "HUNTER", spec = "Marksmanship", reach = "raid" },
  { name = "Mana Spring Totem", class = "SHAMAN", reach = "group", wants = "healer" },
  { name = "Paladin aura", class = "PALADIN", reach = "group", wants = "tank" },
  { name = "Blood Pact", class = "WARLOCK", reach = "group", wants = "tank" },
}

local IS_SIZE = {}
for _, n in ipairs(RP.SIZES) do IS_SIZE[n] = true end

---------------------------------------------------------------------------
-- Records
---------------------------------------------------------------------------

-- A record's slots as { [slot] = name }, up to size. seen: names already placed, so nobody's in twice.
local function Unpack(slots, size, seen)
  local people, n = {}, 0
  for name in ((type(slots) == "string" and slots or "") .. ","):gmatch("([^,]*),") do
    n = n + 1
    if n > size then break end
    name = TLN.Pretty(TLN.Clean(name, 48))
    local k = TLN.Key(name)
    if k and not seen[k] then
      seen[k] = true
      people[n] = name
    end
  end
  return people
end

local function Pack(people, size)
  local t, last = {}, 0
  for i = 1, size do
    t[i] = people[i] or ""
    if people[i] then last = i end
  end
  return table.concat(t, ",", 1, last)
end

-- A raid's name: no escape codes, and never blank.
local function RaidName(name, n)
  name = TLN.Clean(name, RP.NAME_LENGTH)
  return name ~= "" and name or ("Raid " .. n)
end

-- Raids in a record's form, from a record (received or ours) or a plan being worked on.
local function PackRaids(raids)
  local out, seen = {}, {}
  for i, r in ipairs(type(raids) == "table" and raids or {}) do
    if i > RP.MOST_RAIDS then break end
    local size = type(r) == "table" and tonumber(r.size)
    if not IS_SIZE[size or 0] then return nil end
    local people = r.people or Unpack(r.slots, size, seen)
    out[i] = { name = RaidName(r.name, i), size = size, slots = Pack(people, size) }
  end
  return out
end

local function Sanitize(r)
  local event = TLN.Clean(r.event, 80)
  if event == "" or (r.id ~= event and r.id ~= event .. DRAFT) then return nil end
  if type(r.raids) == "table" then -- as received: names are checked from slots, never taken as a list
    for _, x in ipairs(r.raids) do if type(x) == "table" then x.people = nil end end
  end
  local raids = PackRaids(r.raids)
  if not raids or (#raids == 0 and not r.deleted) then return nil end
  return {
    id = r.id, event = event, start = TLN.Time(r.start) or 0, raids = raids,
    updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy, deleted = r.deleted,
  }
end

function RP.IsDraft(id) return type(id) == "string" and id:sub(-#DRAFT) == DRAFT end

-- A record as a plan to read or change: always a fresh copy, so the stored record stays as it was.
local function Open(rec)
  local plan, seen = { raids = {} }, {}
  for i, r in ipairs(rec.raids) do
    plan.raids[i] = { name = r.name, size = r.size, people = Unpack(r.slots, r.size, seen) }
  end
  return plan
end

-- Where someone is in a plan: the raid's number, their group in it, and their slot; nil if they aren't.
function RP.WhereIs(plan, name)
  local k = TLN.Key(name)
  if not plan or not k then return nil end
  for i, r in ipairs(plan.raids) do
    for slot, n in pairs(r.people) do
      if TLN.Key(n) == k then return i, math.ceil(slot / RP.GROUP), slot end
    end
  end
  return nil
end

-- "Raid 2, group 1", or nil.
function RP.WhereText(plan, name)
  local i, group = RP.WhereIs(plan, name)
  return i and (plan.raids[i].name .. ", group " .. group) or nil
end

---------------------------------------------------------------------------
-- Telling people where they are
---------------------------------------------------------------------------

-- Published groups changed: tell me if where I am has. Drafts are never mentioned.
local function OnChange(id, rec, _, previous)
  if RP.IsDraft(id) or not TLN_DB.settings.eventAlerts or not TLN.IsNews(rec) then return end
  local EV = TLN.Events
  local e = EV.Get(rec.event)
  if not e or e.cancelled or EV.Ends(e) < GetServerTime() then return end
  local me = TLN.Me()
  local had = previous ~= nil and not previous.deleted
  local was = had and RP.WhereText(Open(previous), me) or nil
  local title, at = TLN.TECH .. e.title .. "|r", TLN.FormatEventTime(e.start)
  if rec.deleted then
    if was then TLN.Print("The raid groups for " .. title .. " on " .. at .. " have been taken down for now.") end
    return
  end
  local where = RP.WhereText(Open(rec), me)
  if where then
    if where ~= was then
      TLN.Notify(title .. " on " .. at .. ": you're " .. (was and "now " or "") .. "in " .. TLN.TECH .. where .. "|r.",
        title .. ": you're in " .. where, "reminder")
    end
  elseif was then
    TLN.Notify("You're no longer in the raid groups for " .. title .. " on " .. at .. ".",
      "You're no longer in the raid groups for " .. title, "reminder")
  elseif not had then
    local mine = EV.MySignUp(e.id)
    if mine and mine.status == "accept" then
      TLN.Print("The raid groups for " .. title .. " on " .. at .. " are up. "
        .. (EV.OnStandby(e, me) and "You're on standby." or "You haven't been placed in one yet."))
    end
  end
end

Store.Register(COL, { code = "rp", write = TLN.RaidLeaders.CanWrite, sanitize = Sanitize, onChange = OnChange,
  expired = function(r, now)
    return ((r.start and r.start > 0) and r.start or r.updated or 0) < now - KEEP_DAYS * 86400
  end })

---------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------

-- The published record, and the draft's (officers and raid leaders only), for an event; nil if none.
function RP.PublishedRecord(eventId) return Store.Get(COL, eventId) end
function RP.DraftRecord(eventId)
  return eventId and TLN.IAmRaidLeader() and Store.Get(COL, eventId .. DRAFT) or nil
end

-- The published groups as a plan, or nil.
function RP.Published(eventId)
  local rec = RP.PublishedRecord(eventId)
  return rec and Open(rec) or nil
end

-- True if I can change this event's groups: an officer or raid leader, for a raid that isn't over.
function RP.CanEdit(e)
  return e ~= nil and e.kind == "raid" and not e.cancelled and TLN.Events.Ends(e) >= GetServerTime() and TLN.IAmRaidLeader()
end

-- The size a new raid starts at: the event's own raid's, or 10.
function RP.UsualSize(e)
  local raid = TLN.Events.RaidOf(e)
  return raid and IS_SIZE[raid.size] and raid.size or RP.SIZES[1]
end

-- The plan to work on: the draft, or a copy of what's published, or one empty raid.
function RP.Edit(eventId)
  local rec = RP.DraftRecord(eventId) or RP.PublishedRecord(eventId)
  if rec then return Open(rec) end
  return { raids = { { name = "Raid 1", size = RP.UsualSize(TLN.Events.Get(eventId)), people = {} } } }
end

function RP.CountPlaced(raid)
  local n = 0
  for _ in pairs(raid.people) do n = n + 1 end
  return n
end

-- Someone's sign-up for an event, or nil.
function RP.SignUp(eventId, name)
  local k = TLN.Key(name)
  return k and Store.Get("signups", eventId .. ":" .. k) or nil
end

-- Why someone who's been placed isn't coming after all, or nil if they are (or might be).
function RP.Problem(e, name)
  local su = RP.SignUp(e.id, name)
  if not su then return "hasn't replied" end
  if su.status == "decline" then return "can't come" end
  if TLN.Events.OnStandby(e, name) then return "on standby" end
  return nil
end

-- Everyone still to place: coming, then maybe; in each, tanks, healers, then DPS, by name. Standby is left
-- out: take someone off standby first.
local ROLE_ORDER = { tank = 1, healer = 2, dps = 3 }
function RP.Pool(e, plan)
  local out = {}
  for _, su in ipairs(TLN.Events.SignUps(e.id)) do
    if su.status ~= "decline" and not TLN.Events.OnStandby(e, su.name) and not RP.WhereIs(plan, su.name) then
      out[#out + 1] = su
    end
  end
  table.sort(out, function(a, b)
    if a.status ~= b.status then return a.status == "accept" end
    if a.role ~= b.role then return ROLE_ORDER[a.role] < ROLE_ORDER[b.role] end
    return a.owner < b.owner
  end)
  return out
end

---------------------------------------------------------------------------
-- Changing a plan (in memory: RP.SaveDraft and RP.Publish share it)
---------------------------------------------------------------------------

-- Puts someone in a slot, from wherever they were. Anyone already there swaps into their old slot, or
-- goes back to be placed again. Returns true if anything changed.
function RP.Place(plan, name, raid, slot)
  local to = plan.raids[raid]
  if not TLN.Key(name) or not to or slot < 1 or slot > to.size then return false end
  local fromRaid, _, fromSlot = RP.WhereIs(plan, name)
  if fromRaid == raid and fromSlot == slot then return false end
  local there = to.people[slot]
  if fromRaid then plan.raids[fromRaid].people[fromSlot] = there end
  to.people[slot] = name
  return true
end

function RP.Unplace(plan, name)
  local raid, _, slot = RP.WhereIs(plan, name)
  if not raid then return false end
  plan.raids[raid].people[slot] = nil
  return true
end

-- Adds an empty raid. Its name is the first "Raid n" not in use. Returns its number, or nil if there are six.
function RP.AddRaid(plan, size)
  if #plan.raids >= RP.MOST_RAIDS then return nil end
  local used, n = {}, 1
  for _, r in ipairs(plan.raids) do used[r.name] = true end
  while used["Raid " .. n] do n = n + 1 end
  plan.raids[#plan.raids + 1] = { name = "Raid " .. n, size = IS_SIZE[size] and size or RP.SIZES[1], people = {} }
  return #plan.raids
end

-- Removes a raid: its people go back to be placed again. The last one can't be removed.
function RP.RemoveRaid(plan, raid)
  if #plan.raids < 2 or not plan.raids[raid] then return false end
  table.remove(plan.raids, raid)
  return true
end

-- Changes a raid's size. Anyone beyond a smaller raid's last slot moves to an empty one, or if there
-- aren't any goes back to be placed again.
function RP.SetSize(plan, raid, size)
  local r = plan.raids[raid]
  if not r or not IS_SIZE[size] or r.size == size then return false end
  for slot = size + 1, r.size do
    local name = r.people[slot]
    r.people[slot] = nil
    for free = 1, name and size or 0 do
      if not r.people[free] then r.people[free] = name break end
    end
  end
  r.size = size
  return true
end

---------------------------------------------------------------------------
-- Sharing it
---------------------------------------------------------------------------

local function Put(e, id, plan)
  return Store.Put(COL, id, { event = e.id, start = e.start, raids = PackRaids(plan.raids) })
end

local function Editable(eventId)
  local e = TLN.Events.Get(eventId)
  if not TLN.IAmRaidLeader() then return nil, "Only officers and raid leaders can change raid groups." end
  if not RP.CanEdit(e) then return nil, "That raid is over or cancelled, so its groups can't be changed." end
  return e
end

-- Shares the draft with other officers and raid leaders. Returns the record, or nil and why not.
function RP.SaveDraft(eventId, plan)
  local e, err = Editable(eventId)
  if not e then return nil, err end
  return Put(e, eventId .. DRAFT, plan)
end

-- Shows the plan to everyone, and clears the draft.
function RP.Publish(eventId, plan)
  local e, err = Editable(eventId)
  if not e then return nil, err end
  local placed = 0
  for _, r in ipairs(plan.raids) do placed = placed + RP.CountPlaced(r) end
  if placed == 0 then return nil, "Place someone in a raid first." end
  local rec = Put(e, eventId, plan)
  if rec then RP.Discard(eventId) end
  return rec
end

-- Throws the draft away, going back to what's published.
function RP.Discard(eventId)
  if not RP.DraftRecord(eventId) then return false end
  return Store.Delete(COL, eventId .. DRAFT) ~= nil
end

-- Hides published groups from members again, keeping them as the draft unless there's one already.
function RP.TakeDown(eventId)
  local e, err = Editable(eventId)
  if not e then return nil, err end
  local plan = RP.Published(eventId)
  if not plan then return nil, "There aren't any published groups to take down." end
  if not RP.DraftRecord(eventId) then Put(e, eventId .. DRAFT, plan) end
  return Store.Delete(COL, eventId)
end

-- Invites one published raid's people, leaving out anyone who can't come or is on standby. Returns how many.
function RP.Invite(eventId, raid)
  if not TLN.IAmRaidLeader() then TLN.Print("Only officers and raid leaders can send event invites.") return 0 end
  local e, plan = TLN.Events.Get(eventId), RP.Published(eventId)
  local r = e and plan and plan.raids[raid]
  if not r then TLN.Print("Publish the raid groups first, then invite.") return 0 end
  local names, left = {}, {}
  for slot = 1, r.size do
    local name = r.people[slot]
    local problem = name and RP.Problem(e, name)
    if problem then left[#left + 1] = name .. " (" .. problem .. ")"
    elseif name then names[#names + 1] = name end
  end
  if #left > 0 then TLN.Print("Not invited to " .. r.name .. ": " .. table.concat(left, ", ") .. ".") end
  return TLN.Events.InviteNames(names, "Everyone in " .. r.name .. " is already in your group.")
end

---------------------------------------------------------------------------
-- The buff check
---------------------------------------------------------------------------

local function ClassName(file)
  local names = LOCALIZED_CLASS_NAMES_MALE
  return names and names[file] or (file:sub(1, 1) .. file:sub(2):lower())
end

local function Join(list)
  if #list < 2 then return list[1] or "" end
  return table.concat(list, ", ", 1, #list - 1) .. " and " .. list[#list]
end

-- Who could fix a group that wants a buff it hasn't got, with one swap inside the raid, or nil. Either
-- someone who gives it can be spared from their group, or the only one who wants it can join them.
local function Swap(groups, g, buff)
  local function Gives(p) return p.file == buff.class end
  local function Wants(p) return p.role == buff.wants end
  local function Count(list, test)
    local n = 0
    for _, p in ipairs(list) do if test(p) then n = n + 1 end end
    return n
  end
  local here = groups[g]
  -- Room for one more: a place that's empty, or held by someone who could swap out without being missed.
  local roomHere = Count(here, Wants) < RP.GROUP
  for h, there in ipairs(groups) do
    if h ~= g then
      for _, p in ipairs(there) do
        if Gives(p) and roomHere then
          local othersWant = Count(there, Wants) - (Wants(p) and 1 or 0)
          if Count(there, Gives) > 1 or othersWant == 0 then return p.name, g end
        end
      end
      local roomThere = Count(there, function(p) return Gives(p) or Wants(p) end) < RP.GROUP
      if Count(there, Gives) > 0 and roomThere and Count(here, Wants) == 1 then
        for _, p in ipairs(here) do if Wants(p) then return p.name, h end end
      end
    end
  end
  return nil
end

-- What a raid has and hasn't got. Anyone who isn't coming after all doesn't count.
--   { coming = n, roles = { tank = n, healer = n, dps = n },
--     missing = { "No Mage: Arcane Intellect", ... },
--     unsure = { "Trueshot Aura: check Hargood Storm's spec", ... },   their profile doesn't say
--     swaps = { "Group 2 has a healer but no Mana Spring Totem: try moving Capel Thistle there", ... } }
function RP.Check(e, raid)
  local SP = TLN.Specs
  local out = { coming = 0, roles = { tank = 0, healer = 0, dps = 0 }, missing = {}, unsure = {}, swaps = {} }
  local groups, byClass = {}, {}
  for g = 1, raid.size / RP.GROUP do groups[g] = {} end
  for slot = 1, raid.size do
    local name = raid.people[slot]
    local g = groups[math.ceil(slot / RP.GROUP)]
    if name and not RP.Problem(e, name) then
      local role = RP.SignUp(e.id, name).role
      local _, file = SP.Class(name)
      local profile = TLN.Profiles.Get(name)
      local spec = SP.Find(file, profile and profile.spec, role)
      local p = { name = name, role = role, file = file, spec = spec and spec.name }
      g[#g + 1] = p
      out.coming, out.roles[role] = out.coming + 1, out.roles[role] + 1
      if file then
        byClass[file] = byClass[file] or {}
        table.insert(byClass[file], p)
      end
    end
  end
  if out.coming == 0 then return out end

  -- Whole-raid buffs, one line for everything a missing class or spec would bring.
  local lines, order = {}, {}
  for _, b in ipairs(RP.BUFFS) do
    if b.reach == "raid" then
      local have, unknown = false, nil
      for _, p in ipairs(byClass[b.class] or {}) do
        if not b.spec or p.spec == b.spec then have = true
        elseif not p.spec then unknown = unknown or p.name end
      end
      if not have and unknown then
        out.unsure[#out.unsure + 1] = b.name .. ": check " .. unknown .. "'s spec"
      elseif not have then
        local who = (byClass[b.class] and b.spec and (b.spec .. " ") or "") .. ClassName(b.class)
        if not lines[who] then lines[who] = {} order[#order + 1] = who end
        table.insert(lines[who], b.name)
      end
    end
  end
  for _, who in ipairs(order) do out.missing[#out.missing + 1] = "No " .. who .. ": " .. Join(lines[who]) end

  -- Group buffs, only where a swap would help.
  for _, b in ipairs(RP.BUFFS) do
    for g, list in ipairs(b.reach == "group" and groups or {}) do
      local wants, gives = false, false
      for _, p in ipairs(list) do
        wants, gives = wants or p.role == b.wants, gives or p.file == b.class
      end
      if wants and not gives then
        local who, to = Swap(groups, g, b)
        if who then
          out.swaps[#out.swaps + 1] = "Group " .. g .. " has a " .. b.wants .. " but no " .. b.name .. ": try moving "
            .. who .. " to group " .. to
        end
      end
    end
  end
  return out
end
