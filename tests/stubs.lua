-- Minimal stand-ins for the WoW API so the addon's logic (Core + Modules) can run outside the game.
-- UI files aren't loaded in tests.

CHECKS = 0
function check(cond, msg)
  if not cond then error("FAILED: " .. msg, 2) end
  CHECKS = CHECKS + 1
end

-- Time ------------------------------------------------------------------
NOW = 1765000000
function SetNow(t) NOW = t end
function GetServerTime() return math.floor(NOW) end -- whole seconds, as in the game; GetTime has fractions
function GetTime() return NOW end
-- The realm's clock: REALM_LEAD seconds ahead of GMT, read through REALM_API, "local"
-- (C_DateAndTime.GetServerTimeLocal), "game" (GetGameTime) or "both". With no lead the game doesn't
-- say. REALM_LOCAL_RAW makes GetServerTimeLocal give that instead (a bad reading, such as 0).
REALM_LEAD, REALM_API, REALM_LOCAL_RAW = nil, "local", nil
C_DateAndTime = { GetServerTimeLocal = function()
  if REALM_LOCAL_RAW then return REALM_LOCAL_RAW end
  if REALM_LEAD and (REALM_API == "local" or REALM_API == "both") then return NOW + REALM_LEAD end
end }
function GetGameTime()
  if not (REALM_LEAD and (REALM_API == "game" or REALM_API == "both")) then return nil end
  local d = os.date("!*t", NOW + REALM_LEAD)
  return d.hour, d.min
end
-- The test VM's os.date only does "!" (GMT) for "!*t", so format GMT strings from that table here.
local DAYS = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }
local MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October",
  "November", "December" }
function date(f, t)
  if type(f) == "string" and f:sub(1, 1) == "!" and f ~= "!*t" then
    local d = os.date("!*t", t)
    return (f:sub(2):gsub("%%(.)", function(c)
      if c == "Y" then return string.format("%04d", d.year) end
      if c == "m" then return string.format("%02d", d.month) end
      if c == "d" then return string.format("%02d", d.day) end
      if c == "H" then return string.format("%02d", d.hour) end
      if c == "M" then return string.format("%02d", d.min) end
      if c == "S" then return string.format("%02d", d.sec) end
      if c == "w" then return tostring(d.wday - 1) end
      if c == "A" then return DAYS[d.wday] end
      if c == "a" then return DAYS[d.wday]:sub(1, 3) end
      if c == "B" then return MONTHS[d.month] end
      if c == "b" then return MONTHS[d.month]:sub(1, 3) end
      if c == "%" then return "%" end
      error("date stub: %" .. c .. " isn't supported")
    end))
  end
  return os.date(f, t)
end

-- Lua 5.1 globals the game provides --------------------------------------
strlower = string.lower
unpack = unpack or table.unpack
tinsert = table.insert
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
UNKNOWNOBJECT = "Unknown"
SlashCmdList = {}
UISpecialFrames = {}
function geterrorhandler() return function(e) error(e, 0) end end

