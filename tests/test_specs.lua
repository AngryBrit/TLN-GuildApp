-- Specs (icons from what people type) and the event line-up's blocks.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, EV, SP, Store = ns.TLN, ns.TLN.Events, ns.TLN.Specs, ns.Store
local ICONS = "Interface\\Icons\\"

-- Finding a spec ---------------------------------------------------------------------------------------
local function found(file, text, role)
  local spec = SP.Find(file, text, role)
  return spec and spec.name
end
check(found("PRIEST", "Discipline") == "Discipline", "a spec by its name")
check(found("WARRIOR", "prot") == "Protection" and found("DRUID", "Resto / boomkin") == "Restoration", "short names work")
check(found("HUNTER", "BM") == "Beast Mastery", "capitals don't matter")
check(found("PRIEST", "Holy, Shadow", "dps") == "Shadow", "with two, the one that suits the role wins")
check(found("PRIEST", "Shadow", "healer") == "Shadow", "one that doesn't suit the role still shows")
check(found("MAGE", "Holy") == nil, "only that class's own specs count")
check(found("MAGE", "whatever's needed") == nil and found("MAGE", "") == nil and found("MAGE", nil) == nil, "no spec in the text")
check(found(nil, "Holy") == nil, "nothing without a class")
for file, class in pairs(SP.CLASSES) do
  check(#class.specs == 3, file .. " has three trees")
  for _, spec in ipairs(class.specs) do
    check(found(file, spec.name) == spec.name, file .. " " .. spec.name .. " is found by its own name")
    check(spec.tank or spec.healer or spec.dps, file .. " " .. spec.name .. " has a role")
  end
end

-- Icons --------------------------------------------------------------------------------------------------
-- The stub roster makes everyone a warrior, so give these members their own classes.
local CLASS = { ["memberlass hart"] = { "Druid", "DRUID" }, ["altylass hart"] = { "Priest", "PRIEST" },
  ["otherofficer quayle"] = { "Mage", "MAGE" } }
for _, m in ipairs(TLN.rosterList) do
  if CLASS[m.key] then m.class, m.classFile = CLASS[m.key][1], CLASS[m.key][2] end
end
local function profile(name, class, spec)
  Store.Apply("profiles", name:lower(), { owner = name, name = name, main = "", role = "", spec = spec, availability = "",
    about = "", class = class, level = 60, profs = {}, updated = NOW, updatedBy = name })
end
profile("Memberlass Hart", "Druid", "Feral")
check(SP.Icon("Memberlass Hart", "tank") == ICONS .. "Ability_Racial_BearForm", "a feral tank is a bear")
check(SP.Icon("Memberlass Hart", "dps") == ICONS .. "Ability_Druid_CatForm", "a feral DPS is a cat")
check(SP.Icon("Altylass Hart", "healer") == ICONS .. "ClassIcon_Priest", "no spec on their profile: the class's icon")
check(SP.Icon("Nobody Atall", "dps") == SP.UNKNOWN_ICON, "someone we know nothing about: a question mark")
check(SP.Text("Memberlass Hart") == "Druid, Feral" and SP.Text("Altylass Hart") == "Priest" and SP.Text("Nobody Atall") == "",
  "class and spec as text")
check(SP.Colour("DRUID", "x") == "x", "no colour without the game's colours")
RAID_CLASS_COLORS = { DRUID = { colorStr = "ffff7c0a" } }
check(SP.Colour("DRUID", "x") == "|cffff7c0ax|r", "the class's colour")
RAID_CLASS_COLORS = nil

-- The line-up ----------------------------------------------------------------------------------------------
local e = EV.Save(nil, { title = "Molten Core", kind = "raid", start = NOW + 86400, duration = 180, need = { tank = 2 } })
local function signup(owner, status, role, at)
  Store.Apply("signups", e.id .. ":" .. owner:lower(), { owner = owner, name = owner, event = e.id, status = status,
    role = role, note = "", start = e.start, updated = NOW + at, updatedBy = owner })
end
local empty = EV.LineUp(e.id)
check(#empty.blocks == 2 and empty.blocks[1].title == "Tanks" and empty.blocks[1].count == "0 of 2"
  and empty.blocks[2].title == "Healers" and empty.blocks[2].count == "0", "tanks and healers always show")
signup("Memberlass Hart", "accept", "tank", 3)
signup("Altylass Hart", "accept", "dps", 2)
signup("Otherofficer Quayle", "accept", "dps", 4)
signup("Officerguy Steele", "decline", "dps", 1)
signup("Gone Away", "accept", "dps", 5) -- not in the guild any more, and no profile
local l = EV.LineUp(e.id)
check(#l.blocks == 5, "a block for each DPS class, after the tanks and healers")
check(l.blocks[1].count == "1 of 2" and l.blocks[1].people[1].name == "Memberlass Hart", "tanks by role, whatever their class")
check(l.blocks[3].title == "Mage" and l.blocks[4].title == "Priest" and l.blocks[4].icon == ICONS .. "ClassIcon_Priest",
  "classes in order, with their icons")
check(l.blocks[5].title == "Class not known" and l.blocks[5].people[1].name == "Gone Away", "unknown classes go last")
check(l.number["officerguy steele"] == 1 and l.number["altylass hart"] == 2 and l.number["gone away"] == 5,
  "everyone's numbered in the order they replied")
EV.SetStandby(e.id, "Altylass Hart", true)
check(#EV.LineUp(e.id).blocks == 4, "standby isn't in the blocks")

-- Changing a reply keeps its number ------------------------------------------------------------------------
local function number(name) return EV.LineUp(e.id).number[name:lower()] end
-- an older version changes its reply: the change arrives without the first reply's time
signup("Memberlass Hart", "tentative", "dps", 50)
check(number("Memberlass Hart") == 3, "a change from an older version keeps its number")
check(Store.Get("signups", e.id .. ":memberlass hart").first == NOW + 3, "the first reply's time is kept")
-- a newer copy that knows an earlier time is believed; one that makes no sense isn't
local function change(at, first)
  Store.Apply("signups", e.id .. ":memberlass hart", { owner = "Memberlass Hart", name = "Memberlass Hart", event = e.id,
    status = "accept", role = "tank", note = "", start = e.start, updated = NOW + at, updatedBy = "Memberlass Hart", first = first })
  return Store.Get("signups", e.id .. ":memberlass hart").first
end
check(change(60, NOW + 2) == NOW + 2, "the time a newer version sends is used")
check(change(70, NOW + 500) == NOW + 2 and change(80, "soon") == NOW + 2 and change(90, -5) == NOW + 2,
  "times that can't be right are ignored")
-- my own reply, changed later
local e2 = EV.Save(nil, { title = "Onyxia's Lair", kind = "raid", start = NOW + 86400, duration = 90, need = {} })
local began = NOW
EV.SignUp(e2.id, "accept", "dps")
SetNow(began + 100)
Store.Apply("signups", e2.id .. ":altylass hart", { owner = "Altylass Hart", name = "Altylass Hart", event = e2.id,
  status = "accept", role = "healer", note = "", start = e2.start, updated = NOW, updatedBy = "Altylass Hart" })
SetNow(began + 200)
local mine = EV.SignUp(e2.id, "tentative", "tank")
check(mine.first == began and mine.updated == began + 200, "my first reply's time stays when I change it")
check(EV.LineUp(e2.id).number["officerguy steele"] == 1, "and so does my number")

-- Dropping out and signing up again goes to the end ----------------------------------------------------------
SetNow(began + 300)
check(EV.SignUp(e2.id, "decline").first == began, "saying you can't come doesn't change your place")
SetNow(began + 400)
check(EV.SignUp(e2.id, "accept", "tank").first == began + 400, "coming back is a new place")
check(EV.LineUp(e2.id).number["officerguy steele"] == 2, "at the end")
SetNow(began + 500)
check(EV.SignUp(e2.id, "accept", "dps").first == began + 400, "which is kept after that")
local function hart(status, at, first)
  Store.Apply("signups", e2.id .. ":altylass hart", { owner = "Altylass Hart", name = "Altylass Hart", event = e2.id,
    status = status, role = "healer", note = "", start = e2.start, updated = began + at, updatedBy = "Altylass Hart",
    first = first and began + first })
  return EV.FirstReply(Store.Get("signups", e2.id .. ":altylass hart")) - began
end
check(hart("decline", 600) == 100 and hart("tentative", 700) == 700, "the same for someone on an older version")
check(hart("accept", 900, 850) == 850, "someone who came back goes to the end even if we missed them dropping out")
