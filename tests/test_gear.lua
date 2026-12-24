-- Gear: each member's addon shares what they're wearing on their profile.

local ns = LoadAddon()
Boot({})
CatchUp(ns) -- until then, changes stay in this copy (test_catchup.lua)
RunTimers()
local TLN, PR, Store = ns.TLN, ns.TLN.Profiles, ns.Store
local function copy(t) return ns.Codec.Deserialize(ns.Codec.Serialize(t)) end

SetMe("Memberlass Hart", 4)

-- Reading what I wear, shirt (4) and tabard (19) included
EQUIPPED[1] = { 16921, 0, 76 }      -- head
EQUIPPED[4] = { 6125, 0, 1 }        -- shirt
EQUIPPED[16] = { 17076, 1900, 80 }  -- main hand, enchanted
EQUIPPED[11] = { 19140, 0, 71 }     -- ring
EQUIPPED[19] = { 15196, 0, 1 }      -- tabard
AVERAGE_ILVL = 74.6
PR.RefreshFromGame()
RunTimers()
local mine = PR.Mine()
check(mine and mine.gear == "1:16921:0:76,4:6125:0:1,11:19140:0:71,16:17076:1900:80,19:15196:0:1", "worn gear is shared, slot by slot")
check(mine.ilvl == 75, "with the average item level the character window shows")

local gear = PR.Gear(mine)
check(#gear == 5 and gear[1].label == "Head" and gear[2].label == "Shirt" and gear[3].label == "Tabard"
  and gear[4].label == "Ring" and gear[5].label == "Main hand", "shown in the character window's order")
check(gear[5].item == 17076 and gear[5].enchant == 1900 and gear[5].level == 80, "with item, enchant and level")

-- Shared only when it changes, a minute after the last change
ClearSent()
PR.RefreshFromGame()
RunTimers()
check(#SentRecords(ns) == 0, "nothing sent when the gear hasn't changed")
EQUIPPED[1] = { 16955, 0, 83 }
FireEvent("PLAYER_EQUIPMENT_CHANGED", 1, false)
FireEvent("PLAYER_EQUIPMENT_CHANGED", 1, true)
RunTimers()
local sent = SentRecords(ns)
check(#sent == 1 and sent[1].code == "pr" and sent[1].rec.gear:find("1:16955:0:83", 1, true), "a change is shared once")

-- Average item level when the game doesn't give one: the average of what's worn
AVERAGE_ILVL = nil
PR.RefreshFromGame()
RunTimers()
check(PR.Mine().ilvl == 78, "worked out from the items when the game doesn't say, leaving out the shirt and tabard")

-- Received gear is checked
check(PR.CleanGear("1:16921:0:76, 4:6125:0:1, 99:1:0:1, 2:abc:0:1, 3:0:0:1, 16:17076:1900:80,1:5:0:1") ==
  "1:16921:0:76,4:6125:0:1,16:17076:1900:80", "unknown slots, junk, a zero item and repeats are dropped")
check(PR.CleanGear(nil) == nil and PR.CleanGear("") == "", "nil means not shared; empty means nothing worn")
local p = copy(PR.Mine())
p.owner, p.name, p.id, p.gear, p.ilvl = "otherofficer quayle", "Otherofficer Quayle", "otherofficer quayle", "5:16916:0:76,junk", 99999
p.updated, p.updatedBy = NOW + 50, "Otherofficer Quayle"
Receive(ns, "profiles", "otherofficer quayle", p, "GUILD", "Otherofficer Quayle-")
local got = PR.Get("Otherofficer Quayle")
check(got and got.gear == "5:16916:0:76" and got.ilvl == nil, "a received profile keeps only clean gear and a sensible item level")

-- A profile from before gear was shared has none
Store.All("profiles")["altylass hart"] = { id = "altylass hart", owner = "altylass hart", name = "Altylass Hart", role = "",
  profs = {}, updated = NOW }
check(#PR.Gear(PR.Get("Altylass Hart")) == 0, "an older profile shows no gear")
