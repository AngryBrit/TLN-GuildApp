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
check(r and r.id == "officerguy:blacksmithing" and r.ids == "2660,9964,16728" and r.skill == 300, "opening my profession window shares known recipes")
RunTimers()
local sent = SentRecords(ns)
check(#sent == 1 and sent[1].code == "rc" and sent[1].channel == "GUILD", "recipe list goes to the guild")
check(PROF.Scan() == nil, "nothing is sent again when nothing changed")
TRADE.known[3115] = true
check(PROF.Scan() and PROF.GetList("officerguy:blacksmithing").ids == "2660,3115,9964,16728", "learning a recipe shares the new list")
TRADE_LINKED = true
TRADE.known[3491] = true
check(PROF.Scan() == nil, "someone else's linked profession isn't recorded as mine")
TRADE_LINKED, TRADE = false, nil
check(PROF.Scan() == nil, "nothing to scan with the window closed")

-- Other members' lists
Receive(ns, "recipes", "memberlass:blacksmithing", { owner = "memberlass", name = "Memberlass", prof = "Blacksmithing", skill = 210,
  ids = "2660,3491,7408", updated = T0, updatedBy = "Memberlass" }, "GUILD", "Memberlass-")
check(PROF.GetList("memberlass:blacksmithing") ~= nil, "guildie's recipes arrive")
Receive(ns, "recipes", "memberlass:mining", { owner = "altylass", name = "Altylass", prof = "Mining", ids = "1",
  updated = T0, updatedBy = "Altylass" }, "GUILD", "Altylass-")
check(PROF.GetList("memberlass:mining") == nil, "recipe list filed under someone else's name is rejected")
Receive(ns, "recipes", "altylass:mining", { owner = "altylass", name = "Altylass", prof = "Mining", ids = "12;DROP,13x,14",
  updated = T0, updatedBy = "Altylass" }, "GUILD", "Altylass-")
check(PROF.GetList("altylass:mining").ids == "12,13,14", "recipe ids are cleaned")

-- Directory and search
local crafters = PROF.Crafters()
check(#crafters == 3 and crafters[1].prof == "Blacksmithing" and crafters[1].name == "Officerguy" and crafters[1].count == 4,
  "directory lists crafters by profession, highest skill first")
local found = PROF.Search("sharpening")
check(#found == 1 and found[1].name == "Rough Sharpening Stone" and #found[1].crafters == 2, "search finds a recipe and everyone who knows it")
check(#PROF.Search("stone") == 2 and #PROF.Search("x") == 0, "partial names match; one letter is too short")
local who = PROF.WhoCanMake(7408)
check(#who == 1 and who[1] == "Memberlass", "who can make it, by recipe")
check(#PROF.WhoCanMake(0, "lionheart helm") == 1, "who can make it, by name")

-- Crafting requests
SetMe("Memberlass", 4)
RunTimers()
ClearSent()
local req = PROF.Request(nil, { item = "Lionheart Helm", recipe = 16728, qty = 1, note = "mats in the post", mats = true })
check(req and req.status == "open" and req.owner == "memberlass" and req.mats, "member asks for something to be made")
RunTimers()
check(SentRecords(ns)[1].code == "cr", "request is shared")
check(select(2, PROF.Request(nil, { item = " " })) ~= nil, "item is required")
check(PROF.ForMeCount() == 0, "my own request isn't counted as one for me")

-- The officer (who knows the recipe) sees it and claims it
SetMe("Officerguy", 1)
check(PROF.ForMeCount() == 1 and PROF.ICanMake(req), "crafters see requests they can make")
local c = PROF.Claim(req.id)
check(c and c.status == "claimed" and c.crafter == "officerguy", "crafter claims a request")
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
Receive(ns, "requests", r2.id, from("Altylass", { status = "claimed", crafter = "altylass", crafterName = "Altylass", id = r2.id,
  owner = r2.owner, name = r2.name, item = r2.item, recipe = r2.recipe, qty = r2.qty, note = r2.note, mats = r2.mats, created = r2.created }),
  "GUILD", "Altylass-")
check(PROF.GetRequest(r2.id).crafter == "altylass", "another member can claim an open request")
Receive(ns, "requests", r2.id, (function()
  local x = from("Altylass", { qty = 50 }) x.id = r2.id
  for k, v in pairs(Store.Get("requests", r2.id)) do if x[k] == nil then x[k] = v end end
  return x end)(), "GUILD", "Altylass-")
check(PROF.GetRequest(r2.id).qty == 1, "the crafter can't change what was asked for")
local function r2rec(fields, who)
  local base = Store.Get("requests", r2.id)
  local x = {}
  for k, v in pairs(base) do x[k] = v end
  for k, v in pairs(fields) do x[k] = v end
  x.updated, x.updatedBy = base.updated + 1, who
  return x
end
Receive(ns, "requests", r2.id, r2rec({ status = "claimed", crafter = "memberlass", crafterName = "Memberlass" }, "Memberlass"), "GUILD", "Memberlass-")
check(PROF.GetRequest(r2.id).crafter == "altylass", "nobody can take a request someone else has claimed")
Receive(ns, "requests", r2.id, r2rec({ status = "done" }, "Altylass"), "GUILD", "Altylass-")
check(PROF.GetRequest(r2.id).status == "done", "the crafter marks it done")

-- Notifications to the person who asked
SetMe("Memberlass", 4)
ClearPrints()
Receive(ns, "requests", req.id, from("Otherofficer", { status = "done" }), "GUILD", "Otherofficer-")
check(Printed("Officerguy has made your"), "the asker is told when it's made")

-- Listing
check(#PROF.Requests("open") == 0 and #PROF.Requests("all") == 2 and #PROF.Requests("mine") == 1, "request filters")

-- Owner edits and removes; others can't
local r3 = PROF.Request(nil, { item = "Heavy Copper Maul", qty = 2 })
check(PROF.Request(r3.id, { item = "Heavy Copper Maul", qty = 3 }).qty == 3, "the asker can edit their request")
SetMe("Altylass", 4)
check(select(2, PROF.Request(r3.id, { item = "Something else" })) ~= nil, "nobody else can edit it")
check(PROF.RemoveRequest(r3.id) == nil and PROF.GetRequest(r3.id) ~= nil, "nobody else can remove it")
SetMe("Memberlass", 4)
PROF.RemoveRequest(r3.id)
check(PROF.GetRequest(r3.id) == nil, "the asker can remove it")

-- Alerts for crafters
SetMe("Officerguy", 1)
ClearPrints()
Receive(ns, "requests", "new1", { owner = "altylass", name = "Altylass", item = "Rough Sharpening Stone", recipe = 0, qty = 20,
  status = "open", crafter = "", created = T0, updated = T0 + 50, updatedBy = "Altylass" }, "GUILD", "Altylass-")
check(Printed("Altylass is asking for %[Rough Sharpening Stone%] x20%. You can make it"), "crafters are told about requests they can make")

-- /tln craft
ClearPrints()
SlashCmdList.THELORDNELSON("craft spurs")
check(Printed("Mithril Spurs") and Printed("Officerguy"), "/tln craft finds crafters")
