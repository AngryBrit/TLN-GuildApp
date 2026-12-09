-- The Lord Nelson – guild addon
-- Loot: a history of who got what. Officers record it. While an officer is in a group, good drops
-- are collected into a pending list on their own client, ready to confirm or dismiss.

local ADDON, ns = ...
local TLN = ns.TLN
local Store = ns.Store

local Loot = TLN.RegisterModule("Loot", {})
local COL = "loot"

local DAY = 86400
local KEEP_DAYS = 365
local PENDING_DAYS = 7
local BOSS_MINUTES = 15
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
  local q = math.floor(tonumber(r.quality) or 1)
  return {
    id = r.id, link = link or "", item = item, itemId = itemId or 0, quality = math.max(0, math.min(8, q)),
    player = player, source = TLN.Clean(r.source, 60), event = TLN.Clean(r.event, 80),
    at = tonumber(r.at) or tonumber(r.updated) or 0, note = TLN.Clean(r.note, 100), author = TLN.Clean(r.author, 48),
    updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy, deleted = r.deleted,
  }
end

Store.Register(COL, { code = "lo", write = "officer", sanitize = Sanitize,
  expired = function(r, now) return (r.at or r.updated or 0) < now - KEEP_DAYS * DAY end })

---------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------

function Loot.Get(id) return Store.Get(COL, id) end

-- What to show for an item: its link if we have one, otherwise its name in brackets.
function Loot.ItemText(r)
  if r.link and r.link ~= "" then return r.link end
  return "[" .. (r.item or "?") .. "]"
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
      or strlower(r.source):find(s, 1, true) or strlower(r.note):find(s, 1, true)) and true or false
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

---------------------------------------------------------------------------
-- Changes (officers)
---------------------------------------------------------------------------

-- Records (id nil) or edits loot. fields: item (link or name), player, source, event, at, note.
function Loot.Save(id, fields)
  if not TLN.IAmOfficer() then return nil, "Only officers can record loot." end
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
  r.event = TLN.Clean(fields.event, 80)
  r.at = tonumber(fields.at) or r.at or GetServerTime()
  r.note = TLN.Clean(fields.note, 100)
  r.author = r.author or TLN.Me()
  return Store.Put(COL, id or Store.NewId(), r)
end

function Loot.Delete(id)
  if not TLN.IAmOfficer() then TLN.Print("Only officers can remove loot.") return end
  Store.Delete(COL, id)
end

---------------------------------------------------------------------------
-- Pending loot (this client only, never shared)
---------------------------------------------------------------------------

local lastBoss -- { name, at }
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

-- Where the loot probably came from: the boss killed in the last few minutes, otherwise the instance.
function Loot.CurrentSource()
  local now = GetServerTime()
  if lastBoss and now - lastBoss.at <= BOSS_MINUTES * 60 then return lastBoss.name end
  if IsInInstance and TLN.Safe(IsInInstance) and GetRealZoneText then
    local zone = TLN.Safe(GetRealZoneText)
    if type(zone) == "string" then return TLN.Clean(zone, 60) end
  end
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
  local p = {
    pid = now .. "-" .. pendingCounter, link = parsed, item = name, itemId = itemId, quality = Loot.Quality(parsed),
    player = who, source = Loot.CurrentSource(), event = current and current.id or "", at = now,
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
function Loot.ConfirmPending(pid, fields)
  local p = Loot.GetPending(pid)
  if not p then return nil, "That drop is no longer waiting." end
  local merged = { item = p.link, player = p.player, source = p.source, event = p.event, at = p.at }
  for k, v in pairs(fields or {}) do merged[k] = v end
  local r, err = Loot.Save(nil, merged)
  if r then Loot.DismissPending(pid) end
  return r, err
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

function Loot.OnLootMessage(text, looterArg)
  local s = TLN_DB and TLN_DB.settings
  if not s or not s.lootCapture or not TLN.IAmOfficer() or not IsInGroup() then return end
  if type(text) ~= "string" or TLN.IsSecret(text) then return end
  local link = Loot.ParseLink(text)
  if not link then return end
  local q = Loot.Quality(link)
  if not q or q < (s.lootQuality or 4) then return end
  local who = Loot.Looter(text)
  if not who then return end
  if type(looterArg) == "string" and looterArg ~= "" and not TLN.IsSecret(looterArg) and who ~= TLN.Me() then
    who = looterArg
  end
  local p = Loot.AddPending(link, who)
  if p then
    TLN.Print(p.player .. " got " .. link .. ". It's waiting in " .. TLN.TECH .. "Loot|r for you to record.")
  end
end

TLN.On("CHAT_MSG_LOOT", function(text, looter)
  Loot.OnLootMessage(text, looter)
end)

TLN.On("ENCOUNTER_END", function(_, name, _, _, success)
  if success == 1 and type(name) == "string" and not TLN.IsSecret(name) then
    lastBoss = { name = TLN.Clean(name, 60), at = GetServerTime() }
  end
end)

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
    TLN.Print("  " .. TLN.FormatDate(r.at) .. "  " .. Loot.ItemText(r) .. "  " .. r.player
      .. (r.source ~= "" and ("  ·  " .. r.source) or ""))
  end
end)
