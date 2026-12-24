-- Loot history: links, recording, permissions, pending drops from loot messages.

local ns = LoadAddon()
Boot({})
TLN_DB.settings.lootAuto = false -- the pending list first; recording straight away is tested at the end
RunTimers()
local TLN, Loot, EV = ns.TLN, ns.TLN.Loot, ns.TLN.Events
local DAY = 86400
local T0 = NOW

local EPIC = "|cffa335ee|Hitem:19019::::::::60:::::|h[Thunderfury, Blessed Blade of the Windseeker]|h|r"
local RARE = "|cff0070dd|Hitem:2000::::::::60:::::|h[Archeus]|h|r"
local MIDNIGHT = "|cnIQ4:|Hitem:17076::::::::60:::::|h[Bonereaver's Edge]|h|r"
local CRAFTED = "|cnIQ4:|Hitem:1234::::::::60:::::|h[Fine Sword |A:Professions-ChatIcon-Quality-Tier3:17:17::1|a]|h|r"

-- Item links
local link, id, name = Loot.ParseLink("Hardyy receives loot: " .. EPIC .. ".")
check(link == EPIC and id == 19019 and name == "Thunderfury, Blessed Blade of the Windseeker", "item link found in a loot message")
check(Loot.Quality(EPIC) == 4 and Loot.Quality(RARE) == 3 and Loot.Quality(MIDNIGHT) == 4, "quality read from the link's colour")
check(select(3, Loot.ParseLink(CRAFTED)) == "Fine Sword", "crafted-quality icon is left out of the name")
check(Loot.ParseLink("|cffa335ee|Hitem:1|h[Evil|r|cffff0000 text]|h|r") == nil, "link hiding escape codes in its name is rejected")
check(Loot.ParseLink("|cffa335ee|Hspell:1|h[Not an item]|h|r") == nil, "only item links are accepted")
check(Loot.ParseLink("[Just a name]") == nil, "plain text isn't a link")

-- Officers record loot
ClearSent()
local r = Loot.Save(nil, { item = EPIC, player = "memberlass hart-Realm", source = "Ragnaros", note = "first one!" })
check(r and r.item == "Thunderfury, Blessed Blade of the Windseeker" and r.player == "Memberlass Hart" and r.quality == 4,
  "officer records loot from a link")
