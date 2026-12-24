-- The Lord Nelson – guild addon
-- Recruitment (officers only): applicants, trials, notes and one vote per officer.
--
-- Both collections use the OFFICER channel: records are only sent to officers, only accepted
-- from officers, and a client that isn't an officer neither keeps nor asks for them.

local ADDON, ns = ...
local TLN = ns.TLN
local Store = ns.Store

local RC = TLN.RegisterModule("Recruitment", {})
local RECRUITS, VOTES = "recruits", "votes"

local DAY = 86400
local KEEP_DAYS = 365

RC.STATUSES = { "applied", "trial", "accepted", "declined" }
RC.STATUS_LABEL = { applied = "Applied", trial = "On trial", accepted = "Accepted", declined = "Declined" }

---------------------------------------------------------------------------
-- Collections
---------------------------------------------------------------------------

local function SanitizeRecruit(r)
  local k = TLN.Key(r.name)
  if not k or k ~= r.id then return nil end
  return {
    id = r.id, name = TLN.Pretty(TLN.Clean(r.name, 48)), class = TLN.Clean(r.class, 30), spec = TLN.Clean(r.spec, 40),
    level = math.max(0, math.min(200, math.floor(tonumber(r.level) or 0))), source = TLN.Clean(r.source, 60),
    status = RC.STATUS_LABEL[r.status] and r.status or "applied", trialStart = TLN.Time(r.trialStart),
    notes = TLN.CleanBlock(r.notes, 800), author = TLN.Clean(r.author, 48), added = TLN.Time(r.added) or TLN.Time(r.updated) or 0,
    updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy, deleted = r.deleted,
  }
end

local function Finished(r) return r.status == "accepted" or r.status == "declined" or r.deleted end

Store.Register(RECRUITS, { code = "rr", channel = "OFFICER", write = "officer", sanitize = SanitizeRecruit,
  expired = function(r, now) return Finished(r) and (r.updated or 0) < now - KEEP_DAYS * DAY end })

-- Votes are separate records (id "recruit:officer") so two officers voting at once don't overwrite each other.
local function SanitizeVote(r)
  local owner, recruit = TLN.Key(r.owner), TLN.Key(r.recruit)
  if not owner or not recruit or r.id ~= recruit .. ":" .. owner then return nil end
  return {
    id = r.id, owner = owner, name = TLN.Pretty(TLN.Clean(r.name, 48)), recruit = recruit,
    vote = (r.vote == "yes" or r.vote == "no") and r.vote or "", note = TLN.Clean(r.note, 80),
    updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy, deleted = r.deleted,
  }
end

local function CanWriteVote(rec, author, existing)
  if not TLN.IsOfficer(author) then return false end
  if existing and existing.owner ~= rec.owner then return false end
  return TLN.Key(author) == rec.owner -- only your own vote
end

Store.Register(VOTES, { code = "rv", channel = "OFFICER", write = CanWriteVote, sanitize = SanitizeVote,
  expired = function(r, now) return (r.updated or 0) < now - KEEP_DAYS * DAY end })

---------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------

function RC.Get(name) return Store.Get(RECRUITS, TLN.Key(name)) end

-- show: "active" (applied and on trial) or "all". Active first, newest first.
function RC.List(show)
  local list = Store.List(RECRUITS, function(r) return show == "all" or not Finished(r) end)
  local order = { trial = 1, applied = 2, accepted = 3, declined = 4 }
  table.sort(list, function(a, b)
    if order[a.status] ~= order[b.status] then return order[a.status] < order[b.status] end
    return (a.added or 0) > (b.added or 0)
  end)
  return list
end

function RC.ActiveCount()
  if not TLN_DB or not TLN.IAmOfficer() then return 0 end
  return #RC.List("active")
end

-- { yes = { names }, no = { names } }
function RC.Votes(name)
  local k = TLN.Key(name)
  local out = { yes = {}, no = {} }
  for _, v in ipairs(Store.List(VOTES, function(v) return v.recruit == k end)) do
    if out[v.vote] then table.insert(out[v.vote], v.name) end
  end
  table.sort(out.yes)
  table.sort(out.no)
  return out
end

function RC.MyVote(name)
  local v = Store.Get(VOTES, (TLN.Key(name) or "") .. ":" .. (TLN.MyKey() or ""))
  return v and v.vote ~= "" and v.vote or nil
end

function RC.TrialDays(r)
  if r.status ~= "trial" or not r.trialStart then return nil end
  return math.floor((GetServerTime() - r.trialStart) / DAY) + 1
end

---------------------------------------------------------------------------
-- Changes (officers)
---------------------------------------------------------------------------

-- Adds or edits an applicant. fields: name, class, spec, level, source, status, notes.
function RC.Save(fields)
  if not TLN.IAmOfficer() then return nil, "Only officers can use recruitment." end
  local k = TLN.Key(fields.name)
  if not k then return nil, "Enter the applicant's character name." end
  local existing = Store.Get(RECRUITS, k)
  local r = {}
  for key, v in pairs(existing or {}) do r[key] = v end
  r.name = TLN.Pretty(TLN.Clean(fields.name, 48))
  r.class, r.spec = TLN.Clean(fields.class, 30), TLN.Clean(fields.spec, 40)
  r.level = math.max(0, math.min(200, math.floor(tonumber(fields.level) or 0)))
  r.source = TLN.Clean(fields.source, 60)
  r.notes = TLN.CleanBlock(fields.notes, 800)
  r.status = RC.STATUS_LABEL[fields.status] and fields.status or r.status or "applied"
  if r.status == "trial" and not r.trialStart then r.trialStart = GetServerTime() end
  r.author = r.author or TLN.Me()
  r.added = r.added or GetServerTime()
  r.deleted = nil
  return Store.Put(RECRUITS, k, r)
