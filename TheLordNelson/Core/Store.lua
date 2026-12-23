-- The Lord Nelson – guild addon
-- Store: shared records grouped into collections, with per-collection write rules.
--
-- TLN_DB.data[collection][id] = record
-- Every record carries: id, updated, updatedBy, createdBy, and deleted (tombstone).
--
-- A module registers each collection it owns:
--   Store.Register("announcements", {
--     code = "an",                 short name used on the wire
--     write = "officer",           "officer" | "owner" | "member" | function(rec, author, existing, relay)
--                                  (a function may return "later": refused for now, but held and tried
--                                  again when the roster updates; see Store.Hold)
--     channel = "GUILD",           or "OFFICER" (record is only sent to and accepted from officers)
--     sanitize = function(rec),    validate and clamp an incoming record; return nil to reject
--     apply = function(id, rec),   optional: fully custom handling of incoming records
--     wire = function(rec),        optional: trimmed copy to send
--     expired = function(rec, now) optional: true if the record should be dropped
--     wins = function(rec, existing) optional: true if an incoming record should replace the stored
--                                  one (default Store.Wins: newer wins)
--     onChange = function(id, rec, isNew, previous)  optional: called after an incoming record is stored
--     first = true,                optional: catch-up sends it before other collections, as their write
--                                  rules depend on it (raid leaders)
--   })

local ADDON, ns = ...
local TLN = ns.TLN

local Store = {}
ns.Store = Store
TLN.Store = Store

local defs, byCode = {}, {}
Store.defs = defs

function Store.Register(name, def)
  def.name = name
  def.write = def.write or "officer"
  def.channel = def.channel or "GUILD"
  defs[name] = def
  byCode[def.code] = def
  return def
end

function Store.Def(name) return defs[name] end

