-- Professions directory and crafting requests.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, PROF, Store = ns.TLN, ns.TLN.Professions, ns.Store
local T0 = NOW

SPELLS = { [2660] = "Rough Sharpening Stone", [3115] = "Rough Grinding Stone", [9964] = "Mithril Spurs",
  [16728] = "Lionheart Helm", [3491] = "Big Bronze Knife", [7408] = "Heavy Copper Maul" }

-- Scanning my own profession window
TRADE = { name = "Blacksmithing", skill = 300, max = 300, all = { 2660, 3115, 9964, 16728, 3491 },
  known = { [2660] = true, [9964] = true, [16728] = true } }
ClearSent()
local r = PROF.Scan()
check(r and r.id == "officerguy steele:blacksmithing" and r.ids == "2660,9964,16728" and r.skill == 300, "opening my profession window shares known recipes")
RunTimers()
local sent = SentRecords(ns)
check(#sent == 1 and sent[1].code == "rc" and sent[1].channel == "GUILD", "recipe list goes to the guild")
check(PROF.Scan() == nil, "nothing is sent again when nothing changed")
TRADE.known[3115] = true
check(PROF.Scan() and PROF.GetList("officerguy steele:blacksmithing").ids == "2660,3115,9964,16728", "learning a recipe shares the new list")
TRADE_LINKED = true
TRADE.known[3491] = true
check(PROF.Scan() == nil, "someone else's linked profession isn't recorded as mine")
TRADE_LINKED, TRADE = false, nil
check(PROF.Scan() == nil, "nothing to scan with the window closed")

-- Categories, as the profession window shows them
TRADE = { name = "Blacksmithing", skill = 300, max = 300, all = { 2660, 3115, 9964, 16728, 3491 },
  known = { [2660] = true, [3115] = true, [9964] = true, [16728] = true, [3491] = true },
  catOf = { [2660] = 30, [3115] = 30, [9964] = 21, [16728] = 21, [3491] = 99 },
  top = { 1 },
  categories = {
    [1] = { name = "Blacksmithing", hasProgressBar = true, subs = { 20, 30 } },
    [20] = { name = "Armour", parentCategoryID = 1, subs = { 21 } },
    [21] = { name = "Plate", parentCategoryID = 20 },
    [30] = { name = "Materials", parentCategoryID = 1 },
  } }
r = PROF.Scan()
check(r and r.cats == "Armour: Plate=2;Materials=2;Other=1" and r.ids == "9964,16728,2660,3115,3491",
  "recipes are grouped in the window's category order, with the parent category in the name")
local groups = PROF.Groups(r)
check(#groups == 3 and groups[1].name == "Armour: Plate" and groups[1].ids[1] == 16728 and groups[1].ids[2] == 9964
  and groups[3].name == "Other" and groups[3].ids[1] == 3491, "groups come back in order, each sorted by recipe name")
check(PROF.Scan() == nil, "nothing is sent again when the categories haven't changed")
TRADE.catOf[3491] = 30
check(PROF.Scan() and PROF.GetList("officerguy steele:blacksmithing").cats == "Armour: Plate=2;Materials=3",
  "a recipe moving category shares the list again")
ClearPrints()
SlashCmdList.THELORDNELSON("recipecheck")
check(Printed("5 learned, 5 with a category, 2 different categories") and Printed("shown as Armour: Plate")
  and Printed("headings: Armour: Plate=2;Materials=3"), "recipecheck reports what the game says")
-- A client that fills in a table instead of returning one
local realInfo = C_TradeSkillUI.GetCategoryInfo
C_TradeSkillUI.GetCategoryInfo = function(id, out)
  if not out then return nil end
  for k, v in pairs(TRADE.categories[id] or {}) do out[k] = v end
end
TRADE.catOf[3491] = 21
check(PROF.Scan() and PROF.GetList("officerguy steele:blacksmithing").cats == "Armour: Plate=3;Materials=2",
  "categories still found when the game fills in a table")
C_TradeSkillUI.GetCategoryInfo = realInfo
-- A client that returns the category list as a table
local realCats = C_TradeSkillUI.GetCategories
C_TradeSkillUI.GetCategories = function() return { 30, 1 } end
check(PROF.Scan() and PROF.GetList("officerguy steele:blacksmithing").cats == "Materials=2;Armour: Plate=3",
  "category order still read when the game returns a list")
C_TradeSkillUI.GetCategories = realCats
TRADE = nil
-- Put the plain list back for the checks below.
Store.Put("recipes", "officerguy steele:blacksmithing", { owner = "officerguy steele", name = "Officerguy Steele", prof = "Blacksmithing",
  skill = 300, max = 300, ids = "2660,3115,9964,16728" })
local plain = PROF.Groups(PROF.GetList("officerguy steele:blacksmithing"))
check(#plain == 1 and plain[1].name == nil and #plain[1].ids == 4, "a list without categories is one unnamed group")

-- Links: the recipe, and the item it makes
CRAFTS[16728] = 12640
check(PROF.CraftedItem(16728) == 12640 and PROF.CraftedItem(2660) == nil, "finds the item a recipe makes")
check(PROF.ItemLink(12640):find("|Hitem:12640", 1, true) ~= nil, "and its link")
C_Spell.GetSpellLink = function(id) return "|cff71d5ff|Hspell:" .. id .. ":0|h[" .. SPELLS[id] .. "]|h|r" end
check(PROF.RecipeLink(16728):find("|Hspell:16728", 1, true) ~= nil and PROF.RecipeLink(nil) == nil, "recipe links")

-- Other members' lists
Receive(ns, "recipes", "memberlass hart:blacksmithing", { owner = "memberlass hart", name = "Memberlass Hart", prof = "Blacksmithing", skill = 210,
  ids = "2660,3491,7408", updated = T0, updatedBy = "Memberlass Hart" }, "GUILD", "Memberlass Hart-")
check(PROF.GetList("memberlass hart:blacksmithing") ~= nil, "guildie's recipes arrive")
Receive(ns, "recipes", "memberlass hart:mining", { owner = "altylass hart", name = "Altylass Hart", prof = "Mining", ids = "1",
  updated = T0, updatedBy = "Altylass Hart" }, "GUILD", "Altylass Hart-")
check(PROF.GetList("memberlass hart:mining") == nil, "recipe list filed under someone else's name is rejected")
Receive(ns, "recipes", "altylass hart:mining", { owner = "altylass hart", name = "Altylass Hart", prof = "Mining", ids = "12;DROP,13x,14",
  updated = T0, updatedBy = "Altylass Hart" }, "GUILD", "Altylass Hart-")
check(PROF.GetList("altylass hart:mining").ids == "12,13,14", "recipe ids are cleaned")
Receive(ns, "recipes", "altylass hart:mining", { owner = "altylass hart", name = "Altylass Hart", prof = "Mining", ids = "12,13,14",
  cats = "Ore=2;Bad;=3;Bars|x=1", updated = T0 + 1, updatedBy = "Altylass Hart" }, "GUILD", "Altylass Hart-")
check(PROF.GetList("altylass hart:mining").cats == "Ore=2;Barsx=1", "categories are cleaned")
local mg = PROF.Groups(PROF.GetList("altylass hart:mining"))
check(#mg == 2 and mg[1].name == "Ore" and #mg[1].ids == 2 and mg[2].name == "Barsx", "and split the list")
Receive(ns, "recipes", "altylass hart:mining", { owner = "altylass hart", name = "Altylass Hart", prof = "Mining", ids = "12,13,14",
  cats = "Ore=900", updated = T0 + 2, updatedBy = "Altylass Hart" }, "GUILD", "Altylass Hart-")
mg = PROF.Groups(PROF.GetList("altylass hart:mining"))
check(#mg == 1 and #mg[1].ids == 3, "a category claiming more recipes than the list has stops at the end")

-- Directory and search
local crafters = PROF.Crafters()
check(#crafters == 3 and crafters[1].prof == "Blacksmithing" and crafters[1].name == "Officerguy Steele" and crafters[1].count == 4,
  "directory lists crafters by profession, highest skill first")
local found = PROF.Search("sharpening")
check(#found == 1 and found[1].name == "Rough Sharpening Stone" and #found[1].crafters == 2, "search finds a recipe and everyone who knows it")
check(#PROF.Search("stone") == 2 and #PROF.Search("x") == 0, "partial names match; one letter is too short")
local who = PROF.WhoCanMake(7408)
check(#who == 1 and who[1] == "Memberlass Hart", "who can make it, by recipe")
check(#PROF.WhoCanMake(0, "lionheart helm") == 1, "who can make it, by name")

-- Crafting requests
SetMe("Memberlass Hart", 4)
RunTimers()
ClearSent()
local req = PROF.Request(nil, { item = "Lionheart Helm", recipe = 16728, qty = 1, note = "mats in the post", mats = true })
check(req and req.status == "open" and req.owner == "memberlass hart" and req.mats, "member asks for something to be made")
RunTimers()
check(SentRecords(ns)[1].code == "cr", "request is shared")
check(select(2, PROF.Request(nil, { item = " " })) ~= nil, "item is required")
check(PROF.ForMeCount() == 0, "my own request isn't counted as one for me")

-- The officer (who knows the recipe) sees it and claims it
SetMe("Officerguy Steele", 1)
check(PROF.ForMeCount() == 1 and PROF.ICanMake(req), "crafters see requests they can make")
local c = PROF.Claim(req.id)
check(c and c.status == "claimed" and c.crafter == "officerguy steele", "crafter claims a request")
check(select(2, PROF.Claim(req.id)) ~= nil, "a claimed request can't be claimed again")

-- Members can claim, give back and finish, but nothing else
local function from(who, fields)
  local base = Store.Get("requests", req.id)
  local rec = {}
  for k, v in pairs(base) do rec[k] = v end
  for k, v in pairs(fields) do rec[k] = v end
  rec.updated = (base.updated or 0) + 1
  rec.updatedBy = who
  return rec
end
local r2 = PROF.Request(nil, { item = "Mithril Spurs", recipe = 9964 })
Receive(ns, "requests", r2.id, from("Altylass Hart", { status = "claimed", crafter = "altylass hart", crafterName = "Altylass Hart", id = r2.id,
  owner = r2.owner, name = r2.name, item = r2.item, recipe = r2.recipe, qty = r2.qty, note = r2.note, mats = r2.mats, created = r2.created }),
  "GUILD", "Altylass Hart-")
check(PROF.GetRequest(r2.id).crafter == "altylass hart", "another member can claim an open request")
Receive(ns, "requests", r2.id, (function()
  local x = from("Altylass Hart", { qty = 50 }) x.id = r2.id
  for k, v in pairs(Store.Get("requests", r2.id)) do if x[k] == nil then x[k] = v end end
  return x end)(), "GUILD", "Altylass Hart-")
check(PROF.GetRequest(r2.id).qty == 1, "the crafter can't change what was asked for")
local function r2rec(fields, who)
  local base = Store.Get("requests", r2.id)
  local x = {}
  for k, v in pairs(base) do x[k] = v end
  for k, v in pairs(fields) do x[k] = v end
  x.updated, x.updatedBy = base.updated + 1, who
  return x
end
Receive(ns, "requests", r2.id, r2rec({ status = "claimed", crafter = "memberlass hart", crafterName = "Memberlass Hart" }, "Memberlass Hart"), "GUILD", "Memberlass Hart-")
check(PROF.GetRequest(r2.id).crafter == "altylass hart", "nobody can take a request someone else has claimed")
Receive(ns, "requests", r2.id, r2rec({ status = "done" }, "Altylass Hart"), "GUILD", "Altylass Hart-")
check(PROF.GetRequest(r2.id).status == "done", "the crafter marks it done")

-- Notifications to the person who asked
SetMe("Memberlass Hart", 4)
ClearPrints()
Receive(ns, "requests", req.id, from("Otherofficer Quayle", { status = "done" }), "GUILD", "Otherofficer Quayle-")
check(Printed("Officerguy Steele has made your"), "the asker is told when it's made")

-- Listing
check(#PROF.Requests("open") == 0 and #PROF.Requests("all") == 2 and #PROF.Requests("mine") == 1, "request filters")

-- Owner edits and removes; others can't
local r3 = PROF.Request(nil, { item = "Heavy Copper Maul", qty = 2 })
check(PROF.Request(r3.id, { item = "Heavy Copper Maul", qty = 3 }).qty == 3, "the asker can edit their request")
SetMe("Altylass Hart", 4)
check(select(2, PROF.Request(r3.id, { item = "Something else" })) ~= nil, "nobody else can edit it")
check(PROF.RemoveRequest(r3.id) == nil and PROF.GetRequest(r3.id) ~= nil, "nobody else can remove it")
SetMe("Memberlass Hart", 4)
PROF.RemoveRequest(r3.id)
check(PROF.GetRequest(r3.id) == nil, "the asker can remove it")

-- Alerts for crafters
SetMe("Officerguy Steele", 1)
ClearPrints()
Receive(ns, "requests", "new1", { owner = "altylass hart", name = "Altylass Hart", item = "Rough Sharpening Stone", recipe = 0, qty = 20,
  status = "open", crafter = "", created = T0, updated = T0 + 50, updatedBy = "Altylass Hart" }, "GUILD", "Altylass Hart-")
check(Printed("Altylass Hart is asking for %[Rough Sharpening Stone%] x20%. You can make it"), "crafters are told about requests they can make")

-- /tln craft
ClearPrints()
SlashCmdList.THELORDNELSON("craft spurs")
check(Printed("Mithril Spurs") and Printed("Officerguy Steele"), "/tln craft finds crafters")
