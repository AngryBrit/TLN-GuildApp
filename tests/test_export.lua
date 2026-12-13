-- Export: the roster, attendance, loot and an event's line-up as text to copy out of the game.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, EV, Loot, EX = ns.TLN, ns.TLN.Events, ns.TLN.Loot, ns.TLN.Export
local DAY, HOUR = 86400, 3600

local function Lines(text)
  local t = {}
  for line in (text .. "\n"):gmatch("(.-)\n") do t[#t + 1] = line end
  return t
end
local function Cells(line)
  local t = {}
  for c in (line .. "\t"):gmatch("(.-)\t") do t[#t + 1] = c end
  return t
end

-- The table format
local sheet = EX.Table("sheet", { "A", "B", "C" }, { { "x|cffff0000y", "", 3 }, { "tab\there", "line\nbreak" } })
local rows = Lines(sheet)
check(#rows == 3 and rows[1] == "A\tB\tC", "a spreadsheet export starts with a header row")
check(#Cells(rows[2]) == 3 and #Cells(rows[3]) == 3, "every row has a cell for each column")
check(not sheet:find("|", 1, true), "escape codes are removed")
check(Cells(rows[3])[1] == "tab here" and Cells(rows[3])[2] == "line break", "tabs and line breaks in cells become spaces")
local chat = EX.Table("chat", { "A", "B", "C" }, { { "Pellew Thorne", "", "Tanks" } })
check(chat == "Pellew Thorne - Tanks", "a Discord export is one line per row, skipping empty cells")

-- Roster
local roster = Lines(EX.Roster("sheet"))
check(roster[1]:find("^Name\tRank\tLevel\tClass\tRole") and #roster == 1 + #TLN.rosterList, "roster has a row per member")
check(EX.Roster("chat"):find("Memberlass Hart - Rank 4 - 60 - Warrior", 1, true), "roster for Discord")

-- An event with sign-ups and attendance
local e = EV.Save(nil, { title = "Molten Core", kind = "raid", start = NOW + HOUR, duration = 120, need = {} })
local function signup(owner, status, role)
  ns.Store.Apply("signups", e.id .. ":" .. owner:lower(), { owner = owner, name = owner, event = e.id, status = status,
    role = role, note = "", start = e.start, updated = NOW + 1, updatedBy = owner })
end
signup("Memberlass Hart", "accept", "healer")
signup("Altylass Hart", "decline", "dps")
local ev = Lines(EX.Event("sheet", e.id))
check(ev[1]:find("^Molten Core, ") and ev[2]:find("^Name\tReply\tRole"), "event export has the title, then a header")
check(Cells(ev[3])[1] == "Memberlass Hart" and Cells(ev[3])[2] == "Coming" and Cells(ev[3])[6] == "",
  "Coming first, and attended is blank before attendance is taken")
SetNow(e.start + 10 * 60)
GROUP = { "Memberlass Hart" }
EV.TakeAttendance(e.id)
ev = Lines(EX.Event("sheet", e.id))
check(Cells(ev[3])[6] == "Yes" and Cells(ev[4])[1] == "Altylass Hart" and Cells(ev[4])[6] == "No", "attended shown once taken")
check(EX.Event("sheet", "nope") == "", "an unknown event exports nothing")

-- Attendance
SetNow(NOW + DAY)
local att = Lines(EX.Attendance("sheet"))
check(att[1]:find("^Name\tAttended\tEvents") and Cells(att[2])[4] == "100%", "attendance, best first")

-- Loot, with the search applied
Loot.Save(nil, { item = "Robe of Volatile Power", player = "Memberlass Hart", source = "Baron Geddon", instance = "Molten Core" })
Loot.Save(nil, { item = "Onslaught Girdle", player = "Altylass Hart", source = "Ragnaros", instance = "Molten Core" })
local loot = Lines(EX.Loot("sheet"))
check(#loot == 3 and loot[1]:find("^Date\tItem\tWho got it"), "loot export has a row per item")
local found = Lines(EX.Loot("sheet", "geddon"))
check(#found == 2 and Cells(found[2])[2] == "Robe of Volatile Power", "loot export follows the search")

-- The chat command needs the window's copy box
ClearPrints()
SlashCmdList.THELORDNELSON("export nonsense")
check(Printed("Export what"), "unknown export explains the choices")
