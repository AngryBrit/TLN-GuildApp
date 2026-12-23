-- The Lord Nelson – guild addon
-- Bounties: officers put a reward on a blacklisted player. A member who kills them claims it,
-- saying where and when, and an officer confirms the claim. Every bounty scores points on the
-- bounty hunters' board; one with gold is paid by the officer by hand (mail or trade), who then
-- marks it paid.
--
-- One collection holds two kinds of record:
--   bounty  written by officers: target, gold, points, note, at, ends, status ("open" or "done"),
--           hunter and doneAt once collected, confirmedBy, paid
--   claim   written by the hunter, whose status officers set: bounty (its id), hunter, note, at,
--           status ("pending", "confirmed" or "rejected")
-- Claims are records of their own, so a hunter never edits an officer's bounty.

local ADDON, ns = ...
local TLN = ns.TLN
local Store = ns.Store

local BT = TLN.RegisterModule("Bounties", {})
local COL = "bounties"

BT.POINTS = { 1, 2, 3, 5, 10 }
BT.POINTS_LABEL = {}
for _, p in ipairs(BT.POINTS) do BT.POINTS_LABEL[p] = p == 1 and "1 point" or (p .. " points") end
BT.DEFAULT_POINTS = { watch = 1, avoid = 2, kos = 3 } -- by the blacklist entry's severity
BT.DAYS = { 1, 3, 7, 14, 30 }
BT.DAYS_LABEL = { [1] = "1 day", [3] = "3 days", [7] = "1 week", [14] = "2 weeks", [30] = "1 month" }
BT.MAX_GOLD = 100000
BT.GRACE_DAYS = 7  -- an ended bounty is kept this long, so claims made in time can still be settled
local KEEP_DAYS = 365
local CLAIM_STATUS = { pending = true, confirmed = true, rejected = true }

---------------------------------------------------------------------------
-- Text
---------------------------------------------------------------------------

-- "1,500g", or "" for none.
function BT.GoldText(g)
  g = math.floor(tonumber(g) or 0)
  if g <= 0 then return "" end
  local s = tostring(g):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
  return s .. "g"
end

-- "1,500g and 3 points", or "3 points".
function BT.RewardText(b)
  local gold, points = BT.GoldText(b.gold), BT.POINTS_LABEL[b.points] or ((b.points or 0) .. " points")
  return gold ~= "" and (gold .. " and " .. points) or points
end

---------------------------------------------------------------------------
-- Collection
---------------------------------------------------------------------------

local function Sanitize(r)
  local rec = { id = r.id, updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy, deleted = r.deleted }
  if r.kind == "claim" then
    local hunter, bounty = TLN.Pretty(TLN.Clean(r.hunter, 48)), TLN.Clean(r.bounty, 80)
    if not TLN.Key(hunter) or bounty == "" or not CLAIM_STATUS[r.status] then return nil end
    rec.kind, rec.bounty, rec.hunter, rec.status = "claim", bounty, hunter, r.status
    rec.note, rec.at = TLN.Clean(r.note, 150), math.floor(TLN.Time(r.at) or 0)
    return rec
  end
  if r.kind ~= "bounty" or (r.status ~= "open" and r.status ~= "done") then return nil end
  local target = TLN.Pretty(TLN.Clean(r.target, 48))
  if not TLN.Key(target) then return nil end
  rec.kind, rec.target, rec.status = "bounty", target, r.status
  rec.gold = math.max(0, math.min(BT.MAX_GOLD, math.floor(tonumber(r.gold) or 0)))
  rec.points = math.max(1, math.min(100, math.floor(tonumber(r.points) or 1)))
  rec.note = TLN.Clean(r.note, 150)
  rec.at, rec.ends = math.floor(TLN.Time(r.at) or 0), math.floor(TLN.Time(r.ends) or 0)
  if r.status == "done" then
    rec.hunter = TLN.Pretty(TLN.Clean(r.hunter, 48))
    if not TLN.Key(rec.hunter) then return nil end
    rec.doneAt = math.floor(TLN.Time(r.doneAt) or 0)
    rec.confirmedBy = TLN.Clean(r.confirmedBy, 48)
    rec.paid = r.paid == true or nil
  end
  return rec
end

-- Officers write anything. A member writes only their own claim, and only while it's pending:
-- once an officer has confirmed or rejected it, it's theirs.
local function CanWrite(rec, author, existing)
  if TLN.IsOfficer(author) then return true end
  if rec.kind ~= "claim" or TLN.Key(author) ~= TLN.Key(rec.hunter) then return false end
  if existing then
    if existing.kind ~= "claim" or existing.status ~= "pending" or existing.bounty ~= rec.bounty
      or TLN.Key(existing.hunter) ~= TLN.Key(rec.hunter) then return false end
  end
  return rec.status == "pending"
