-- The Lord Nelson – guild addon
-- Loot: a history of who got what. Every member's copy records good drops it sees in a raid, so the
-- history fills in even when no officer is there. Officers also record loot by hand, edit and remove
-- it, and can have drops collected into a pending list on their own client to confirm or dismiss
-- instead (lootAuto off).

local ADDON, ns = ...
local TLN = ns.TLN
local Store = ns.Store

local Loot = TLN.RegisterModule("Loot", {})
local COL = "loot"

local DAY = 86400
local KEEP_DAYS = 365
local PENDING_DAYS = 7
local BOSS_MINUTES = 5 -- boss loot arrives within seconds of the kill; much later than this, it's trash
local LOOTED_SECONDS = 120
Loot.HISTORY_DAYS = 90
Loot.MAX_PENDING = 50

Loot.QUALITIES = { 3, 4, 5 }
Loot.QUALITY_LABEL = { [3] = "Rare and better", [4] = "Epic and better", [5] = "Legendary only" }

---------------------------------------------------------------------------
-- Item links
---------------------------------------------------------------------------

-- Pulls the first item link out of some text. Returns link, item id, item name (or nil).
-- Only a plain item link is accepted: |c<colour>|Hitem:<numbers>|h[Name]|h|r
function Loot.ParseLink(text)
  if type(text) ~= "string" or TLN.IsSecret(text) then return nil end
  local link = text:match("(|c[%w:]+|Hitem:[%-%d:]+|h%[.-%]|h|r)")
  if not link or #link > 400 then return nil end
  local name = link:match("|h%[(.-)%]|h")
  -- Crafted items carry a quality icon (|A…|a) in the name; nothing else is allowed in there.
  local plain = name:gsub("|A[%w%-_:%.]+|a", "")
  if plain:find("|", 1, true) then return nil end
  plain = plain:match("^%s*(.-)%s*$")
  if plain == "" then return nil end
  return link, tonumber(link:match("|Hitem:(%d+)")), plain
end

local HEX_QUALITY = {
  ff9d9d9d = 0, ffffffff = 1, ff1eff00 = 2, ff0070dd = 3, ffa335ee = 4, ffff8000 = 5, ffe6cc80 = 6, ff00ccff = 7,
}

-- Item quality (0 poor … 5 legendary), from the game if it knows the item, otherwise from the link's colour.
function Loot.Quality(link)
  if type(link) ~= "string" then return nil end
  local q
  if C_Item and C_Item.GetItemQualityByID then q = TLN.Safe(C_Item.GetItemQualityByID, link) end
  if type(q) ~= "number" and GetItemInfo then q = select(3, TLN.Safe(GetItemInfo, link)) end
  if type(q) == "number" then return q end
  local iq = link:match("^|cnIQ(%d):")
  if iq then return tonumber(iq) end
  local hex = link:match("^|c(%x%x%x%x%x%x%x%x)")
  return hex and HEX_QUALITY[hex:lower()]
end

---------------------------------------------------------------------------
-- Collection
---------------------------------------------------------------------------

local function Sanitize(r)
  local player = TLN.Pretty(TLN.Clean(r.player, 48))
  local link, itemId, name = Loot.ParseLink(r.link)
  local item = name or TLN.Clean(r.item, 80)
  if not TLN.Key(player) or item == "" then return nil end
  local q = math.floor(TLN.Num(r.quality) or 1)
  return {
    id = r.id, link = link or "", item = item, itemId = itemId or 0, quality = math.max(0, math.min(8, q)),
    player = player, source = TLN.Clean(r.source, 60), event = TLN.Clean(r.event, 80),
    instance = TLN.Clean(r.instance, 60), difficulty = TLN.Clean(r.difficulty, 30),
    at = TLN.Time(r.at) or TLN.Time(r.updated) or 0, note = TLN.Clean(r.note, 100), author = TLN.Clean(r.author, 48),
    updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy, deleted = r.deleted,
  }