end

function RC.SetStatus(name, status)
  local r = RC.Get(name)
  if not r then return nil end
  if not TLN.IAmOfficer() then TLN.Print("Only officers can use recruitment.") return nil end
  local c = {}
  for k, v in pairs(r) do c[k] = v end
  c.status = status
  if status == "trial" then c.trialStart = GetServerTime() end
  return Store.Put(RECRUITS, r.id, c)
end

function RC.Vote(name, vote)
  local k, me = TLN.Key(name), TLN.MyKey()
  if not k or not RC.Get(name) then return nil end
  if not TLN.IAmOfficer() then TLN.Print("Only officers can vote.") return nil end
  return Store.Put(VOTES, k .. ":" .. me, { owner = me, name = TLN.Me(), recruit = k, vote = vote == "no" and "no" or "yes" })
end

function RC.Delete(name)
  if not TLN.IAmOfficer() then TLN.Print("Only officers can use recruitment.") return end
  local k = TLN.Key(name)
  Store.Delete(RECRUITS, k)
end

-- Sends a guild invite (officers need the guild's invite permission in game).
function RC.GuildInvite(name)
  local invite = (C_GuildInfo and C_GuildInfo.Invite) or GuildInvite
  if invite and name then
    pcall(invite, name)
    TLN.Print("Sent a guild invite to " .. TLN.Pretty(name) .. ".")
  end
end

---------------------------------------------------------------------------
-- If this character stops being an officer, forget the officer-only data: every officer-channel
-- collection (recruitment, the guild bank's officer copy, officer notes), and the officer log.
--
-- TLN_DB is shared by every character on the account, so an officer playing an alt below officer
-- rank mustn't lose it: the officer log is never synced, so it would be gone for good. The account's
-- officer characters are remembered in TLN_DB.officerChars, and the data is only wiped when the last
-- of them is found to have lost the rank.
---------------------------------------------------------------------------

RC.OFFICER_CHAR_DAYS = 30 -- how long an officer character missing from the roster still counts

function RC.ForgetIfNotOfficer()
  -- Only in The Lord Nelson: a rank in another guild says nothing about this guild's officer data,
  -- and dormant characters must never wipe TLN_DB. The addon stays active for a few seconds after
  -- leaving the guild, so check the guild itself too. An officer who leaves keeps the data while the
  -- addon is dormant (it's never shown or sent then); they stay in officerChars, so it's wiped if
  -- they come back below officer rank.
  if not TLN.Active() or TLN.GuildStatus() ~= "member" then return false end
  if not TLN_DB or not IsInGuild() or not TLN.RosterLoaded() then return false end
  local _, _, rankIndex = GetGuildInfo("player")
  if type(rankIndex) ~= "number" then return false end -- guild info not loaded yet
  local me = TLN.MyKey()
  if not me then return false end
  -- No list yet (the first run since it was added): we can't tell whose the data is, so a character
  -- that isn't an officer forgets it, as before.
  local fresh = TLN_DB.officerChars == nil
  TLN_DB.officerChars = TLN_DB.officerChars or {}
  local chars = TLN_DB.officerChars
  -- Each is kept with the last time the roster showed it as an officer. The account's other officers
  -- that the roster shows have lost the rank don't count any more. One that isn't on the roster at
  -- all is kept for a while, as it may just not have loaded, but not for good: older versions could
  -- add an officer of another guild, who will never be on ours.
  local now = GetServerTime()
  for k, seen in pairs(chars) do
    if k ~= me then
      if TLN.RosterEntry(k) then
        chars[k] = TLN.IsOfficer(k) and now or nil
      elseif type(seen) ~= "number" then
        chars[k] = now -- saved by an older version (true): start counting from now
      elseif seen < now - RC.OFFICER_CHAR_DAYS * 86400 then
        chars[k] = nil
      end
    end
  end
  if TLN.IAmOfficer() then
    chars[me] = now
    return false
  end
  local was = chars[me]
  chars[me] = nil
  -- Only a character we saw as an officer losing the rank wipes anything, and only once no other
  -- character on the account is an officer.
  if not (was or fresh) or next(chars) ~= nil then return false end
  local had = false
  for col, def in pairs(Store.defs) do
    if def.channel == "OFFICER" then
      if next(Store.All(col)) ~= nil then had = true end
      wipe(Store.All(col))
      ns.Sync.ForgetCaught(def)
    end
  end
  if TLN.Audit and TLN.Audit.Forget() then had = true end -- the officer log too
  return had
end

TLN.On("GUILD_ROSTER_UPDATE", function()
  if RC.ForgetIfNotOfficer() then TLN.Changed() end
end)

TLN.AddCommand({ "recruit" }, "recruit [name]", "officers: open recruitment, or an applicant", function(rest)
  if not TLN.IAmOfficer() then TLN.Print("Recruitment is for officers.") return end
  if not ns.UI then return end
  if rest ~= "" and RC.Get(rest) then ns.UI.Show("recruitment", "detail", TLN.Key(rest))
  elseif rest ~= "" then ns.UI.Show("recruitment", "form", rest)
  else ns.UI.Show("recruitment") end
end)
