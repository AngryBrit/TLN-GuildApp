-- Events, sign-ups, attendance, reminders and invites.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, EV, Store = ns.TLN, ns.TLN.Events, ns.Store
local DAY, HOUR = 86400, 3600

-- Officers create events
ClearSent()
local e = EV.Save(nil, { title = "Molten Core", kind = "raid", start = NOW + 2 * DAY, duration = 180,
  desc = "Bring fire resistance.\nMeet at the stone.", need = { tank = 2, healer = 5, dps = 99 } })
check(e and e.title == "Molten Core" and e.need.dps == 40, "officer creates an event (role counts capped at 40)")
RunTimers()
local sent = SentRecords(ns)
check(#sent == 1 and sent[1].code == "ev" and sent[1].channel == "GUILD", "new event is shared with the guild")
check(select(2, EV.Save(nil, { title = "", start = NOW + DAY })) == "Give the event a title.", "title is required")
check(select(2, EV.Save(nil, { title = "Old", start = NOW - 3 * DAY })) ~= nil, "start time in the past is refused")

-- Members can't create or edit events
SetMe("Memberlass Hart", 4)
check(EV.Save(nil, { title = "Mine", start = NOW + DAY }) == nil, "member can't create an event")
Receive(ns, "events", "fake", { title = "Fake raid", kind = "raid", start = NOW + DAY, duration = 60, need = {},
  updated = NOW, updatedBy = "Memberlass Hart" }, "GUILD", "Memberlass Hart-")
check(EV.Get("fake") == nil, "member's event is ignored by others")

-- Sign-ups
local su = EV.SignUp(e.id, "accept", "healer", "might be 10 mins late")
check(su and su.id == e.id .. ":memberlass hart" and su.role == "healer", "member signs up as a healer")
check(EV.SummaryText(e.id) == "1 coming", "summary counts the sign-up")
EV.SignUp(e.id, "tentative")
check(EV.MySignUp(e.id).status == "tentative" and EV.MySignUp(e.id).role == "healer", "changing reply keeps role and note")
check(EV.MySignUp(e.id).note == "might be 10 mins late", "note kept")

local function signup(owner, status, role, updatedBy, extra)
  local r = { owner = owner, name = owner, event = e.id, status = status, role = role, note = "", start = e.start,
    updated = NOW + 5, updatedBy = updatedBy or owner }
  for k, v in pairs(extra or {}) do r[k] = v end
  return r
end
Receive(ns, "signups", e.id .. ":altylass hart", signup("Altylass Hart", "accept", "tank"), "GUILD", "Altylass Hart-")
Receive(ns, "signups", e.id .. ":otherofficer quayle", signup("Otherofficer Quayle", "accept", "dps"), "GUILD", "Otherofficer Quayle-")
local s = EV.Summary(e.id)
check(s.accept == 2 and s.tentative == 1 and s.roles.tank == 1 and s.roles.dps == 1, "line-up counted by status and role")

-- Nobody can sign up for someone else
Receive(ns, "signups", e.id .. ":altylass hart", signup("Altylass Hart", "decline", "tank", "Otherofficer Quayle", { updated = NOW + 10 }), "GUILD", "Altylass Hart-")
check(Store.Get("signups", e.id .. ":altylass hart").status == "accept", "live change claiming someone else made it is ignored")
Receive(ns, "signups", e.id .. ":otherofficer quayle", signup("Otherofficer Quayle", "decline", "dps", "Altylass Hart", { updated = NOW + 10 }), "GUILD", "Altylass Hart-")
check(Store.Get("signups", e.id .. ":otherofficer quayle").status == "accept", "a member can't change someone else's sign-up")
Receive(ns, "signups", e.id .. ":altylass hart", signup("Altylass Hart", "accept", "healer", "Otherofficer Quayle", { updated = NOW + 11 }), "GUILD", "Otherofficer Quayle-")
check(Store.Get("signups", e.id .. ":altylass hart").role == "healer", "officers can tidy up a sign-up")
Receive(ns, "signups", e.id .. ":altylass hart", signup("Altylass Hart", "accept", "tank", "Altylass Hart", { updated = NOW + 12 }), "GUILD", "Altylass Hart-")
Receive(ns, "signups", e.id .. ":bob", signup("Altylass Hart", "accept", "tank"), "GUILD", "Altylass Hart-")
check(Store.Get("signups", e.id .. ":bob") == nil, "sign-up filed under the wrong id is rejected")

-- Reminders
SetNow(e.start - 10 * 60)
EV.Check()
check(Printed("Molten Core|r starts in 10 minutes"), "reminder 10 minutes before the start")
local before = #PRINTS
EV.Check()
check(#PRINTS == before, "reminder only once")
EV.SignUp(e.id, "decline")

-- Attendance (officer, in a raid)
SetMe("Officerguy Steele", 1)
SetNow(e.start + 20 * 60)
GROUP, IN_RAID = { "Memberlass Hart", "Altylass Hart" }, true
EV.Check()
check(Printed("Take attendance for Molten Core now?"), "officer is prompted to take attendance after the start")
local taken = EV.TakeAttendance(e.id)
check(taken and #taken.attended == 3, "attendance records everyone in the raid, including me")
GROUP = { "Memberlass Hart", "Otherofficer Quayle" }
taken = EV.TakeAttendance(e.id)
check(#taken.attended == 4, "a second snapshot adds latecomers without duplicates")
SetMe("Memberlass Hart", 4)
check(EV.TakeAttendance(e.id) == nil, "members can't take attendance")

-- Attendance rates, alts count towards their main
SetMe("Officerguy Steele", 1)
local e2 = EV.Save(nil, { title = "Onyxia", kind = "raid", start = NOW + HOUR, duration = 60, need = {} })
SetNow(e2.start + 10 * 60)
GROUP = { "Otherofficer Quayle" }
EV.TakeAttendance(e2.id)
SetNow(NOW + DAY)
local a, t = EV.AttendanceFor("Memberlass Hart")
check(a == 1 and t == 2, "member attended 1 of 2 events (" .. a .. "/" .. t .. ")")
check(EV.AttendanceText("Memberlass Hart") == "50%", "shown as a percentage")
Receive(ns, "profiles", "altylass hart", { owner = "Altylass Hart", name = "Altylass Hart", main = "Hardmain Brace", role = "", spec = "",
  availability = "", about = "", class = "", level = 1, profs = {}, updated = NOW, updatedBy = "Altylass Hart" }, "GUILD", "Altylass Hart-")
local a2 = EV.AttendanceFor("Hardmain Brace")
check(a2 == 1, "an alt's attendance counts for its main")

-- Invites
SetNow(NOW + 30 * DAY)
local e3 = EV.Save(nil, { title = "Zul'Gurub", kind = "raid", start = NOW + DAY, duration = 180, need = {} })
for _, n in ipairs({ "Pellew Thorne", "Fremantle Rook", "Berryy Marsh", "Duckworth Grey", "Codrington Vale", "Blackwood Finch" }) do
  Receive(ns, "signups", e3.id .. ":" .. n:lower(), { owner = n, name = n, event = e3.id, status = "accept", role = "dps",
    note = "", start = e3.start, updated = NOW, updatedBy = n }, "WHISPER", "Memberlass Hart-")
end
GROUP, IN_RAID = {}, false
INVITED = {}
EV.InviteSignedUp(e3.id)
check(#INVITED == 4, "not in a group: invites the first 4 to fill a party (" .. #INVITED .. ")")
GROUP = { "Pellew Thorne" }
INVITED = {}
EV.InviteSignedUp(e3.id)
check(IN_RAID and #INVITED == 5, "in a party: converts to a raid and invites the rest")

-- Cancelling
EV.SetCancelled(e3.id, true)
check(EV.Get(e3.id).cancelled, "officer cancels an event")
SetMe("Memberlass Hart", 4)
check(select(2, EV.SignUp(e3.id, "accept")) == "That event has been cancelled.", "can't sign up to a cancelled event")

-- Expiry
SetNow(NOW + 200 * DAY)
Store.Prune()
check(EV.Get(e.id) == nil and Store.Get("signups", e.id .. ":altylass hart") == nil, "old events and their sign-ups are pruned")
