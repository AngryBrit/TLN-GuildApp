-- Recruitment: officer-only data, trials and votes.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, RC, Store = ns.TLN, ns.TLN.Recruitment, ns.Store
local T0, DAY = NOW, 86400

-- Officers add applicants; it goes on the officer channel only
ClearSent()
local r = RC.Save({ name = "newbie-Realm", class = "Priest", spec = "Holy", level = 45, source = "Trade chat", notes = "Friendly, raids twice a week." })
check(r and r.id == "newbie" and r.name == "Newbie" and r.status == "applied" and r.author == "Officerguy", "officer adds an applicant")
RunTimers()
local sent = SentRecords(ns)
check(#sent == 1 and sent[1].code == "rr" and sent[1].channel == "OFFICER", "applicant is shared on the officer channel only")
check(select(2, RC.Save({ name = "" })) ~= nil, "name is required")

-- Trials
SetNow(T0 + 100)
RC.SetStatus("Newbie", "trial")
check(RC.Get("newbie").status == "trial" and RC.Get("newbie").trialStart == T0 + 100, "starting a trial records when")
SetNow(T0 + 100 + 5 * DAY)
check(RC.TrialDays(RC.Get("newbie")) == 6, "trial day count")
check(RC.ActiveCount() == 1, "active applicants counted")

-- Votes: one per officer, kept apart
RunTimers()
ClearSent()
RC.Vote("Newbie", "yes")
RunTimers()
sent = SentRecords(ns)
check(#sent == 1 and sent[1].code == "rv" and sent[1].channel == "OFFICER" and sent[1].id == "newbie:officerguy", "my vote is shared with officers")
Receive(ns, "votes", "newbie:otherofficer", { owner = "otherofficer", name = "Otherofficer", recruit = "newbie", vote = "no",
  updated = NOW, updatedBy = "Otherofficer" }, "OFFICER", "Otherofficer-")
local v = RC.Votes("Newbie")
check(#v.yes == 1 and #v.no == 1 and v.no[1] == "Otherofficer", "two officers' votes both count")
RC.Vote("Newbie", "no")
v = RC.Votes("Newbie")
check(#v.yes == 0 and #v.no == 2 and RC.MyVote("Newbie") == "no", "changing my vote replaces it")
Receive(ns, "votes", "newbie:officerguy", { owner = "officerguy", name = "Officerguy", recruit = "newbie", vote = "yes",
  updated = NOW + 10, updatedBy = "Otherofficer" }, "OFFICER", "Otherofficer-")
check(RC.MyVote("Newbie") == "no", "an officer can't change someone else's vote")

-- Records from members, or on the guild channel, are ignored
Receive(ns, "recruits", "sneaky", { name = "Sneaky", status = "accepted", updated = NOW, updatedBy = "Memberlass" }, "OFFICER", "Memberlass-")
check(RC.Get("sneaky") == nil, "a member can't add applicants")
Receive(ns, "recruits", "sneaky", { name = "Sneaky", status = "applied", updated = NOW, updatedBy = "Otherofficer" }, "GUILD", "Otherofficer-")
check(RC.Get("sneaky") == nil, "recruitment on the guild channel is ignored")
Receive(ns, "recruits", "other", { name = "Other", status = "applied", updated = NOW, updatedBy = "Otherofficer" }, "OFFICER", "Otherofficer-")
check(RC.Get("other") ~= nil, "another officer's applicant arrives")

-- Lists, accepting and inviting
RC.SetStatus("Other", "declined")
check(#RC.List("active") == 1 and #RC.List("all") == 2, "finished applicants only show under all")
RC.GuildInvite("Newbie")
check(GUILD_INVITES[1] == "Newbie", "officer can send a guild invite")

-- Members can't do any of it, and don't receive it
SetMe("Memberlass", 4)
check(RC.Save({ name = "Bob" }) == nil, "member can't add applicants")
Receive(ns, "recruits", "third", { name = "Third", status = "applied", updated = NOW, updatedBy = "Otherofficer" }, "OFFICER", "Otherofficer-")
check(RC.Get("third") == nil, "a member's client doesn't keep recruitment records")
FireEvent("GUILD_ROSTER_UPDATE")
check(next(Store.All("recruits")) == nil and next(Store.All("votes")) == nil, "a character that's no longer an officer forgets recruitment data")

-- Sync scope: members never ask for, or answer with, officer data
SetMe("Officerguy", 1)
local r2 = RC.Save({ name = "Fourth" })
ClearSent()
RunTimers()
ClearSent()
ns.Sync.OnAddonMessage("TLN2", "Rrr:0,rv:0", "OFFICER", "Memberlass-")
RunTimers()
check(#SENT == 0, "an officer-data request from a member gets no answer")
ns.Sync.OnAddonMessage("TLN2", "Rrr:0,rv:0", "OFFICER", "Otherofficer-")
RunTimers()
local answered = false
for _, s in ipairs(SentRecords(ns)) do if s.code == "rr" and s.channel == "WHISPER" and s.target == "Otherofficer-" then answered = true end end
check(answered, "another officer's request is answered with a whisper")
