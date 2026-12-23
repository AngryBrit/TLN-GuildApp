-- Recruitment: officer-only data, trials and votes.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, RC, Store = ns.TLN, ns.TLN.Recruitment, ns.Store
local T0, DAY = NOW, 86400

-- Officers add applicants; it goes on the officer channel only
ClearSent()
local r = RC.Save({ name = "newbie fairweather-Realm", class = "Priest", spec = "Holy", level = 45, source = "Trade chat", notes = "Friendly, raids twice a week." })
check(r and r.id == "newbie fairweather" and r.name == "Newbie Fairweather" and r.status == "applied" and r.author == "Officerguy Steele", "officer adds an applicant")
RunTimers()
local sent = SentRecords(ns)
check(#sent == 1 and sent[1].code == "rr" and sent[1].channel == "OFFICER", "applicant is shared on the officer channel only")
check(select(2, RC.Save({ name = "" })) ~= nil, "name is required")

-- Trials
SetNow(T0 + 100)
RC.SetStatus("Newbie Fairweather", "trial")
check(RC.Get("newbie fairweather").status == "trial" and RC.Get("newbie fairweather").trialStart == T0 + 100, "starting a trial records when")
SetNow(T0 + 100 + 5 * DAY)
check(RC.TrialDays(RC.Get("newbie fairweather")) == 6, "trial day count")
check(RC.ActiveCount() == 1, "active applicants counted")

-- Votes: one per officer, kept apart
RunTimers()
ClearSent()
RC.Vote("Newbie Fairweather", "yes")
RunTimers()
sent = SentRecords(ns)
check(#sent == 1 and sent[1].code == "rv" and sent[1].channel == "OFFICER" and sent[1].id == "newbie fairweather:officerguy steele", "my vote is shared with officers")
Receive(ns, "votes", "newbie fairweather:otherofficer quayle", { owner = "otherofficer quayle", name = "Otherofficer Quayle", recruit = "newbie fairweather", vote = "no",
  updated = NOW, updatedBy = "Otherofficer Quayle" }, "OFFICER", "Otherofficer Quayle-")
local v = RC.Votes("Newbie Fairweather")
check(#v.yes == 1 and #v.no == 1 and v.no[1] == "Otherofficer Quayle", "two officers' votes both count")
RC.Vote("Newbie Fairweather", "no")
v = RC.Votes("Newbie Fairweather")
check(#v.yes == 0 and #v.no == 2 and RC.MyVote("Newbie Fairweather") == "no", "changing my vote replaces it")
Receive(ns, "votes", "newbie fairweather:officerguy steele", { owner = "officerguy steele", name = "Officerguy Steele", recruit = "newbie fairweather", vote = "yes",
  updated = NOW + 10, updatedBy = "Otherofficer Quayle" }, "OFFICER", "Otherofficer Quayle-")
check(RC.MyVote("Newbie Fairweather") == "no", "an officer can't change someone else's vote")

-- Records from members, or on the guild channel, are ignored
Receive(ns, "recruits", "sneaky lurk", { name = "Sneaky Lurk", status = "accepted", updated = NOW, updatedBy = "Memberlass Hart" }, "OFFICER", "Memberlass Hart-")
check(RC.Get("sneaky lurk") == nil, "a member can't add applicants")
Receive(ns, "recruits", "sneaky lurk", { name = "Sneaky Lurk", status = "applied", updated = NOW, updatedBy = "Otherofficer Quayle" }, "GUILD", "Otherofficer Quayle-")
check(RC.Get("sneaky lurk") == nil, "recruitment on the guild channel is ignored")
Receive(ns, "recruits", "other", { name = "Other", status = "applied", updated = NOW, updatedBy = "Otherofficer Quayle" }, "OFFICER", "Otherofficer Quayle-")
check(RC.Get("other") ~= nil, "another officer's applicant arrives")

-- Lists, accepting and inviting
RC.SetStatus("Other", "declined")
check(#RC.List("active") == 1 and #RC.List("all") == 2, "finished applicants only show under all")
RC.GuildInvite("Newbie Fairweather")
check(GUILD_INVITES[1] == "Newbie Fairweather", "officer can send a guild invite")

-- Members can't do any of it, and don't receive it
SetMe("Memberlass Hart", 4)
check(RC.Save({ name = "Bob Tanner" }) == nil, "member can't add applicants")
Receive(ns, "recruits", "third", { name = "Third", status = "applied", updated = NOW, updatedBy = "Otherofficer Quayle" }, "OFFICER", "Otherofficer Quayle-")
check(RC.Get("third") == nil, "a member's client doesn't keep recruitment records")
FireEvent("GUILD_ROSTER_UPDATE")
check(next(Store.All("recruits")) ~= nil, "an officer's alt below officer rank keeps the account's recruitment data")
SetMe("Officerguy Steele", 4) -- the officer is demoted
FireEvent("GUILD_ROSTER_UPDATE")
check(next(Store.All("recruits")) == nil and next(Store.All("votes")) == nil, "a character that's no longer an officer forgets recruitment data")
-- Upgrading from a version without the list of the account's officers: no way to tell whose the data
-- is, so a character that isn't an officer forgets it, as before.
SetMe("Officerguy Steele", 1)
RC.Save({ name = "Newbie Fairweather" })
TLN_DB.officerChars = nil
SetMe("Memberlass Hart", 4)
FireEvent("GUILD_ROSTER_UPDATE")
check(next(Store.All("recruits")) == nil, "the first time, a character that isn't an officer forgets it")
-- A character in another guild: the addon is dormant, and a rank there says nothing about ours.
SetMe("Officerguy Steele", 1)
RC.Save({ name = "Newbie Fairweather" })
TLN_DB.officerChars = nil
GUILD_NAME = "The Shire"
FireEvent("PLAYER_GUILD_UPDATE")
-- Just left: the addon stays on for a few seconds, but the new guild's roster still doesn't count.
SetMe("Memberlass Hart", 4)
FireEvent("GUILD_ROSTER_UPDATE")
check(TLN.Active() and next(Store.All("recruits")) ~= nil and TLN_DB.officerChars == nil,
  "just after leaving, the new guild's rank leaves the officer data alone")
SetMe("Officerguy Steele", 1)
RunTimers()
check(not TLN.Active(), "in another guild the addon is dormant")
SetMe("Memberlass Hart", 4)
FireEvent("GUILD_ROSTER_UPDATE")
check(next(Store.All("recruits")) ~= nil and TLN_DB.officerChars == nil, "a character in another guild leaves the officer data alone")
SetMe("Memberlass Hart", 1)
FireEvent("GUILD_ROSTER_UPDATE")
check(TLN_DB.officerChars == nil, "an officer of another guild isn't counted as one of ours")
SetMe("Officerguy Steele", 1)
GUILD_NAME = "The Lord Nelson"
FireEvent("GUILD_ROSTER_UPDATE")
check(TLN.Active() and next(Store.All("recruits")) ~= nil, "back in the guild, the officer data is still there")

-- Sync scope: members never ask for, or answer with, officer data
SetMe("Officerguy Steele", 1)
local r2 = RC.Save({ name = "Fourth" })
ClearSent()
RunTimers()
ClearSent()
ns.Sync.OnAddonMessage("TLN", "Rrr:0,rv:0", "OFFICER", "Memberlass Hart-")
RunTimers()
check(#SENT == 0, "an officer-data request from a member gets no answer")
ns.Sync.OnAddonMessage("TLN", "Rrr:0,rv:0", "OFFICER", "Otherofficer Quayle-")
RunTimers()
local answered = false
for _, s in ipairs(SentRecords(ns)) do if s.code == "rr" and s.channel == "WHISPER" and s.target == "Otherofficer Quayle-" then answered = true end end
check(answered, "another officer's request is answered with a whisper")
