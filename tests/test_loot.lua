-- Loot history: links, recording, permissions, pending drops from loot messages.

local ns = LoadAddon()
Boot({})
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
  and p.difficulty == "Normal" and p.event == mc.id,
  "epic drop goes to pending, tagged with the instance, its difficulty and tonight's event")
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

SetMe("Memberlass Hart", 4)
FireEvent("CHAT_MSG_LOOT", "Altylass Hart receives loot: " .. CRAFTED .. ".", "Altylass Hart")
SetMe("Officerguy Steele", 1)
GROUP = {}
FireEvent("CHAT_MSG_LOOT", "Altylass Hart receives loot: " .. CRAFTED .. ".", "Altylass Hart")
check(#Loot.Pending() == 4, "only officers in a group collect drops")

-- Confirming and dismissing
local before = #Loot.List()
local target = Loot.Pending()[3] -- Memberlass Hart, from Ragnaros
local rec = Loot.ConfirmPending(target.pid, { note = "BiS" })
check(rec and rec.player == "Memberlass Hart" and rec.source == "Ragnaros" and rec.note == "BiS" and rec.event == mc.id
  and rec.instance == "Molten Core" and rec.difficulty == "Normal", "confirming records the drop with any changes")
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

-- Where drops came from: boss, instance, difficulty, and mobs I loot myself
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
  and bossPending.difficulty == "Heroic", "boss, instance and difficulty are recorded together")
check(Loot.PlaceText(bossPending) == "Razorgore the Untamed  ·  Blackwing Lair"
  and Loot.PlaceText(bossPending, true) == "Razorgore the Untamed in Blackwing Lair (Heroic)",
  "shown short in lists and in full in the detail")

SetNow(T0 + 6 * 60)
FireEvent("CHAT_MSG_LOOT", "Altylass Hart receives loot: " .. TRASH .. ".", "Altylass Hart")
p = Loot.Pending()[1]
check(p.source == "" and p.instance == "Blackwing Lair" and Loot.PlaceText(p) == "Blackwing Lair"
  and Loot.PlaceText(p, true) == "Blackwing Lair (Heroic)", "trash after the boss window gets just the instance")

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
check(placed and placed.instance == "Blackwing Lair" and placed.difficulty == "Heroic", "confirmed drop keeps instance and difficulty")
local kept = Loot.Save(placed.id, { item = BOSSDROP, player = "Altylass Hart", source = "Razorgore the Untamed", note = "main spec" })
check(kept.instance == "Blackwing Lair" and kept.difficulty == "Heroic", "an edit that leaves them out keeps them")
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
