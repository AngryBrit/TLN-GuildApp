-- The Lord Nelson – guild addon
-- Polls: officers ask a question with 2 to 6 answers; every member gets one vote, which they can
-- change until the poll closes. Results show counts, not names (votes still travel in guild sync,
-- like sign-ups, so they aren't secret).

local ADDON, ns = ...
local TLN = ns.TLN
local Store = ns.Store

local PO = TLN.RegisterModule("Polls", {})
local POLLS, VOTES = "polls", "pollvotes"

local DAY = 86400
local KEEP_DAYS = 30   -- after closing
local GRACE = 300      -- a vote made just before closing may arrive a little after

PO.MAX_OPTIONS = 6
PO.LENGTHS = { 1, 3, 7 }
PO.LENGTH_LABEL = { [1] = "1 day", [3] = "3 days", [7] = "1 week" }

---------------------------------------------------------------------------
-- Collections
---------------------------------------------------------------------------

local function CleanOptions(list)
  local out = {}
  if type(list) ~= "table" then return out end
  for _, o in ipairs(list) do
    local t = TLN.Clean(o, 40)
    if t ~= "" and #out < PO.MAX_OPTIONS then out[#out + 1] = t end
  end
  return out
end

local function SanitizePoll(r)
  local question = TLN.Clean(r.question, 120)
  local options = CleanOptions(r.options)
  if question == "" or #options < 2 then return nil end
  return {
    id = r.id, question = question, options = options, closes = tonumber(r.closes) or 0,
    opened = tonumber(r.opened) or 0, author = TLN.Clean(r.author, 48),
    updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy, deleted = r.deleted,
  }
end

local function Gone(closes, now) return (closes or 0) < now - KEEP_DAYS * DAY end

Store.Register(POLLS, { code = "po", write = "officer", sanitize = SanitizePoll,
  expired = function(r, now) return Gone(r.closes, now) end,
  onChange = function(_, rec, isNew)
    if isNew and not rec.deleted and PO.IsOpen(rec) and TLN_DB.settings.loginAnnouncements and TLN.IsNews(rec) then
      TLN.Print("New poll: |cffffffff" .. rec.question .. "|r. Type " .. TLN.TECH .. "/tln polls|r to vote.")
    end
  end })

-- One vote per person per poll: id "poll:owner".
local function SanitizeVote(r)
  local owner, poll = TLN.Key(r.owner), TLN.Clean(r.poll, 80)
  if not owner or poll == "" or r.id ~= poll .. ":" .. owner then return nil end
  local choice = math.floor(tonumber(r.choice) or 0)
  if choice < 1 or choice > PO.MAX_OPTIONS then return nil end
  return {
    id = r.id, owner = owner, name = TLN.Pretty(TLN.Clean(r.name, 48)), poll = poll, choice = choice,
    closes = tonumber(r.closes) or 0,
    updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy, deleted = r.deleted,
  }
end

local function CanWriteVote(rec, author, existing)
  if TLN.Key(author) ~= rec.owner then return false end -- only your own vote
  if existing and existing.owner ~= rec.owner then return false end
  local p = Store.All(POLLS)[rec.poll]
  if p then
    if (rec.updated or GetServerTime()) > (p.closes or 0) + GRACE then return false end
    if p.options and rec.choice > #p.options then return false end
  end
  return true
end

Store.Register(VOTES, { code = "pv", write = CanWriteVote, sanitize = SanitizeVote,
  expired = function(r, now) return Gone(r.closes, now) end })

---------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------

function PO.Get(id) return Store.Get(POLLS, id) end

function PO.IsOpen(p) return p and not p.deleted and GetServerTime() < (p.closes or 0) or false end

-- Open polls first (closing soonest at the top), then closed ones (newest first).
function PO.List()
  local list = Store.List(POLLS)
  table.sort(list, function(a, b)
    local ao, bo = PO.IsOpen(a), PO.IsOpen(b)
    if ao ~= bo then return ao end
    if ao then return a.closes < b.closes end
    return a.closes > b.closes
  end)
  return list
end

function PO.Open() return Store.List(POLLS, function(p) return PO.IsOpen(p) end) end
function PO.Closed() return Store.List(POLLS, function(p) return not PO.IsOpen(p) end) end

-- { counts = { [1] = n, … }, total = n }
function PO.Results(id)
  local p = PO.Get(id)
  local counts, total = {}, 0
  for i = 1, p and #p.options or 0 do counts[i] = 0 end
  if not p then return { counts = counts, total = 0 } end
  for _, v in ipairs(Store.List(VOTES, function(v) return v.poll == id end)) do
    if counts[v.choice] then
      counts[v.choice] = counts[v.choice] + 1
      total = total + 1
    end
  end
  return { counts = counts, total = total }
end

function PO.MyVote(id)
  local v = Store.Get(VOTES, (id or "") .. ":" .. (TLN.MyKey() or ""))
  return v and v.choice or nil
end

-- Open polls I haven't voted in.
function PO.UnvotedCount()
  if not TLN_DB then return 0 end
  local n = 0
  for _, p in ipairs(PO.Open()) do if not PO.MyVote(p.id) then n = n + 1 end end
  return n
end

---------------------------------------------------------------------------
-- Changes
---------------------------------------------------------------------------

function PO.Vote(id, choice)
  local p, me = PO.Get(id), TLN.MyKey()
  if not p or not me then return nil, "That poll has gone." end
  if not PO.IsOpen(p) then return nil, "This poll has closed." end
  choice = math.floor(tonumber(choice) or 0)
  if choice < 1 or choice > #p.options then return nil, "Pick one of the answers." end
  return Store.Put(VOTES, id .. ":" .. me, { owner = me, name = TLN.Me(), poll = id, choice = choice, closes = p.closes })
end

-- fields: question, options (list of text; blanks are skipped), days (1, 3 or 7).
function PO.Save(fields)
  if not TLN.IAmOfficer() then return nil, "Only officers can start polls." end
  local question = TLN.Clean(fields.question, 120)
  if question == "" then return nil, "Write the question." end
  local options = CleanOptions(fields.options)
  if #options < 2 then return nil, "Give at least two answers." end
  local days = PO.LENGTH_LABEL[tonumber(fields.days)] and tonumber(fields.days) or 3
  local now = GetServerTime()
  return Store.Put(POLLS, Store.NewId(), {
    question = question, options = options, opened = now, closes = now + days * DAY, author = TLN.Me(),
  })
end

-- Closes a poll now; the results stay.
function PO.Close(id)
  local p = PO.Get(id)
  if not p then return nil end
  if not TLN.IAmOfficer() then TLN.Print("Only officers can close polls.") return nil end
  local c = {}
  for k, v in pairs(p) do c[k] = v end
  c.closes = math.min(c.closes, GetServerTime())
  return Store.Put(POLLS, id, c)
end

function PO.Delete(id)
  if not TLN.IAmOfficer() then TLN.Print("Only officers can remove polls.") return end
  Store.Delete(POLLS, id)
end

function PO.OnLogin()
  C_Timer.After(27, function()
    if not TLN.Active() or not TLN_DB.settings.loginAnnouncements then return end
    local n = PO.UnvotedCount()
    if n > 0 then
      TLN.Print(n .. (n == 1 and " poll is" or " polls are") .. " waiting for your vote. Type " .. TLN.TECH .. "/tln polls|r to vote.")
    end
  end)
end

TLN.AddCommand({ "polls", "poll" }, "polls", "open guild polls", function()
  if ns.UI then ns.UI.Show("polls") end
end)
