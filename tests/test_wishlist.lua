-- Loot wishlist: members list items they want; officers see who wanted a drop.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, WL, Loot, EV, Store = ns.TLN, ns.TLN.Wishlist, ns.TLN.Loot, ns.TLN.Events, ns.Store
local DAY, HOUR = 86400, 3600

local ROBE = "|cffa335ee|Hitem:19375::::::::60:::::|h[Robe of Volatile Power]|h|r"
local GIRDLE = "|cffa335ee|Hitem:19137::::::::60:::::|h[Onslaught Girdle]|h|r"
local function Link(id) return "|cffa335ee|Hitem:" .. id .. "::::::::60:::::|h[Item " .. id .. "]|h|r" end

-- Adding and removing
SetMe("Memberlass Hart", 4)
RunTimers()
ClearSent()
local r = WL.Add(ROBE)
check(r and #r.items == 1 and r.items[1].i == 19375 and r.items[1].n == "Robe of Volatile Power", "add an item by its link")
RunTimers()
local sent = SentRecords(ns)
check(#sent == 1 and sent[1].code == "wl" and sent[1].channel == "GUILD", "the wishlist is shared with the guild")
check(select(2, WL.Add(ROBE)):find("already on your wishlist"), "the same item can't be added twice")
check(select(2, WL.Add("Robe of Volatile Power")) == "Shift-click an item into the box.", "a typed name isn't enough")
WL.Add(GIRDLE)
check(WL.Wants("Memberlass Hart", 19137) and #WL.MyItems() == 2, "two items on the list")
WL.Remove(19137)
check(not WL.Wants("Memberlass Hart", 19137) and #WL.MyItems() == 1, "remove an item")
check(WL.Remove(19137) == nil, "removing something not on the list does nothing")

-- The limit
for i = 1, WL.MAX - 1 do WL.Add(Link(50000 + i)) end
check(#WL.MyItems() == WL.MAX, "fills to " .. WL.MAX)
check(select(2, WL.Add(Link(60000))):find("full"), "a full wishlist says so")
for i = 1, WL.MAX - 1 do WL.Remove(50000 + i) end

-- Nobody else can change my list
Receive(ns, "wishlist", "memberlass hart", { owner = "Memberlass Hart", name = "Memberlass Hart", items = {},
  updated = NOW + 10, updatedBy = "Altylass Hart" }, "GUILD", "Altylass Hart-")
check(#WL.Get("Memberlass Hart").items == 1, "someone else can't change my wishlist")
Receive(ns, "wishlist", "bob", { owner = "Altylass Hart", name = "Altylass Hart", items = {}, updated = NOW, updatedBy = "Altylass Hart" },
  "GUILD", "Altylass Hart-")
check(Store.Get("wishlist", "bob") == nil, "a wishlist filed under the wrong name is refused")

-- Other people's lists, and who should get it
local function list(owner, ids)
  local items = {}
  for _, id in ipairs(ids) do items[#items + 1] = { i = id, n = "Item " .. id, l = Link(id) } end
  Receive(ns, "wishlist", owner:lower(), { owner = owner, name = owner, items = items, updated = NOW, updatedBy = owner },
    "GUILD", owner .. "-")
end
list("Altylass Hart", { 19375 })
list("Otherofficer Quayle", { 19375, 19137 })
SetMe("Officerguy Steele", 1)
-- Attendance: Otherofficer Quayle at both raids, Memberlass Hart and Altylass Hart at one
local raids = {}
for i = 1, 2 do
  local e = EV.Save(nil, { title = "Molten Core " .. i, kind = "raid", start = NOW + i * HOUR, duration = 60, need = {} })
  raids[i] = e
end
SetNow(NOW + 90 * 60)
GROUP, IN_RAID = { "Otherofficer Quayle", "Memberlass Hart" }, true
EV.TakeAttendance(raids[1].id)
SetNow(NOW + 60 * 60)
GROUP = { "Otherofficer Quayle", "Altylass Hart" }
EV.TakeAttendance(raids[2].id)
SetNow(NOW + DAY)
-- Memberlass Hart also had an item recently
Loot.Save(nil, { item = "|cffa335ee|Hitem:16800::::::::60:::::|h[Arcanist Boots]|h|r", player = "Memberlass Hart" })

local who = WL.WhoWants(19375)
check(#who == 3 and who[1].name == "Otherofficer Quayle", "best attendance comes first")
check(who[2].name == "Altylass Hart" and who[3].name == "Memberlass Hart", "then fewer items in the last 30 days")
check(WL.WantedText(19375):find("^Otherofficer Quayle %(upgrade, 100%%, none in 30 days%), Altylass Hart %(upgrade, 50%%, none in 30 days%)"),
  "wanted-by text with how much, attendance and recent loot")
check(#WL.WhoWants(0) == 0 and WL.WantedText(99) == "", "nobody wants an unknown item")

-- How much they want it
SetMe("Memberlass Hart", 4)
check(WL.Priority(WL.MyItems()[1]) == "u" and WL.MyItems()[1].p == nil, "an item is an upgrade unless I say otherwise")
local before = WL.Mine().updated
SetNow(NOW + 1)
check(WL.SetPriority(19375, "b") and WL.Priority(WL.MyItems()[1]) == "b", "I can mark an item best in slot")
check(WL.SetPriority(19375, "b") == nil and WL.SetPriority(19375, "x") == nil and WL.SetPriority(1, "o") == nil,
  "an unchanged, unknown or missing priority does nothing")
check(WL.Mine().updated > before, "and the change is shared")
who = WL.WhoWants(19375)
check(who[1].name == "Memberlass Hart" and who[1].p == "b", "best in slot comes before better attendance")
check(WL.WantedText(19375):find("^Memberlass Hart %(best in slot,"), "and says so")
WL.Add(GIRDLE, "o")
check(WL.Priority(WL.MyItems()[2]) == "o", "a priority can be given when adding")
WL.Add(Link(50001), "nonsense")
check(WL.MyItems()[3].p == nil, "a made-up priority isn't kept")
WL.Remove(50001)
check(WL.MyItems()[1].p == "b" and WL.MyItems()[2].p == "o", "changing the list keeps the others' priorities")
Receive(ns, "wishlist", "altylass hart", { owner = "Altylass Hart", name = "Altylass Hart",
  items = { { i = 19375, n = "Robe", l = "", p = "zz" }, { i = 19137, n = "Girdle", l = "", p = "o" } },
  updated = NOW, updatedBy = "Altylass Hart" }, "GUILD", "Altylass Hart-")
local alty = WL.Get("Altylass Hart").items
check(alty[1].p == nil and alty[2].p == "o", "a received list keeps only real priorities")
who = WL.WhoWants(19137)
check(#who == 3 and who[1].name == "Otherofficer Quayle" and who[2].p == "o" and who[3].p == "o", "off-spec comes after upgrades")

-- Only my group
GROUP, IN_RAID = { "Otherofficer Quayle" }, false
local only = WL.GroupKeys()
check(only and only["otherofficer quayle"] and only["memberlass hart"], "my group, me included")
who = WL.WhoWants(19375, only)
check(#who == 2 and who[1].name == "Memberlass Hart" and who[2].name == "Otherofficer Quayle", "just those in my group want it")
check(not WL.WantedText(19375, only):find("Altylass"), "and the text leaves the rest out")
GROUP, IN_RAID = { "Otherofficer Quayle", "Altylass Hart" }, true
check(WL.GroupKeys()["altylass hart"], "a raid's names count too")
SECRETS["Altylass Hart"] = true
check(WL.GroupKeys() == nil, "if the game hides someone's name, everyone's shown rather than leaving them out")
SECRETS["Altylass Hart"] = nil
GROUP, IN_RAID = {}, false
check(WL.GroupKeys() == nil, "not in a group, no filter")
SetMe("Officerguy Steele", 1)

-- Getting an item takes it off your list
SetMe("Memberlass Hart", 4)
ClearPrints()
Receive(ns, "loot", "l1", { link = ROBE, item = "Robe of Volatile Power", itemId = 19375, quality = 4, player = "Memberlass Hart",
  source = "Golemagg", at = NOW, updated = NOW + 5, updatedBy = "Officerguy Steele" }, "GUILD", "Officerguy Steele-")
check(not WL.Wants("Memberlass Hart", 19375) and Printed("from your wishlist"), "loot you get comes off your wishlist")
check(WL.Wants("Altylass Hart", 19375), "other people's lists are left alone")

-- An officer recording loot for themselves
SetMe("Otherofficer Quayle", 0)
Loot.Save(nil, { item = GIRDLE, player = "Otherofficer Quayle" })
check(not WL.Wants("Otherofficer Quayle", 19137), "an officer's own record takes it off their list too")
