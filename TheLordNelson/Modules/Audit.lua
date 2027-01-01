-- The Lord Nelson – guild addon
-- Officer log: a local record of the changes this copy of the addon has seen (who added, changed or
-- removed what, and when). Kept only while you're an officer, never synced, and wiped if you lose
-- officer rank. Several changes made while you were offline arrive as one, so they show as one.

local ADDON, ns = ...
local TLN = ns.TLN
local Store = ns.Store

local AU = TLN.RegisterModule("Audit", {})

AU.MAX = 1000
AU.KEEP_DAYS = 90

local function Title(r) return r and r.title or "an event" end
local function EventTitle(id)
  local e = id and Store.All("events")[id]
  return e and e.title or "an event"
end

-- What each collection is called in the log, and how a record is described.
-- Collections not listed here (profiles, recipes, groups, poll votes, the guild bank's officer copy)
-- aren't logged: they're filled in by the game or change too often to be useful. For the guild bank
-- only showing a tab to members and hiding it again are logged (addOnly), not each new look at it; the
-- same for raid leaders.
AU.KINDS = {
  announcements = { "announcement", function(r) return r.title end },
  events = { "event", function(r) return Title(r) .. ", " .. ((r.start or 0) > 0 and (TLN.ServerDate("%a %d %b, %H:%M", r.start) .. " server time") or "unknown date") end },
  series = { "repeating event", function(r) return r.title end },
  signups = { "sign-up", function(r)
    local label = TLN.Events and TLN.Events.STATUS_LABEL[r.status] or r.status
    return r.name .. " for " .. EventTitle(r.event) .. (label and (" (" .. label .. ")") or "")
  end },
  -- Published raid groups only: drafts change with every move.
  raidplans = { "raid groups", function(r) return EventTitle(r.event) end,
    skip = function(id) return TLN.RaidPlans.IsDraft(id) end },
  loot = { "loot", function(r) return r.item .. " to " .. r.player end },
  wishlist = { "wishlist", function(r) return r.name end },
  polls = { "poll", function(r) return r.question end },
  recruits = { "applicant", function(r) return r.name end },
  onotes = { "officer note", function(r) return r.member end },
  votes = { "recruitment vote", function(r) return r.name .. " on " .. TLN.Pretty(r.recruit) end },
  blacklist = { "blacklist entry", function(r) return r.kind == "guild" and ("<" .. r.name .. ">") or r.name end },
  requests = { "crafting request", function(r) return r.item .. " for " .. r.name end },
  attunements = { "attunement", function(r) return r.name end },
  -- Officers' copies mirror the raid leader rank here, refreshing each record daily: only someone
  -- getting or losing the rank is logged (addOnly).
  raidleaders = { "raid leader", function(r) return r.name end, addOnly = true },
  bounties = { "bounty", function(r)
    if r.kind == "claim" then
      local b = TLN.Bounties and TLN.Bounties.Get(r.bounty)
      return "claim by " .. r.hunter .. (b and (" on " .. b.target) or "") .. " (" .. r.status .. ")"
    end
    return r.target .. ", " .. TLN.Bounties.RewardText(r) .. (r.status == "done" and (", collected by " .. r.hunter) or "")
  end },
  bank = { "guild bank tab shown to members", function(r) return r.name ~= "" and r.name or ("Tab " .. r.tab) end,
    addOnly = true, skip = function(id) return id == "gold" end },
}

AU.ACTION_LABEL = { added = "Added", changed = "Changed", removed = "Removed" }

function AU.Log()
  TLN_DB.audit = TLN_DB.audit or {}
  return TLN_DB.audit
end

-- Newest first; entries from the same second keep the order they arrived in.
local function Newest(a, b)
  if a.at ~= b.at then return a.at > b.at end
  return (a.n or 0) > (b.n or 0)
end

local function Trim(log, now)
  local cutoff = now - AU.KEEP_DAYS * 86400
  table.sort(log, Newest)
  for i = #log, 1, -1 do
    if i > AU.MAX or log[i].at < cutoff then table.remove(log, i) end
  end
end

function AU.Record(col, id, rec, previous)
  if not TLN_DB or not TLN.IAmOfficer() then return end
  local kind = AU.KINDS[col]
  if not kind or type(rec) ~= "table" then return end
  local now = GetServerTime()
  -- The first time the log starts, don't fill it with the old records catch-up brings in.
  TLN_DB.auditSince = TLN_DB.auditSince or now
  if (rec.updated or 0) < TLN_DB.auditSince then return end

  local action
  if rec.deleted then
    if not previous or previous.deleted then return end
    action = "removed"
  elseif not previous or previous.deleted then
    action = "added"
  else
    action = "changed"
  end
  if (kind.addOnly and action == "changed") or (kind.skip and kind.skip(id)) then return end
  local ok, label = pcall(kind[2], rec)
  label = ok and type(label) == "string" and label or id
  local log = AU.Log()
  TLN_DB.auditSeq = (TLN_DB.auditSeq or 0) + 1
  log[#log + 1] = {
    n = TLN_DB.auditSeq, at = rec.updated or now, who = TLN.Pretty(rec.updatedBy or "?"), col = col, id = id,
    action = action, label = TLN.Clean(label, 120),
  }
  if #log > AU.MAX + 50 then Trim(log, now) end
end

Store.OnRecorded(AU.Record)

-- "Changed event: Raid night, Fri 20:00"
function AU.Text(e)
  local kind = AU.KINDS[e.col]
  return AU.ACTION_LABEL[e.action] .. " " .. (kind and kind[1] or e.col) .. ": " .. e.label
end

-- Newest first; search matches who or what.
function AU.List(search)
  local log = AU.Log()
  table.sort(log, Newest)
  local s = search and strlower(TLN.Clean(search, 40)) or ""
  if s == "" then return log end
  local out = {}
  for _, e in ipairs(log) do
    if strlower(e.who):find(s, 1, true) or strlower(AU.Text(e)):find(s, 1, true) then out[#out + 1] = e end
  end
  return out
end

-- Forgets the log (when officer rank is lost). Returns true if there was anything.
function AU.Forget()
  local had = TLN_DB.audit and #TLN_DB.audit > 0
  TLN_DB.audit, TLN_DB.auditSince, TLN_DB.auditSeq = nil, nil, nil
  return had and true or false
end

function AU.OnLoad()
  if TLN_DB.audit then Trim(TLN_DB.audit, GetServerTime()) end
end
