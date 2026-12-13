-- The Lord Nelson – guild addon
-- Guild bank: what's in the guild vault, as an officer last saw it.
--
-- The game only lets an addon read the guild bank while it's open at the vault, so an officer's addon
-- copies each tab they look at and shares it. Two collections, both written only by officers:
--   bankall (officer channel): every tab an officer has looked at, id = the tab's number ("1" to "8").
--   bank (guild channel): the tabs officers have chosen to show members, the same ids, and "gold".
-- A tab is shown to members while it has a live record in `bank`, so officers switch it on by copying
-- the tab there and off by removing it. A new tab starts hidden from members.
--
-- A tab's items are one string, "slot:item:count[:enchant:suffix]" per slot, comma-separated.

local ADDON, ns = ...
local TLN = ns.TLN
local Store = ns.Store

local GB = TLN.RegisterModule("GuildBank", {})
local BANK, ALL = "bank", "bankall"

GB.SLOTS = 98      -- slots in a tab: 14 columns of 7
GB.MAX_TABS = 8
GB.WAIT = 3        -- seconds to wait after the last change in a tab before sharing it
GB.REFRESH = 6 * 3600 -- share an unchanged tab again after this long, so "seen" stays current

---------------------------------------------------------------------------
-- Collections
---------------------------------------------------------------------------

local function Whole(v, min, max)
  v = tonumber(v)
  if not v or v ~= math.floor(v) or v < min or v > max then return nil end
  return v
end

