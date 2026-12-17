-- The Lord Nelson – guild addon
-- Specs: each class's three talent trees with the game's icon for each. WoW Forever has dual spec, so a
-- profile names up to two, the main one first: "Holy, Shadow". Profiles from before there were tick
-- boxes hold whatever people typed ("resto", "Feral tank"), which is matched to the trees here.

local ADDON, ns = ...
local TLN = ns.TLN

local SP = TLN.RegisterModule("Specs", {})

local ICONS = "Interface\\Icons\\"
SP.UNKNOWN_ICON = ICONS .. "INV_Misc_QuestionMark"
SP.ROLE_ICON = { tank = ICONS .. "INV_Shield_06", healer = ICONS .. "Spell_Holy_FlashHeal",
  dps = ICONS .. "INV_Sword_04" }

-- By the game's class file name. Each tree: its name, its icon, the roles it plays, and how people
-- write it: a word they typed counts if it starts with one of these. tankIcon is used instead when
-- they've signed up as a tank (a bear, not a cat). A loose word only counts if nothing else they typed
-- names a tree, so "Disc healer" isn't Holy as well.
SP.CLASSES = {
  DRUID = { icon = "ClassIcon_Druid", specs = {
    { name = "Balance", icon = "Spell_Nature_StarFall", dps = true, words = { "bal", "boom", "moon" } },
    { name = "Feral", icon = "Ability_Druid_CatForm", tankIcon = "Ability_Racial_BearForm", tank = true, dps = true,
      words = { "feral", "bear", "cat" } },
    { name = "Restoration", icon = "Spell_Nature_HealingTouch", healer = true, words = { "rest", "tree" }, loose = "heal" } } },
  HUNTER = { icon = "ClassIcon_Hunter", specs = {
    { name = "Beast Mastery", icon = "Ability_Hunter_BeastTaming", dps = true, words = { "beast", "bm" } },
    { name = "Marksmanship", icon = "Ability_Marksmanship", dps = true, words = { "mark", "mm" } },
    { name = "Survival", icon = "Ability_Hunter_SwiftStrike", dps = true, words = { "surv", "sv" } } } },
  MAGE = { icon = "ClassIcon_Mage", specs = {
    { name = "Arcane", icon = "Spell_Holy_MagicalSentry", dps = true, words = { "arc" } },
    { name = "Fire", icon = "Spell_Fire_FireBolt02", dps = true, words = { "fire" } },
    { name = "Frost", icon = "Spell_Frost_FrostBolt02", dps = true, words = { "frost" } } } },
  PALADIN = { icon = "ClassIcon_Paladin", specs = {
    { name = "Holy", icon = "Spell_Holy_HolyBolt", healer = true, words = { "holy" }, loose = "heal" },
    { name = "Protection", icon = "Spell_Holy_DevotionAura", tank = true, words = { "prot" }, loose = "tank" },
    { name = "Retribution", icon = "Spell_Holy_AuraOfLight", dps = true, words = { "ret" } } } },
  PRIEST = { icon = "ClassIcon_Priest", specs = {
    { name = "Discipline", icon = "Spell_Holy_PowerWordShield", healer = true, words = { "disc" } },
    { name = "Holy", icon = "Spell_Holy_HolyBolt", healer = true, words = { "holy" }, loose = "heal" },
    { name = "Shadow", icon = "Spell_Shadow_ShadowWordPain", dps = true, words = { "shad", "spriest" } } } },
  ROGUE = { icon = "ClassIcon_Rogue", specs = {
    { name = "Assassination", icon = "Ability_Rogue_Eviscerate", dps = true, words = { "ass", "muti" } },
    { name = "Combat", icon = "Ability_BackStab", dps = true, words = { "com" } },
    { name = "Subtlety", icon = "Ability_Stealth", dps = true, words = { "sub" } } } },
  SHAMAN = { icon = "ClassIcon_Shaman", specs = {
    { name = "Elemental", icon = "Spell_Nature_Lightning", dps = true, words = { "ele" } },
    { name = "Enhancement", icon = "Spell_Nature_LightningShield", dps = true, words = { "enh" } },
    { name = "Restoration", icon = "Spell_Nature_MagicImmunity", healer = true, words = { "rest" }, loose = "heal" } } },
  WARLOCK = { icon = "ClassIcon_Warlock", specs = {
    { name = "Affliction", icon = "Spell_Shadow_DeathCoil", dps = true, words = { "aff" } },
    { name = "Demonology", icon = "Spell_Shadow_Metamorphosis", dps = true, words = { "demo" } },
    { name = "Destruction", icon = "Spell_Shadow_RainOfFire", dps = true, words = { "dest" } } } },
  WARRIOR = { icon = "ClassIcon_Warrior", specs = {
    { name = "Arms", icon = "Ability_Warrior_SavageBlow", dps = true, words = { "arms" } },
    { name = "Fury", icon = "Ability_Warrior_InnerRage", dps = true, words = { "fury" } },
    { name = "Protection", icon = "Ability_Warrior_DefensiveStance", tank = true, words = { "prot" }, loose = "tank" } } },
}

