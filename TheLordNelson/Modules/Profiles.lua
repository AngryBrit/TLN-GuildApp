-- The Lord Nelson – guild addon
-- Profiles: each member's main/alt link, role, spec, availability, professions, attunements and gear.
-- Members edit their own; officers can tidy up anyone's.

local ADDON, ns = ...
local TLN = ns.TLN
local Store = ns.Store

local PR = TLN.RegisterModule("Profiles", {})
local COL = "profiles"

PR.ROLES = { "", "tank", "healer", "dps" }
PR.ROLE_LABEL = { [""] = "Not set", tank = "Tank", healer = "Healer", dps = "DPS" }

-- Attunements a character has, as a sorted comma list of attunement ids. nil means not checked yet.
function PR.CleanAtt(v)
  if type(v) ~= "string" then return nil end
  local ids, seen = {}, {}
  for id in v:gmatch("[^,]+") do
    id = TLN.Clean(id, 48)
    if id:match("^[%w%-_: ]+$") and not seen[id] and #ids < 30 then -- spaces: see Attunements' Sanitize
      seen[id] = true
      ids[#ids + 1] = id
    end
  end
  table.sort(ids)
  return table.concat(ids, ",")
end

-- A whole number from 1 up to the game's largest ids, or nil: for icon file ids and skill lines.
local function GameId(v)
  v = tonumber(v)
  if v and v >= 1 and v < 2^31 and v == math.floor(v) then return v end
  return nil
end

-- Gear: what a character is wearing, shared on their profile (added in 2.12.0). One entry per slot,
-- "slot:item:enchant:item level", comma-separated. nil means not shared yet. GEAR_SLOTS is every slot
-- in the character window's order, with the name of its slot for the game's empty-slot picture.
PR.GEAR_SLOTS = {
  { 1, "Head", "HeadSlot" }, { 2, "Neck", "NeckSlot" }, { 3, "Shoulders", "ShoulderSlot" }, { 15, "Back", "BackSlot" },
  { 5, "Chest", "ChestSlot" }, { 4, "Shirt", "ShirtSlot" }, { 19, "Tabard", "TabardSlot" }, { 9, "Wrists", "WristSlot" },
  { 10, "Hands", "HandsSlot" }, { 6, "Waist", "WaistSlot" }, { 7, "Legs", "LegsSlot" }, { 8, "Feet", "FeetSlot" },
  { 11, "Ring", "Finger0Slot" }, { 12, "Ring", "Finger1Slot" }, { 13, "Trinket", "Trinket0Slot" },
  { 14, "Trinket", "Trinket1Slot" }, { 16, "Main hand", "MainHandSlot" }, { 17, "Off hand", "SecondaryHandSlot" },
  { 18, "Ranged", "RangedSlot" },
}
-- Worn for looks: left out of the average item level.
PR.COSMETIC_SLOTS = { [4] = true, [19] = true }
local SLOT_LABEL = {}
for _, s in ipairs(PR.GEAR_SLOTS) do SLOT_LABEL[s[1]] = s[2] end

local function Whole(v, max)
  v = tonumber(v)
  if v and v >= 0 and v <= max and v == math.floor(v) then return v end
end

function PR.CleanGear(v)
  if type(v) ~= "string" then return nil end
  local out, seen = {}, {}
  for entry in v:gmatch("[^,]+") do
    local slot, item, enchant, level = entry:match("^%s*(%d+):(%d+):(%d+):(%d+)%s*$")
    slot, item, enchant, level = tonumber(slot), GameId(item), Whole(enchant, 2^31 - 1), Whole(level, 5000)
    if slot and SLOT_LABEL[slot] and not seen[slot] and item and enchant and level then
      seen[slot] = true
      out[#out + 1] = { slot, string.format("%d:%d:%d:%d", slot, item, enchant, level) }
    end
  end
  table.sort(out, function(a, b) return a[1] < b[1] end)
  for i, x in ipairs(out) do out[i] = x[2] end
  return table.concat(out, ",")
end

-- A profile's gear in showing order: { { slot, label, item, enchant, level }, ... }. Empty if not shared.
function PR.Gear(p)
  local by = {}
  for entry in ((p and p.gear) or ""):gmatch("[^,]+") do
    local slot, item, enchant, level = entry:match("^(%d+):(%d+):(%d+):(%d+)$")
    if slot then by[tonumber(slot)] = { tonumber(item), tonumber(enchant), tonumber(level) } end
  end
  local out = {}
  for _, s in ipairs(PR.GEAR_SLOTS) do
    local g = by[s[1]]
    if g then out[#out + 1] = { slot = s[1], label = s[2], item = g[1], enchant = g[2], level = g[3] } end
  end
  return out
end

local function Sanitize(r)
  local owner = TLN.Key(r.owner)
  if not owner or owner ~= r.id then return nil end
  local profs = {}
  if type(r.profs) == "table" then
    for _, p in ipairs(r.profs) do
      if type(p) == "table" and #profs < 6 then
        local n = TLN.Clean(p.n, 40)
        -- i: the game's icon for it, k: its skill line (both optional: added in 2.11.0)
        if n ~= "" then
          profs[#profs + 1] = { n = n, s = TLN.Num(p.s) or 0, m = TLN.Num(p.m) or 0, i = GameId(p.i), k = GameId(p.k) }
        end
      end
    end
  end
  return {
    id = r.id, owner = owner, name = TLN.Pretty(TLN.Clean(r.name, 48)),
    main = TLN.Pretty(TLN.Clean(r.main, 48)), role = PR.ROLE_LABEL[r.role] and r.role or "",
    spec = TLN.Clean(r.spec, 40), availability = TLN.Clean(r.availability, 80), about = TLN.Clean(r.about, 200),
    class = TLN.Clean(r.class, 30), level = TLN.Num(r.level) or 0, profs = profs, att = PR.CleanAtt(r.att),
    gear = PR.CleanGear(r.gear), ilvl = Whole(r.ilvl, 5000), -- both optional: added in 2.12.0
    updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy, deleted = r.deleted,
  }
end

Store.Register(COL, { code = "pr", write = "owner", sanitize = Sanitize })

function PR.Get(name)
  local k = TLN.Key(name)
  return k and Store.Get(COL, k)
end

function PR.Mine()
  return PR.Get(TLN.Me())
end

-- Key of the character's main (itself if it's a main or has no profile).
function PR.MainKey(name)
  local p = PR.Get(name)
  local mk = p and p.main ~= "" and TLN.Key(p.main)
  return mk or TLN.Key(name)
end

function PR.AltsOf(name)
  local k = TLN.Key(name)
  local out = {}
  for _, p in ipairs(Store.List(COL)) do
    if p.main ~= "" and TLN.Key(p.main) == k and p.id ~= k then out[#out + 1] = p.name end
  end
  table.sort(out)
  return out
end

-- Character keys that belong to the same person: their main plus every alt with a profile.
function PR.PersonKeys(name)
  local mainKey = PR.MainKey(name)
  local keys = {}
  if not mainKey then return keys end
  keys[mainKey] = true
  keys[TLN.Key(name)] = true
  for _, alt in ipairs(PR.AltsOf(mainKey)) do keys[TLN.Key(alt)] = true end
  return keys
end

-- The primary professions by skill line, with the game's icon for each. A profile from before 2.11.0
-- has only names, so they're matched by English name too.
local PRIMARY = {
  [171] = { "alchemy", "Interface\\Icons\\Trade_Alchemy" },
  [164] = { "blacksmithing", "Interface\\Icons\\Trade_BlackSmithing" },
  [333] = { "enchanting", "Interface\\Icons\\Trade_Engraving" },
  [202] = { "engineering", "Interface\\Icons\\Trade_Engineering" },
  [182] = { "herbalism", "Interface\\Icons\\Trade_Herbalism" },
  [773] = { "inscription", "Interface\\Icons\\INV_Inscription_Tradeskill01" },
  [755] = { "jewelcrafting", "Interface\\Icons\\INV_Misc_Gem_01" },
  [165] = { "leatherworking", "Interface\\Icons\\Trade_LeatherWorking" },
  [186] = { "mining", "Interface\\Icons\\Trade_Mining" },
  [393] = { "skinning", "Interface\\Icons\\INV_Misc_Pelt_Wolf_01" },
  [197] = { "tailoring", "Interface\\Icons\\Trade_Tailoring" },
}
local SECONDARY = {
  [185] = { "cooking", "Interface\\Icons\\INV_Misc_Food_15" },
  [356] = { "fishing", "Interface\\Icons\\Trade_Fishing" },
  [129] = { "first aid", "Interface\\Icons\\Spell_Holy_SealOfSacrifice" },
  [794] = { "archaeology", "Interface\\Icons\\Trade_Archaeology" },
}
local BY_NAME = {} -- English name to skill line, for either kind
for line, v in pairs(PRIMARY) do BY_NAME[v[1]] = line end
for line, v in pairs(SECONDARY) do BY_NAME[v[1]] = line end

-- true for a primary profession: a crafting or gathering one, not cooking, fishing, first aid or archaeology.
function PR.IsPrimary(x)
  if x.k then return PRIMARY[x.k] ~= nil end
  return not SECONDARY[BY_NAME[strlower(x.n)] or 0]
end

-- The profession's icon: the game's, else the usual one for its name, else nil.
function PR.ProfIcon(x)
  if x.i then return x.i end
  local line = x.k or BY_NAME[strlower(x.n)]
  local known = line and (PRIMARY[line] or SECONDARY[line])
  return known and known[2] or nil
end

-- A character's primary professions, in the order the game lists them.
function PR.PrimaryProfs(p)
  local out = {}
  for _, x in ipairs(p and p.profs or {}) do
    if PR.IsPrimary(x) then out[#out + 1] = x end
  end
  return out
end

-- The rest: cooking, fishing, first aid and archaeology.
function PR.SecondaryProfs(p)
  local out = {}
  for _, x in ipairs(p and p.profs or {}) do
    if not PR.IsPrimary(x) then out[#out + 1] = x end
  end
  return out
end

-- The primary professions as icons, for a list: the name where there's no icon.
function PR.ProfIcons(p, size)
  local t = {}
  for _, x in ipairs(PR.PrimaryProfs(p)) do
    local icon = PR.ProfIcon(x)
    t[#t + 1] = icon and ("|T" .. icon .. ":" .. (size or 18) .. ":" .. (size or 18) .. "|t") or x.n
  end
  return table.concat(t, " ")
end

function PR.ProfsText(p)
  if not p or not p.profs or #p.profs == 0 then return "" end
  local t = {}
  for _, x in ipairs(p.profs) do
    t[#t + 1] = (x.s and x.s > 0) and (x.n .. " " .. x.s) or x.n
  end
  return table.concat(t, ", ")
end

---------------------------------------------------------------------------
-- My profile
---------------------------------------------------------------------------

local function ReadProfessions()
  local out = {}
  if not GetProfessions or not GetProfessionInfo then return out end
  local ok, p1, p2, p3, p4, p5 = pcall(GetProfessions)
  if not ok then return out end
  local list = { p1, p2, p3, p4, p5 } -- primary, primary, archaeology, fishing, cooking (any may be nil)
  for i = 1, 5 do
    local idx = list[i]
    if idx then
      -- name, icon, skill, max, abilities, spell offset, skill line (TLN.Safe gives only four back)
      local ok2, name, icon, skill, max, _, _, line = pcall(GetProfessionInfo, idx)
      if ok2 and type(name) == "string" and not TLN.IsSecret(name) and name ~= "" then
        out[#out + 1] = { n = name, s = skill or 0, m = max or 0, i = GameId(icon), k = GameId(line) }
      end
    end
  end
  return out
end

-- What I'm wearing, as PR.CleanGear keeps it; nil if the game can't tell us.
local function ReadGear()
  if not GetInventoryItemID then return nil end
  local getLevel = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo
  local t = {}
  for _, s in ipairs(PR.GEAR_SLOTS) do
    local item = GameId(TLN.Safe(GetInventoryItemID, "player", s[1]))
    if item then
      local link = TLN.Safe(GetInventoryItemLink, "player", s[1])
      local enchant, level = 0, 0
      if type(link) == "string" then
        enchant = tonumber(link:match("item:%d+:(%d+)")) or 0
        if getLevel then level = tonumber((TLN.Safe(getLevel, link))) or 0 end
      end
      t[#t + 1] = string.format("%d:%d:%d:%d", s[1], item, enchant, math.floor(level + 0.5))
    end
  end
  return PR.CleanGear(table.concat(t, ","))
end

-- My average item level, as the character window shows it; else the average of what's worn.
local function ReadItemLevel(gear)
  if GetAverageItemLevel then
    local ok, _, equipped = pcall(GetAverageItemLevel)
    if ok and type(equipped) == "number" and not TLN.IsSecret(equipped) and equipped > 0 then
      return math.floor(equipped + 0.5)
    end
  end
  local sum, n = 0, 0
  for _, g in ipairs(PR.Gear({ gear = gear })) do
    if g.level > 0 and not PR.COSMETIC_SLOTS[g.slot] then sum, n = sum + g.level, n + 1 end
  end
  return n > 0 and math.floor(sum / n + 0.5) or nil
end

local function Same(a, b)
  return ns.Codec.Serialize(a) == ns.Codec.Serialize(b)
end

local function CopyOf(p)
  local c = {}
  for k, v in pairs(p or {}) do c[k] = v end
  return c
end

-- My profile with the given fields changed, not saved yet.
local function Changed(me, fields)
  local p = CopyOf(PR.Mine())
  p.owner, p.name = me, TLN.Me()
  for k, v in pairs(fields or {}) do p[k] = v end
  p.main = TLN.Pretty(TLN.Clean(p.main, 48))
  if TLN.Key(p.main) == me then p.main = "" end
  p.role = PR.ROLE_LABEL[p.role] and p.role or ""
  p.spec = TLN.Clean(p.spec, 40)
  p.availability = TLN.Clean(p.availability, 80)
  p.about = TLN.Clean(p.about, 200)
  p.class = p.class or ""
  p.level = p.level or 0
  p.profs = p.profs or {}
  return p
end

-- Characters whose changes from the game are only in this copy so far (see PR.RefreshFromGame):
-- TLN_DB.profileUnshared = { [key] = true }. Saved, as nobody else may be on all session.
local function Unshared()
  TLN_DB.profileUnshared = TLN_DB.profileUnshared or {}
  return TLN_DB.profileUnshared
end

-- Saves my profile with the given fields changed. Returns record or nil, error.
function PR.SaveMine(fields)
  local me = TLN.MyKey()
  if not me then return nil, "Not ready yet." end
  local saved, err = Store.Put(COL, me, Changed(me, fields))
  if saved then Unshared()[me] = nil end
  return saved, err
end

-- Puts the given fields in this copy of my profile only. It keeps the time it had, so a newer one from
-- the guild still replaces it.
local function KeepHere(fields)
  local me = TLN.MyKey()
  if not me then return end
  local held = Store.All(COL)[me]
  local p = Changed(me, fields)
  p.id, p.createdBy, p.updatedBy = me, p.createdBy or TLN.Me(), p.updatedBy or TLN.Me()
  p.updated = held and held.updated or 1
  Store.All(COL)[me] = p
  Unshared()[me] = true
  TLN.Changed()
end

-- Records an earlier build filed under my first name alone, before it knew my surname: removes them,
-- so the directory and roster don't show me twice. Only for characters with a surname.
function PR.TidyFirstName()
  local me, short = TLN.MyKey(), TLN.Lower((UnitName("player") or ""):match("^(%S+)") or "")
  if not me or short == "" or short == me or not me:find(" ", 1, true) then return end
  -- Only if the first name can only mean me: not if someone else is called just that, or shares it.
  if TLN.Key(short) ~= me then return end
  for _, col in ipairs({ COL, "recipes" }) do
    for _, r in ipairs(Store.List(col, function(r) return r.owner == short end)) do Store.Delete(col, r.id) end
  end
end

-- Refreshes class, level, professions, attunements and gear from the game; only shares it if something changed.
-- Until the guild's updates are in, the profile here may be an old one (I may have changed it on another
-- computer, or reinstalled). Sharing it would make the old role, spec and so on the newest, so until then
-- the changes stay in this copy, and PR.OnLogin has them shared once we've caught up.
function PR.RefreshFromGame()
  if not TLN.Active() then return end
  if not TLN.RosterLoaded() then C_Timer.After(10, PR.RefreshFromGame) return end
  PR.TidyFirstName()
  local current = PR.Mine()
  local class = TLN.Safe(UnitClass, "player") or ""
  local level = TLN.Safe(UnitLevel, "player") or 0
  local profs = ReadProfessions()
  local caughtUp = ns.Sync.CaughtUp()
  if caughtUp and TLN.Professions then TLN.Professions.ForgetDropped(profs) end
  local att = TLN.Attunements and TLN.Attunements.MineText() or (current and current.att)
  local gear = ReadGear()
  if gear == nil and current then gear = current.gear end
  local ilvl = ReadItemLevel(gear) or (current and current.ilvl)
  local waiting = caughtUp and Unshared()[TLN.MyKey()]
  if current and not waiting and current.class == class and current.level == level and Same(current.profs or {}, profs)
    and current.att == att and current.gear == gear and current.ilvl == ilvl then return end
  local fields = { class = class, level = level, profs = profs, att = att, gear = gear, ilvl = ilvl }
  if caughtUp then PR.SaveMine(fields) else KeepHere(fields) end
end

local refreshTimer
local function QueueRefresh()
  if refreshTimer then refreshTimer:Cancel() end
  -- Skill-ups fire this a lot while crafting, so wait for things to settle before sharing.
  refreshTimer = C_Timer.NewTimer(60, PR.RefreshFromGame)
end

function PR.OnLogin()
  C_Timer.After(10, PR.RefreshFromGame)
  ns.Sync.OnCaughtUp(PR.RefreshFromGame)
end

TLN.On("SKILL_LINES_CHANGED", QueueRefresh)
TLN.On("PLAYER_LEVEL_UP", QueueRefresh)
TLN.On("PLAYER_EQUIPMENT_CHANGED", QueueRefresh)
