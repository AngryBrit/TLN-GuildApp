-- Officer notes: officers' private notes on members, on the officer channel only.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, Store, ON = ns.TLN, ns.Store, ns.TLN.OfficerNotes

-- Officers write them, and they go on the officer channel only
ClearSent()
local n = ON.Set("Memberlass Hart", "Great healer, wants to move to the main raid.\nAsk about Thursdays.")
check(n and n.id == "memberlass hart" and n.member == "Memberlass Hart" and n.text:find("\n"), "an officer writes a note on a member")
RunTimers()
local sent = SentRecords(ns)
check(#sent == 1 and sent[1].code == "on" and sent[1].channel == "OFFICER", "it's shared on the officer channel only")
check(ns.Sync.RequestKind(Store.Def("onotes")) == "R", "and asked for with the officer catch-up")
check(ON.Get("memberlass hart").text:find("^Great healer"), "officers can read it")
check(ON.Set("Memberlass Hart", "Great healer, wants to move to the main raid.\nAsk about Thursdays.") == n, "saving the same text changes nothing")
check(#TLN.Audit.List() > 0 and TLN.Audit.Text(TLN.Audit.List()[1]) == "Added officer note: Memberlass Hart", "it goes in the officer log")

-- Clearing it
check(ON.Set("Memberlass Hart", "   ") and ON.Get("Memberlass Hart") == nil, "empty text clears the note")
check(Store.All("onotes")["memberlass hart"].text == "", "and doesn't keep what it said")
check(ON.Set("Memberlass Hart", "") == nil, "clearing again does nothing")
check(ON.Set("Memberlass Hart", string.rep("x", 2000)).text:len() == ON.MAX, "a note is cut to its longest")

-- From other officers
Receive(ns, "onotes", "altylass hart", { member = "Altylass Hart", text = "Alt of Memberlass.", updated = NOW + 1,
  updatedBy = "Otherofficer Quayle" }, "OFFICER", "Otherofficer Quayle-")
check(ON.Get("Altylass Hart") and ON.Get("Altylass Hart").text == "Alt of Memberlass.", "another officer's note arrives")
Receive(ns, "onotes", "officerguy steele", { member = "Officerguy Steele", text = "Made up", updated = NOW + 1,
  updatedBy = "Memberlass Hart" }, "OFFICER", "Memberlass Hart-")
check(Store.Get("onotes", "officerguy steele") == nil, "a member can't write one")
Receive(ns, "onotes", "someone else", { member = "Altylass Hart", text = "Filed wrongly", updated = NOW + 1,
  updatedBy = "Otherofficer Quayle" }, "OFFICER", "Otherofficer Quayle-")
check(Store.Get("onotes", "someone else") == nil, "a note filed under someone else's name is refused")

-- Members never see, write or keep them
SetMe("Memberlass Hart", 4)
check(ON.Get("Altylass Hart") == nil, "members can't read notes")
check(select(2, ON.Set("Altylass Hart", "Hi")) ~= nil, "or write them")
Receive(ns, "onotes", "pellew thorne", { member = "Pellew Thorne", text = "x", updated = NOW + 2,
  updatedBy = "Otherofficer Quayle" }, "OFFICER", "Otherofficer Quayle-")
check(Store.All("onotes")["pellew thorne"] == nil, "a member's copy doesn't keep them")
SetMe("Officerguy Steele", 4) -- the officer is demoted
FireEvent("GUILD_ROSTER_UPDATE")
check(next(Store.All("onotes")) == nil, "a character that's no longer an officer forgets them")
