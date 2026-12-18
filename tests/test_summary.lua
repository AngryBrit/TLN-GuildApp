-- Summary: what's waiting for me (the minimap tooltip) and what's new since I was last on (Home).

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, EV = ns.TLN, ns.TLN.Events
local DAY = 86400

local function find(list, pattern)
  for _, w in ipairs(list) do
    if w.text:find(pattern) then return w end
  end
end

-- Nothing yet
SetMe("Memberlass Hart", 4)
TLN.since = NOW
check(#TLN.Waiting() == 0, "nothing's waiting to begin with")
check(TLN.SinceLastOnText() == "", "and nothing's new")

-- Another officer adds things while I'm away
SetNow(NOW + 60)
SetMe("Otherofficer Quayle", 0)
local e = EV.Save(nil, { title = "Onyxia's Lair", kind = "raid", start = NOW + 2 * DAY, duration = 90, need = {} })
EV.Save(nil, { title = "Molten Core", kind = "raid", start = NOW + 3 * DAY, duration = 120, need = {} })
local p = TLN.Polls.Save({ question = "Raid night?", options = { "Friday", "Saturday" }, days = 3 })
TLN.Loot.Save(nil, { item = "Robe of Volatile Power", player = "Altylass Hart", source = "Baron Geddon" })
SetMe("Memberlass Hart", 4)

local waiting = TLN.Waiting()
local ev = find(waiting, "^2 events this week to reply to$")
check(ev and ev.n == 2 and ev.tab == "events", "two events to reply to")
check(find(waiting, "^1 poll to vote in$"), "one poll to vote in")
check(not find(waiting, "applicant"), "members aren't told about applicants")

local since = TLN.SinceLastOnText()
check(since:find("2 events added or changed", 1, true), "new events count since I was last on: " .. since)
check(since:find("1 item of loot", 1, true), "and loot")
check(since:find("1 new poll", 1, true), "and polls")

-- Replying and voting clears them
EV.SignUp(e.id, "accept")
TLN.Polls.Vote(p.id, 1)
waiting = TLN.Waiting()
check(find(waiting, "^1 event this week to reply to$"), "one event left to reply to")
check(not find(waiting, "poll"), "no polls left")

-- What I did myself isn't news
TLN.since = NOW
SetNow(NOW + 60)
EV.SignUp(e.id, "tentative")
check(TLN.SinceLastOnText() == "", "my own changes don't count")

-- The tooltip
local lines = {}
local tip = { AddLine = function(_, t) lines[#lines + 1] = t end }
TLN.AddWaitingLines(tip)
check(lines[1] == "1 event this week to reply to", "the tooltip lists what's waiting")
SetNow(NOW + 7 * DAY)
lines = {}
TLN.AddWaitingLines(tip)
check(lines[1] == "Nothing waiting for you.", "and says when there's nothing")