-- Checks a tab's item list: known slots, sensible numbers, one item per slot, sorted by slot.
function GB.CleanItems(s)
  if type(s) ~= "string" then return "" end
  local bySlot, slots = {}, {}
  for entry in s:gmatch("[^,]+") do
    local f = {}
    for part in (entry:gsub("%s", "") .. ":"):gmatch("([^:]*):") do f[#f + 1] = part end
    local slot, item, count = Whole(f[1], 1, GB.SLOTS), Whole(f[2], 1, 9999999), Whole(f[3], 1, 10000)
    local enchant, suffix = Whole(f[4] or 0, 0, 999999) or 0, Whole(f[5] or 0, -99999, 99999) or 0
    if slot and item and count and not bySlot[slot] then
      bySlot[slot] = slot .. ":" .. item .. ":" .. count .. ((enchant ~= 0 or suffix ~= 0) and (":" .. enchant .. ":" .. suffix) or "")
      slots[#slots + 1] = slot
    end
  end
  table.sort(slots)
  local out = {}
  for i, slot in ipairs(slots) do out[i] = bySlot[slot] end
  return table.concat(out, ",")
end

local function CleanIcon(v)
  if tonumber(v) then return Whole(v, 0, 99999999) end
  if type(v) == "string" and #v <= 120 and v:match("^[%w_\\ %-%.]+$") then return v end
end

local function Meta(r, out)
  out.id, out.updated, out.updatedBy, out.createdBy, out.deleted = r.id, r.updated, r.updatedBy, r.createdBy, r.deleted
  return out
end

local function SanitizeTab(r)
  local tab = Whole(tonumber(r.id), 1, GB.MAX_TABS)
  if not tab or tostring(tab) ~= r.id then return nil end
  return Meta(r, { tab = tab, name = TLN.Clean(r.name, 40), icon = CleanIcon(r.icon), items = GB.CleanItems(r.items) })
end

local function SanitizeBank(r)
  if r.id == "gold" then return Meta(r, { money = Whole(r.money, 0, 99999999999) or 0 }) end
  return SanitizeTab(r)
end

Store.Register(BANK, { code = "gb", write = "officer", sanitize = SanitizeBank })
Store.Register(ALL, { code = "ga", channel = "OFFICER", write = "officer", sanitize = SanitizeTab })

---------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------

-- The tabs I can see, by number: every tab for officers, the shared ones for members. Each is
-- { id, tab, name, icon, items, updated, updatedBy, shared }.
function GB.Tabs()
  local officer = TLN.IAmOfficer()
  local byId = {}
  for _, r in ipairs(Store.List(BANK, function(_, id) return id ~= "gold" end)) do byId[r.id] = r end
  if officer then
    for _, r in ipairs(Store.List(ALL)) do
      local b = byId[r.id]
      -- The newer copy wins, so a tab shared just now by another officer shows their latest look.
      if not b or (r.updated or 0) >= (b.updated or 0) then byId[r.id] = r end
    end
  end
  local out = {}
  for id, r in pairs(byId) do
    out[#out + 1] = { id = id, tab = r.tab, name = r.name ~= "" and r.name or ("Tab " .. r.tab), icon = r.icon,
      items = r.items, updated = r.updated, updatedBy = r.updatedBy, shared = Store.Get(BANK, id) ~= nil }
  end
  table.sort(out, function(a, b) return a.tab < b.tab end)
  return out
end

-- A tab's items: list of { slot, item, count, enchant, suffix }, by slot.
function GB.Items(t)
  local out = {}
  for entry in tostring(t and t.items or ""):gmatch("[^,]+") do
    local slot, item, count, enchant, suffix = entry:match("^(%d+):(%d+):(%d+):?(%d*):?(%-?%d*)$")
    if slot then
      out[#out + 1] = { slot = tonumber(slot), item = tonumber(item), count = tonumber(count),
        enchant = tonumber(enchant) or 0, suffix = tonumber(suffix) or 0 }
    end
  end
  return out
end

-- The item string the game wants for a tooltip or link.
function GB.ItemString(it)
  return "item:" .. it.item .. ":" .. it.enchant .. ":0:0:0:0:" .. it.suffix
end

-- The guild's gold in copper, when it was seen and by whom; nil if nobody's shared it.
function GB.Gold()
  local g = Store.Get(BANK, "gold")
  if g then return g.money, g.updated, g.updatedBy end
end

-- "1,234g 56s 78c"
function GB.MoneyText(copper)
  copper = math.floor(tonumber(copper) or 0)
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  local gold = tostring(g):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
  return gold .. "g " .. s .. "s " .. c .. "c"
end

---------------------------------------------------------------------------
-- Changes (officers)
---------------------------------------------------------------------------

local function TabFields(r)
  return { tab = r.tab, name = r.name, icon = r.icon, items = r.items }
end

-- Shows a tab to members, or stops showing it.
function GB.SetShared(id, on)
  if not TLN.IAmOfficer() then return nil, "Only officers can choose what members see." end
  if on then
    local r = Store.Get(ALL, id) or Store.Get(BANK, id)
    if not r then return nil end
    return Store.Put(BANK, id, TabFields(r))
  end
  if Store.Get(BANK, id) then return Store.Delete(BANK, id) end
end

local function Same(a, b)
  return a and a.name == b.name and a.icon == b.icon and a.items == b.items
    and (a.updated or 0) >= GetServerTime() - GB.REFRESH
end

-- Saves one tab as I saw it: always for officers, and for members too if they're shown it.
function GB.SaveTab(snap)
  if not TLN.IAmOfficer() then return end
  local id = tostring(snap.tab)
  local saved = false
  if not Same(Store.Get(ALL, id), snap) then saved = Store.Put(ALL, id, TabFields(snap)) and true or saved end
  if Store.Get(BANK, id) and not Same(Store.Get(BANK, id), snap) then
    saved = Store.Put(BANK, id, TabFields(snap)) and true or saved
  end
  return saved
end

function GB.SaveGold(copper)
  if not TLN.IAmOfficer() or type(copper) ~= "number" then return end
  local g = Store.Get(BANK, "gold")
  if g and g.money == copper and (g.updated or 0) >= GetServerTime() - GB.REFRESH then return end
  return Store.Put(BANK, "gold", { money = copper })
end

-- Forgets tabs the guild no longer has (n is how many it has now).
function GB.DropTabsAfter(n)
  if not TLN.IAmOfficer() or type(n) ~= "number" or n < 1 then return end
  for tab = n + 1, GB.MAX_TABS do
    local id = tostring(tab)
    if Store.Get(ALL, id) then Store.Delete(ALL, id) end
    if Store.Get(BANK, id) then Store.Delete(BANK, id) end
  end
end

---------------------------------------------------------------------------
-- Reading the vault while it's open
---------------------------------------------------------------------------

-- The item, enchant and suffix from a link's item string ("item:id:enchant:gem:gem:gem:gem:suffix:...").
local function ParseLink(link)
  local s = type(link) == "string" and link:match("|Hitem:([^|]+)|")
  if not s then return nil end
  local f = {}
  for part in (s .. ":"):gmatch("([^:]*):") do f[#f + 1] = part end
  return tonumber(f[1]), tonumber(f[2]) or 0, tonumber(f[7]) or 0
end

-- One tab as the game has it now, or nil if I can't see it.
function GB.ReadTab(tab)
  local name, icon, viewable = TLN.Safe(GetGuildBankTabInfo, tab)
  if not viewable then return nil end
  local items = {}
  for slot = 1, GB.SLOTS do
    local item, enchant, suffix = ParseLink(TLN.Safe(GetGuildBankItemLink, tab, slot))
    if item then
      local _, count = TLN.Safe(GetGuildBankItemInfo, tab, slot)
      items[#items + 1] = slot .. ":" .. item .. ":" .. math.max(1, tonumber(count) or 1)
        .. ((enchant ~= 0 or suffix ~= 0) and (":" .. enchant .. ":" .. suffix) or "")
    end
  end
  return { tab = tab, name = TLN.Clean(name, 40), icon = CleanIcon(icon), items = GB.CleanItems(table.concat(items, ",")) }
end

local open = false
local pending = {}   -- tab number -> its latest reading, waiting to be shared
local flushGen = 0

-- Shares the readings waiting. The newest reading of each tab wins, so one taken while the tab was
-- still loading is replaced by the full one before this runs.
function GB.Flush()
  flushGen = flushGen + 1
  if not TLN.Active() then wipe(pending) return end
  for tab, snap in pairs(pending) do
    pending[tab] = nil
    GB.SaveTab(snap)
  end
end

local function FlushSoon()
  flushGen = flushGen + 1
  local gen = flushGen
  C_Timer.After(GB.WAIT, function()
    if gen == flushGen then GB.Flush() end
  end)
end

local function ReadCurrent()
  if not open or not TLN.IAmOfficer() then return end
  local tab = TLN.Safe(GetCurrentGuildBankTab)
  if type(tab) ~= "number" or tab < 1 or tab > GB.MAX_TABS then return end
  local snap = GB.ReadTab(tab)
  if snap then
    pending[tab] = snap
    FlushSoon()
  end
end

local function ReadTabsAndGold()
  if not open or not TLN.IAmOfficer() then return end
  GB.DropTabsAfter(TLN.Safe(GetNumGuildBankTabs))
  GB.SaveGold(TLN.Safe(GetGuildBankMoney))
end

local GUILD_BANKER = (Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.GuildBanker) or 10

TLN.On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(kind)
  if kind ~= GUILD_BANKER then return end
  open = true
  -- The vault fills in a moment after it opens.
  C_Timer.After(1, function()
    if not TLN.Active() then return end
    ReadTabsAndGold()
    ReadCurrent()
  end)
end)

TLN.On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(kind)
  if kind ~= GUILD_BANKER then return end
  open = false
  GB.Flush()
end)

TLN.On("GUILDBANKBAGSLOTS_CHANGED", ReadCurrent)
TLN.On("GUILDBANK_UPDATE_MONEY", function() if open then GB.SaveGold(TLN.Safe(GetGuildBankMoney)) end end)
TLN.On("GUILDBANK_UPDATE_TABS", ReadTabsAndGold)

TLN.AddCommand({ "bank" }, "bank [item]", "show the guild bank, or search it for an item", function(rest)
  if ns.UI then ns.UI.Show("bank", rest ~= "" and rest or nil) end
end)
