-- Event alerts: an event I'm going to is cancelled or moved; a nudge about one I haven't replied to.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, Store, EV = ns.TLN, ns.Store, ns.TLN.Events
local DAY, HOUR = 86400, 3600

-- Another officer's change to an event, as it arrives
local function change(e, fields)
  local r = {}
  for k, v in pairs(e) do r[k] = v end
  for k, v in pairs(fields) do r[k] = v end
  SetNow(NOW + 1)
  r.updated, r.updatedBy = NOW, "Otherofficer Quayle"
  Receive(ns, "events", e.id, r, "GUILD", "Otherofficer Quayle-")
  return EV.Get(e.id) or Store.All("events")[e.id]
end

SetMe("Officerguy Steele", 1)
local e = EV.Save(nil, { title = "Onyxia's Lair", kind = "raid", start = NOW + 3 * DAY, duration = 90, need = {} })
SetMe("Memberlass Hart", 4)
EV.SignUp(e.id, "accept", "healer")
TLN_DB.reminded[e.id] = true -- as if the reminder had gone off already

-- Moved
ClearPrints()
local moved = change(e, { start = e.start + 2 * HOUR })
check(Printed("Onyxia's Lair|r has moved from") and Printed("You're still down as coming"), "I'm told when an event I'm going to moves")
check(TLN_DB.reminded[e.id] == nil, "and I'll be reminded at the new time")
ClearPrints()
change(moved, { title = "Onyxia's Lair (bring fire resistance)" })
check(not Printed("has moved"), "other changes don't set it off")

-- Cancelled
ClearPrints()
local cancelled = change(EV.Get(e.id), { cancelled = true })
check(Printed("has been cancelled"), "I'm told when it's cancelled")
ClearPrints()
change(cancelled, { cancelled = false, start = cancelled.start + HOUR })
check(Printed("is back on") and not Printed("has moved"), "bringing it back says so, with its time")

-- Removed
ClearPrints()
change(EV.Get(e.id), { deleted = true })
check(Printed("has been cancelled"), "removing it counts as cancelling")

-- Not for events I'm not going to, or old news, or with the setting off
SetMe("Officerguy Steele", 1)
local e2 = EV.Save(nil, { title = "Zul'Gurub", kind = "raid", start = NOW + 3 * DAY, duration = 90, need = {} })
SetMe("Memberlass Hart", 4)
ClearPrints()
change(e2, { start = e2.start + HOUR })
check(not Printed("has moved"), "not for an event I haven't replied to")
EV.SignUp(e2.id, "decline")
change(EV.Get(e2.id), { start = e2.start + 2 * HOUR })
check(not Printed("has moved"), "or one I said I can't come to")
EV.SignUp(e2.id, "tentative")
local old = EV.Get(e2.id)
local stale = {}
for k, v in pairs(old) do stale[k] = v end
stale.start, stale.updated, stale.updatedBy = old.start + 3 * HOUR, TLN.since - 3 * DAY, "Otherofficer Quayle"
Store.All("events")[e2.id].updated = TLN.since - 4 * DAY
Receive(ns, "events", e2.id, stale, "WHISPER", "Otherofficer Quayle-")
check(EV.Get(e2.id).start == stale.start and not Printed("has moved"), "or for a change from before I was last on")
TLN_DB.settings.eventAlerts = false
change(EV.Get(e2.id), { start = stale.start + HOUR })
check(not Printed("has moved"), "or with the setting off")
TLN_DB.settings.eventAlerts = true

-- My own change moves my own reminder
SetMe("Officerguy Steele", 1)
local e3 = EV.Save(nil, { title = "Blackwing Lair", kind = "raid", start = NOW + DAY, duration = 90, need = {} })
TLN_DB.reminded[e3.id] = true
EV.Save(e3.id, { title = "Blackwing Lair", kind = "raid", start = e3.start + HOUR, duration = 90, need = {} })
check(TLN_DB.reminded[e3.id] == nil, "an officer moving an event moves their own reminder")

-- The nudge the day before
SetMe("Memberlass Hart", 4)
ClearPrints()
local e4 = Store.Get("events", e3.id)
SetNow(e4.start - 40 * HOUR)
EV.Check()
check(not Printed("haven't replied"), "no nudge two days before")
SetNow(e4.start - 20 * HOUR)
EV.Check()
check(Printed("Blackwing Lair|r is on .* and you haven't replied yet"), "a nudge the day before an event I haven't replied to")
ClearPrints()
EV.Check()
check(not Printed("haven't replied"), "only once")
SetMe("Altylass Hart", 4)
EV.Check()
check(Printed("haven't replied"), "another character on the account gets their own nudge")
SetMe("Officerguy Steele", 1)
local e5 = EV.Save(nil, { title = "Molten Core", kind = "raid", start = NOW + 20 * HOUR, duration = 90, need = {} })
EV.SignUp(e5.id, "decline")
ClearPrints()
EV.Check()
check(not Printed("Molten Core|r is on"), "not for an event I've replied to, even with Can't come")
