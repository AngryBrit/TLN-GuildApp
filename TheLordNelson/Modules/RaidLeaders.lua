-- The Lord Nelson – guild addon
-- Raid leaders: the guild rank that organises raids (TLN.RAID_LEADER_RANK in Core/Init.lua, the third
-- rank down). Besides everything a member does, they create, change, cancel and remove events (one-off
-- and repeating), put people on standby, invite sign-ups and take attendance. Nothing else: loot
-- (recorded automatically), recruitment, officer notes, the blacklist's officer side and the rest stay
-- with officers. Officers can do all of it too, so the raid leader check (TLN.IsRaidLeader) counts
-- officers as well. Promoting or demoting someone in the game is all it takes: each copy goes by the
-- rank in its own roster.
--
-- The raidleaders collection mirrors the rank, for two reasons:
-- * In 2.23.0 officers named raid leaders by hand in it, and copies on that version still go by it. So
--   officers' copies keep it in step with the rank (RL.Mirror): a record for everyone at the rank, and a
--   tombstone for anyone who isn't, including anyone a 2.23.0 officer names by hand.
-- * A tombstone says until when they had the rank (till), so what they did as a raid leader still
--   reaches players catching up after they've stepped down (see TLN.IsRaidLeader).
-- On this version the records never let anyone in on their own: the rank decides.

local ADDON, ns = ...
local TLN = ns.TLN
local Store = ns.Store

local RL = TLN.RegisterModule("RaidLeaders", {})
local COL = "raidleaders"
RL.COL = COL

