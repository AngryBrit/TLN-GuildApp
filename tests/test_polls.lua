-- Guild polls: officers ask, members vote once (and can change it) until the poll closes.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, PO, Store = ns.TLN, ns.TLN.Polls, ns.Store
local DAY = 86400

-- Only officers start polls
SetMe("Memberlass Hart", 4)
local p, err = PO.Save({ question = "Raid night?", options = { "Friday", "Saturday" }, days = 3 })
check(p == nil and err:find("officers"), "members can't start polls")

SetMe("Officerguy Steele", 1)
check(select(2, PO.Save({ question = "", options = { "A", "B" } })) == "Write the question.", "a question is needed")
check(select(2, PO.Save({ question = "Q?", options = { "Only one", "", "  " } })) == "Give at least two answers.",
  "blank answers don't count")
RunTimers()
ClearSent()
ClearPrints()
p = PO.Save({ question = "Which night for Blackwing Lair?", options = { "Friday", "", "Saturday", "Sunday" }, days = 7 })
check(p and #p.options == 3 and p.options[2] == "Saturday", "blank answers are skipped")
check(p.closes == NOW + 7 * DAY, "closes after the chosen length")
RunTimers()
local sent = SentRecords(ns)
check(#sent == 1 and sent[1].code == "po" and sent[1].channel == "GUILD", "the poll is shared with the guild")

Receive(ns, "polls", "fake", { question = "Free gold?", options = { "Yes", "No" }, closes = NOW + DAY,
  updated = NOW, updatedBy = "Memberlass Hart" }, "GUILD", "Memberlass Hart-")
check(PO.Get("fake") == nil, "a poll from a member is refused")

-- A new poll from someone else is mentioned in chat
SetMe("Memberlass Hart", 4)
ClearPrints()
Receive(ns, "polls", "p2", { question = "Loot rules?", options = { "Keep", "Change" }, closes = NOW + DAY, opened = NOW,
  author = "Otherofficer Quayle", updated = NOW, updatedBy = "Otherofficer Quayle" }, "GUILD", "Otherofficer Quayle-")
check(Printed("New poll: .*Loot rules%?"), "a new poll is mentioned in chat")
check(PO.UnvotedCount() == 2, "two polls waiting for my vote")

-- Voting
RunTimers()
ClearSent()
check(PO.Vote(p.id, 2) and PO.MyVote(p.id) == 2, "vote for an answer")
RunTimers()
sent = SentRecords(ns)
check(#sent == 1 and sent[1].code == "pv", "the vote is shared")
check(PO.UnvotedCount() == 1, "voted polls no longer count as waiting")
PO.Vote(p.id, 3)
local r = PO.Results(p.id)
check(PO.MyVote(p.id) == 3 and r.total == 1 and r.counts[2] == 0 and r.counts[3] == 1, "changing your vote replaces it")
check(select(2, PO.Vote(p.id, 4)) == "Pick one of the answers.", "an answer that isn't there is refused")

-- Other people's votes
local function vote(name, choice, at)
  Receive(ns, "pollvotes", p.id .. ":" .. name:lower(), { owner = name, name = name, poll = p.id, choice = choice,
    closes = p.closes, updated = at or NOW, updatedBy = name }, "GUILD", name .. "-")
end
vote("Altylass Hart", 1)
vote("Otherofficer Quayle", 3)
r = PO.Results(p.id)
check(r.total == 3 and r.counts[1] == 1 and r.counts[3] == 2, "results count everyone's votes")
Receive(ns, "pollvotes", p.id .. ":altylass hart", { owner = "Altylass Hart", name = "Altylass Hart", poll = p.id, choice = 2,
  closes = p.closes, updated = NOW + 5, updatedBy = "Memberlass Hart" }, "GUILD", "Memberlass Hart-")
check(PO.Results(p.id).counts[1] == 1, "nobody can vote for someone else")
Receive(ns, "pollvotes", "wrong:officerguy steele", { owner = "Officerguy Steele", name = "Officerguy Steele", poll = p.id, choice = 1,
  updated = NOW, updatedBy = "Officerguy Steele" }, "GUILD", "Officerguy Steele-")
check(Store.Get("pollvotes", "wrong:officerguy steele") == nil, "a vote filed under the wrong id is refused")
Receive(ns, "pollvotes", p.id .. ":officerguy steele", { owner = "Officerguy Steele", name = "Officerguy Steele", poll = p.id, choice = 6,
  closes = p.closes, updated = NOW, updatedBy = "Officerguy Steele" }, "GUILD", "Officerguy Steele-")
check(PO.Results(p.id).total == 3, "a vote for an answer the poll doesn't have is refused")

-- Closing
SetNow(p.closes + 60)
check(not PO.IsOpen(PO.Get(p.id)) and select(2, PO.Vote(p.id, 1)) == "This poll has closed.", "no voting after it closes")
vote("Officerguy Steele", 1, p.closes + 120)
check(PO.Results(p.id).total == 4, "a vote cast just before closing still counts when it arrives late")
vote("Officerguy Steele", 2, p.closes + 600)
check(PO.Results(p.id).counts[2] == 0, "a vote made well after closing is refused")
check(#PO.Open() == 0 and #PO.Closed() == 2 and PO.UnvotedCount() == 0, "closed polls aren't waiting")

-- Officers can close a poll early, and remove it
SetNow(NOW - 7 * DAY)
SetMe("Officerguy Steele", 1)
local q = PO.Save({ question = "Early close?", options = { "Yes", "No" }, days = 1 })
check(PO.IsOpen(q), "a new poll is open")
PO.Close(q.id)
check(not PO.IsOpen(PO.Get(q.id)), "closing ends it now")
SetMe("Memberlass Hart", 4)
PO.Delete(q.id)
check(PO.Get(q.id) ~= nil, "members can't remove polls")
SetMe("Officerguy Steele", 1)
PO.Delete(q.id)
check(PO.Get(q.id) == nil, "officers can")

-- Export
local text = TLN.Export.Poll("sheet", p.id)
check(text:find("^Which night for Blackwing Lair%?\nAnswer\tVotes\tShare\nFriday\t2\t50%%"), "export a poll's results")

-- Old polls and their votes are tidied away
local p2 = Store.All("polls").p2
check(p2 ~= nil, "the closed poll is still kept")
SetNow(p.closes + 31 * DAY)
Store.Prune()
check(Store.All("polls")[p.id] == nil and Store.All("pollvotes")[p.id .. ":altylass hart"] == nil,
  "polls and votes go 30 days after closing")
