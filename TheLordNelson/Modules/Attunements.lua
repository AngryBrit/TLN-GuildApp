-- The Lord Nelson – guild addon
-- Attunements: which raids each character can enter, checked automatically.
--
-- A client can only check its own character, so each member's addon checks itself (completed
-- quests, items carried in bags, achievements) and shares the result on its profile (the `att`
-- field). Officers decide what's checked: Onyxia's Lair is built in, and they can edit it or add
-- raids as WoW Forever releases them. A character is attuned if any one check passes, so Alliance
-- and Horde quests can sit side by side.

local ADDON, ns = ...
local TLN = ns.TLN
local Store = ns.Store

local AT = TLN.RegisterModule("Attunements", {})
local COL = "attunements"

AT.MAX_QUESTS, AT.MAX_ITEMS = 20, 10

-- Built in. Of WoW Forever's launch raids (The Barrow Deeps, Hyjal Summit and Onyxia's Lair), only
-- Onyxia's Lair needs an attunement: the quest chain that ends with a Drakefire Amulet (item 16309),
-- which raiders carry in their bags. Either counts: the chain's last quest, done (6502 for the
-- Alliance, "Drakefire Amulet"; 6602 for the Horde, "Blood of the Black Dragon Champion"), or the
-- amulet in their bags. A record in the collection with the same id replaces a built-in one; a
-- removed record (tombstone) hides it.
AT.DEFAULTS = {
  { id = "std-ony", name = "Onyxia's Lair", short = "Ony", quests = "6502,6602", items = "16309", achievement = 0, order = 10 },
}
local DEFAULT_BY_ID = {}
for _, d in ipairs(AT.DEFAULTS) do DEFAULT_BY_ID[d.id] = d end

function AT.IsBuiltIn(id) return DEFAULT_BY_ID[id] ~= nil end

---------------------------------------------------------------------------
-- Collection
---------------------------------------------------------------------------

