-- The Lord Nelson – guild addon
-- Keystone board: each character's Mythic+ keystone, shared automatically, so guildies can see whose
-- keys are about and post a group for their own. Keys reset each week, and so does the board.

local ADDON, ns = ...
local TLN = ns.TLN
local Store = ns.Store

local KS = TLN.RegisterModule("Keystones", {})
local COL = "keystones"

local DAY = 86400

-- When the current week started (the last weekly reset).
function KS.LastReset(now)
  now = now or GetServerTime()
  local untilReset = C_DateAndTime and TLN.Safe(C_DateAndTime.GetSecondsUntilWeeklyReset)
  if type(untilReset) == "number" and untilReset > 0 and untilReset <= 7 * DAY then
    return now + untilReset - 7 * DAY
  end
  return now - 7 * DAY
end

---------------------------------------------------------------------------
-- Collection: one record per character, id = their name key
---------------------------------------------------------------------------

local function Sanitize(r)
  local owner = TLN.Key(r.owner)
  local map, level = math.floor(tonumber(r.map) or 0), math.floor(tonumber(r.level) or 0)
  if not owner or r.id ~= owner then return nil end
  if not r.deleted and (map <= 0 or level < 2) then return nil end
  return {
    id = r.id, owner = owner, name = TLN.Pretty(TLN.Clean(r.name, 48)), map = math.min(map, 100000),
    dungeon = TLN.Clean(r.dungeon, 40), level = math.min(level, 40),
    updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy, deleted = r.deleted,
  }
end

Store.Register(COL, { code = "ks", write = "owner", sanitize = Sanitize,
  -- last week's keys are gone
  expired = function(r, now) return (r.updated or 0) < KS.LastReset(now) end })

---------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------

-- This week's keys, highest first.
function KS.List()
  local since = KS.LastReset()
  local list = Store.List(COL, function(r) return (r.updated or 0) >= since end)
  table.sort(list, function(a, b)
    if a.level ~= b.level then return a.level > b.level end
    if a.dungeon ~= b.dungeon then return a.dungeon < b.dungeon end
    return a.owner < b.owner
  end)
  return list
end

function KS.Mine()
  local r = Store.Get(COL, TLN.MyKey() or "")
  return r and (r.updated or 0) >= KS.LastReset() and r or nil
end

function KS.Text(r) return "+" .. r.level .. " " .. r.dungeon end

-- The key in my bags, from the game: { map, level, dungeon }, or nil.
function KS.ReadMine()
  if not C_MythicPlus then return nil end
  local map = TLN.Safe(C_MythicPlus.GetOwnedKeystoneChallengeMapID)
  local level = TLN.Safe(C_MythicPlus.GetOwnedKeystoneLevel)
  if type(map) ~= "number" or map <= 0 or type(level) ~= "number" or level < 2 then return nil end
  local name = C_ChallengeMode and TLN.Safe(C_ChallengeMode.GetMapUIInfo, map)
  return { map = map, level = level, dungeon = type(name) == "string" and name ~= "" and name or ("Dungeon " .. map) }
end

---------------------------------------------------------------------------
-- Sharing my key: only when it changes, and taken down when I don't have one
---------------------------------------------------------------------------

function KS.Refresh()
  if not TLN_DB or not TLN.Active() or not C_MythicPlus then return end
  local me = TLN.MyKey()
  if not me then return end
  local key, cur = KS.ReadMine(), KS.Mine()
  if key then
    if cur and cur.map == key.map and cur.level == key.level then return end
    Store.Put(COL, me, { owner = me, name = TLN.Me(), map = key.map, level = key.level, dungeon = key.dungeon })
  elseif cur then
    Store.Delete(COL, me)
  end
end

local queued = false
local function Queue(seconds)
  if queued then return end
  queued = true
  C_Timer.After(seconds, function()
    queued = false
    KS.Refresh()
  end)
end

function KS.OnLogin() Queue(15) end
TLN.On("CHALLENGE_MODE_COMPLETED", function() Queue(5) end)
TLN.On("BAG_UPDATE_DELAYED", function() Queue(10) end)

-- Posts a group in the group finder for my key.
function KS.PostGroup()
  local mine = KS.Mine()
  if not mine then return nil, "You don't have a keystone this week." end
  return TLN.Groups.Post({ activity = KS.Text(mine), kind = "dungeon", minutes = 60 })
end

TLN.AddCommand({ "keys" }, "keys", "list this week's guild keystones", function()
  local list = KS.List()
  if #list == 0 then TLN.Print("No keys shared yet this week.") return end
  for _, r in ipairs(list) do TLN.Print(KS.Text(r) .. "  " .. r.name) end
end)