-- The version raid leaders became a rank. Older copies refuse some of those raid leaders' events.
RL.VERSION = "2.24.0"
-- Nothing a raid leader wrote is older than raid leaders: 21 December 2026, 00:00 GMT, a little before
-- 2.23.0's release. A copy that refused their records before it updated asks for everything since then again.
RL.RELEASED = 1797811200
-- The collections raid leaders write (events and repeating events), and so the ones asked for again.
RL.CODES = { "ev", "es" }
-- How long an officer's copy waits after a roster update before bringing the collection in step with
-- the rank, so a catch-up has time to bring other officers' records first.
RL.MIRROR_DELAY = 30
-- A relayed record written this long after someone was last known to have the rank still counts: rosters
-- are only read now and then.
RL.SEEN_SLACK = 86400
-- How long this copy remembers seeing someone at the rank (events last 120 days after they're over).
RL.SEEN_KEEP = 150 * 86400

local function Sanitize(r)
  local k = TLN.Key(r.name)
  if not k or k ~= r.id then return nil end
  local till = tonumber(r.till)
  return {
    id = r.id, name = TLN.Pretty(TLN.Clean(r.name, 48)), till = till and math.max(0, math.floor(till)) or nil,
    updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy, deleted = r.deleted,
  }
end

local lastRoster = 0 -- server time of our last roster update
local mirrorPending = false
local function ScheduleMirror()
  if mirrorPending then return end
  mirrorPending = true
  C_Timer.After(RL.MIRROR_DELAY, function() RL.Mirror() end)
end

-- Another officer's change: an officer's copy checks it against a fresh roster (RL.Mirror runs after it).
local function OnChange()
  if TLN.Active() and TLN.IAmOfficer() then TLN.RequestRoster() end
end

Store.Register(COL, { code = "rl", write = "officer", sanitize = Sanitize, first = true, onChange = OnChange })

-- When this copy last saw them at the raid leader rank, from its own roster or an officer's tombstone.
function RL.LastSeen(name)
  local k = TLN.Key(name)
  if not k then return nil end
  local seen = TLN_DB.raidLeaderSeen and TLN_DB.raidLeaderSeen[k]
  local r = Store.All(COL)[k]
  if type(r) == "table" then
    -- A live record: an officer saw them at the rank (or named them, on 2.23.0) when it was written. A
    -- tombstone: until when they had the rank (a 2.23.0 tombstone has no till: it was made when they stopped).
    local t = r.deleted and (r.till or r.updated) or r.updated
    seen = math.max(seen or 0, tonumber(t) or 0)
  end
  return seen
end

-- True if name runs raids: an officer, or a member at the raid leader rank in our roster.
-- wroteAt: for a record relayed in a catch-up, when it was written. Someone who had the rank then still
-- counts, so what they did before they stepped down still reaches players catching up. Live changes and
-- my own leave it out: those need a raid leader now.
function TLN.IsRaidLeader(name, wroteAt)
  if TLN.IsOfficer(name) or TLN.HasRaidLeaderRank(name) then return true end
  if wroteAt == nil or not TLN.IsGuildMember(name) then return false end
  local seen = RL.LastSeen(name)
  return seen ~= nil and seen > 0 and (tonumber(wroteAt) or math.huge) <= seen + RL.SEEN_SLACK
end

function TLN.IAmRaidLeader()
  return TLN.IsRaidLeader(TLN.Me())
end

-- A write rule for collections officers and raid leaders share: rec is relayed when it came in a
-- catch-up (see Store.CanWrite). A live change from a guild member who isn't a raid leader may come
-- from someone just promoted, before our roster shows it, so it's held and tried again ("later").
function RL.CanWrite(rec, author, _, relay)
  if TLN.IsRaidLeader(author, relay and rec.updated or nil) then return true end
  return (not relay and TLN.IsGuildMember(author)) and "later" or false
end

-- The raid leaders in the guild (officers aren't listed: they count anyway), by name.
function RL.List()
  local out = {}
  for _, m in ipairs(TLN.rosterList) do
    if TLN.HasRaidLeaderRank(m.key) and not TLN.IsOfficer(m.key) then out[#out + 1] = m end
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

-- Officers' copies: brings the collection in step with the rank (and the rank alone, not anyone's
-- /tln officerrank, so officers agree). A record another officer changed after our last roster update
-- is left alone: their roster may be newer than ours. Returns how many records it changed.
function RL.Mirror()
  mirrorPending = false
  if not TLN.Active() or not TLN.RosterLoaded() or not TLN.IAmOfficer() then return 0 end
  local me = TLN.Key(TLN.Me())
  local function newer(r) return r and (tonumber(r.updated) or 0) > lastRoster and TLN.Key(r.updatedBy) ~= me end
  local all, n = Store.All(COL), 0
  -- Officers don't need a record (they count anyway, on every version), but whether someone is an
  -- officer depends on each player's /tln officerrank. So a record is added only for those who aren't
  -- officers here, and removed only from those without the rank: officers with different settings
  -- can't undo each other.
  for _, m in ipairs(TLN.rosterList) do
    local r = all[m.key]
    if TLN.HasRaidLeaderRank(m.key) and not TLN.IsOfficer(m.key) and (not r or r.deleted) and not newer(r)
      and Store.Put(COL, m.key, { name = m.name }) then
      n = n + 1
    end
  end
  local stale = {}
  for k, r in pairs(all) do
    if type(r) == "table" and not r.deleted and not TLN.HasRaidLeaderRank(k) and not newer(r) then
      stale[#stale + 1] = k
    end
  end
  for _, k in ipairs(stale) do
    local seen = TLN_DB.raidLeaderSeen and TLN_DB.raidLeaderSeen[k]
    if Store.Put(COL, k, { name = all[k].name, deleted = true, till = seen or 0 }) then n = n + 1 end
  end
  return n
end

-- Every copy notes who it sees at the rank, and when; officers' copies then mirror it.
TLN.On("GUILD_ROSTER_UPDATE", function()
  if not TLN.Active() or not TLN.RosterLoaded() then return end
  local now = GetServerTime()
  lastRoster = now
  TLN_DB.raidLeaderSeen = TLN_DB.raidLeaderSeen or {}
  local seen = TLN_DB.raidLeaderSeen
  for _, m in ipairs(TLN.rosterList) do
    if TLN.HasRaidLeaderRank(m.key) then seen[m.key] = now end
  end
  for k, t in pairs(seen) do
    if type(t) ~= "number" or now - t > RL.SEEN_KEEP then seen[k] = nil end
  end
  if TLN.IAmOfficer() then ScheduleMirror() end
end)

-- Updating from a version without rank raid leaders: it refused some of their events, and catch-up only
-- goes back a day before the newest record we hold, so ask for those collections again from when raid
-- leaders came in. Once per account; Sync keeps asking until someone with rank raid leaders answers.
-- The 2.23.0 rewind (raidLeadersRewound) doesn't count: that version refused some of them too.
function RL.OnLoad()
  TLN_DB.raidLeadersRewound = nil
  if TLN_DB.raidLeaderRankRewound then return end
  TLN_DB.raidLeaderRankRewound = true
  ns.Sync.Rewind(RL.CODES, RL.RELEASED, RL.VERSION)
end

TLN.AddCommand({ "raidleaders", "raidleader" }, "raidleaders",
  "list the raid leaders (the guild's raid leader rank), who can create and run events", function()
  local names = {}
  for _, m in ipairs(RL.List()) do names[#names + 1] = m.name end
  TLN.Print(#names > 0 and ("Raid leaders: " .. table.concat(names, ", ") .. ". Officers can run raids too.")
    or "No one has the raid leader rank yet, so only officers create events.")
end)