-- "7848, 6602 x" -> "7848,6602": whole numbers only, no repeats, at most max.
function AT.IdList(v, max)
  local out, seen = {}, {}
  for n in tostring(v or ""):gmatch("%d+") do
    local id = tonumber(n)
    if id and id > 0 and id < 1e9 and not seen[id] and #out < max then
      seen[id] = true
      out[#out + 1] = id
    end
  end
  return table.concat(out, ",")
end

function AT.Ids(csv)
  local out = {}
  for n in tostring(csv or ""):gmatch("%d+") do out[#out + 1] = tonumber(n) end
  return out
end

-- A short name for the roster column: the one given, or the name's initials ("Blackwing Lair" -> "BL").
local function ShortOf(short, name)
  short = TLN.Clean(short, 8)
  if short ~= "" then return short end
  local t = {}
  for w in name:gsub("'", ""):gmatch("%w+") do t[#t + 1] = w:sub(1, 1):upper() end
  return table.concat(t):sub(1, 4)
end

local function Sanitize(r)
  local name = TLN.Clean(r.name, 40)
  -- Spaces are allowed: officers with surnames made ids like "collingwud ashford-..." before 2.12.0.
  if name == "" or type(r.id) ~= "string" or not r.id:match("^[%w%-_: ]+$") or #r.id > 48 then return nil end
  return {
    id = r.id, name = name, short = ShortOf(r.short, name),
    quests = AT.IdList(r.quests, AT.MAX_QUESTS), items = AT.IdList(r.items, AT.MAX_ITEMS),
    achievement = math.max(0, math.min(1e9, math.floor(tonumber(r.achievement) or 0))),
    order = math.max(0, math.min(999, math.floor(tonumber(r.order) or 100))),
    updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy, deleted = r.deleted,
  }
end

local QueueCheck -- below

Store.Register(COL, { code = "at", write = "officer", sanitize = Sanitize,
  onChange = function() QueueCheck() end })

---------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------

-- Every attunement in use, built-in ones first unless officers changed the order.
function AT.List()
  local all = Store.All(COL)
  local out = {}
  for _, d in ipairs(AT.DEFAULTS) do
    if not all[d.id] then out[#out + 1] = d end
  end
  for _, r in pairs(all) do
    if not r.deleted then out[#out + 1] = r end
  end
  table.sort(out, function(a, b)
    if a.order ~= b.order then return a.order < b.order end
    return a.name < b.name
  end)
  return out
end

function AT.Get(id)
  if not id or id == "" then return nil end
  local r = Store.All(COL)[id]
  if r then return not r.deleted and r or nil end
  return DEFAULT_BY_ID[id]
end

-- Built-in attunements officers have removed.
function AT.Hidden()
  local out, all = {}, Store.All(COL)
  for _, d in ipairs(AT.DEFAULTS) do
    if all[d.id] and all[d.id].deleted then out[#out + 1] = d end
  end
  return out
end

-- What's checked, in words: "quest 7761, or item 16309".
function AT.ChecksText(a)
  local t = {}
  for _, id in ipairs(AT.Ids(a.quests)) do t[#t + 1] = "quest " .. id end
  for _, id in ipairs(AT.Ids(a.items)) do t[#t + 1] = "item " .. id end
  if (a.achievement or 0) > 0 then t[#t + 1] = "achievement " .. a.achievement end
  return table.concat(t, ", or ")
end

-- A character's status from their shared profile: true, false, or nil if not known.
function AT.Status(name, id)
  local p = TLN.Profiles.Get(name)
  if not p or p.att == nil then return nil end
  for x in p.att:gmatch("[^,]+") do
    if x == id then return true end
  end
  return false
end

-- Short names of what a character is attuned to ("MC, Ony"), "" for none, nil if not known.
function AT.ShortText(name)
  local p = TLN.Profiles.Get(name)
  if not p or p.att == nil then return nil end
  local t = {}
  for _, a in ipairs(AT.List()) do
    if AT.Status(name, a.id) then t[#t + 1] = a.short end
  end
  return table.concat(t, ", ")
end

-- A picture for an attunement, from the game: its achievement's icon, else the icon of the first item
-- it needs (for Onyxia's Lair, the Drakefire Amulet), else a key.
local KEY_ICON = "Interface\\Icons\\INV_Misc_Key_03"
local function GameIcon(v)
  if TLN.IsSecret(v) then return nil end
  if type(v) == "number" and v > 0 then return v end
  if type(v) == "string" and v:match("^[%w\\_%-%.]+$") then return v end
  return nil
end
function AT.Icon(a)
  if (a.achievement or 0) > 0 and GetAchievementInfo then
    -- id, name, points, completed, month, day, year, description, flags, icon
    local ok, _, _, _, _, _, _, _, _, _, icon = pcall(GetAchievementInfo, a.achievement)
    if ok and GameIcon(icon) then return GameIcon(icon) end
  end
  local itemIcon = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
  for _, id in ipairs(AT.Ids(a.items)) do
    local icon = itemIcon and GameIcon(TLN.Safe(itemIcon, id))
    if icon then return icon end
  end
  return KEY_ICON
end

-- The icons of what a character is attuned to, for the roster: "" for none, nil if not known.
function AT.Icons(name, size)
  local p = TLN.Profiles.Get(name)
  if not p or p.att == nil then return nil end
  local s = size or 18
  local t = {}
  for _, a in ipairs(AT.List()) do
    if AT.Status(name, a.id) then t[#t + 1] = "|T" .. AT.Icon(a) .. ":" .. s .. ":" .. s .. "|t" end
  end
  return table.concat(t, " ")
end

---------------------------------------------------------------------------
-- Checking my own character
---------------------------------------------------------------------------

local function QuestDone(id)
  local fn = (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or IsQuestFlaggedCompleted
  return fn and TLN.Safe(fn, id) == true
end

-- Carried in bags: raid entrances look in your bags, not your bank.
local function ItemCount(id, includeBank)
  local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
  local n = fn and TLN.Safe(fn, id, includeBank)
  return type(n) == "number" and n or 0
end
local function HaveItem(id) return ItemCount(id, false) > 0 end

-- An item the attunement needs that's in my bank but not my bags, or nil.
function AT.InBank(a)
  for _, id in ipairs(AT.Ids(a.items)) do
    if ItemCount(id, false) == 0 and ItemCount(id, true) > 0 then return id end
  end
end

local function AchievementDone(id)
  if not GetAchievementInfo then return false end
  local _, _, _, done = TLN.Safe(GetAchievementInfo, id)
  return done == true
end

-- How my character meets an attunement: "quest", id (or "item" / "achievement"), or nil.
function AT.Check(a)
  for _, id in ipairs(AT.Ids(a.quests)) do if QuestDone(id) then return "quest", id end end
  for _, id in ipairs(AT.Ids(a.items)) do if HaveItem(id) then return "item", id end end
  if (a.achievement or 0) > 0 and AchievementDone(a.achievement) then return "achievement", a.achievement end
  return nil
end

local function CanCheck()
  return (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or IsQuestFlaggedCompleted
    or (C_Item and C_Item.GetItemCount) or GetItemCount or GetAchievementInfo
end

-- The ids of everything my character is attuned to, as shared on my profile; nil if the game
-- can't tell us.
function AT.MineText()
  if not CanCheck() then return nil end
  local ids = {}
  for _, a in ipairs(AT.List()) do
    if AT.Check(a) then ids[#ids + 1] = a.id end
  end
  return TLN.Profiles.CleanAtt(table.concat(ids, ","))
end

-- Checks again shortly after something that might change it, and shares it if it did.
local pending = false
QueueCheck = function()
  if pending or not C_Timer then return end
  pending = true
  C_Timer.After(5, function()
    pending = false
    if not TLN_DB or not TLN.Active() then return end
    local p = TLN.Profiles.Mine()
    if not p or p.att ~= AT.MineText() then TLN.Profiles.RefreshFromGame() end
  end)
end
AT.QueueCheck = function() QueueCheck() end

local function UsesItems()
  for _, a in ipairs(AT.List()) do if a.items ~= "" then return true end end
  return false
end

TLN.On("QUEST_TURNED_IN", function() QueueCheck() end)
TLN.On("ACHIEVEMENT_EARNED", function() QueueCheck() end)
TLN.On("BAG_UPDATE_DELAYED", function() if UsesItems() then QueueCheck() end end)

---------------------------------------------------------------------------
-- Changes (officers)
---------------------------------------------------------------------------

-- Adds (id nil) or edits an attunement. fields: name, short, quests, items, achievement.
function AT.Save(id, fields)
  if not TLN.IAmOfficer() then return nil, "Only officers can change attunements." end
  local name = TLN.Clean(fields.name, 40)
  if name == "" then return nil, "Give the raid's name." end
  local quests, items = AT.IdList(fields.quests, AT.MAX_QUESTS), AT.IdList(fields.items, AT.MAX_ITEMS)
  local achievement = math.max(0, math.floor(tonumber(fields.achievement) or 0))
  if quests == "" and items == "" and achievement == 0 then
    return nil, "Add a quest, an item or an achievement to check."
  end
  local existing = AT.Get(id)
  local order = existing and existing.order
  if not order then
    order = 0
    for _, a in ipairs(AT.List()) do order = math.max(order, a.order) end
    order = order + 10
  end
  local r = Store.Put(COL, id or Store.NewId(), {
    name = name, short = ShortOf(fields.short, name), quests = quests, items = items, achievement = achievement,
    order = math.min(999, order),
  })
  if r then QueueCheck() end
  return r
end

function AT.Remove(id)
  if not TLN.IAmOfficer() then TLN.Print("Only officers can change attunements.") return nil end
  local a = AT.Get(id)
  if not a then return nil end
  local r = {}
  for k, v in pairs(a) do r[k] = v end
  r.deleted = true
  return Store.Put(COL, id, r)
end

-- Brings back the built-in attunements officers removed. Returns how many.
function AT.RestoreBuiltIn()
  if not TLN.IAmOfficer() then return 0 end
  local n = 0
  for _, d in ipairs(AT.Hidden()) do
    local r = {}
    for k, v in pairs(d) do r[k] = v end
    if Store.Put(COL, d.id, r) then n = n + 1 end
  end
  if n > 0 then QueueCheck() end
  return n
end

---------------------------------------------------------------------------
-- Chat commands
---------------------------------------------------------------------------

local function PrintMine()
  local list = AT.List()
  if #list == 0 then TLN.Print("No attunements are set up.") return end
  TLN.Print("Your attunements on this character:")
  for _, a in ipairs(list) do
    local how, id = AT.Check(a)
    if how then
      -- Attuned by a quest, but the item the entrance looks for is in the bank: say so.
      local banked = how ~= "item" and AT.InBank(a)
      TLN.Print("  " .. TLN.TECH .. a.name .. "|r: yes (" .. how .. " " .. id .. ")"
        .. (banked and (". Item " .. banked .. " is in your bank: carry it in your bags to get in.") or ""))
    elseif AT.InBank(a) then
      TLN.Print("  " .. TLN.TECH .. a.name .. "|r: no. Item " .. AT.InBank(a) .. " is in your bank: carry it in your bags to get in.")
    else
      TLN.Print("  " .. TLN.TECH .. a.name .. "|r: no. Checks " .. AT.ChecksText(a) .. ".")
    end
  end
end

-- Lists the quests in my quest log with their ids, to find a new raid's attunement quest.
local function PrintQuests()
  if not C_QuestLog or not C_QuestLog.GetNumQuestLogEntries or not C_QuestLog.GetInfo then
    TLN.Print("The game didn't give a quest list.")
    return
  end
  local n = TLN.Safe(C_QuestLog.GetNumQuestLogEntries) or 0
  local shown = 0
  for i = 1, n do
    local info = TLN.Safe(C_QuestLog.GetInfo, i)
    if type(info) == "table" and not info.isHeader and info.questID and info.title then
      if shown == 0 then TLN.Print("Quests in your log, with their ids:") end
      TLN.Print("  " .. TLN.TECH .. info.questID .. "|r  " .. TLN.Clean(info.title, 80))
      shown = shown + 1
    end
  end
  if shown == 0 then TLN.Print("Your quest log is empty.") end
end

TLN.AddCommand({ "attune", "attunements" }, "attune [quests]",
  "your raid attunements, or the ids of the quests in your log", function(rest)
    if strlower(TLN.Clean(rest, 20)) == "quests" then PrintQuests() else PrintMine() end
  end)