end

-- The start of an automatic record's id: the item and who got it (see Loot.AutoId).
local function AutoPrefix(itemId, player)
  local who = (TLN.Key(player) or "x"):gsub("[^%w]", "_"):sub(1, 40)
  return string.format("auto-%d-%s-", itemId or 0, who)
end

local MEMBER_LATE = 600 -- a member's record must be written within this many seconds of the drop
-- and, sent live, arrive within this many of being written: the game holds addon messages back in a
-- boss fight (Sync keeps them for WAIT_SECONDS), and the queue adds a little more
local MEMBER_LIVE = (ns.Sync and ns.Sync.WAIT_SECONDS or 900) + 900
local MAX_COPIES = 20 -- more of one item to one player in one night than this isn't a real drop

-- The same drop: the same player (the id can't tell some names apart, see AutoPrefix) within two minutes.
local function SameDrop(r, player, at)
  return TLN.Key(r.player) == TLN.Key(player) and math.abs((tonumber(r.at) or 0) - at) <= 120
end

-- Officers record, edit and remove loot. A member's copy may only add a drop as it happens: a record
-- whose id is the one every copy works out for that item, player and night (Loot.AutoId), with no
-- note, written within MEMBER_LATE seconds of the drop and, when it comes live, within MEMBER_LIVE of
-- now. The night may be the one either side of ours, for a copy whose realm clock is an hour out
-- near the 6am line. Another member's copy of the same drop is let in too (LootWins keeps the first
-- written), and so is a different drop written earlier (a copy that hadn't caught up gave the later
-- one its id), but never over a record an officer has written. Members never edit or remove. A record
-- relayed in a catch-up can be older, so a modified client answering one could still slip in a made-up
-- drop; officers can remove it. Before 2.22 loot was officers' only, so older copies refuse members'.
local function CanWrite(rec, author, existing, relay)
  if TLN.IsOfficer(author) then return true end
  if rec.deleted or (tonumber(rec.itemId) or 0) <= 0 or (rec.note or "") ~= "" or type(rec.id) ~= "string" then
    return false
  end
  local at = tonumber(rec.at) or 0
  local updated = tonumber(rec.updated) or GetServerTime() -- a record of mine not yet saved: now
  if updated < at or updated > at + MEMBER_LATE then return false end
  if not relay and updated < GetServerTime() - MEMBER_LIVE then return false end -- sent live, so it's new
  local prefix, copy = AutoPrefix(rec.itemId, rec.player), nil
  for _, shift in ipairs({ 0, -3600, 3600 }) do
    local base = prefix .. TLN.ServerDate("%Y%m%d", at - Loot.NIGHT_HOURS * 3600 + shift) .. "-"
    if rec.id:sub(1, #base) == base then copy = rec.id:sub(#base + 1) break end
  end
  local n = tonumber(copy and copy:match("^[1-9]%d?$") or "") -- "-01" would be a second id for copy 1
  if not n or n > MAX_COPIES then return false end
  return not existing or (not existing.deleted and not TLN.IsOfficer(existing.updatedBy)
    and (SameDrop(existing, rec.player, at) or updated < (tonumber(existing.updated) or 0)))
end

-- Which of two copies of a loot record to keep. An officer's beats a member's whatever their times, so
-- a member's copy written just after an officer's (on a slow connection) gives way everywhere. Of two
-- members' copies of a drop the first written stays, so a later one can't replace it. Otherwise newer
-- wins, as for every collection.
local function LootWins(rec, existing)
  if not existing then return true end
  local mine, theirs = TLN.IsOfficer(rec.updatedBy), TLN.IsOfficer(existing.updatedBy)
  if mine ~= theirs then return mine end
  if not mine and rec.updated ~= existing.updated then return rec.updated < existing.updated end
  return Store.Wins(rec, existing)
end

Store.Register(COL, { code = "lo", write = CanWrite, wins = LootWins, sanitize = Sanitize,
  expired = function(r, now) return (r.at or r.updated or 0) < now - KEEP_DAYS * DAY end,
  -- an item you get comes off your wishlist
  onChange = function(_, rec) if TLN.Wishlist then TLN.Wishlist.OnLoot(rec) end end })

---------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------

function Loot.Get(id) return Store.Get(COL, id) end

-- What to show for an item: its link if we have one, otherwise its name in brackets.
function Loot.ItemText(r)
  if r.link and r.link ~= "" then return r.link end
  return "[" .. (r.item or "?") .. "]"
end

-- Where it came from, for showing. Short: "Ragnaros · Molten Core". Long: "Ragnaros in Molten Core".
-- Empty if nothing is known. WoW Forever's dungeons and raids have no difficulty settings, so a
-- record's difficulty (from older versions) isn't shown.
function Loot.PlaceText(r, long)
  local source, instance = r.source or "", r.instance or ""
  if instance == source then instance = "" end
  if not long then
    if source ~= "" and instance ~= "" then return source .. "  ·  " .. instance end
    return source ~= "" and source or instance
  end
  local text = source
  if instance ~= "" then text = text ~= "" and (text .. " in " .. instance) or instance end
  return text
end

local function Newest(a, b)
  if a.at ~= b.at then return a.at > b.at end
  return a.id > b.id
end

-- All loot, newest first. search matches item, player, source or note.
function Loot.List(search)
  local s = search and strlower(TLN.Clean(search, 40)) or ""
  local list = Store.List(COL, function(r)
    if s == "" then return true end
    return (strlower(r.item):find(s, 1, true) or strlower(r.player):find(s, 1, true)
      or strlower(r.source):find(s, 1, true) or strlower(r.instance or ""):find(s, 1, true)
      or strlower(r.note):find(s, 1, true)) and true or false
  end)
  table.sort(list, Newest)
  return list
end

-- A person's loot in the last `days` days, alts included, newest first.
function Loot.ForPlayer(name, days)
  local keys = TLN.Profiles.PersonKeys(name)
  local since = GetServerTime() - (days or Loot.HISTORY_DAYS) * DAY
  local list = Store.List(COL, function(r) return r.at >= since and keys[TLN.Key(r.player)] end)
  table.sort(list, Newest)
  return list
end

-- Raid nights: loot grouped by instance and evening, newest night first. Loot before 6 in the morning
-- counts as the night before, so a raid that runs past midnight stays together. Each night is
-- { key, instance, event, night (its evening, for the date), items (newest first), players }.
-- event is the first one any of its loot names.
Loot.NIGHT_HOURS = 6

function Loot.Nights()
  local byKey, nights = {}, {}
  for _, r in ipairs(Loot.List()) do
    local evening = (r.at or 0) - Loot.NIGHT_HOURS * 3600
    local instance = r.instance or ""
    local key = strlower(instance) .. "|" .. TLN.ServerDate("%Y%m%d", evening)
    local n = byKey[key]
    if not n then
      n = { key = key, instance = instance, event = "", night = evening, items = {},
        players = {}, seen = {} }
      byKey[key] = n
      nights[#nights + 1] = n
    end
    n.items[#n.items + 1] = r
    n.night = math.min(n.night, evening)
    if n.event == "" and (r.event or "") ~= "" then n.event = r.event end
    local pk = TLN.Key(r.player)
    if pk and not n.seen[pk] then
      n.seen[pk] = true
      n.players[#n.players + 1] = r.player
    end
  end
  for _, n in ipairs(nights) do n.seen = nil end
  return nights
end

function Loot.Night(key)
  for _, n in ipairs(Loot.Nights()) do
    if n.key == key then return n end
  end
end

-- A night's heading: "Molten Core", or its event's title, or "Other loot" when neither is known.
function Loot.NightTitle(n)
  if n.instance ~= "" then return n.instance end
  local e = n.event ~= "" and TLN.Events and TLN.Events.Get(n.event)
  return e and e.title or "Other loot"
end

-- A night's raid picture, or nil: by the instance's name, or else by its event. Small (for lists)
-- unless large is true.
function Loot.NightArt(n, large)
  local EV = TLN.Events
  if not EV then return nil end
  local raid = EV.RaidNamed(n.instance) or (n.event ~= "" and EV.RaidOf(EV.Get(n.event))) or nil
  return EV.RaidPicture(raid, not large)
end

-- A night's title after its raid's picture, if it has one.
function Loot.NightText(n, size)
  local art, s = Loot.NightArt(n), size or 16
  return art and ("|T" .. art .. ":" .. s .. ":" .. s .. "|t  " .. Loot.NightTitle(n)) or Loot.NightTitle(n)
end

---------------------------------------------------------------------------
-- Changes (officers)
---------------------------------------------------------------------------

-- Makes and saves a loot record (id nil for a new one), as Loot.Save. Whether I may is up to the
-- collection's write rule: anything for an officer, a new automatic record for a member.
local function Build(id, fields)
  local link, itemId, name = Loot.ParseLink(fields.item)
  -- A link that's been typed over can't be trusted, but its [name] can still be used.
  local typed = type(fields.item) == "string" and (fields.item:match("%[(.-)%]") or fields.item) or ""
  local item = name or TLN.Clean(typed, 80)
  if item == "" then return nil, "Add the item: shift-click it into the box, or type its name." end
  local player = TLN.Pretty(TLN.Clean(fields.player, 48))
  if not TLN.Key(player) then return nil, "Say who got it." end

  local existing = id and Loot.Get(id)
  local r = {}
  for k, v in pairs(existing or {}) do r[k] = v end
  r.link, r.item, r.itemId = link or "", item, itemId or 0
  r.quality = (link and Loot.Quality(link)) or (existing and existing.item == item and existing.quality) or 1
  r.player = player
  r.source = TLN.Clean(fields.source, 60)
  r.instance = fields.instance ~= nil and TLN.Clean(fields.instance, 60) or r.instance or ""
  r.difficulty = fields.difficulty ~= nil and TLN.Clean(fields.difficulty, 30) or r.difficulty or ""
  r.event = TLN.Clean(fields.event, 80)
  r.at = tonumber(fields.at) or r.at or GetServerTime()
  r.note = TLN.Clean(fields.note, 100)
  r.author = r.author or TLN.Me()
  local saved = Store.Put(COL, id or Store.NewId(), r)
  if saved and TLN.Wishlist then TLN.Wishlist.OnLoot(saved) end
  return saved
end

-- Officers: records (id nil) or edits loot.
-- fields: item (link or name), player, source, instance, event, at, note.
-- instance is kept as it was when left out. difficulty is only kept from older records (see PlaceText).
function Loot.Save(id, fields)
  if not TLN.IAmOfficer() then return nil, "Only officers can record loot." end
  return Build(id, fields)
end

function Loot.Delete(id)
  if not TLN.IAmOfficer() then TLN.Print("Only officers can remove loot.") return end
  Store.Delete(COL, id)
end

---------------------------------------------------------------------------
-- Pending loot (this client only, never shared)
---------------------------------------------------------------------------

local lastBoss -- { name, at, instance }: the last boss killed
local looted = {} -- [itemId] = { name, at }: what came out of corpses I looted myself, and from whom
local pendingCounter = 0

local function PendingList()
  TLN_DB.pendingLoot = TLN_DB.pendingLoot or {}
  return TLN_DB.pendingLoot
end

-- Pending drops, newest first. Drops older than a week are forgotten.
function Loot.Pending()
  local list, now = PendingList(), GetServerTime()
  for i = #list, 1, -1 do
    if (list[i].at or 0) < now - PENDING_DAYS * DAY then table.remove(list, i) end
  end
  return list
end

function Loot.PendingCount()
  if not TLN_DB or not TLN.IAmOfficer() then return 0 end
  return #Loot.Pending()
end

local PLACE_TYPES = { party = true, raid = true, scenario = true }

local function Text(v, max)
  if type(v) ~= "string" or TLN.IsSecret(v) then return "" end
  return TLN.Clean(v, max)
end

-- The dungeon, raid or scenario we're in: "Molten Core". "" outside one.
function Loot.CurrentPlace()
  if GetInstanceInfo then
    local name, kind = TLN.Safe(GetInstanceInfo)
    if type(kind) ~= "string" or TLN.IsSecret(kind) or not PLACE_TYPES[kind] then return "" end
    return Text(name, 60)
  end
  if IsInInstance and TLN.Safe(IsInInstance) and GetRealZoneText then
    return Text(TLN.Safe(GetRealZoneText), 60)
  end
  return ""
end

-- True in a raid instance. Drops are only recorded there, not in dungeons, scenarios or the open world.
-- Only the instance's type is looked at: its name can be secret.
function Loot.InRaid()
  for _, fn in ipairs({ GetInstanceInfo, IsInInstance }) do
    local ok, _, kind = pcall(fn)
    if ok and type(kind) == "string" and not TLN.IsSecret(kind) then return kind == "raid" end
  end
  return false
end

-- Who dropped an item: the mob whose corpse I looted it from, otherwise a boss killed in the last
-- few minutes, otherwise "" (we can't tell which trash mob someone else's loot came from).
function Loot.CurrentSource(itemId, player)
  local now = GetServerTime()
  local mob = itemId and looted[itemId]
  if mob and now - mob.at <= LOOTED_SECONDS and TLN.Key(player) == TLN.MyKey() then return mob.name end
  if lastBoss and now - lastBoss.at <= BOSS_MINUTES * 60 then return lastBoss.name end
  return ""
end

function Loot.AddPending(link, player)
  local parsed, itemId, name = Loot.ParseLink(link)
  local who = TLN.Pretty(TLN.Clean(player, 48))
  if not parsed or not TLN.Key(who) then return nil end
  local list, now = Loot.Pending(), GetServerTime()
  for _, p in ipairs(list) do
    -- The same drop can be announced more than once (rolls, master loot); keep one.
    if p.link == parsed and TLN.Key(p.player) == TLN.Key(who) and now - p.at < 120 then return nil end
  end
  pendingCounter = pendingCounter + 1
  local current = TLN.Events and TLN.Events.Current()
  local instance = Loot.CurrentPlace()
  local p = {
    pid = now .. "-" .. pendingCounter, link = parsed, item = name, itemId = itemId, quality = Loot.Quality(parsed),
    player = who, source = Loot.CurrentSource(itemId, who), instance = instance,
    event = current and current.id or "", at = now,
  }
  table.insert(list, 1, p)
  while #list > Loot.MAX_PENDING do table.remove(list) end
  TLN.Changed()
  return p
end

function Loot.GetPending(pid)
  for i, p in ipairs(Loot.Pending()) do
    if p.pid == pid then return p, i end
  end
end

function Loot.DismissPending(pid)
  local _, i = Loot.GetPending(pid)
  if i then
    table.remove(PendingList(), i)
    TLN.Changed()
  end
end

function Loot.ClearPending()
  wipe(PendingList())
  TLN.Changed()
end

-- Records a pending drop (with any changes made in the form) and removes it from the list.
-- The id of the automatic record another copy in the raid has already made for a waiting drop (a
-- member's, say): the same item for the same player within five minutes. nil if there isn't one.
function Loot.RecordedAs(p)
  if not p or (p.itemId or 0) == 0 then return nil end
  local prefix = AutoPrefix(p.itemId, p.player)
  for id, r in pairs(Store.All(COL)) do
    if not r.deleted and id:sub(1, #prefix) == prefix and TLN.Key(r.player) == TLN.Key(p.player)
      and math.abs((r.at or 0) - (p.at or 0)) <= 300 then
      return id
    end
  end
end

-- Records a waiting drop. If it's already been recorded (another copy in the raid got there), that
-- record is updated with what the officer says, so there's still one record of the drop.
function Loot.ConfirmPending(pid, fields)
  local p = Loot.GetPending(pid)
  if not p then return nil, "That drop is no longer waiting." end
  local merged = { item = p.link, player = p.player, source = p.source, instance = p.instance or "",
    event = p.event, at = p.at }
  for k, v in pairs(fields or {}) do merged[k] = v end
  local r, err = Loot.Save(Loot.RecordedAs(p), merged)
  if r then Loot.DismissPending(pid) end
  return r, err
end

---------------------------------------------------------------------------
-- Recording drops straight away (officers, lootAuto)
---------------------------------------------------------------------------

-- Drops this client has recorded lately: [base id|player] = { n, at }. A drop announced twice is kept once,
-- and a second copy of the same item to the same person that night gets a record of its own.
-- Saved so a /reload mid-raid keeps counting; forgotten after a day.
local function AutoSeen()
  TLN_DB.autoLoot = TLN_DB.autoLoot or {}
  return TLN_DB.autoLoot
end

-- The id of a drop recorded automatically: the item, who got it, the raid night (by server time) and
-- which copy it is that night. Every officer in the raid works out the same id for the same drop, so
-- their copies of the addon make one record between them, not one each.
function Loot.AutoId(itemId, player, at, n)
  return AutoPrefix(itemId, player) .. TLN.ServerDate("%Y%m%d", at - Loot.NIGHT_HOURS * 3600) .. "-" .. (n or 1)
end

-- True if another copy has already recorded (or an officer removed) this drop: the same item for the
-- same player within two minutes, whatever its id. Before 2.22 the night in the id was the UK's, so an
-- officer on an older version can give the same drop another id.
local function AlreadyRecorded(itemId, player, at)
  local prefix = AutoPrefix(itemId, player)
  for id, r in pairs(Store.All(COL)) do
    if id:sub(1, #prefix) == prefix and SameDrop(r, player, at) then return true end
  end
  return false
end

Loot.AUTO_WAIT = 5 -- an officer waits up to this many seconds before writing, so another's record can arrive first
-- A member waits longer, and more spread out, so an officer in the raid writes first and a raid full
-- of members doesn't all write the same drop at once: between MEMBER_WAIT[1] and MEMBER_WAIT[2] seconds.
Loot.MEMBER_WAIT = { 6, 20 }
Loot.MEMBER_QUALITY = 4 -- members record Epic and better, so the history's the same whoever's there

-- How long this copy waits before writing a drop.
function Loot.AutoWait()
  if TLN.IAmOfficer() then return math.random(1, Loot.AUTO_WAIT) end
  return Loot.MEMBER_WAIT[1] + math.random() * (Loot.MEMBER_WAIT[2] - Loot.MEMBER_WAIT[1])
end

-- Records a drop for the guild. Returns the id it means to use, or nil if it was a repeat. It's written
-- after a random wait (Loot.AutoWait), and only if nobody has written (or removed) that drop by then.
-- If a different drop already has that id (another player whose name looks the same in an id, or a
-- record someone sent to take it first), the next free copy number is used, which every copy works
-- out the same way.
function Loot.AutoRecord(link, player)
  local parsed, itemId = Loot.ParseLink(link)
  local who = TLN.Pretty(TLN.Clean(player, 48))
  if not parsed or not TLN.Key(who) then return nil end
  local now, seen = GetServerTime(), AutoSeen()
  for k, s in pairs(seen) do
    if type(s) ~= "table" or now - (s.at or 0) > DAY then seen[k] = nil end
  end
  local base = Loot.AutoId(itemId, who, now, 0) .. "|" .. TLN.Key(who) -- the id can't tell some names apart
  local s = seen[base]
  if s and now - s.at < 120 then return nil end -- the same drop announced again (rolls, master loot)
  local n = (s and s.n or 0) + 1
  seen[base] = { n = n, at = now }
  local id = Loot.AutoId(itemId, who, now, n)
  local current = TLN.Events and TLN.Events.Current()
  local fields = { item = parsed, player = who, source = Loot.CurrentSource(itemId, who), instance = Loot.CurrentPlace(),
    event = current and current.id or "", at = now, note = "" }
  C_Timer.After(Loot.AutoWait(), function()
    if not TLN.Active() or AlreadyRecorded(itemId, who, now) then return end
    while Store.All(COL)[id] do
      n = n + 1
      if n > MAX_COPIES then return end
      id = Loot.AutoId(itemId, who, now, n)
    end
    if (seen[base] or {}).at == now then seen[base].n = math.max(seen[base].n, n) end
    if Build(id, fields) then
      TLN.Print(who .. " got " .. parsed .. ". It's recorded in " .. TLN.TECH .. "Loot|r.")
    elseif TLN.IAmOfficer() then
      -- can't write yet (the roster hasn't loaded): keep it to record by hand. A member's copy leaves it
      -- to the others in the raid.
      local p = Loot.AddPending(parsed, who)
      if p then TLN.Print(who .. " got " .. parsed .. ". It's waiting in " .. TLN.TECH .. "Loot|r for you to record.") end
    end
  end)
  return id
end

---------------------------------------------------------------------------
-- Watching loot messages
---------------------------------------------------------------------------

-- Turns a game format string such as "%s receives loot: %s." into a Lua pattern.
local function ToPattern(fmt)
  local p = fmt:gsub("%%%d*%$?[sd]", "\001")
  p = p:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
  p = p:gsub("\001", "(.+)")
  return "^" .. p .. "$"
end

local patterns
local function Patterns()
  if patterns then return patterns end
  patterns = { others = {}, self = {} }
  -- Uses the game's own text, so it works in every language.
  for _, f in ipairs({ LOOT_ITEM_MULTIPLE or "%s receives loot: %sx%d.", LOOT_ITEM or "%s receives loot: %s." }) do
    table.insert(patterns.others, ToPattern(f))
  end
  for _, f in ipairs({ LOOT_ITEM_SELF_MULTIPLE or "You receive loot: %sx%d.", LOOT_ITEM_SELF or "You receive loot: %s." }) do
    table.insert(patterns.self, ToPattern(f))
  end
  return patterns
end

-- Who received the item in a loot message, or nil if the message isn't someone receiving loot.
function Loot.Looter(text)
  local p = Patterns()
  for _, pat in ipairs(p.self) do
    if text:match(pat) then return TLN.Me() end
  end
  for _, pat in ipairs(p.others) do
    local who = text:match(pat)
    if who then return who end
  end
end

-- A loot message: in a raid, in a group, a good drop is recorded (or, for an officer who's chosen to check
-- each one, kept in Waiting). Officers choose how good; members record Epic and better.
function Loot.OnLootMessage(text, looterArg)
  local s = TLN_DB and TLN_DB.settings
  if not s or not s.lootCapture or not IsInGroup() or not Loot.InRaid() then return end
  if type(text) ~= "string" or TLN.IsSecret(text) then return end
  local link = Loot.ParseLink(text)
  if not link then return end
  local officer = TLN.IAmOfficer()
  local q = Loot.Quality(link)
  if not q or q < (officer and s.lootQuality or Loot.MEMBER_QUALITY) then return end
  local who = Loot.Looter(text)
  if not who then return end
  if type(looterArg) == "string" and not TLN.IsSecret(looterArg) and looterArg ~= "" and who ~= TLN.Me()
    and (TLN.HasSurname(looterArg) or not TLN.HasSurname(who)) then
    who = looterArg -- unless it's only a first name and the message has the full one
  end
  if s.lootAuto or not officer then
    Loot.AutoRecord(link, who)
    return
  end
  local p = Loot.AddPending(link, who)
  if p then
    TLN.Print(p.player .. " got " .. link .. ". It's waiting in " .. TLN.TECH .. "Loot|r for you to record.")
  end
end

TLN.On("CHAT_MSG_LOOT", function(text, looter)
  Loot.OnLootMessage(text, looter)
end)

-- A new pull: whatever drops next isn't from the last boss.
TLN.On("ENCOUNTER_START", function()
  lastBoss = nil
end)

TLN.On("ENCOUNTER_END", function(_, name, _, _, success)
  if success == 1 and type(name) == "string" and not TLN.IsSecret(name) then
    lastBoss = { name = TLN.Clean(name, 60), at = GetServerTime(), instance = (Loot.CurrentPlace()) }
  end
end)

-- Leaving the instance (or moving to another one) forgets its last boss.
local function PlaceChanged()
  if lastBoss and lastBoss.instance ~= (Loot.CurrentPlace()) then lastBoss = nil end
end
TLN.On("PLAYER_ENTERING_WORLD", PlaceChanged)
TLN.On("ZONE_CHANGED_NEW_AREA", PlaceChanged)

-- The name of the unit (target or mouseover) whose GUID is guid, if it's not secret.
local function UnitWithGuid(guid)
  for _, unit in ipairs({ "target", "mouseover" }) do
    local g = TLN.Safe(UnitGUID, unit)
    if type(g) == "string" and g == guid then
      local name = Text(TLN.Safe(UnitName, unit), 60)
      if name ~= "" and name ~= UNKNOWNOBJECT then return name end
    end
  end
end

-- When I open a corpse, note which mob each item came from, so my own loot can name it.
function Loot.OnLootOpened()
  if not GetNumLootItems or not GetLootSlotLink or not GetLootSourceInfo then return end
  local now = GetServerTime()
  for id, m in pairs(looted) do
    if now - m.at > LOOTED_SECONDS then looted[id] = nil end
  end
  local n = TLN.Safe(GetNumLootItems)
  if type(n) ~= "number" then return end
  for slot = 1, math.min(n, 30) do
    local _, itemId = Loot.ParseLink(TLN.Safe(GetLootSlotLink, slot))
    local guid = TLN.Safe(GetLootSourceInfo, slot)
    if itemId and type(guid) == "string" then
      local name = UnitWithGuid(guid)
      if name then looted[itemId] = { name = name, at = now } end
    end
  end
end

TLN.On("LOOT_OPENED", function() Loot.OnLootOpened() end)

---------------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------------

TLN.AddCommand({ "loot" }, "loot [name]", "open the loot history, or list what someone has had recently", function(arg)
  if not arg or arg == "" then
    if ns.UI and ns.UI.Show then ns.UI.Show("loot") end
    return
  end
  local list = Loot.ForPlayer(arg)
  if #list == 0 then
    TLN.Print(TLN.Pretty(arg) .. " hasn't had any recorded loot in the last " .. Loot.HISTORY_DAYS .. " days.")
    return
  end
  TLN.Print(TLN.Pretty(arg) .. ": " .. #list .. " item(s) in the last " .. Loot.HISTORY_DAYS .. " days, alts included")
  for i = 1, math.min(8, #list) do
    local r = list[i]
    local place = Loot.PlaceText(r)
    TLN.Print("  " .. TLN.FormatDate(r.at) .. "  " .. Loot.ItemText(r) .. "  " .. r.player
      .. (place ~= "" and ("  ·  " .. place) or ""))
  end
end)
