-- Raid groups: drafts, publishing, who's told, inviting one raid, and the buff check.

local DAY, HOUR = 86400, 3600
-- { name, rank, online, class file }; the roster stub makes everyone a Warrior, so classes are set here
local PEOPLE = {
  { "Pellew Thorne", "WARRIOR" }, { "Fremantle Rook", "PRIEST" }, { "Berryy Marsh", "SHAMAN" }, { "Duckworth Grey", "MAGE" },
  { "Hargood Storm", "HUNTER" }, { "Capel Thistle", "PALADIN" }, { "Hardyy Blackmoor", "DRUID" }, { "Boscawen Pryce", "WARLOCK" },
}
local CLASS = {}
ROSTER[#ROSTER + 1] = { "Raidleader Vane-", 2, true }
for _, p in ipairs(PEOPLE) do
  ROSTER[#ROSTER + 1] = { p[1] .. "-", 4, true }
  CLASS[p[1] .. "-"] = p[2]
end
local roster = GetGuildRosterInfo
function GetGuildRosterInfo(i)
  local r = { roster(i) }
  local file = CLASS[r[1]]
  if file then r[5], r[11] = file:sub(1, 1) .. file:sub(2):lower(), file end
  return unpack(r, 1, 17)
end

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, Store, EV, RP = ns.TLN, ns.Store, ns.TLN.Events, ns.TLN.RaidPlans

local function signup(e, name, status, role)
  Store.Apply("signups", e.id .. ":" .. name:lower(), { owner = name, name = name, event = e.id, status = status or "accept",
    role = role or "dps", note = "", start = e.start, updated = NOW, updatedBy = name })
end
local function spec(name, text)
  Store.Apply("profiles", name:lower(), { owner = name, name = name, spec = text, role = "dps", updated = NOW, updatedBy = name })
end
local function has(list, text)
  for _, s in ipairs(list) do if s:find(text, 1, true) then return true end end
  return false
end

SetMe("Officerguy Steele", 1)
local e = EV.Save(nil, { title = "Barrow Deeps", kind = "raid", start = NOW + 2 * DAY, duration = 180, need = {} })
signup(e, "Pellew Thorne", "accept", "tank")
signup(e, "Fremantle Rook", "accept", "healer")
signup(e, "Berryy Marsh", "accept", "healer")
signup(e, "Duckworth Grey")
signup(e, "Hargood Storm", "tentative")
signup(e, "Capel Thistle", "decline")
signup(e, "Memberlass Hart")

-- A new plan, and who's still to place ------------------------------------------------------------------
local plan = RP.Edit(e.id)
check(#plan.raids == 1 and plan.raids[1].name == "Raid 1" and plan.raids[1].size == 10, "starts as one raid of the event's size")
local pool = RP.Pool(e, plan)
check(#pool == 6 and pool[1].name == "Pellew Thorne" and pool[2].name == "Berryy Marsh" and pool[6].name == "Hargood Storm",
  "still to place: tanks, healers, DPS, then maybes, without anyone who can't come")
EV.SetStandby(e.id, "Duckworth Grey", true)
check(#RP.Pool(EV.Get(e.id), plan) == 5, "standby isn't there to place")
EV.SetStandby(e.id, "Duckworth Grey", false)
e = EV.Get(e.id)

-- Placing ---------------------------------------------------------------------------------------------------
check(RP.Place(plan, "Pellew Thorne", 1, 1) and RP.Place(plan, "Fremantle Rook", 1, 6), "people go in places")
check(RP.WhereText(plan, "pellew thorne") == "Raid 1, group 1" and RP.WhereText(plan, "Fremantle Rook") == "Raid 1, group 2",
  "five to a group")
check(not RP.Place(plan, "Pellew Thorne", 1, 1), "putting them where they are changes nothing")
check(not RP.Place(plan, "Pellew Thorne", 1, 11) and not RP.Place(plan, "Pellew Thorne", 2, 1), "only places there are")
RP.Place(plan, "Pellew Thorne", 1, 6)
check(plan.raids[1].people[6] == "Pellew Thorne" and plan.raids[1].people[1] == "Fremantle Rook", "a filled place swaps")
RP.Place(plan, "Berryy Marsh", 1, 1)
check(RP.WhereIs(plan, "Fremantle Rook") == nil and RP.CountPlaced(plan.raids[1]) == 2,
  "someone new takes the place, and who was there goes back")
check(RP.Unplace(plan, "Berryy Marsh") and not RP.Unplace(plan, "Berryy Marsh"), "taking someone out")

-- Raids -------------------------------------------------------------------------------------------------------
check(RP.AddRaid(plan, 20) == 2 and plan.raids[2].name == "Raid 2" and plan.raids[2].size == 20, "a second raid")
RP.Place(plan, "Pellew Thorne", 2, 20)
check(RP.WhereIs(plan, "Pellew Thorne") == 2 and RP.CountPlaced(plan.raids[1]) == 0, "moving between raids leaves the first")
RP.SetSize(plan, 2, 10)
check(RP.WhereText(plan, "Pellew Thorne") == "Raid 2, group 1", "shrinking a raid moves people into its empty places")
RP.SetSize(plan, 2, 20)
for i = 1, 11 do plan.raids[2].people[i] = "Filler " .. string.char(64 + i) end
RP.SetSize(plan, 2, 10)
check(RP.CountPlaced(plan.raids[2]) == 10 and not RP.WhereIs(plan, "Filler K"), "with none empty, they go back to be placed")
check(not RP.SetSize(plan, 2, 15), "only 10, 20 or 40")
check(RP.RemoveRaid(plan, 1) and plan.raids[1].name == "Raid 2" and not RP.RemoveRaid(plan, 1), "the last raid can't be removed")
check(RP.AddRaid(plan) == 2 and plan.raids[2].name == "Raid 1", "a new raid takes the first free name")
for _ = 1, 10 do RP.AddRaid(plan) end
check(#plan.raids == 6, "six raids at most")

-- The biggest plan can be sent
for _, r in ipairs(plan.raids) do
  r.size, r.people = 40, {}
  for i = 1, 40 do r.people[i] = "Abcdefghijkl Mnopqrstuvwx" end
end
local big = { event = e.id, start = e.start, raids = {} }
for i, r in ipairs(plan.raids) do big.raids[i] = { name = r.name, size = 40, slots = table.concat(r.people, ",") } end
check(not ns.Sync.TooBig(Store.Def("raidplans"), e.id .. ":draft", big), "six full raids of 40 fit in one record")

-- Drafts: shared with leaders, not shown or told to members ---------------------------------------------------
SetMe("Raidleader Vane", 2)
plan = RP.Edit(e.id)
RP.AddRaid(plan, 10)
RP.Place(plan, "Pellew Thorne", 1, 1)
RP.Place(plan, "Memberlass Hart", 2, 7)
check(RP.Invite(e.id, 1) == 0 and Printed("Publish the raid groups first"), "a draft can't be invited from")
RunTimers() ClearSent()
check(RP.SaveDraft(e.id, plan), "a raid leader saves a draft")
RunTimers()
local sent = SentRecords(ns)
check(#sent == 1 and sent[1].code == "rp" and sent[1].id == e.id .. ":draft" and sent[1].channel == "GUILD", "and it's shared")
check(RP.WhereIs(RP.Edit(e.id), "Memberlass Hart") == 2, "it opens again as it was left, gaps and all")
local _, _, slot = RP.WhereIs(RP.Edit(e.id), "Memberlass Hart")
check(slot == 7, "in the same place")
RP.Place(plan, "Duckworth Grey", 1, 2)
check(not RP.WhereIs(RP.Edit(e.id), "Duckworth Grey"), "changing the plan doesn't touch the saved draft")
SetMe("Memberlass Hart", 4)
check(RP.DraftRecord(e.id) == nil and RP.Published(e.id) == nil and not RP.CanEdit(e), "a member doesn't see it")
check(RP.SaveDraft(e.id, plan) == nil and RP.Publish(e.id, plan) == nil and RP.TakeDown(e.id) == nil, "or change anything")

-- From another leader, as a member gets it
local function slots(t, size)
  local out = {}
  for i = 1, size or 10 do out[i] = t[i] or "" end
  return table.concat(out, ",")
end
local function publish(raids, fields)
  SetNow(NOW + 1)
  local r = { event = e.id, start = e.start, raids = raids, updated = NOW, updatedBy = "Otherofficer Quayle" }
  for k, x in pairs(fields or {}) do r[k] = x end
  Receive(ns, "raidplans", r.id or e.id, r, "GUILD", r.updatedBy .. "-")
end
ClearPrints()
publish({ { name = "Raid 1", size = 10, slots = "Memberlass Hart" } }, { id = e.id .. ":draft" })
check(#PRINTS == 0 and Store.Get("raidplans", e.id .. ":draft").updatedBy == "Otherofficer Quayle", "a draft arriving says nothing")

-- Telling people --------------------------------------------------------------------------------------------------
publish({ { name = "Raid 1", size = 10, slots = "Pellew Thorne" } })
check(Printed("are up") and Printed("haven't been placed"), "published without me: I'm told I'm not in one yet")
ClearPrints()
publish({ { name = "Raid 1", size = 10, slots = "Pellew Thorne,Memberlass Hart" } })
check(Printed("you're in .*Raid 1, group 1"), "I'm told where I am")
ClearPrints()
publish({ { name = "Raid 1", size = 10, slots = "Memberlass Hart,Pellew Thorne" } })
check(#PRINTS == 0, "nothing if my group's the same")
publish({ { name = "Raid 1", size = 10, slots = slots({ [6] = "Memberlass Hart" }) } })
check(Printed("you're now in .*Raid 1, group 2"), "or where I've moved to")
ClearPrints()
publish({ { name = "Raid 1", size = 10, slots = "Pellew Thorne" } })
check(Printed("no longer in the raid groups"), "or that I'm not in one now")
publish({ { name = "Raid 1", size = 10, slots = "Memberlass Hart" } })
ClearPrints()
publish({}, { deleted = true })
check(Printed("taken down") and RP.Published(e.id) == nil, "or that they've been taken down")
ClearPrints()
TLN_DB.settings.eventAlerts = false
publish({ { name = "Raid 1", size = 10, slots = "Memberlass Hart" } })
check(#PRINTS == 0, "not with event alerts off")
TLN_DB.settings.eventAlerts = true
local since = TLN.since
TLN.since = NOW + DAY
publish({ { name = "Raid 1", size = 10, slots = slots({ [6] = "Memberlass Hart" }) } })
check(#PRINTS == 0 and RP.WhereText(RP.Published(e.id), "Memberlass Hart") == "Raid 1, group 2", "or for old news")
TLN.since = since

-- The 15-minute reminder says where I am
local was = NOW
SetNow(e.start - 600)
ClearPrints()
EV.Check()
check(Printed("starts in 10 minutes") and Printed("in Raid 1, group 2"), "the reminder says which raid and group")
SetNow(was)

-- Bad records -------------------------------------------------------------------------------------------------------
local function refused(raids, fields, why)
  local before = Store.All("raidplans")[e.id].updated
  publish(raids, fields)
  check(Store.All("raidplans")[e.id].updated == before, why)
end
local one = { { name = "Raid 1", size = 10, slots = "Pellew Thorne" } }
refused(one, { updatedBy = "Altylass Hart" }, "a member's raid groups are refused")
refused({ { name = "Raid 1", size = 25, slots = "" } }, nil, "an odd size is refused")
refused({ { name = "Raid 1", size = 0 / 0, slots = "" } }, nil, "and a size that isn't a number")
refused({ "Raid 1" }, nil, "and a raid that isn't one")
refused({}, nil, "and no raids at all")
refused(one, { event = "another" }, "and one filed under a different event")
publish({ { name = "|cffff0000Raid 1|r and a very long name indeed", size = 10, slots = "Pellew Thorne,pellew thorne,,|Hx|hBad,"
  .. ("Extra Person,"):rep(3) .. slots({}, 20) .. ",Too Far", people = { [1] = "Sneaked In" } }, { name = 5, size = 10, slots = { "x" } },
  { name = "Raid 3", size = 10, slots = "Pellew Thorne" } })
local rec = Store.Get("raidplans", e.id)
plan = RP.Published(e.id)
check(#rec.raids[1].name <= 20 and not rec.raids[1].name:find("|", 1, true), "names are cleaned and clipped")
check(RP.CountPlaced(plan.raids[1]) == 3 and RP.CountPlaced(plan.raids[3]) == 0, "nobody's in twice, or past the last place")
check(rec.raids[1].people == nil and not RP.WhereIs(plan, "Sneaked In"), "only slots are read")
check(RP.CountPlaced(plan.raids[2]) == 0, "slots that aren't text are empty")

-- Publishing, and a draft on top of it --------------------------------------------------------------------------------
SetMe("Raidleader Vane", 2)
SetNow(NOW + 60)
check(RP.Publish(e.id, { raids = { { name = "Raid 1", size = 10, people = {} } } }) == nil, "an empty plan can't be published")
plan = { raids = { { name = "Raid 1", size = 10, people = {} }, { name = "Raid 2", size = 10, people = {} } } }
RP.Place(plan, "Pellew Thorne", 1, 1)
RP.Place(plan, "Fremantle Rook", 1, 2)
RP.Place(plan, "Berryy Marsh", 2, 1)
RP.Place(plan, "Duckworth Grey", 1, 3)
check(RP.Publish(e.id, plan) and RP.DraftRecord(e.id) == nil, "publishing clears the draft")
RP.Place(plan, "Berryy Marsh", 1, 4)
RP.SaveDraft(e.id, plan)
check(RP.WhereIs(RP.Edit(e.id), "Berryy Marsh") == 1 and RP.WhereIs(RP.Published(e.id), "Berryy Marsh") == 2,
  "a later draft leaves what's published alone")
check(RP.Discard(e.id) and RP.WhereIs(RP.Edit(e.id), "Berryy Marsh") == 2, "discarding it goes back to what's published")

-- Inviting one raid ------------------------------------------------------------------------------------------------------
SetNow(NOW + 1)
signup(e, "Fremantle Rook", "decline", "healer")
EV.SetStandby(e.id, "Duckworth Grey", true)
e = EV.Get(e.id)
GROUP, IN_RAID, INVITED = {}, false, {}
ClearPrints()
check(RP.Invite(e.id, 1) == 1 and #INVITED == 1 and INVITED[1] == "Pellew Thorne", "only that raid, and only who's coming")
check(Printed("Fremantle Rook %(can't come%)") and Printed("Duckworth Grey %(on standby%)"), "and says who was left out")
GROUP = { "Berryy Marsh" }
ClearPrints()
check(RP.Invite(e.id, 2) == 0 and Printed("Everyone in Raid 2 is already in your group"), "no one left to invite")
GROUP, INVITED = {}, {}
check(EV.InviteSignedUp(e.id) == 3, "inviting everyone still works")
SetMe("Memberlass Hart", 4)
check(RP.Invite(e.id, 1) == 0, "members can't invite a raid")

-- Exporting
SetMe("Raidleader Vane", 2)
local chat = TLN.Export.RaidGroups("chat", e.id)
check(chat:find("Raid 1 (3 of 10)", 1, true) and chat:find("Group 1: Pellew Thorne (Tank), Fremantle Rook (Healer)", 1, true),
  "for Discord, a line for each group")
check(TLN.Export.RaidGroups("sheet", e.id):find("Raid 1\t1\tFremantle Rook\tPriest\tHealer\tcan't come", 1, true), "for a spreadsheet, a row each")

-- Taking it down keeps it as a draft
check(RP.TakeDown(e.id) and RP.Published(e.id) == nil and RP.WhereIs(RP.Edit(e.id), "Pellew Thorne") == 1, "taking it down keeps it as a draft")

-- The officer log has published groups, not drafts
SetMe("Officerguy Steele", 1)
TLN.Audit.Forget()
RP.SaveDraft(e.id, plan)
check(#TLN.Audit.List() == 0, "drafts aren't logged")
RP.Publish(e.id, plan)
check(TLN.Audit.Text(TLN.Audit.List()[1]) == "Added raid groups: Barrow Deeps", "publishing is")

-- The buff check ------------------------------------------------------------------------------------------------------------
SetNow(NOW + 1)
local f = EV.Save(nil, { title = "Barrow Deeps", kind = "raid", start = NOW + DAY, duration = 180, need = {} })
signup(f, "Pellew Thorne", "accept", "tank")
signup(f, "Fremantle Rook", "accept", "healer")
signup(f, "Berryy Marsh")
signup(f, "Hargood Storm")
signup(f, "Hardyy Blackmoor")
signup(f, "Capel Thistle")
local function raid(people) return { name = "Raid 1", size = 10, people = people } end
local c = RP.Check(f, raid({}))
check(c.coming == 0 and #c.missing == 0, "an empty raid isn't missing anything yet")
c = RP.Check(f, raid({ "Pellew Thorne", "Fremantle Rook" }))
check(c.coming == 2 and c.roles.tank == 1 and c.roles.healer == 1, "counts the roles")
check(has(c.missing, "No Mage: Arcane Intellect") and not has(c.missing, "Fortitude") and not has(c.missing, "Battle Shout"),
  "says what's missing, not what's there")
check(has(c.missing, "No Druid: Mark of the Wild, a battle res, Leader of the Pack and Moonkin Aura"), "one line for each class")
check(has(RP.Check(f, raid({ "Hargood Storm" })).unsure, "Trueshot Aura: check Hargood Storm's spec"), "a spec nobody's given is a question")
spec("Hargood Storm", "Survival")
c = RP.Check(f, raid({ "Hargood Storm" }))
check(#c.unsure == 0 and has(c.missing, "No Marksmanship Hunter: Trueshot Aura"), "the wrong spec is missing")
spec("Hargood Storm", "Marksmanship")
check(not has(RP.Check(f, raid({ "Hargood Storm" })).missing, "Trueshot"), "the right one isn't")
c = RP.Check(f, raid({ "Capel Thistle", "Duckworth Grey" }))
check(c.coming == 1 and has(c.missing, "No Mage"), "someone without a sign-up doesn't count")

-- Group buffs: only where a swap would help
c = RP.Check(f, raid({ "Fremantle Rook", [6] = "Berryy Marsh" }))
check(has(c.swaps, "Group 1 has a healer but no Mana Spring Totem: try moving Berryy Marsh to group 1"), "a shaman who's free could move")
check(#RP.Check(f, raid({ "Fremantle Rook", "Berryy Marsh" })).swaps == 0, "nothing when they're together")
check(#RP.Check(f, raid({ "Fremantle Rook" })).swaps == 0, "nothing when there's no shaman to move")
signup(f, "Boscawen Pryce", "accept", "healer")
c = RP.Check(f, raid({ "Fremantle Rook", [6] = "Berryy Marsh", [7] = "Boscawen Pryce" }))
check(has(c.swaps, "try moving Fremantle Rook to group 2"), "if their own group needs them, the healer moves instead")

-- Events that can't be changed, and clearing up
EV.SetCancelled(f.id, true)
check(not RP.CanEdit(EV.Get(f.id)) and RP.SaveDraft(f.id, RP.Edit(f.id)) == nil, "a cancelled raid's groups can't be changed")
local d = EV.Save(nil, { title = "Deadmines", kind = "dungeon", start = NOW + DAY, duration = 60, need = {} })
check(not RP.CanEdit(d), "only raids have raid groups")
SetNow(e.start + 121 * DAY)
Store.Prune()
check(next(Store.All("raidplans")) == nil, "they're cleared with their event")