-- A character's class: the name as the game shows it, and the class file ("PRIEST"; nil if not known).
-- From the guild roster, or their profile if they've left.
function SP.Class(name)
  local m = TLN.RosterEntry(name)
  if m and m.class ~= "" then return m.class, SP.CLASSES[m.classFile or ""] and m.classFile or nil end
  local p = TLN.Profiles.Get(name)
  local class = p and p.class or ""
  local file = class:upper()
  return class, SP.CLASSES[file] and file or nil
end

SP.MOST = 2 -- dual spec

-- The trees some text names, in the order it names them: two at most.
function SP.Parse(file, text)
  local class, out, seen = SP.CLASSES[file or ""], {}, {}
  if not class then return out end
  local function Look(matches)
    for word in strlower(text or ""):gmatch("%a+") do
      for _, spec in ipairs(class.specs) do
        if #out < SP.MOST and not seen[spec] and matches(spec, word) then
          seen[spec] = true
          out[#out + 1] = spec
        end
      end
    end
  end
  Look(function(spec, word)
    for _, w in ipairs(spec.words) do
      if word:sub(1, #w) == w then return true end
    end
    return false
  end)
  if #out == 0 then
    Look(function(spec, word) return spec.loose ~= nil and word:sub(1, #spec.loose) == spec.loose end)
  end
  return out
end

-- The tree they'd be in for a role: the first they have that plays it, else their main one, or nil.
function SP.Find(file, text, role)
  local specs = SP.Parse(file, text)
  for _, spec in ipairs(specs) do
    if not role or spec[role] then return spec end
  end
  return specs[1]
end

-- The trees on a character's profile, main one first.
function SP.Of(name)
  local _, file = SP.Class(name)
  local p = TLN.Profiles.Get(name)
  return SP.Parse(file, p and p.spec)
end

function SP.CanPlay(name, role)
  for _, spec in ipairs(SP.Of(name)) do
    if spec[role] then return true end
  end
  return false
end

-- Their other spec, if they have two, when they're playing a role.
function SP.Other(name, role)
  local specs = SP.Of(name)
  if #specs < 2 then return nil end
  local used = specs[1]
  if not used[role] and specs[2][role] then used = specs[2] end
  return used == specs[1] and specs[2] or specs[1]
end

-- What they could switch to from a role: "Shadow (DPS)", or "" for nothing. A feral DPS can turn bear
-- without changing spec, so that counts too.
function SP.SwitchText(name, role)
  local other, t = SP.Other(name, role), {}
  for _, spec in ipairs(SP.Of(name)) do
    local roles = {}
    for _, x in ipairs({ "tank", "healer", "dps" }) do
      if spec[x] and (spec == other or x ~= role) then roles[#roles + 1] = TLN.Profiles.ROLE_LABEL[x] end
    end
    if #roles > 0 then t[#t + 1] = spec.name .. " (" .. table.concat(roles, " or ") .. ")" end
  end
  return table.concat(t, ", ")
end

-- Ticks or unticks a tree in a list of chosen ones. Returns the new list, or nil if there are two already.
function SP.Tick(chosen, spec, on)
  local list = {}
  for _, s in ipairs(chosen) do
    if s ~= spec then list[#list + 1] = s end
  end
  if on then
    if #list >= SP.MOST then return nil end
    list[#list + 1] = spec
  end
  return list
end

-- Chosen trees as a profile keeps them: "Holy, Shadow".
function SP.Names(specs)
  local t = {}
  for i, spec in ipairs(specs) do t[i] = spec.name end
  return table.concat(t, ", ")
end

function SP.SpecIcon(spec, role)
  return ICONS .. (role == "tank" and spec.tankIcon or spec.icon)
end

function SP.ClassIcon(file)
  local class = SP.CLASSES[file or ""]
  return class and (ICONS .. class.icon) or SP.UNKNOWN_ICON
end

-- The icon for a character playing a role: their spec's, else their class's, else a question mark.
function SP.Icon(name, role)
  local _, file = SP.Class(name)
  local p = TLN.Profiles.Get(name)
  local spec = SP.Find(file, p and p.spec, role)
  if not spec then return SP.ClassIcon(file) end
  return SP.SpecIcon(spec, role)
end

-- "Priest, Discipline": their class and the spec they'd be in for a role (with no role, their main).
-- A spec that can't be matched shows as they typed it. "" if neither is known.
function SP.Text(name, role)
  local class, file = SP.Class(name)
  local p = TLN.Profiles.Get(name)
  local found = SP.Find(file, p and p.spec, role)
  local spec = found and found.name or (p and p.spec) or ""
  return class .. (class ~= "" and spec ~= "" and ", " or "") .. spec
end

-- Text in a class's colour, where the game gives one.
function SP.Colour(file, text)
  local c = file and RAID_CLASS_COLORS and RAID_CLASS_COLORS[file]
  return c and c.colorStr and ("|c" .. c.colorStr .. text .. "|r") or text
end