end

local function Expired(r, now)
  if r.kind == "bounty" and r.status == "open" and not r.deleted then
    return (r.ends or 0) + BT.GRACE_DAYS * 86400 < now
  end
  return (r.doneAt and r.doneAt > 0 and r.doneAt or r.at or 0) < now - KEEP_DAYS * 86400
end

-- Tells the people it matters to about a change that came in from someone else.
local function OnChange(id, rec, isNew, previous)
  if rec.deleted then return end
  local me = TLN.MyKey()
  if rec.kind == "bounty" then
    if isNew and rec.status == "open" and TLN.IsNews(rec) then
      TLN.Print((rec.createdBy or "An officer") .. " has put a bounty of " .. BT.RewardText(rec) .. " on "
        .. TLN.TECH .. rec.target .. "|r. Type " .. TLN.TECH .. "/tln bounties|r to see it.")
    elseif rec.status == "done" and (not previous or previous.status ~= "done") then
      if TLN.Key(rec.hunter) == me then
        local gold = BT.GoldText(rec.gold)
        TLN.Print("Your bounty on " .. rec.target .. " is confirmed: " .. (BT.POINTS_LABEL[rec.points] or rec.points)
          .. (gold ~= "" and (", and " .. gold .. " to come from " .. (rec.confirmedBy or "an officer")) or "") .. ".")
        TLN.PlayAlertSound("reminder")
      else
        TLN.Print(rec.hunter .. " collected the bounty on " .. rec.target .. ".")
      end
    elseif rec.paid and previous and not previous.paid and TLN.Key(rec.hunter) == me then
      TLN.Print((rec.updatedBy or "An officer") .. " has paid your " .. BT.GoldText(rec.gold) .. " bounty on " .. rec.target .. ".")
    end
  elseif rec.kind == "claim" then
    local b = Store.Get(COL, rec.bounty)
    local target = b and b.target or "a blacklisted player"
    if isNew and rec.status == "pending" and TLN.IAmOfficer() and TLN.IsNews(rec) then
      TLN.Print(rec.hunter .. " claims the bounty on " .. target .. ". Type " .. TLN.TECH .. "/tln bounties|r to check it.")
    elseif rec.status == "rejected" and previous and previous.status == "pending" and TLN.Key(rec.hunter) == me then
      TLN.Print("Your claim on the bounty for " .. target .. " wasn't accepted. Ask " .. (rec.updatedBy or "an officer") .. " why.")
    end
  end
end

Store.Register(COL, { code = "bt", write = CanWrite, sanitize = Sanitize, expired = Expired, onChange = OnChange })

---------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------

function BT.Get(id)
  local r = Store.Get(COL, id)
  return r and r.kind == "bounty" and r or nil
end

function BT.GetClaim(id)
  local r = Store.Get(COL, id)
  return r and r.kind == "claim" and r or nil
end

-- Open and not yet ended: it can be claimed.
function BT.IsOpen(b)
  return b ~= nil and b.status == "open" and not b.deleted and (b.ends or 0) > GetServerTime()
end

