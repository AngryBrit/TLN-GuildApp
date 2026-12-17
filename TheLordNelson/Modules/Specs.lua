-- The Lord Nelson – guild addon
-- Specs: each class's three talent trees with the game's icon for each, worked out from what people
-- typed as their spec on their profile ("Holy", "resto", "Feral tank").

local ADDON, ns = ...
local TLN = ns.TLN

local SP = TLN.RegisterModule("Specs", {})

local ICONS = "Interface\\Icons\\"
SP.UNKNOWN_ICON = ICONS .. "INV_Misc_QuestionMark"
SP.ROLE_ICON = { tank = ICONS .. "INV_Shield_06", healer = ICONS .. "Spell_Holy_FlashHeal",
  dps = ICONS .. "INV_Sword_04" }

-- By the game's class file name. Each tree: its name, its icon, the roles it plays, and how people
-- write it: a word they typed counts if it starts with one of these. tankIcon is used instead when
-- they've signed up as a tank (a bear, not a cat).
SP.CLASSES = {
  DRUID = { icon = "ClassIcon_Druid", specs = {
    { name = "Balance", icon = "Spell_Nature_StarFall", dps = true, words = { "bal", "boom", "moon" } },
    { name = "Feral", icon = "Ability_Druid_CatForm", tankIcon = "Ability_Racial_BearForm", tank = true, dps = true,
      words = { "feral", "bear", "cat" } },
    { name = "Restoration", icon = "Spell_Nature_HealingTouch", healer = true, words = { "rest", "heal", "tree" } } } },
  HUNTER = { icon = "ClassIcon_Hunter", specs = {
    { name = "Beast Mastery", icon = "Ability_Hunter_BeastTaming", dps = true, words = { "beast", "bm" } },
    { name = "Marksmanship", icon = "Ability_Marksmanship", dps = true, words = { "mark", "mm" } },
    { name = "Survival", icon = "Ability_Hunter_SwiftStrike", dps = true, words = { "surv", "sv" } } } },
  MAGE = { icon = "ClassIcon_Mage", specs = {
    { name = "Arcane", icon = "Spell_Holy_MagicalSentry", dps = true, words = { "arc" } },
    { name = "Fire", icon = "Spell_Fire_FireBolt02", dps = true, words = { "fire" } },
    { name = "Frost", icon = "Spell_Frost_FrostBolt02", dps = true, words = { "frost" } } } },
  PALADIN = { icon = "ClassIcon_Paladin", specs = {
    { name = "Holy", icon = "Spell_Holy_HolyBolt", healer = true, words = { "holy", "heal" } },
    { name = "Protection", icon = "Spell_Holy_DevotionAura", tank = true, words = { "prot", "tank" } },
    { name = "Retribution", icon = "Spell_Holy_AuraOfLight", dps = true, words = { "ret" } } } },
  PRIEST = { icon = "ClassIcon_Priest", specs = {
    { name = "Discipline", icon = "Spell_Holy_PowerWordShield", healer = true, words = { "disc" } },
    { name = "Holy", icon = "Spell_Holy_HolyBolt", healer = true, words = { "holy", "heal" } },
    { name = "Shadow", icon = "Spell_Shadow_ShadowWordPain", dps = true, words = { "shad", "sp" } } } },
  ROGUE = { icon = "ClassIcon_Rogue", specs = {
    { name = "Assassination", icon = "Ability_Rogue_Eviscerate", dps = true, words = { "ass", "muti" } },
    { name = "Combat", icon = "Ability_BackStab", dps = true, words = { "com" } },
    { name = "Subtlety", icon = "Ability_Stealth", dps = true, words = { "sub" } } } },
  SHAMAN = { icon = "ClassIcon_Shaman", specs = {
    { name = "Elemental", icon = "Spell_Nature_Lightning", dps = true, words = { "ele" } },
    { name = "Enhancement", icon = "Spell_Nature_LightningShield", tank = true, dps = true, words = { "enh" } },
    { name = "Restoration", icon = "Spell_Nature_MagicImmunity", healer = true, words = { "rest", "heal" } } } },
  WARLOCK = { icon = "ClassIcon_Warlock", specs = {
    { name = "Affliction", icon = "Spell_Shadow_DeathCoil", dps = true, words = { "aff" } },
    { name = "Demonology", icon = "Spell_Shadow_Metamorphosis", dps = true, words = { "demo" } },
    { name = "Destruction", icon = "Spell_Shadow_RainOfFire", dps = true, words = { "dest" } } } },
  WARRIOR = { icon = "ClassIcon_Warrior", specs = {
    { name = "Arms", icon = "Ability_Warrior_SavageBlow", dps = true, words = { "arms" } },
    { name = "Fury", icon = "Ability_Warrior_InnerRage", dps = true, words = { "fury" } },
    { name = "Protection", icon = "Ability_Warrior_DefensiveStance", tank = true, words = { "prot", "tank" } } } },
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

-- The tree someone means by what they typed, or nil. If they named more than one ("Holy, Shadow"),
-- the first that suits the role wins, else the first they wrote.
function SP.Find(file, text, role)
  local class = SP.CLASSES[file or ""]
  if not class then return nil end
  local first
  for word in strlower(text or ""):gmatch("%a+") do
    for _, spec in ipairs(class.specs) do
      for _, w in ipairs(spec.words) do
        if word:sub(1, #w) == w then
          if not role or spec[role] then return spec end
          first = first or spec
        end
      end
    end
  end
  return first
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
  return ICONS .. (role == "tank" and spec.tankIcon or spec.icon)
end

-- "Priest, Discipline": their class, and their spec as they typed it. "" if neither is known.
function SP.Text(name)
  local class, p = SP.Class(name), TLN.Profiles.Get(name)
  local spec = p and p.spec or ""
  return class .. (class ~= "" and spec ~= "" and ", " or "") .. spec
end

-- Text in a class's colour, where the game gives one.
function SP.Colour(file, text)
  local c = file and RAID_CLASS_COLORS and RAID_CLASS_COLORS[file]
  return c and c.colorStr and ("|c" .. c.colorStr .. text .. "|r") or text
end
