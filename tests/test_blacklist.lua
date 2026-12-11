-- Blacklist rules, carried over from the early blacklist-only build.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, BL, Store = ns.TLN, ns.TLN.Blacklist, ns.Store
local function copy(t) return ns.Codec.Deserialize(ns.Codec.Serialize(t)) end

-- Names
check(TLN.Key("Éowyn-Realm") == TLN.Key("éowyn"), "accented capital matches lower case")
check(TLN.Key("  Bob-Somerealm ") == "bob", "realm and spaces stripped")
check(TLN.Key("Collingwud Ashford") == "collingwud" and TLN.Key("Collingwud Ashford-Realm") == "collingwud"
  and TLN.Key("Collingwud") == "collingwud", "a surname is ignored, so the roster's full name matches the short one")
check(TLN.Pretty("Collingwud Ashford-Realm") == "Collingwud Ashford", "but it's kept for display")
check(TLN.Pretty("sneaky|cff") == "Sneakycff", "pipes removed from display names")

-- Officer report
ClearSent()
local e = BL.Submit({
  name = "Ninjaman", class = "Rogue", guild = "Bad Guys~|x", reasons = { ninja = true, camp = true },
  where = "Deadmines", text = "Rolled need on everything ~ | test\nnewline", severity = "kos",
})
check(e and e.status == "active" and e.severity == "kos", "officer report goes straight onto the list as Kill on sight")
RunTimers()
local sent = SentRecords(ns)
check(#sent == 1 and sent[1].code == "bl" and sent[1].channel == "GUILD", "change is broadcast to the guild")
for _, s in ipairs(SENT) do check(#s.msg <= 255, "message fits (" .. #s.msg .. " bytes)") end
check(sent[1].rec.reports[1].text == e.reports[1].text, "report text survives the round trip")

-- Member-created entry arrives in chunks, out of order
local big = {
  name = "Spammer", class = "", guild = "", reasons = { spam = true }, severity = "kos", status = "active",
  addedBy = "Memberlass", added = NOW, updated = NOW, updatedBy = "Memberlass", reports = {},
}
for i = 1, 8 do
  big.reports[i] = { id = "Memberlass:" .. i, by = "Memberlass", at = NOW + i, text = string.rep("long report text ", 10), r = "spam" }
end
local chunks = ns.Sync.Chunks(ns.Sync.Encode(Store.Def("blacklist"), "spammer", big))
check(#chunks > 1, "large entry needs several chunks")
for i = #chunks, 1, -1 do ns.Sync.OnAddonMessage("TLN", chunks[i], "GUILD", "Memberlass-") end
local got = Store.All("blacklist").spammer
check(got and #got.reports == 8, "chunks reassembled out of order")
check(got.status == "review", "member-created entry is forced to Reported even if it claims Blacklisted")

-- Members can't delete
local tamper = copy(got)
tamper.deleted, tamper.updated, tamper.updatedBy = true, NOW + 100, "Memberlass"
Receive(ns, "blacklist", "spammer", tamper, "GUILD", "Memberlass-")
check(not Store.All("blacklist").spammer.deleted, "member's delete is ignored")

-- Officer's confirm arrives via a sync relay
local conf = copy(got)
conf.status, conf.updated, conf.updatedBy = "active", NOW + 200, "Otherofficer"
Receive(ns, "blacklist", "spammer", conf, "WHISPER", "Memberlass-")
check(Store.All("blacklist").spammer.status == "active", "officer's confirm is applied")

-- Live change must come from its author
local spoof = copy(got)
spoof.status, spoof.updated, spoof.updatedBy = "cleared", NOW + 300, "Otherofficer"
Receive(ns, "blacklist", "spammer", spoof, "GUILD", "Memberlass-")
check(Store.All("blacklist").spammer.status == "active", "live change claiming to be from someone else is ignored")

-- Older change doesn't win
local stale = copy(got)
stale.status, stale.updated, stale.updatedBy = "cleared", NOW + 50, "Otherofficer"
Receive(ns, "blacklist", "spammer", stale, "WHISPER", "Memberlass-")
check(Store.All("blacklist").spammer.status == "active", "older change doesn't overwrite a newer one")

-- Outsiders
local outsider = copy(big)
outsider.name = "Newguy"
Receive(ns, "blacklist", "newguy", outsider, "WHISPER", "Randomstranger-")
check(Store.All("blacklist").newguy == nil, "whispers from outside the guild are ignored")

-- Key must match the name
Receive(ns, "blacklist", "someoneelse", copy(big), "GUILD", "Memberlass-")
check(Store.All("blacklist").someoneelse == nil, "entry filed under the wrong key is rejected")

-- Member actions
SetMe("Memberlass", 4)
Store.All("blacklist").spammer.status = "cleared"
local e2 = BL.Submit({ name = "Spammer", reasons = { harass = true }, where = "", text = "Back at it" })
check(e2.status == "review", "member re-report of a cleared player flags it for review")
check(BL.Submit({ name = "Memberlass", reasons = { other = true }, text = "x" }) == nil, "you can't report yourself")
check(select(2, BL.Submit({ name = "Bob", reasons = {}, text = "x" })) == "Tick at least one offence.", "an offence is required")
BL.SetStatus("spammer", "active")
check(Store.All("blacklist").spammer.status == "review", "members can't confirm")
check(Printed("Only officers"), "member is told why")

-- Alerts
BL.Alert("Ninjaman", "is nearby")
check(Printed("Ninjaman.*is nearby"), "alert printed for a listed player")
local before = #PRINTS
BL.Alert("Ninjaman", "is nearby")
check(#PRINTS == before, "repeat alert is held back by the cooldown")
BL.Alert("Friendlybob", "is nearby")
check(#PRINTS == before, "no alert for someone who isn't listed")
