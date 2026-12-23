-- The Lord Nelson – guild addon
-- Announcements: officer posts (news, rules, raid times) shown on Home and at login.

local ADDON, ns = ...
local TLN = ns.TLN
local Store = ns.Store

local AN = TLN.RegisterModule("Announcements", {})
local COL = "announcements"
local KEEP_DAYS = 180

local function Sanitize(r)
  local title = TLN.Clean(r.title, 80)
  if title == "" then return nil end
  return {
    id = r.id, title = title, body = TLN.CleanBlock(r.body, 1000), pinned = r.pinned == true,
    posted = TLN.Time(r.posted) or 0, author = TLN.Clean(r.author, 48),
    updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy, deleted = r.deleted,
  }
end

local function Expired(r, now)
  return not r.pinned and (r.updated or 0) < now - KEEP_DAYS * 86400
end

local function OnChange(id, rec, isNew)
  if isNew and not rec.deleted and TLN_DB.settings.loginAnnouncements and TLN.IsNews(rec) then
    TLN.Print("New announcement: |cffffffff" .. rec.title .. "|r. Type " .. TLN.TECH .. "/tln|r to read it.")
  end
end

Store.Register(COL, { code = "an", write = "officer", sanitize = Sanitize, expired = Expired, onChange = OnChange })

-- Newest first, pinned at the top.
function AN.List()
  local list = Store.List(COL)
  table.sort(list, function(a, b)
    if a.pinned ~= b.pinned then return a.pinned end
    return (a.posted or 0) > (b.posted or 0)
  end)
  return list
end

function AN.Get(id) return Store.Get(COL, id) end

function AN.IsUnread(r) return not TLN_DB.seen[r.id] end
function AN.MarkRead(r) TLN_DB.seen[r.id] = true end

function AN.UnreadCount()
  local n = 0
  for _, r in ipairs(AN.List()) do if AN.IsUnread(r) then n = n + 1 end end
  return n
end

-- Creates (id nil) or edits an announcement. Returns record, or nil and an error.
function AN.Save(id, title, body, pinned)
  if not TLN.IAmOfficer() then return nil, "Only officers can post announcements." end
  title = TLN.Clean(title, 80)
  if title == "" then return nil, "Give the announcement a title." end
  local existing = id and Store.Get(COL, id)
  local rec = {
    title = title, body = TLN.CleanBlock(body, 1000), pinned = pinned and true or false,
    posted = existing and existing.posted or GetServerTime(), author = existing and existing.author or TLN.Me(),
  }
  id = id or Store.NewId()
  rec = Store.Put(COL, id, rec)
  if rec then TLN_DB.seen[id] = true end
  return rec
end

function AN.Delete(id)
  if not TLN.IAmOfficer() then TLN.Print("Only officers can remove announcements.") return end
  Store.Delete(COL, id)
end

function AN.OnLogin()
  C_Timer.After(25, function()
    if not TLN.Active() or not TLN_DB.settings.loginAnnouncements then return end
    local n = AN.UnreadCount()
    if n > 0 then
      TLN.Print(n .. " unread announcement(s). Type " .. TLN.TECH .. "/tln|r to read them.")
    end
  end)
end