check(r.at == T0 and r.author == "Officerguy Steele", "date and author filled in")
RunTimers()
local sent = SentRecords(ns)
check(#sent == 1 and sent[1].code == "lo" and sent[1].channel == "GUILD", "loot is shared with the guild")
local r2 = Loot.Save(nil, { item = "Robe of Volatile Power", player = "Altylass Hart", source = "Baron Geddon", at = T0 - 2 * DAY })
check(r2 and r2.link == "" and r2.item == "Robe of Volatile Power" and r2.at == T0 - 2 * DAY, "loot recorded by name, with an earlier date")
check(select(2, Loot.Save(nil, { item = "", player = "Bob Tanner" })) ~= nil, "item is required")
check(select(2, Loot.Save(nil, { item = EPIC, player = " " })) ~= nil, "who got it is required")
local edited = Loot.Save(r2.id, { item = "Robe of Volatile Power", player = "Altylass Hart", source = "Baron Geddon", note = "for the healer set" })
check(edited.at == T0 - 2 * DAY and edited.note == "for the healer set", "editing keeps the date")

-- Members can't
SetMe("Memberlass Hart", 4)
check(Loot.Save(nil, { item = EPIC, player = "Memberlass Hart" }) == nil, "member can't record loot")
SetMe("Officerguy Steele", 1)
Receive(ns, "loot", "fake", { item = "Fake", player = "Memberlass Hart", updated = T0, updatedBy = "Memberlass Hart" }, "GUILD", "Memberlass Hart-")
check(Loot.Get("fake") == nil, "member's loot record is ignored by others")

-- From other officers
Receive(ns, "loot", "x1", { link = MIDNIGHT, item = "ignored", player = "Altylass Hart", quality = 4, at = T0 - DAY,
  updated = T0, updatedBy = "Otherofficer Quayle" }, "GUILD", "Otherofficer Quayle-")
check(Loot.Get("x1") and Loot.Get("x1").link == MIDNIGHT and Loot.Get("x1").item == "Bonereaver's Edge", "link survives the trip intact")
Receive(ns, "loot", "x2", { link = "|cffa335ee|Hitem:1|h[Bad|Hurl:x|h]|h|r", item = "Shown instead", player = "Altylass Hart",
  at = T0 - 3 * DAY, updated = T0, updatedBy = "Otherofficer Quayle" }, "GUILD", "Otherofficer Quayle-")
check(Loot.Get("x2") and Loot.Get("x2").link == "" and Loot.Get("x2").item == "Shown instead", "a dodgy link is dropped, the record kept")
Receive(ns, "loot", "old", { item = "Ancient", player = "Altylass Hart", at = T0 - 400 * DAY, updated = T0, updatedBy = "Otherofficer Quayle" },
  "GUILD", "Otherofficer Quayle-")
check(Loot.Get("old") == nil, "loot older than a year isn't kept")

-- Searching and per-person history (alts count towards their main)
Receive(ns, "profiles", "altylass hart", { owner = "altylass hart", name = "Altylass Hart", main = "Memberlass Hart", updated = T0, updatedBy = "Altylass Hart" },
  "GUILD", "Altylass Hart-")
check(#Loot.List() == 4, "everything listed")
check(#Loot.List("ragnaros") == 1 and #Loot.List("ROBE") == 1 and #Loot.List("altylass hart") == 3, "search by source, item and name")
local mine = Loot.ForPlayer("Memberlass Hart")
check(#mine == 4 and mine[1].id == r.id, "a main's history includes their alts, newest first")
check(#Loot.ForPlayer("Altylass Hart") == 4, "looking up an alt gives the whole person")
SetNow(T0) -- one of them was exactly a day ago then
check(#Loot.ForPlayer("Memberlass Hart", 1) == 2, "history limited to recent days")

-- Pending drops while in a group
local mc = EV.Save(nil, { title = "Molten Core", kind = "raid", start = T0 - 600, duration = 180 })
GROUP = { "Memberlass Hart", "Altylass Hart" }
ZONE = "Molten Core"
RunTimers()
ClearSent()
FireEvent("CHAT_MSG_LOOT", "Altylass Hart receives loot: " .. EPIC .. ".", "Altylass Hart")
local p = Loot.Pending()[1]
check(#Loot.Pending() == 1 and p.player == "Altylass Hart" and p.source == "" and p.instance == "Molten Core"
  and p.difficulty == nil and p.event == mc.id,
  "epic drop goes to pending, tagged with the instance and tonight's event, but no difficulty")
FireEvent("ENCOUNTER_END", 672, "Ragnaros", 9, 40, 1)
FireEvent("CHAT_MSG_LOOT", "Memberlass Hart receives loot: " .. EPIC .. ".", "Memberlass Hart-Realm")
check(#Loot.Pending() == 2 and Loot.Pending()[1].source == "Ragnaros" and Loot.Pending()[1].player == "Memberlass Hart"
  and Loot.Pending()[1].instance == "Molten Core", "after a boss kill the boss is the source, and the instance is kept")
FireEvent("CHAT_MSG_LOOT", "Memberlass Hart receives loot: " .. EPIC .. ".", "Memberlass Hart")
check(#Loot.Pending() == 2, "the same drop announced twice is kept once")
FireEvent("CHAT_MSG_LOOT", "You receive loot: " .. MIDNIGHT .. "x2.", "Officerguy Steele")
check(#Loot.Pending() == 3 and Loot.Pending()[1].player == "Officerguy Steele", "my own loot is captured")
FireEvent("CHAT_MSG_LOOT", "Altylass Hart receives loot: " .. RARE .. ".", "Altylass Hart")
check(#Loot.Pending() == 3, "rare items are below the default threshold")
FireEvent("CHAT_MSG_LOOT", "Need Roll - 87 for " .. EPIC .. " by Altylass Hart", "Altylass Hart")
check(#Loot.Pending() == 3, "roll messages aren't loot")
TLN_DB.settings.lootQuality = 3
FireEvent("CHAT_MSG_LOOT", "Altylass Hart receives loot: " .. RARE .. ".", "Altylass Hart")
check(#Loot.Pending() == 4, "threshold can be lowered to rare")
RunTimers()
check(#SentRecords(ns) == 0, "pending drops stay on this client")

-- A member's copy doesn't use Waiting: it records the drop itself (more below)
SetMe("Memberlass Hart", 4)
local craftedId = Loot.AutoId(1234, "Altylass Hart", GetServerTime(), 1)
FireEvent("CHAT_MSG_LOOT", "Altylass Hart receives loot: " .. CRAFTED .. ".", "Altylass Hart")
check(#Loot.Pending() == 4, "a member's copy doesn't put drops in Waiting")
RunTimers()
check(Loot.Get(craftedId) and Loot.Get(craftedId).updatedBy == "Memberlass Hart", "it records them itself")
SetMe("Officerguy Steele", 1)
Loot.Delete(craftedId)
ClearSent()
GROUP = {}
FireEvent("CHAT_MSG_LOOT", "Altylass Hart receives loot: " .. CRAFTED .. ".", "Altylass Hart")
check(#Loot.Pending() == 4, "nobody collects drops outside a group")

-- Confirming and dismissing
local before = #Loot.List()
local target = Loot.Pending()[3] -- Memberlass Hart, from Ragnaros
local rec = Loot.ConfirmPending(target.pid, { note = "BiS" })
check(rec and rec.player == "Memberlass Hart" and rec.source == "Ragnaros" and rec.note == "BiS" and rec.event == mc.id
  and rec.instance == "Molten Core" and rec.difficulty == "", "confirming records the drop with any changes")
check(#Loot.Pending() == 3 and #Loot.List() == before + 1, "and takes it off the pending list")
Loot.DismissPending(Loot.Pending()[1].pid)
check(#Loot.Pending() == 2, "dismissing removes it")
check(select(2, Loot.ConfirmPending("nope")) ~= nil, "confirming something no longer pending is refused")

-- Removing loot
Loot.Delete(r2.id)
check(Loot.Get(r2.id) == nil, "officer removes a record")

-- /tln loot <name>
ClearPrints()
SlashCmdList.THELORDNELSON("loot memberlass hart")
check(Printed("Memberlass Hart: 4 item%(s%)"), "/tln loot lists a person's recent loot")

-- Where drops came from: boss, instance, and mobs I loot myself
Loot.ClearPending()
TLN_DB.settings.lootQuality = 4
GROUP = { "Memberlass Hart", "Altylass Hart" }
ZONE, DIFFICULTY = "Blackwing Lair", "Heroic"
FireEvent("PLAYER_ENTERING_WORLD")
local BOSSDROP = "|cffa335ee|Hitem:19364::::::::60:::::|h[Ashkandi, Greatsword of the Brotherhood]|h|r"
local TRASH = "|cffa335ee|Hitem:19436::::::::60:::::|h[Cloak of Draconic Might]|h|r"
local MINE = "|cffa335ee|Hitem:19437::::::::60:::::|h[Boots of Pure Thought]|h|r"

FireEvent("ENCOUNTER_START", 610, "Razorgore the Untamed", 14, 40)
FireEvent("ENCOUNTER_END", 610, "Razorgore the Untamed", 14, 40, 1)
FireEvent("CHAT_MSG_LOOT", "Altylass Hart receives loot: " .. BOSSDROP .. ".", "Altylass Hart")
local bossPending = Loot.Pending()[1]
check(bossPending.source == "Razorgore the Untamed" and bossPending.instance == "Blackwing Lair"
  and bossPending.difficulty == nil, "boss and instance are recorded together, without the difficulty")
check(Loot.PlaceText(bossPending) == "Razorgore the Untamed  ·  Blackwing Lair"
  and Loot.PlaceText(bossPending, true) == "Razorgore the Untamed in Blackwing Lair",
  "shown short in lists and in full in the detail")

SetNow(T0 + 6 * 60)
FireEvent("CHAT_MSG_LOOT", "Altylass Hart receives loot: " .. TRASH .. ".", "Altylass Hart")
p = Loot.Pending()[1]
check(p.source == "" and p.instance == "Blackwing Lair" and Loot.PlaceText(p) == "Blackwing Lair"
  and Loot.PlaceText(p, true) == "Blackwing Lair", "trash after the boss window gets just the instance")

FireEvent("ENCOUNTER_END", 611, "Vaelastrasz the Corrupt", 14, 40, 1)
FireEvent("ENCOUNTER_START", 612, "Broodlord Lashlayer", 14, 40)
FireEvent("CHAT_MSG_LOOT", "Memberlass Hart receives loot: " .. TRASH .. ".", "Memberlass Hart")
check(Loot.Pending()[1].player == "Memberlass Hart" and Loot.Pending()[1].source == "", "the next pull forgets the last boss")
FireEvent("ENCOUNTER_END", 612, "Broodlord Lashlayer", 14, 40, 0)
FireEvent("CHAT_MSG_LOOT", "Memberlass Hart receives loot: " .. BOSSDROP .. ".", "Memberlass Hart")
check(Loot.Pending()[1].source == "", "a wipe isn't a kill")

FireEvent("ENCOUNTER_END", 612, "Broodlord Lashlayer", 14, 40, 1)
ZONE = "Onyxia's Lair"
FireEvent("ZONE_CHANGED_NEW_AREA")
FireEvent("CHAT_MSG_LOOT", "Altylass Hart receives loot: " .. MINE .. ".", "Altylass Hart")
check(Loot.Pending()[1].source == "" and Loot.Pending()[1].instance == "Onyxia's Lair", "another instance forgets the last boss")

-- Corpses I loot myself name the mob
TARGET = { guid = "Creature-0-1-2-3-12457-0001", name = "Onyxian Warder" }
LOOT_WINDOW = { { MINE, TARGET.guid }, { TRASH, "Creature-0-1-2-3-99999-0002" } }
FireEvent("LOOT_OPENED")
FireEvent("CHAT_MSG_LOOT", "You receive loot: " .. MINE .. ".", "Officerguy Steele")
check(Loot.Pending()[1].player == "Officerguy Steele" and Loot.Pending()[1].source == "Onyxian Warder", "a mob I loot myself is named")
FireEvent("CHAT_MSG_LOOT", "You receive loot: " .. TRASH .. ".", "Officerguy Steele")
check(Loot.Pending()[1].source == "", "an item from a corpse I didn't have targeted isn't named")
FireEvent("CHAT_MSG_LOOT", "Memberlass Hart receives loot: " .. MINE .. ".", "Memberlass Hart")
check(Loot.Pending()[1].source == "", "someone else's copy isn't credited to my mob")

-- Secret values are skipped without errors
TARGET = { guid = "Creature-0-1-2-3-12458-0003", name = "Onyxian Whelp" }
LOOT_WINDOW = { { EPIC, TARGET.guid } }
SECRETS[ZONE], SECRETS["Onyxian Whelp"] = true, true
FireEvent("LOOT_OPENED")
FireEvent("CHAT_MSG_LOOT", "You receive loot: " .. EPIC .. ".", "Officerguy Steele")
check(Loot.Pending()[1].item == "Thunderfury, Blessed Blade of the Windseeker" and Loot.Pending()[1].source == ""
  and Loot.Pending()[1].instance == "", "secret instance and mob names are left blank")
for k in pairs(SECRETS) do SECRETS[k] = nil end

-- Confirming keeps the place; editing without it keeps it too; search finds it
local placed = Loot.ConfirmPending(bossPending.pid)
check(placed and placed.instance == "Blackwing Lair" and placed.difficulty == "", "confirmed drop keeps the instance")
local kept = Loot.Save(placed.id, { item = BOSSDROP, player = "Altylass Hart", source = "Razorgore the Untamed", note = "main spec" })
check(kept.instance == "Blackwing Lair", "an edit that leaves it out keeps it")
local older = Loot.Save(nil, { item = "Older record", player = "Altylass Hart", instance = "Blackwing Lair", difficulty = "Heroic" })
check(older.difficulty == "Heroic" and Loot.PlaceText(older, true) == "Blackwing Lair",
  "an older record's difficulty is kept but not shown: WoW Forever has none")
Loot.Delete(older.id)
check(#Loot.List("blackwing") == 1, "search matches the instance")
Receive(ns, "loot", "x3", { item = "Old style", player = "Altylass Hart", source = "Onyxia", at = NOW, updated = NOW,
  updatedBy = "Otherofficer Quayle" }, "GUILD", "Otherofficer Quayle-")
check(Loot.Get("x3") and Loot.Get("x3").instance == "" and Loot.PlaceText(Loot.Get("x3")) == "Onyxia",
  "a record from an older version still loads")
Receive(ns, "loot", "x4", { item = "Long", player = "Altylass Hart", instance = string.rep("a", 90), difficulty = string.rep("b", 50),
  at = NOW, updated = NOW, updatedBy = "Otherofficer Quayle" }, "GUILD", "Otherofficer Quayle-")
check(#Loot.Get("x4").instance == 60 and #Loot.Get("x4").difficulty == 30, "instance and difficulty are clamped")

Loot.ClearPending()
GROUP, ZONE, TARGET, LOOT_WINDOW = {}, nil, nil, {}

-- Pending drops are forgotten after a week
SetNow(T0 + 8 * DAY)
check(#Loot.Pending() == 0, "old pending drops are forgotten")

-- Raid nights: grouped by instance and evening, with loot after midnight counted in the night before
local t = os.date("*t", NOW - 3 * DAY)
t.hour, t.min, t.sec = 20, 0, 0
local EVE = os.time(t)
local function Raid(item, player, instance, at, difficulty, source)
  return Loot.Save(nil, { item = item, player = player, instance = instance, difficulty = difficulty or "Normal",
    source = source or "", at = at })
end
local mc1 = Raid("Onslaught Girdle", "Memberlass Hart", "Molten Core", EVE + 600, "Normal", "Garr")
Raid("Earthshaker", "Altylass Hart", "Molten Core", EVE + 3 * 3600)
Raid("Robe of Volatile Power", "Bob Tanner", "Molten Core", EVE + 5 * 3600) -- 1am
Raid("Ring of Binding", "Bob Tanner", "Onyxia's Lair", EVE + 3600)
Raid("Cloak of Flames", "Memberlass Hart", "Molten Core", EVE + DAY + 3600, "Heroic")
Raid("Bracers of Arcane Accuracy", "Bob Tanner", "Molten Core", EVE + DAY + 7200, "Normal")
local function Find(instance, at)
  for _, n in ipairs(Loot.Nights()) do
    if n.instance == instance and date("%Y%m%d", n.night) == date("%Y%m%d", at) then return n end
  end
end
local mc = Find("Molten Core", EVE)
check(mc and #mc.items == 3 and mc.items[1].item == "Robe of Volatile Power" and mc.items[3].id == mc1.id,
  "a night's loot is grouped, newest first, and loot after midnight stays in the night before")
check(mc and #mc.players == 3 and Loot.NightTitle(mc) == "Molten Core",
  "a night lists who got loot once each, and its title is the raid")
check(Find("Onyxia's Lair", EVE) and #Find("Onyxia's Lair", EVE).items == 1, "another raid the same evening is its own night")
local mc2 = Find("Molten Core", EVE + DAY)
check(mc2 and #mc2.items == 2 and Loot.NightTitle(mc2) == "Molten Core", "the next evening is a new night")
check(Loot.Night(mc.key) and Loot.Night(mc.key).key == mc.key and Loot.Night("nope") == nil, "a night is found by its key")
local nights = Loot.Nights()
for i = 2, #nights do
  if nights[i].items[1].at > nights[i - 1].items[1].at then check(false, "nights are newest first") end
end
check(Loot.NightTitle({ instance = "", event = "" }) == "Other loot", "loot from nowhere known is other loot")

-- Recording drops straight away (the default)
Loot.ClearPending()
TLN_DB.settings.lootAuto, TLN_DB.settings.lootQuality = true, 4
GROUP = { "Memberlass Hart", "Altylass Hart" }
ZONE, DIFFICULTY = "Molten Core", "Normal"
FireEvent("PLAYER_ENTERING_WORLD")
RunTimers()
ClearSent()
ClearPrints()
local function AutoCount()
  local n = 0
  for _, x in ipairs(Loot.List()) do if x.id:find("^auto%-") then n = n + 1 end end
  return n
end
local now = GetServerTime()
local autoId = Loot.AutoId(19019, "Memberlass Hart", now, 1)
FireEvent("CHAT_MSG_LOOT", "Memberlass Hart receives loot: " .. EPIC .. ".", "Memberlass Hart")
check(Loot.Get(autoId) == nil, "a drop is written after a short wait")
RunTimers()
local auto = Loot.Get(autoId)
check(auto and auto.player == "Memberlass Hart" and auto.instance == "Molten Core" and auto.difficulty == ""
  and auto.author == "Officerguy Steele" and auto.at == now, "an officer in a group records a good drop straight away")
check(#Loot.Pending() == 0 and Printed("recorded in"), "it doesn't wait in the pending list, and says it's recorded")
local sentAuto = SentRecords(ns)
check(#sentAuto == 1 and sentAuto[1].code == "lo", "and shares it with the guild")
FireEvent("CHAT_MSG_LOOT", "Memberlass Hart receives loot: " .. EPIC .. ".", "Memberlass Hart")
RunTimers()
check(AutoCount() == 1, "the same drop announced twice is recorded once")
SetNow(now + 300)
FireEvent("CHAT_MSG_LOOT", "Memberlass Hart receives loot: " .. EPIC .. ".", "Memberlass Hart")
RunTimers()
check(AutoCount() == 2 and Loot.Get(Loot.AutoId(19019, "Memberlass Hart", now, 2)), "a second one that night gets its own record")

-- Another officer in the raid got there first: their record stands and mine isn't written
local other = Loot.AutoId(19364, "Altylass Hart", GetServerTime(), 1)
ClearSent()
FireEvent("CHAT_MSG_LOOT", "Altylass Hart receives loot: " .. BOSSDROP .. ".", "Altylass Hart")
Receive(ns, "loot", other, { link = BOSSDROP, item = "Ashkandi, Greatsword of the Brotherhood", player = "Altylass Hart",
  source = "Razorgore the Untamed", instance = "Molten Core", at = GetServerTime(), updated = GetServerTime(),
  updatedBy = "Otherofficer Quayle" }, "GUILD", "Otherofficer Quayle-")
RunTimers()
check(Loot.Get(other) and Loot.Get(other).updatedBy == "Otherofficer Quayle" and Loot.Get(other).source == "Razorgore the Untamed"
  and #SentRecords(ns) == 0, "two officers in one raid make one record between them")
check(Loot.AutoId(19364, "Altylass Hart", GetServerTime(), 1) == other and #other <= 80, "every officer works out the same id")

-- An officer on an older version put another night in its id: it's still the same drop, so mine isn't written
local older = "auto-19019-altylass_hart-20000101-1"
local before = AutoCount()
ClearSent()
FireEvent("CHAT_MSG_LOOT", "Altylass Hart receives loot: " .. EPIC .. ".", "Altylass Hart")
Receive(ns, "loot", older, { link = EPIC, item = "Item 19019", player = "Altylass Hart", instance = "Molten Core",
  at = GetServerTime() - 30, updated = GetServerTime(), updatedBy = "Otherofficer Quayle" }, "GUILD", "Otherofficer Quayle-")
RunTimers()
check(Loot.Get(older) and AutoCount() == before + 1 and not Loot.Get(Loot.AutoId(19019, "Altylass Hart", GetServerTime(), 1))
  and #SentRecords(ns) == 0, "a drop another officer recorded under an older id isn't recorded twice")

-- Members' copies record drops too, Epic and better, waiting longer so an officer in the raid goes first
local count = AutoCount()
local soonest, latest = math.huge, 0
for _ = 1, 50 do
  local w = Loot.AutoWait()
  soonest, latest = math.min(soonest, w), math.max(latest, w)
end
check(soonest >= 1 and latest <= Loot.AUTO_WAIT, "an officer waits up to five seconds before writing a drop")
SetMe("Memberlass Hart", 4)
soonest, latest = math.huge, 0
for _ = 1, 50 do
  local w = Loot.AutoWait()
  soonest, latest = math.min(soonest, w), math.max(latest, w)
end
check(soonest >= 6 and latest <= 20 and soonest > Loot.AUTO_WAIT, "a member waits 6 to 20 seconds, after any officer")
TLN_DB.settings.lootQuality = 3 -- a member's own setting doesn't count
ClearSent()
FireEvent("CHAT_MSG_LOOT", "Altylass Hart receives loot: " .. RARE .. ".", "Altylass Hart")
RunTimers()
check(AutoCount() == count, "a member's copy doesn't record a rare, whatever its own setting")
local trashId = Loot.AutoId(19436, "Altylass Hart", GetServerTime(), 1)
FireEvent("CHAT_MSG_LOOT", "Altylass Hart receives loot: " .. TRASH .. ".", "Altylass Hart")
check(Loot.Get(trashId) == nil, "a member's copy waits before writing")
RunTimers()
check(AutoCount() == count + 1 and Loot.Get(trashId) and Loot.Get(trashId).updatedBy == "Memberlass Hart"
  and #SentRecords(ns) == 1, "then records an epic drop and shares it, with no officer there")
TLN_DB.settings.lootCapture = false
FireEvent("CHAT_MSG_LOOT", "Altylass Hart receives loot: " .. MINE .. ".", "Altylass Hart")
RunTimers()
check(AutoCount() == count + 1, "a member who turned recording off records nothing")
SetMe("Officerguy Steele", 1)
FireEvent("CHAT_MSG_LOOT", "Altylass Hart receives loot: " .. MINE .. ".", "Altylass Hart")
RunTimers()
check(AutoCount() == count + 1, "nor does an officer")
TLN_DB.settings.lootCapture, TLN_DB.settings.lootQuality = true, 4

-- What a member may write: only a drop their copy saw, under the id every copy works out for it.
-- later: how many seconds after the drop the record was written.
local function FromMember(id, fields, who)
  fields.updated, fields.updatedBy = (fields.at or GetServerTime()) + (fields.later or 10), who or "Memberlass Hart"
  fields.later = nil
  Receive(ns, "loot", id, fields, "GUILD", (who or "Memberlass Hart") .. "-")
end
local function Boots(player, at, extra)
  local f = { link = MINE, item = "Boots of Pure Thought", player = player, at = at }
  for k, v in pairs(extra or {}) do f[k] = v end
  return f
end
local dropAt = GetServerTime()
local memberId = Loot.AutoId(19437, "Collingwud Ashford", dropAt, 1)
FromMember(memberId, Boots("Collingwud Ashford", dropAt, { later = 12 }))
check(Loot.Get(memberId) and Loot.Get(memberId).updatedBy == "Memberlass Hart", "a member's automatic record is accepted")
FromMember(memberId, Boots("Collingwud Ashford", dropAt, { later = 15, source = "Ragnaros" }), "Altylass Hart")
check(Loot.Get(memberId).updatedBy == "Memberlass Hart" and Loot.Get(memberId).source ~= "Ragnaros",
  "another member's copy written later doesn't replace it")
FromMember(memberId, Boots("Collingwud Ashford", dropAt, { later = 8, source = "Ragnaros" }), "Altylass Hart")
check(Loot.Get(memberId).updatedBy == "Altylass Hart" and Loot.Get(memberId).source == "Ragnaros",
  "one written first does, so every copy settles on the first")
FromMember(memberId, Boots("Rodneyy Swift", dropAt, { later = 6 }))
check(Loot.Get(memberId).player == "Collingwud Ashford", "a member can't say someone else got it")
local otherId = Loot.AutoId(19436, "Rodneyy Swift", dropAt, 1)
FromMember(otherId, Boots("Rodneyy Swift", dropAt))
check(Loot.Get(otherId) == nil, "or put another item under a drop's id, to block the real one")
FromMember(otherId, { link = TRASH, item = "Cloak of Draconic Might", player = "Rodneyy Swift", at = dropAt, note = "lol" })
check(Loot.Get(otherId) == nil, "or add a note")
local lateId = Loot.AutoId(19436, "Rodneyy Swift", dropAt - 3600, 1)
FromMember(lateId, { link = TRASH, item = "Cloak of Draconic Might", player = "Rodneyy Swift", at = dropAt - 3600, later = 3600 })
check(Loot.Get(lateId) == nil, "or record a drop long after it happened")
local manyId = Loot.AutoId(19436, "Rodneyy Swift", dropAt, 99)
FromMember(manyId, { link = TRASH, item = "Cloak of Draconic Might", player = "Rodneyy Swift", at = dropAt })
check(Loot.Get(manyId) == nil, "or the 99th copy of one item to one player in a night")
FromMember(otherId, { link = TRASH, item = "Cloak of Draconic Might", player = "Rodneyy Swift", at = dropAt })
check(Loot.Get(otherId) and Loot.Get(otherId).player == "Rodneyy Swift", "while the real drop under its own id is fine")
FromMember(memberId, Boots("Collingwud Ashford", dropAt, { deleted = true, later = 7 }))
check(Loot.Get(memberId) and not Loot.Get(memberId).deleted, "members can't remove loot")
FromMember("x-handmade", Boots("Collingwud Ashford", dropAt))
check(Loot.Get("x-handmade") == nil, "or record anything but a drop they saw")
FromMember(autoId, { link = EPIC, item = "Thunderfury", player = "Memberlass Hart", at = now, later = 1 })
check(Loot.Get(autoId).updatedBy == "Officerguy Steele", "or replace one an officer recorded, even with an earlier copy")
check(Loot.Save(memberId, { item = MINE, player = "Collingwud Ashford", note = "Checked" })
  and Loot.Get(memberId).note == "Checked", "an officer can edit a member's record")
FromMember(memberId, Boots("Collingwud Ashford", dropAt, { later = 1 }))
check(Loot.Get(memberId).note == "Checked", "and once an officer has, members can't replace it")
local zeroId = Loot.AutoId(19436, "Boscawen Pryce", dropAt, 1):gsub("%-1$", "-01")
FromMember(zeroId, { link = TRASH, item = "Cloak of Draconic Might", player = "Boscawen Pryce", at = dropAt })
check(Loot.Get(zeroId) == nil, "a copy number written another way (-01) isn't a second id for the same drop")

-- A member's record sent live has to be new; an old one only comes in a catch-up, relayed
local pastAt = dropAt - 3 * 86400
local pastId = Loot.AutoId(19436, "Boscawen Pryce", pastAt, 1)
FromMember(pastId, { link = TRASH, item = "Cloak of Draconic Might", player = "Boscawen Pryce", at = pastAt })
check(Loot.Get(pastId) == nil, "a member can't make up a drop on a past night")
Receive(ns, "loot", pastId, { link = TRASH, item = "Cloak of Draconic Might", player = "Boscawen Pryce", at = pastAt,
  updated = pastAt + 10, updatedBy = "Memberlass Hart" }, "WHISPER", "Altylass Hart-")
check(Loot.Get(pastId) and Loot.Get(pastId).updatedBy == "Memberlass Hart", "but a catch-up brings in one recorded then")
local heldAt = dropAt - 12 * 60
local heldId = Loot.AutoId(19436, "Hargood Storm", heldAt, 1)
FromMember(heldId, { link = TRASH, item = "Cloak of Draconic Might", player = "Hargood Storm", at = heldAt })
check(Loot.Get(heldId) ~= nil, "one the game held back through a boss fight still comes in live")

-- Near the 6am line, a copy whose realm clock is an hour out files a drop under the night either side
local t0 = GetServerTime()
local d = TLN.ServerDate("*t", t0)
local dawn = TLN.ServerTime({ year = d.year, month = d.month, day = d.day, hour = 6, min = 30 })
SetNow(dawn + 10)
local hourOutId = Loot.AutoId(19436, "Pellew Grange", dawn - 3600, 1)
check(hourOutId ~= Loot.AutoId(19436, "Pellew Grange", dawn, 1), "the test drop is on the 6am line")
FromMember(hourOutId, { link = TRASH, item = "Cloak of Draconic Might", player = "Pellew Grange", at = dawn })
check(Loot.Get(hourOutId) ~= nil, "it's still accepted")
local farId = Loot.AutoId(19436, "Pellew Grange", dawn - 2 * 86400, 1) -- two nights before ours
FromMember(farId, { link = TRASH, item = "Cloak of Draconic Might", player = "Pellew Grange", at = dawn })
check(Loot.Get(farId) == nil, "but not under a night a whole day out")
SetNow(t0)

-- The same item twice to one player in a night: a copy that hadn't caught up gave the later drop the
-- first id, so the earlier drop, written first, takes it back
local firstAt, secondAt = t0 - 25 * 60, t0 - 60
local twiceId = Loot.AutoId(19437, "Pellew Grange", firstAt, 1)
FromMember(twiceId, Boots("Pellew Grange", secondAt, { later = 8 }), "Altylass Hart")
check(Loot.Get(twiceId).at == secondAt, "the later drop holds the first id on this copy")
FromMember(twiceId, Boots("Pellew Grange", firstAt, { later = 8 }))
check(Loot.Get(twiceId).at == firstAt, "the earlier drop, written first, replaces it")
FromMember(twiceId, Boots("Pellew Grange", secondAt, { later = 9 }), "Altylass Hart")
check(Loot.Get(twiceId).at == firstAt, "and the later one can't take it back")

-- Someone took a drop's id earlier in the night: the real drop gets the next one instead of being lost
local tonight = GetServerTime()
local takenId = Loot.AutoId(19019, "Rodneyy Swift", tonight, 1)
SetNow(tonight - 2 * 3600)
FromMember(takenId, { link = EPIC, item = "Thunderfury", player = "Rodneyy Swift", at = tonight - 2 * 3600 })
SetNow(tonight)
check(Loot.Get(takenId) ~= nil, "a member's record from earlier holds the id")
FireEvent("CHAT_MSG_LOOT", "Rodneyy Swift receives loot: " .. EPIC .. ".", "Rodneyy Swift")
RunTimers()
local nextId = Loot.AutoId(19019, "Rodneyy Swift", tonight, 2)
check(Loot.Get(nextId) and Loot.Get(nextId).at == tonight, "the real drop is recorded under the next free id")

-- Names that look the same in an id (accented letters) are still different players
FireEvent("CHAT_MSG_LOOT", "Jöhn Ashford receives loot: " .. EPIC .. ".", "Jöhn Ashford")
FireEvent("CHAT_MSG_LOOT", "Jähn Ashford receives loot: " .. EPIC .. ".", "Jähn Ashford")
RunTimers()
local function GotThunderfury(player)
  for _, r in ipairs(Loot.List()) do if r.player == player and r.itemId == 19019 then return true end end
end
check(GotThunderfury("Jöhn Ashford") and GotThunderfury("Jähn Ashford"), "both get a record of their own")

-- A member's copy written just after an officer's (a slow connection) gives way to the officer's
local raceId = Loot.AutoId(19436, "Boscawen Pryce", dropAt, 1)
FromMember(raceId, { link = TRASH, item = "Cloak of Draconic Might", player = "Boscawen Pryce", at = dropAt, later = 7 })
check(Loot.Get(raceId) and Loot.Get(raceId).updatedBy == "Memberlass Hart", "a member's copy arrives first")
Receive(ns, "loot", raceId, { link = TRASH, item = "Cloak of Draconic Might", player = "Boscawen Pryce", at = dropAt,
  source = "Ragnaros", updated = dropAt + 3, updatedBy = "Otherofficer Quayle" }, "GUILD", "Otherofficer Quayle-")
check(Loot.Get(raceId).updatedBy == "Otherofficer Quayle" and Loot.Get(raceId).source == "Ragnaros",
  "then the officer's, written earlier, still wins")

-- An officer who checks each drop first: one a member's copy has recorded is updated, not recorded twice
TLN_DB.settings.lootAuto = false
local seenAt = GetServerTime()
local seenId = Loot.AutoId(19437, "Hargood Storm", seenAt, 1)
FromMember(seenId, Boots("Hargood Storm", seenAt, { later = 8 }))
FireEvent("CHAT_MSG_LOOT", "Hargood Storm receives loot: " .. MINE .. ".", "Hargood Storm")
local waiting = Loot.Pending()[1]
check(waiting and waiting.player == "Hargood Storm" and Loot.RecordedAs(waiting) == seenId, "Waiting knows it's already recorded")
local total = #Loot.List()
local confirmed = Loot.ConfirmPending(waiting.pid, { note = "Checked" })
check(confirmed and confirmed.id == seenId and #Loot.List() == total and Loot.Get(seenId).note == "Checked"
  and Loot.Get(seenId).updatedBy == "Officerguy Steele", "recording it updates that record instead of adding another")
TLN_DB.settings.lootAuto = true
count = AutoCount()

-- Only in raids: not in a dungeon or the open world, even in a group
local pending = #Loot.Pending()
INSTANCE_TYPE, ZONE = "party", "Scarlet Monastery"
FireEvent("CHAT_MSG_LOOT", "Memberlass Hart receives loot: " .. BOSSDROP .. ".", "Memberlass Hart")
RunTimers()
check(not Loot.InRaid() and AutoCount() == count and #Loot.Pending() == pending, "drops in a dungeon aren't recorded")
INSTANCE_TYPE, ZONE = "raid", nil
FireEvent("CHAT_MSG_LOOT", "Memberlass Hart receives loot: " .. BOSSDROP .. ".", "Memberlass Hart")
RunTimers()
check(not Loot.InRaid() and AutoCount() == count and #Loot.Pending() == pending, "nor in the open world")
ZONE = "Molten Core"
FireEvent("CHAT_MSG_LOOT", "Memberlass Hart receives loot: " .. BOSSDROP .. ".", "Memberlass Hart")
RunTimers()
check(Loot.InRaid() and AutoCount() == count + 1, "but the same drop in a raid is")
GROUP, ZONE = {}, nil

-- Raid nights show their raid's picture
local ony = Find("Onyxia's Lair", EVE)
check(Loot.NightArt(ony) and Loot.NightArt(ony):find("raids\\ony%-small$") and Loot.NightText(ony):find("^|T.-ony%-small:16:16|t  Onyxia's Lair$"),
  "a night in a raid with a picture shows it")
check(Loot.NightArt(Find("Molten Core", EVE)) == nil and Loot.NightText(Find("Molten Core", EVE)) == "Molten Core",
  "a raid without a picture just has its name")
check(Loot.NightArt(ony, true):find("raids\\ony$"), "a night's page uses the large picture")