-- Listeners told about every change stored, local or incoming: fn(col, id, rec, previous).
-- previous is the record as it was (nil if new). Used by the officer log.
local recorders = {}
function Store.OnRecorded(fn) recorders[#recorders + 1] = fn end

local function Recorded(col, id, rec, previous)
  for _, fn in ipairs(recorders) do pcall(fn, col, id, rec, previous) end
end

local function Copy(r)
  if not r then return nil end
  local c = {}
  for k, v in pairs(r) do c[k] = v end
  return c
end
-- A shallow copy of a record, to change and Put: a refused Put then leaves the stored one as it was.
Store.Copy = Copy
function Store.DefByCode(code) return byCode[code] end

function Store.All(col)
  local data = TLN_DB.data
  data[col] = data[col] or {}
  return data[col]
end

function Store.Get(col, id)
  local r = id and Store.All(col)[id]
  if r and not r.deleted then return r end
end

-- Live (not deleted) records as an array.
function Store.List(col, filter)
  local out = {}
  for id, r in pairs(Store.All(col)) do
    if not r.deleted and (not filter or filter(r, id)) then out[#out + 1] = r end
  end
  return out
end

local counter = 0
-- A new record id: my key (a surname's space becomes "_", so ids are one word), the time and a counter.
function Store.NewId()
  counter = counter + 1
  local me = (TLN.MyKey() or "x"):gsub("%s", "_")
  return string.format("%s-%x-%x", me, GetServerTime(), counter + math.random(0, 4095) * 16)
end

-- How far ahead of the server clock a record's time may be. Server time is shared, so anything
-- further ahead was made up, and would otherwise win every merge and stop catch-up for its collection.
Store.FUTURE_SLACK = 300

-- Latest change time held for a collection (used for delta sync), never later than now.
function Store.Watermark(col)
  local w = 0
  for _, r in pairs(Store.All(col)) do
    if (r.updated or 0) > w then w = r.updated end
  end
  return math.min(w, GetServerTime() + Store.FUTURE_SLACK)
end

---------------------------------------------------------------------------
-- Permissions
---------------------------------------------------------------------------

-- relay: the record came whispered in a catch-up, not live from its author (see Store.Apply).
-- Returns true or false, and as a second value true if the write rule said "later".
function Store.CanWrite(col, author, rec, existing, relay)
  local def = defs[col]
  if not def or not author then return false end
  local w = def.write
  if type(w) == "function" then
    local ok = w(rec, author, existing, relay)
    if ok == "later" then return false, true end
    return ok and true or false
  end
  if w == "member" then return true end
  if w == "officer" then return TLN.IsOfficer(author) end
  if w == "owner" then
    local owner = existing and existing.owner or rec.owner
    if existing and rec.owner ~= existing.owner then return false end -- ownership can't move
    return TLN.Key(author) == TLN.Key(owner) or TLN.IsOfficer(author)
  end
  return false
end

---------------------------------------------------------------------------
-- Local changes
---------------------------------------------------------------------------

-- Saves a record made on this client and shares it. Returns the record, or nil if not allowed.
function Store.Put(col, id, rec)
  local def = defs[col]
  local all = Store.All(col)
  local existing = all[id]
  -- Until the roster's loaded, we may only know our first name, not the full name records go under.
  if not TLN.RosterLoaded() then return nil, "Still loading the guild roster. Try again in a moment." end
  rec.id = id -- before the check, so a write rule can see which record it is
  if not Store.CanWrite(col, TLN.Me(), rec, existing) then
    TLN.Print("You don't have permission to do that.")
    return nil
  end
  rec.createdBy = (existing and existing.createdBy) or rec.createdBy or TLN.Me()
  rec.updated = math.max(GetServerTime(), ((existing and existing.updated) or 0) + 1)
  rec.updatedBy = TLN.Me()
  if ns.Sync.TooBig and ns.Sync.TooBig(def, id, rec) then
    TLN.Print("That's too much to share with the guild in one go. Try making it shorter.")
    return nil
  end
  all[id] = rec
  Recorded(col, id, rec, existing)
  ns.Sync.Broadcast(def, id, rec)
  TLN.Changed()
  return rec
end

-- Marks a record deleted (kept as a tombstone so syncing doesn't bring it back).
function Store.Delete(col, id)
  local r = Store.All(col)[id]
  if not r then return nil end
  -- Work on a copy so a refused delete leaves the record as it was.
  local copy = {}
  for k, v in pairs(r) do copy[k] = v end
  copy.deleted = true
  return Store.Put(col, id, copy)
end

---------------------------------------------------------------------------
-- Incoming changes
---------------------------------------------------------------------------

-- A fixed text for a value, keys sorted, so two copies of the addon compare records the same way.
local function Canon(v)
  if type(v) ~= "table" then return type(v):sub(1, 1) .. tostring(v) end
  local keys = {}
  for k in pairs(v) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return Canon(a) < Canon(b) end)
  local out = {}
  for _, k in ipairs(keys) do out[#out + 1] = Canon(k) .. "=" .. Canon(v[k]) end
  return "{" .. table.concat(out, ",") .. "}"
end

-- True if an incoming record should replace the stored one. Newer wins. Two changes made in the
-- same second are settled the same way on every copy: the author whose name sorts first, then the
-- record whose text sorts first. Otherwise each copy would keep its own and never agree.
local function Wins(rec, existing)
  if not existing then return true end
  local a, b = rec.updated, existing.updated or 0
  if a ~= b then return a > b end
  local ra, rb = TLN.Key(rec.updatedBy) or "", TLN.Key(existing.updatedBy) or ""
  if ra ~= rb then return ra < rb end
  local ca, cb = Canon(rec), Canon(existing)
  return ca ~= cb and ca < cb
end
Store.Wins = Wins

-- Returns true if anything changed.
-- relay: true for a record whispered in a catch-up, which a write rule may treat differently.
function Store.Apply(col, id, rec, relay)
  local def = defs[col]
  if not def or type(id) ~= "string" or id == "" or #id > 80 or type(rec) ~= "table" then return false end
  if def.channel == "OFFICER" and not TLN.IAmOfficer() then return false end

  rec.updated = tonumber(rec.updated) or 0
  -- NaN, infinities and times date() can't handle would get past the write rules' time checks.
  if not TLN.Time(rec.updated) or rec.updated > GetServerTime() + Store.FUTURE_SLACK then return false end
  rec.updatedBy = TLN.Clean(rec.updatedBy, 48)
  rec.createdBy = TLN.Clean(rec.createdBy, 48)
  rec.deleted = rec.deleted == true or nil
  rec.id = id
  if def.sanitize then rec = def.sanitize(rec) end
  if not rec then return false end
  if def.expired and def.expired(rec, GetServerTime()) then return false end

  if def.apply then
    -- Custom merges change the stored record in place, so keep a copy of how it was.
    local before = Copy(Store.All(col)[id])
    local changed = def.apply(id, rec)
    if changed then Recorded(col, id, Store.All(col)[id], before) end
    return changed
  end

  local all = Store.All(col)
  local existing = all[id]
  if not (def.wins or Wins)(rec, existing) then return false end
  local ok, later = Store.CanWrite(col, rec.updatedBy, rec, existing, relay)
  if not ok then
    if later then Store.Hold(col, id, rec, relay) end
    return false
  end
  all[id] = rec
  Recorded(col, id, rec, existing)
  if def.onChange then def.onChange(id, rec, existing == nil, existing) end
  TLN.Changed()
  return true
end

-- Records a write rule refused "later": the author may be allowed once our roster catches up, such as
-- a member just promoted to raid leader whose first event arrives before our roster shows the new rank.
-- A refused record isn't kept, and catch-up only goes back a day before the newest record held, so it
-- might never be asked for again. Held here for HOLD_SECONDS and tried again when the roster updates;
-- a fresh roster is asked for, and asked for again while anything's still held (TLN.RequestRoster
-- paces it to every 30 seconds). At most HOLD_PER_AUTHOR from one author (enough for a repeating event's
-- dates) and HOLD_MAX in all: when full, the oldest goes, so junk can't keep a real one out for long.
local held, heldCount, holdingSince, heldTicker = {}, 0, nil, nil
Store.HOLD_SECONDS, Store.HOLD_MAX, Store.HOLD_PER_AUTHOR = 600, 100, 20

local function DropOldestHeld(author)
  local oldest, ok
  for k, h in pairs(held) do
    if (not author or h.author == author) and (not oldest or h.at < held[oldest].at) then oldest = k end
  end
  if oldest then held[oldest], heldCount, ok = nil, heldCount - 1, true end
  return ok
end

function Store.Hold(col, id, rec, relay)
  local author = TLN.Key(rec.updatedBy)
  if not author then return end
  local k = col .. "\0" .. id
  local h = held[k]
  if h and (h.rec.updated or 0) > (rec.updated or 0) then return end
  if not h then
    local mine = 0
    for _, x in pairs(held) do if x.author == author then mine = mine + 1 end end
    if mine >= Store.HOLD_PER_AUTHOR then DropOldestHeld(author) end
    if heldCount >= Store.HOLD_MAX then DropOldestHeld() end
    heldCount = heldCount + 1
  end
  held[k] = { col = col, id = id, rec = Copy(rec), relay = relay, author = author,
    at = h and h.at or holdingSince or GetTime() }
  -- A request can go unanswered, so keep asking while anything's held (Store.HeldTick).
  if not heldTicker then heldTicker = C_Timer.NewTicker(30, function() Store.HeldTick() end) end
  -- Ask for a fresh roster (RetryHeld asks again for records it holds again).
  if not holdingSince then TLN.RequestRoster() end
end

function Store.HeldCount() return heldCount end

-- Every 30 seconds while anything's held: drops what's waited too long, and asks for the roster again.
function Store.HeldTick()
  local now = GetTime()
  for k, h in pairs(held) do
    if now - h.at > Store.HOLD_SECONDS then held[k], heldCount = nil, heldCount - 1 end
  end
  if heldCount == 0 or not TLN.Active() then
    if heldTicker then heldTicker:Cancel() heldTicker = nil end
    return
  end
  TLN.RequestRoster()
end

function Store.RetryHeld()
  -- Not while the roster's empty (a loading screen can empty it for a moment): everyone would look like
  -- a stranger, and what's held would be refused for good.
  if heldCount == 0 or not TLN.Active() or not IsInGuild() or not TLN.RosterLoaded() then return end
  local list, now = held, GetTime()
  held, heldCount = {}, 0
  for _, h in pairs(list) do
    if now - h.at <= Store.HOLD_SECONDS then
      holdingSince = h.at -- held again: it keeps its first time, so it still expires
      Store.Apply(h.col, h.id, h.rec, h.relay)
      holdingSince = nil
    end
  end
  -- Still waiting: the game doesn't send rank changes unless asked, so ask again (RequestRoster paces it).
  if heldCount > 0 then TLN.RequestRoster() end
end

---------------------------------------------------------------------------
-- Housekeeping
---------------------------------------------------------------------------

function Store.Prune()
  local now = GetServerTime()
  for col, def in pairs(defs) do
    if def.expired then
      local all = Store.All(col)
      for id, r in pairs(all) do
        if def.expired(r, now) then all[id] = nil end
      end
    end
  end
end

-- Records filed under a bare first name ("collingwud"), from before names were keyed by the full name,
-- are refused now: the first name finds the member's full name ("collingwud ashford"). Copies kept from
-- before that would show a member twice, so once the roster has loaded, each such record is checked
-- as if it had just arrived. One that would be refused is dropped from this copy of the data only
-- (nothing is sent); one that's still good is filed under the full name. Returns how many changed.
local NAME_FIELDS = { "owner", "crafter" }

local function StaleName(r)
  for _, f in ipairs(NAME_FIELDS) do
    local v = r[f]
    if type(v) == "string" and v ~= "" and not v:find(" ", 1, true) and TLN.Key(v) ~= v then return true end
  end
  return false
end

function Store.TidyFirstNames()
  local changed = 0
  for col, def in pairs(defs) do
    local all = Store.All(col)
    for id, r in pairs(all) do
      if type(r) == "table" and StaleName(r) then
        local ok, clean = pcall(def.sanitize or Copy, Copy(r))
        if not ok or not clean then
          all[id] = nil
        else
          for _, f in ipairs(NAME_FIELDS) do
            if type(r[f]) == "string" and type(clean[f]) == "string" then r[f] = clean[f] end
          end
        end
        changed = changed + 1
      end
    end
  end
  if changed > 0 then TLN.Changed() end
  return changed
end

-- Once a session, when the roster first loads (it's what turns first names into full names). This
-- event arrives even while the addon's dormant, when the roster is another guild's, so check first.
local tidied = false
TLN.On("GUILD_ROSTER_UPDATE", function()
  Store.RetryHeld()
  if tidied or not TLN.Active() or not TLN.RosterLoaded() then return end
  tidied = true
  Store.TidyFirstNames()
end)

function Store.Init()
  -- The early, unpublished blacklist-only build kept the blacklist in TLN_DB.entries.
  if TLN_DB.entries then
    local bl = Store.All("blacklist")
    for k, e in pairs(TLN_DB.entries) do
      e.id = k
      e.createdBy = e.createdBy or e.addedBy
      bl[k] = e
    end
    TLN_DB.entries = nil
  end
  -- Records from before future times were refused: bring any far-future time back to now, so the
  -- record can be changed again and catch-up asks for its collection properly.
  local limit = GetServerTime() + Store.FUTURE_SLACK
  for col in pairs(defs) do
    for _, r in pairs(Store.All(col)) do
      if type(r) == "table" and (tonumber(r.updated) or 0) > limit then r.updated = GetServerTime() end
    end
  end
  Store.Prune()
end
