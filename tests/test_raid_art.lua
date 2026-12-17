-- Raids and dungeons on events: which raid an event is (for its picture), from its title or its
-- attunement, and which dungeon (for the form's picker and the event's page).

local ns = LoadAddon()
Boot({})
RunTimers()
local EV = ns.TLN.Events

local function Raid(title, kind, attune)
  local r = EV.RaidOf({ title = title, kind = kind or "raid", attune = attune or "" })
  return r and r.id
end

check(Raid("Onyxia's Lair") == "ony" and Raid("Weekly ONYXIA") == "ony" and Raid("Ony run") == "ony",
  "Onyxia's Lair by name, any case, or by its short name")
check(Raid("Pony race") == nil and Raid("Money run") == nil and Raid("Onyx hunt") == nil,
  "the short name only matches a whole word")
check(Raid("Hyjal Summit") == "hyjal" and Raid("Mount Hyjal clear") == "hyjal", "Hyjal Summit")
check(Raid("The Barrow Deeps") == "barrow" and Raid("Barrow Deeps alt run") == "barrow", "The Barrow Deeps")
check(Raid("Raid night", "raid", "std-ony") == "ony", "a raid needing the Onyxia attunement is Onyxia's Lair")
check(Raid("Raid night") == nil, "a raid it can't place has no picture")
check(Raid("Onyxia's Lair", "social") == nil and Raid("Barrow Deeps", "dungeon") == nil, "only Raid events get one")

check(EV.RaidArt({ title = "Hyjal Summit", kind = "raid" }) == "Interface\\AddOns\\TheLordNelson\\Media\\raids\\hyjal"
  and EV.RaidArt({ title = "Hyjal Summit", kind = "raid" }, true) == "Interface\\AddOns\\TheLordNelson\\Media\\raids\\hyjal-small",
  "the picture for an event's page, and the small one for lists")
check(EV.TitleText({ title = "Onyxia's Lair", kind = "raid" }) == "|TInterface\\AddOns\\TheLordNelson\\Media\\raids\\ony-small:16:16|t  Onyxia's Lair"
  and EV.TitleText({ title = "Guild social", kind = "social" }) == "Guild social", "list titles show the raid's icon first")
-- (run.cjs checks every raid here has its pictures in Media/raids.)

-- Dungeons: which one a Dungeon event is, for the form's picker and the event's page
local function Dungeon(title, kind)
  local d = EV.DungeonOf({ title = title, kind = kind or "dungeon" })
  return d and d.name
end
check(#EV.DUNGEONS == 35 and EV.DUNGEONS[1].id == "d1" and EV.DUNGEONS[1].name == "Hall of Thanes",
  "WoW Forever's dungeons are listed, new ones first")
check(Dungeon("The Deadmines") == "The Deadmines" and Dungeon("Deadmines for the new folk") == "The Deadmines",
  "a dungeon by name, with or without \"The\"")
check(Dungeon("Lower Blackrock Spire") == "Lower Blackrock Spire" and Dungeon("Upper Blackrock Spire run") == "Upper Blackrock Spire",
  "the longest name wins")
check(Dungeon("Dire Maul (North) tribute") == "Dire Maul (North)" and Dungeon("Scarlet Monastery – Library") == "Scarlet Monastery – Library",
  "names with brackets and dashes")
check(Dungeon("Levelling night") == nil and Dungeon("The Deadmines", "raid") == nil, "only Dungeon events it can place")
check(EV.RaidOf({ title = "The Deadmines", kind = "dungeon" }) == nil, "dungeons have no raid picture")

-- Raid sizes
for id, size in pairs({ ony = 40, hyjal = 20, barrow = 10 }) do
  local found
  for _, r in ipairs(ns.TLN.Events.RAIDS) do if r.id == id then found = r.size end end
  check(found == size, id .. " takes " .. size)
end
for _, r in ipairs(EV.RAIDS) do
  check(r.need.tank + r.need.healer + r.need.dps == r.size, r.id .. "'s roles add up to its size")
end

-- What picking a raid puts in the form's numbers
local function Need(id, tank, healer, dps)
  local picked
  for _, r in ipairs(EV.RAIDS) do if r.id == id then picked = r end end
  if id == "dungeon" then picked = EV.DUNGEONS[1] end
  local n = EV.NeedFor(picked, { tank = tank, healer = healer, dps = dps })
  return n and (n.tank .. "/" .. n.healer .. "/" .. n.dps)
end
check(Need("ony", 0, 0, 0) == "2/8/30", "an empty form gets the raid's numbers")
check(Need("barrow", 2, 8, 30) == "2/2/6", "another raid's numbers are replaced")
check(Need("hyjal", 3, 5, 12) == nil and Need(nil, 0, 1, 0) == nil, "numbers an officer typed stay")
check(Need(nil, 2, 4, 14) == "0/0/0" and Need("dungeon", 2, 4, 14) == "0/0/0", "a raid's numbers don't stay for something else")
