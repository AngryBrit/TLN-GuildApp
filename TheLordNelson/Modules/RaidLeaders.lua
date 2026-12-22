-- The Lord Nelson – guild addon
-- Raid leaders: members the officers trust to organise raids. Besides everything a member does, they
-- create, change, cancel and remove events (one-off and repeating), put people on standby, invite
-- sign-ups and take attendance. Nothing else: loot (recorded automatically), recruitment, officer notes,
-- the blacklist's officer side and the rest stay with officers. Officers can do all of it too, so the
-- raid leader check (TLN.IsRaidLeader) counts officers as well.
--
-- Officers name them. One record per raid leader (id = their name key), shared with the whole guild so
-- every copy of the addon agrees who they are, whatever its /tln officerrank. Removing one leaves a
-- tombstone, which says when they stopped. Catch-up sends this collection before any other (first), so
-- a raid leader's events never arrive ahead of the record that lets them in.

local ADDON, ns = ...
local TLN = ns.TLN
local Store = ns.Store

local RL = TLN.RegisterModule("RaidLeaders", {})
local COL = "raidleaders"
RL.COL = COL

-- The version raid leaders came in. Older copies refuse raid leaders' events.
RL.VERSION = "2.23.0"
-- Nothing a raid leader wrote is older than that version: 21 December 2026, 00:00 GMT, a little before
-- its release. A copy that refused their records before it updated asks for everything since then again.
RL.RELEASED = 1797811200
-- The collections raid leaders write (events and repeating events), and so the ones asked for again.
RL.CODES = { "ev", "es" }

local function Sanitize(r)
  local k = TLN.Key(r.name)
  if not k or k ~= r.id then return nil end
  return {
    id = r.id, name = TLN.Pretty(TLN.Clean(r.name, 48)),
    updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy, deleted = r.deleted,
  }
end

Store.Register(COL, { code = "rl", write = "officer", sanitize = Sanitize, first = true })

-- True if name runs raids: an officer, or a guild member an officer has made a raid leader.
-- wroteAt: for a record relayed in a catch-up, when it was written. Someone who was a raid leader then
-- still counts, so what they did before they stepped down still reaches players catching up. Live
-- changes and my own leave it out: those need a raid leader now.
function TLN.IsRaidLeader(name, wroteAt)
  if TLN.IsOfficer(name) then return true end
  local k = TLN.Key(name)
  if not k or not TLN.IsGuildMember(k) then return false end
  local r = Store.All(COL)[k]
  if type(r) ~= "table" then return false end
  if not r.deleted then return true end
  return wroteAt ~= nil and (tonumber(wroteAt) or 0) < (tonumber(r.updated) or 0)
end

function TLN.IAmRaidLeader()
  return TLN.IsRaidLeader(TLN.Me())
end

-- A write rule for collections officers and raid leaders share: rec is relayed when it came in a
-- catch-up (see Store.CanWrite).
function RL.CanWrite(rec, author, _, relay)
  return TLN.IsRaidLeader(author, relay and rec.updated or nil)
end

-- True if an officer has named this member a raid leader (officers aren't named: they count anyway).
function RL.IsNamed(name)
  local k = TLN.Key(name)
  return k ~= nil and Store.Get(COL, k) ~= nil and TLN.IsGuildMember(k)
end

-- The named raid leaders still in the guild, by name.
function RL.List()
  local out = Store.List(COL, function(r) return TLN.IsGuildMember(r.id) end)
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

-- Officers: makes a member a raid leader (on) or stops them being one. Returns the record, or nil and a
-- message to show.
function RL.Set(name, on)
  if not TLN.IAmOfficer() then return nil, "Only officers can choose raid leaders." end
  local k = TLN.Key(name)
  local m = k and TLN.RosterEntry(k)
  if not m then return nil, "There's no one called " .. TLN.Pretty(TLN.Clean(name, 48)) .. " in the guild." end
  local existing = Store.Get(COL, k)
  if on then
    if existing then return existing end
    if TLN.IsOfficer(k) then return nil, m.name .. " is an officer, so they can run raids already." end
    return Store.Put(COL, k, { name = m.name })
  end
  if not existing then return nil, m.name .. " isn't a raid leader." end
  return Store.Delete(COL, k)
end

-- Updating from a version without raid leaders: it refused their events, and catch-up only
-- goes back a day before the newest record we hold, so ask for those collections again from when raid
-- leaders came in. Once per account; Sync keeps asking until someone with raid leaders answers.
function RL.OnLoad()
  if TLN_DB.raidLeadersRewound then return end
  TLN_DB.raidLeadersRewound = true
  ns.Sync.Rewind(RL.CODES, RL.RELEASED, RL.VERSION)
end

TLN.AddCommand({ "raidleader", "raidleaders" }, "raidleader [add|remove <name>]",
  "list the raid leaders, or (officers) make someone one or stop them being one", function(rest)
  local action, name = (rest or ""):match("^%s*(%S*)%s*(.-)%s*$")
  action = strlower(action or "")
  if action == "add" or action == "remove" then
    if name == "" then TLN.Print("Usage: /tln raidleader " .. action .. " <name>") return end
    local r, err = RL.Set(name, action == "add")
    if not r then TLN.Print(err or "You don't have permission to do that.") return end
    TLN.Print(action == "add" and (r.name .. " is a raid leader now: they can create and run events.")
      or (TLN.Pretty(name) .. " isn't a raid leader any more."))
    return
  end
  local names = {}
  for _, r in ipairs(RL.List()) do names[#names + 1] = r.name end
  TLN.Print(#names > 0 and ("Raid leaders: " .. table.concat(names, ", ") .. ". Officers can run raids too.")
    or "No raid leaders yet, so only officers create events. Officers can add one with /tln raidleader add <name>.")
end)