-- Every bounty, newest first. filter: "open" (still to collect, ended ones included), "done" or nil for all.
function BT.List(filter)
  local list = {}
  for _, r in pairs(Store.All(COL)) do
    if r.kind == "bounty" and not r.deleted and (not filter or r.status == filter) then list[#list + 1] = r end
  end
  table.sort(list, function(a, b)
    if (a.at or 0) ~= (b.at or 0) then return (a.at or 0) > (b.at or 0) end
    return a.id < b.id
  end)
  return list
end

-- The bounty out on a player that can still be claimed, if any.
function BT.ForTarget(name)
  local k = TLN.Key(name)
  if not k then return nil end
  for _, b in pairs(Store.All(COL)) do
    if b.kind == "bounty" and BT.IsOpen(b) and TLN.Key(b.target) == k then return b end
  end
end

-- A bounty's claims, oldest first.
function BT.Claims(id)
  local list = {}
  for _, c in pairs(Store.All(COL)) do
    if c.kind == "claim" and not c.deleted and c.bounty == id then list[#list + 1] = c end
  end
  table.sort(list, function(a, b)
    if (a.at or 0) ~= (b.at or 0) then return (a.at or 0) < (b.at or 0) end
    return a.id < b.id
  end)
  return list
end

function BT.PendingCount(id)
  local n = 0
  for _, c in ipairs(BT.Claims(id)) do if c.status == "pending" then n = n + 1 end end
  return n
end

-- My claim on a bounty that's still waiting for an officer.
function BT.MyClaim(id)
  local me = TLN.MyKey()
  for _, c in ipairs(BT.Claims(id)) do
    if c.status == "pending" and TLN.Key(c.hunter) == me then return c end
  end
end

-- Claims waiting for an officer, on bounties not yet collected (the officers' badge).
function BT.Waiting()
  local n = 0
  for _, b in ipairs(BT.List("open")) do n = n + BT.PendingCount(b.id) end
  return n
end

-- Where a bounty's got to: "Open, 3 days left", "Ended", "Collected by X", "Collected by X, paid".
function BT.StatusText(b)
  if b.status == "done" then
    local paid = (b.gold or 0) > 0 and (b.paid and ", paid" or ", not paid yet") or ""
    return "Collected by " .. (b.hunter or "?") .. paid
  end
  local left = (b.ends or 0) - GetServerTime()
  if left <= 0 then return "Ended" end
  if left < 3600 then return "Open, under an hour left" end
  if left < 86400 then
    local h = math.floor(left / 3600)
    return "Open, " .. h .. (h == 1 and " hour left" or " hours left")
  end
  local d = math.floor(left / 86400)
  return "Open, " .. d .. (d == 1 and " day left" or " days left")
end

-- The bounty hunters' board: points, bounties and gold per hunter, most points first.
function BT.Hunters()
  local rows, byKey = {}, {}
  for _, b in ipairs(BT.List("done")) do
    local k = TLN.Key(b.hunter)
    if k then
      local r = byKey[k]
      if not r then
        r = { key = k, name = b.hunter, bounties = 0, points = 0, gold = 0 }
        byKey[k] = r
        rows[#rows + 1] = r
      end
      r.bounties, r.points, r.gold = r.bounties + 1, r.points + (b.points or 0), r.gold + (b.gold or 0)
    end
  end
  table.sort(rows, function(a, b)
    if a.points ~= b.points then return a.points > b.points end
    if a.bounties ~= b.bounties then return a.bounties > b.bounties end
    return a.key < b.key
  end)
  return rows
end

---------------------------------------------------------------------------
-- Officers
---------------------------------------------------------------------------

local function Copy(r)
  local c = {}
  for k, v in pairs(r) do c[k] = v end
  return c
end

-- "1,500", "1500g", " 200 " -> number; "" -> 0; anything else -> nil.
function BT.ParseGold(text)
  text = tostring(text or ""):gsub("[%s,]", ""):gsub("[gG]$", "")
  if text == "" then return 0 end
  local n = tonumber(text)
  if not n or n < 0 or n % 1 ~= 0 then return nil end
  return n
end

-- Posts a bounty, or changes an open one (fields.id). fields: target, gold (text or number), points,
-- days (how long from now it lasts; when changing one, nil keeps its end) and note.
-- Returns the bounty, or nil and why not.
function BT.Post(fields)
  if not TLN.IAmOfficer() then return nil, "Only officers can post bounties." end
  local existing = fields.id and BT.Get(fields.id)
  if fields.id and not existing then return nil, "That bounty has gone." end
  if existing and existing.status ~= "open" then return nil, "That bounty has already been collected." end
  local target = existing and existing.target or TLN.Pretty(TLN.Clean(fields.target, 48))
  local e = TLN.Blacklist.Find(target)
  if not existing then
    if not e or TLN.Blacklist.IsGuild(e) or e.status ~= "active" then
      return nil, "Bounties are for players confirmed on the blacklist."
    end
    if BT.ForTarget(target) then return nil, "There's already a bounty out on " .. target .. ". Change that one instead." end
  end
  local gold = BT.ParseGold(fields.gold)
  if not gold then return nil, "Enter the gold as a whole number, or leave it empty." end
  if gold > BT.MAX_GOLD then return nil, "That's more gold than a bounty can be (" .. BT.GoldText(BT.MAX_GOLD) .. ")." end
  local points = BT.POINTS_LABEL[tonumber(fields.points)] and tonumber(fields.points) or 1
  local now = GetServerTime()
  local b = existing and Copy(existing) or { kind = "bounty", target = e.name, status = "open", at = now }
  b.gold, b.points, b.note = gold, points, TLN.Clean(fields.note, 150)
  local days = tonumber(fields.days)
  if BT.DAYS_LABEL[days] then b.ends = now + days * 86400
  elseif not existing then b.ends = now + 7 * 86400 end
  local rec, err = Store.Put(COL, existing and existing.id or Store.NewId(), b)
  if not rec then return nil, err or "Couldn't save the bounty." end
  return rec
end

function BT.Cancel(id)
  if not TLN.IAmOfficer() or not BT.Get(id) then return false end
  return Store.Delete(COL, id) ~= nil
end

-- Cancels the open bounties on a player (when they're cleared or taken off the blacklist).
function BT.CancelFor(name)
  local k = TLN.Key(name)
  if not k or not TLN.IAmOfficer() then return 0 end
  local n = 0
  for _, b in ipairs(BT.List("open")) do
    if TLN.Key(b.target) == k and BT.Cancel(b.id) then n = n + 1 end
  end
  return n
end

-- Confirms a claim: the bounty is collected, its hunter gets the points, and other claims on it
-- are turned down.
function BT.Confirm(claimId)
  if not TLN.IAmOfficer() then return nil, "Only officers can confirm claims." end
  local c = BT.GetClaim(claimId)
  local b = c and BT.Get(c.bounty)
  if not c or c.status ~= "pending" then return nil, "That claim has already been dealt with." end
  if not b or b.status ~= "open" then return nil, "That bounty has already been collected." end
  local now = GetServerTime()
  local nb = Copy(b)
  nb.status, nb.hunter, nb.doneAt, nb.confirmedBy, nb.paid = "done", c.hunter, now, TLN.Me(), nil
  if not Store.Put(COL, b.id, nb) then return nil, "Couldn't save it." end
  for _, other in ipairs(BT.Claims(b.id)) do
    if other.status == "pending" then
      local nc = Copy(other)
      nc.status = other.id == claimId and "confirmed" or "rejected"
      Store.Put(COL, other.id, nc)
    end
  end
  local gold = BT.GoldText(nb.gold)
  TLN.Print("Confirmed: " .. c.hunter .. " collects the bounty on " .. b.target .. " (" .. BT.RewardText(nb) .. ")."
    .. (gold ~= "" and (" Send them " .. gold .. ", then mark it paid.") or ""))
  return nb
end

function BT.Reject(claimId)
  if not TLN.IAmOfficer() then return nil, "Only officers can turn down claims." end
  local c = BT.GetClaim(claimId)
  if not c or c.status ~= "pending" then return nil, "That claim has already been dealt with." end
  local nc = Copy(c)
  nc.status = "rejected"
  return Store.Put(COL, c.id, nc)
end

function BT.MarkPaid(id)
  local b = BT.Get(id)
  if not TLN.IAmOfficer() or not b or b.status ~= "done" or (b.gold or 0) <= 0 or b.paid then return nil end
  local nb = Copy(b)
  nb.paid = true
  return Store.Put(COL, id, nb)
end

---------------------------------------------------------------------------
-- Hunters
---------------------------------------------------------------------------

-- Claims a bounty: note says where and when. Returns the claim, or nil and why not.
function BT.Claim(id, note)
  local b = BT.Get(id)
  if not b then return nil, "That bounty has gone." end
  if b.status == "done" then return nil, "That bounty has already been collected." end
  if not BT.IsOpen(b) then return nil, "That bounty has ended." end
  local me = TLN.MyKey()
  if not me then return nil, "Still loading the guild roster. Try again in a moment." end
  if TLN.Key(b.target) == me then return nil, "You can't claim a bounty on yourself." end
  if BT.MyClaim(id) then return nil, "You've already claimed it. An officer will check it soon." end
  note = TLN.Clean(note, 150)
  if note == "" then return nil, "Say where and when you got them, so an officer can check." end
  local rec, err = Store.Put(COL, Store.NewId(), {
    kind = "claim", bounty = id, hunter = TLN.Me(), note = note, at = GetServerTime(), status = "pending",
  })
  if not rec then return nil, err or "Couldn't save your claim." end
  return rec
end

-- Withdraws my claim while it's still waiting.
function BT.Withdraw(claimId)
  local c = BT.GetClaim(claimId)
  if not c or c.status ~= "pending" or TLN.Key(c.hunter) ~= TLN.MyKey() then return false end
  return Store.Delete(COL, claimId) ~= nil
end

TLN.AddCommand({ "bounties", "bounty" }, "bounties", "see the bounties on blacklisted players", function()
  ns.UI.Show("blacklist", "bounties")
end)