PRINTS = {}
function print(...)
  local parts = {}
  for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
  PRINTS[#PRINTS + 1] = table.concat(parts, " ")
end
function Printed(pattern)
  for _, p in ipairs(PRINTS) do if p:find(pattern) then return true end end
  return false
end

-- Timers ---------------------------------------------------------------------
-- A test clock: each timer runs when it's due, soonest first (two due together run in the order they
-- were set), and the time moves on to each as it runs, as it does in the game.
--   Advance(seconds)  runs what falls due in that time, leaving the clock that much later
--   RunTimers()       runs everything waiting, however far off, so the clock ends at the last one
-- Both leave NOW on a whole second, so a test can use it as a record's time.
local timers, timerSeq = {}, 0
local function SetTimer(delay, fn)
  timerSeq = timerSeq + 1
  timers[#timers + 1] = { due = NOW + math.max(0, delay or 0), seq = timerSeq, fn = fn }
end
C_Timer = {
  After = SetTimer,
  NewTimer = function(delay, fn)
    local t = { cancelled = false }
    function t:Cancel() self.cancelled = true end
    SetTimer(delay, function() if not t.cancelled then fn() end end)
    return t
  end,
  NewTicker = function() return { Cancel = function() end } end, -- tests call the ticked function directly
}
-- Runs the soonest timer due by `limit` (any, if nil). Returns false if there isn't one.
local function RunNext(limit)
  local best
  for i, t in ipairs(timers) do
    local b = best and timers[best]
    if (not limit or t.due <= limit) and (not b or t.due < b.due or (t.due == b.due and t.seq < b.seq)) then best = i end
  end
  if not best then return false end
  local t = table.remove(timers, best)
  NOW = math.max(NOW, t.due)
  t.fn()
  return true
end
function Advance(seconds)
  local stop = NOW + seconds
  while RunNext(stop) do end
  NOW = math.ceil(math.max(NOW, stop))
end
function RunTimers()
  local n = 0
  while RunNext() do
    n = n + 1
    if n >= 100000 then error("RunTimers: timers keep setting more timers", 2) end
  end
  NOW = math.ceil(NOW)
end

-- Frames and events -------------------------------------------------------------
local eventFrames = {}
function CreateFrame()
  local f = { events = {} }
  function f:RegisterEvent(e) self.events[e] = true end
  function f:UnregisterEvent(e) self.events[e] = nil end
  function f:SetScript(name, fn) if name == "OnEvent" then self.onEvent = fn end end
  eventFrames[#eventFrames + 1] = f
  return f
end
function FireEvent(event, ...)
  for _, f in ipairs(eventFrames) do
    if f.events[event] and f.onEvent then f.onEvent(f, event, ...) end
  end
end

-- Player and guild ------------------------------------------------------------------
ME, MY_RANK = "Officerguy Steele", 1
ROSTER = {
  { "Officerguy Steele-", 1, true }, { "Memberlass Hart-", 4, true }, { "Otherofficer Quayle-", 0, false }, { "Altylass Hart-", 4, false },
}
function SetMe(name, rank) ME, MY_RANK = name, rank end

-- As in WoW Forever, UnitName gives a player's first name, then their surname (nil if they have none).
-- For "player" it gives ME whole, so SetMe can switch character mid-test; the tests of finding my full
-- name in the roster set ME to a first name.
local function FirstAndSurname(full)
  if not full then return nil end
  local first, surname = full:match("^(%S+) (.+)$")
  return first or full, surname
end
function UnitName(u) if u == "player" then return ME end end
function UnitClass(u) if u == "player" then return "Warrior", "WARRIOR" end end
function UnitLevel(u) if u == "player" then return 60 end end
-- Set GUILD_NAME to pretend to be in another guild, nil for no guild, or "" for "not loaded yet".
GUILD_NAME = "The Lord Nelson"
function IsInGuild() return GUILD_NAME ~= nil end
function GetGuildInfo(u)
  if u == "player" and GUILD_NAME then
    if GUILD_NAME == "" then return nil end
    return GUILD_NAME, "Rank", MY_RANK
  end
end
function GetNumGuildMembers() return #ROSTER end
function GetGuildRosterInfo(i)
  local r = ROSTER[i]
  return r[1], "Rank " .. r[2], r[2], 60, "Warrior", "Stormwind", "", "", r[3], 0, "WARRIOR",
    0, 0, false, false, 0, r[4] -- r[4]: character ID (guid)
end
function GetNormalizedRealmName() return "Realm" end
function GetGuildRosterLastOnline() return 0, 0, 2, 0 end
C_GuildInfo = { GuildRoster = function() end }

-- Group: set GROUP = { "Name", … } (other members) and IN_RAID to simulate a group.
GROUP, IN_RAID = {}, false
function IsInGroup() return #GROUP > 0 end
function IsInRaid() return IN_RAID and #GROUP > 0 end
function GetNumSubgroupMembers() return #GROUP end
function GetNumGroupMembers() return #GROUP > 0 and #GROUP + 1 or 0 end
function GetRaidRosterInfo(i) -- raid1 is the player in this stub
  if i == 1 then return ME end
  return GROUP[i - 1]
end
function UnitExists(u) return u == "player" or (u == "target" and TARGET ~= nil) or (u:match("^party(%d)$") and GROUP[tonumber(u:match("%d"))]) ~= nil end
function UnitIsPlayer() return true end
function UnitIsUnit(a, b) return a == b or (b == "player" and a == "raid1") end
local baseUnitName = UnitName
function UnitName(u)
  local i = u:match("^party(%d)$")
  if i then return FirstAndSurname(GROUP[tonumber(i)]) end
  return baseUnitName(u)
end
INVITED = {}
C_PartyInfo = {
  InviteUnit = function(name) INVITED[#INVITED + 1] = name end,
  ConvertToRaid = function() IN_RAID = true end,
}
time = os.time

-- Instances: set ZONE to pretend to be inside one (a raid, unless INSTANCE_TYPE says otherwise).
ZONE, INSTANCE_TYPE, DIFFICULTY = nil, "raid", "Normal"
function IsInInstance() return ZONE ~= nil end
function GetRealZoneText() return ZONE or "Stormwind City" end
function GetInstanceInfo()
  if not ZONE then return "Stormwind City", "none", 0, "", 0 end
  return ZONE, INSTANCE_TYPE, 14, DIFFICULTY, 20
end

-- Target and loot window: set TARGET = { guid, name } (and player = true for a player, whose name the
-- game gives in two parts) and LOOT_WINDOW = { { link, sourceGuid }, … }.
TARGET, LOOT_WINDOW = nil, {}
MY_GUID = nil
function UnitGUID(u)
  if u == "player" then return MY_GUID end
  if u == "target" and TARGET then return TARGET.guid end
end
local unitNameWithParty = UnitName
function UnitName(u)
  if u == "target" then
    if TARGET and TARGET.player then return FirstAndSurname(TARGET.name) end
    return TARGET and TARGET.name
  end
  return unitNameWithParty(u)
end
function GetNumLootItems() return #LOOT_WINDOW end
function GetLootSlotLink(i) return LOOT_WINDOW[i] and LOOT_WINDOW[i][1] end
function GetLootSourceInfo(i) if LOOT_WINDOW[i] then return LOOT_WINDOW[i][2], 1 end end

-- Sounds: PLAYED lists the sound ids played. This client has every sound but the map ping.
SOUNDKIT = { RAID_WARNING = 8959, READY_CHECK = 8960, ALARM_CLOCK_WARNING_3 = 12889, UI_RAID_BOSS_WHISPER_WARNING = 37666,
  TELL_MESSAGE = 3081, IG_PLAYER_INVITE = 880 }
PLAYED = {}
function PlaySound(id, channel) PLAYED[#PLAYED + 1] = id end
-- Sound files: PLAYED_FILES lists the names played ("move" for ...\sounds\move.ogg).
PLAYED_FILES = {}
function PlaySoundFile(path, channel) PLAYED_FILES[#PLAYED_FILES + 1] = path:match("([%w_]+)%.ogg$") or path end

-- Attunements: add ids to QUESTS_DONE, ITEMS_HELD (bags), ITEMS_BANKED and ACHIEVEMENTS_DONE. QUEST_LOG lists
-- { questID, title } in the quest log.
QUESTS_DONE, ITEMS_HELD, ITEMS_BANKED, ACHIEVEMENTS_DONE, QUEST_LOG = {}, {}, {}, {}, {}
C_QuestLog = {
  IsQuestFlaggedCompleted = function(id) return QUESTS_DONE[id] == true end,
  GetNumQuestLogEntries = function() return #QUEST_LOG end,
  GetInfo = function(i) local q = QUEST_LOG[i] return q and { questID = q[1], title = q[2], isHeader = false } end,
}
C_Item = { GetItemCount = function(id, bank) return (ITEMS_HELD[id] or 0) + (bank and ITEMS_BANKED[id] or 0) end }
function GetAchievementInfo(id) return id, "Achievement " .. id, 10, ACHIEVEMENTS_DONE[id] == true end

-- Combat: set IN_COMBAT to pretend to be fighting.
IN_COMBAT = false
function InCombatLockdown() return IN_COMBAT end

-- Secret values: put a value in SECRETS to make issecretvalue report it as secret.
SECRETS = {}
function issecretvalue(v) return SECRETS[v] == true end

PROFS = { "Mining", "Blacksmithing" }
function GetProfessions() return 1, 2, nil, nil, nil end
function GetProfessionInfo(i) return PROFS[i], nil, 150, 300 end

-- Professions: set TRADE = { name, skill, max, known = { [id] = true }, all = { ids } } to open a window.
SPELLS = {}
C_Spell = { GetSpellName = function(id) return SPELLS[id] end }
TRADE, TRADE_LINKED = nil, false
C_TradeSkillUI = {
  IsTradeSkillReady = function() return TRADE ~= nil end,
  IsTradeSkillLinked = function() return TRADE_LINKED end,
  GetBaseProfessionInfo = function()
    return TRADE and { professionName = TRADE.name, skillLevel = TRADE.skill, maxSkillLevel = TRADE.max } or nil
  end,
  GetAllRecipeIDs = function() return TRADE and TRADE.all or {} end,
  GetRecipeInfo = function(id)
    return { learned = TRADE.known[id] == true, name = SPELLS[id], categoryID = TRADE.catOf and TRADE.catOf[id] }
  end,
  -- TRADE.categories = { [id] = { name, parentCategoryID, hasProgressBar, subs = { ids } } }, TRADE.top = { ids }
  GetCategories = function() return unpack(TRADE and TRADE.top or {}) end,
  GetSubCategories = function(id) return unpack(TRADE.categories[id] and TRADE.categories[id].subs or {}) end,
  GetCategoryInfo = function(id) return TRADE.categories and TRADE.categories[id] end,
  GetRecipeSchematic = function(id) return CRAFTS[id] and { outputItemID = CRAFTS[id] } or { outputItemID = nil } end,
}
CRAFTS = {} -- recipe id -> item id it makes
C_Item.GetItemInfo = function(id) return "Item " .. id, "|cff1eff00|Hitem:" .. id .. "::::|h[Item " .. id .. "]|h|r" end

-- Worn gear: EQUIPPED[slot] = { item id, enchant id, item level }. AVERAGE_ILVL is what the character
-- window shows (nil: the game doesn't say).
EQUIPPED, AVERAGE_ILVL = {}, nil
function GetInventoryItemID(unit, slot) return unit == "player" and EQUIPPED[slot] and EQUIPPED[slot][1] or nil end
function GetInventoryItemLink(unit, slot)
  local e = unit == "player" and EQUIPPED[slot]
  if e then return "|cffa335ee|Hitem:" .. e[1] .. ":" .. e[2] .. "::::::::60:::::|h[Item " .. e[1] .. "]|h|r" end
end
C_Item.GetDetailedItemLevelInfo = function(link)
  local id = tonumber(tostring(link):match("item:(%d+)"))
  for _, e in pairs(EQUIPPED) do if e[1] == id then return e[3] end end
end
function GetAverageItemLevel() if AVERAGE_ILVL then return AVERAGE_ILVL + 3, AVERAGE_ILVL end return 0, 0 end
GUILD_INVITES = {}
C_GuildInfo.Invite = function(name) GUILD_INVITES[#GUILD_INVITES + 1] = name end

-- Right-click menus: RightClick(which, context) opens the menu the game would and returns what the addon
-- added to it, as { text, fn, items }, or nil if that's nothing.
local menuMods = {}
Menu = { ModifyMenu = function(tag, fn) menuMods[tag] = menuMods[tag] or {} table.insert(menuMods[tag], fn) end }
local MenuNode
function MenuNode(text, fn)
  local n = { text = text, fn = fn, items = {} }
  function n:CreateButton(t, f) local c = MenuNode(t, f) table.insert(self.items, c) return c end
  function n:CreateTitle(t) return self:CreateButton(t) end
  function n:CreateDivider() end
  function n:Find(t) for _, c in ipairs(self.items) do if c.text == t then return c end end end
  return n
end
function RightClick(which, context)
  local root = MenuNode("root")
  for _, fn in ipairs(menuMods["MENU_UNIT_" .. which] or {}) do fn(nil, root, context) end
  return #root.items > 0 and root or nil
end
function GetZoneText() return ZONE or "Stormwind City" end

-- Addon messages -------------------------------------------------------------------------
SENT = {}
C_ChatInfo = {
  RegisterAddonMessagePrefix = function() end,
  SendAddonMessage = function(prefix, msg, channel, target)
    SENT[#SENT + 1] = { prefix = prefix, msg = msg, channel = channel, target = target }
    return 0
  end,
}
Enum = { SendAddonMessageResult = { Success = 0, AddonMessageThrottle = 3, ChannelThrottle = 8, NotInGuild = 10,
  AddOnMessageLockdown = 11 } }

-- Loading -------------------------------------------------------------------------------------
function LoadAddon()
  local ns = {}
  for _, path in ipairs(ADDON_FILES) do
    local chunk = assert(loadfile(path))
    chunk("TheLordNelson", ns)
  end
  return ns
end

-- Logs out: every copy of the addon loaded so far stops hearing events and its timers are dropped, so
-- LoadAddon and Boot can start a new session (pass Boot the TLN_DB to keep).
function EndSession()
  for i = #eventFrames, 1, -1 do eventFrames[i] = nil end
  for i = #timers, 1, -1 do timers[i] = nil end
end

-- Loads saved data, logs in and loads the guild roster.
function Boot(db)
  TLN_DB = db
  FireEvent("ADDON_LOADED", "TheLordNelson")
  FireEvent("PLAYER_LOGIN")
  FireEvent("PLAYER_ENTERING_WORLD")
  FireEvent("GUILD_ROSTER_UPDATE")
end

-- Delivers a record from another player, the way the addon would receive it. A whispered record is a
-- catch-up relay, so the sender is made a catch-up peer first (use DeliverRaw to skip that).
function Receive(ns, col, id, rec, channel, sender)
  if channel == "WHISPER" then ns.Sync.AddPeer(sender) end
  DeliverRaw(ns, col, id, rec, channel, sender)
end

function DeliverRaw(ns, col, id, rec, channel, sender)
  local def = ns.Store.Def(col)
  for _, msg in ipairs(ns.Sync.Chunks(ns.Sync.Encode(def, id, rec))) do
    ns.Sync.OnAddonMessage("TLN", msg, channel, sender)
  end
end

-- Has an online member answer our login catch-up with nothing new, so this copy counts as caught up.
function CatchUp(ns, answerer)
  Advance(20) -- the request goes out 15 seconds after login
  ns.Sync.OnAddonMessage("TLN", "S" .. ns.TLN.MyKey(), "GUILD", (answerer or "Memberlass Hart") .. "-")
  Advance(30)
  if not ns.Sync.CaughtUp() then error("CatchUp: our request wasn't answered", 2) end
end

-- Decodes every record message sent so far: list of { code, id, rec, channel, target }.
function SentRecords(ns)
  local bufs, out = {}, {}
  for _, s in ipairs(SENT) do
    local id, i, n, chunk = s.msg:match("^D(%x+):(%d+):(%d+):(.*)$")
    if id then
      local b = bufs[id] or { parts = {}, n = tonumber(n), got = 0 }
      bufs[id] = b
      b.parts[tonumber(i)] = chunk
      b.got = b.got + 1
      if b.got == b.n then
        local m = ns.Codec.Deserialize(table.concat(b.parts))
        out[#out + 1] = { code = m.c, id = m.i, rec = m.r, channel = s.channel, target = s.target }
      end
    end
  end
  return out
end

function ClearSent() for i = #SENT, 1, -1 do SENT[i] = nil end end
function ClearPrints() for i = #PRINTS, 1, -1 do PRINTS[i] = nil end end
