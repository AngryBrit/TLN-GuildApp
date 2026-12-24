-- Bounties: officers post them on blacklisted players, members claim them, officers confirm,
-- and only the right people can write each part.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, BL, BT, Store = ns.TLN, ns.TLN.Blacklist, ns.TLN.Bounties, ns.Store

local function Sent(code)
  RunTimers()
  local out = {}
  for _, r in ipairs(SentRecords(ns)) do if r.code == code then out[#out + 1] = r end end
  ClearSent()
  return out
end
local OFFICER, MEMBER = "Officerguy Steele", "Memberlass Hart"
local TARGET = "Sneakyloot Fenn"

---------------------------------------------------------------------------
-- Posting
---------------------------------------------------------------------------

local b, err = BT.Post({ target = TARGET, gold = "500", points = 3, days = 7 })
check(not b and err:find("confirmed on the blacklist"), "no bounty on someone who isn't blacklisted")

BL.Submit({ name = TARGET, reasons = { camp = true }, text = "Camped the flight master", severity = "kos" })
BL.Submit({ kind = "guild", name = "Bad Company", reasons = { grief = true }, text = "Whole guild griefing", severity = "avoid" })
check(not BT.Post({ target = "Bad Company", points = 1, days = 7 }), "no bounty on a guild")
Sent("bl")

check(select(2, BT.Post({ target = TARGET, gold = "lots", points = 3, days = 7 })):find("whole number"),
  "gold must be a number")
check(select(2, BT.Post({ target = TARGET, gold = "200000", points = 3, days = 7 })):find("more gold"),
  "and not too much of it")

b = BT.Post({ target = "sneakyloot fenn", gold = "1,500g", points = 3, days = 7, note = "Usually in Westfall" })
check(b and b.kind == "bounty" and b.status == "open" and b.target == TARGET and b.gold == 1500 and b.points == 3,
  "an officer posts a bounty")
local posted = NOW
check(b.ends == NOW + 7 * 86400, "it lasts as long as they chose")
local sent = Sent("bt")
check(#sent == 1 and sent[1].channel == "GUILD", "it's shared with the guild")
local ID = b.id

SetNow(posted) -- sending it took a moment
check(BT.RewardText(b) == "1,500g and 3 points", "the reward reads well")
check(BT.StatusText(b) == "Open, 7 days left", "and how long's left")
check(BT.ForTarget("Sneakyloot Fenn-SomeRealm") == b, "it's found by the target's name")
check(select(2, BT.Post({ target = TARGET, points = 1, days = 3 })):find("already a bounty"), "one bounty per player at a time")

local changed = BT.Post({ id = ID, gold = "2000", points = 5 })
check(changed and changed.gold == 2000 and changed.points == 5 and changed.ends == NOW + 7 * 86400,
  "an officer can change it, keeping its end")
check(BT.RewardText(BT.Get(ID)) == "2,000g and 5 points", "the change is kept")

-- The blacklist mentions it.
ClearPrints()
BL.Alert(TARGET, "is your target", true)
check(Printed("Bounty: 2,000g and 5 points"), "a blacklist alert mentions the bounty")

---------------------------------------------------------------------------
-- Claiming
---------------------------------------------------------------------------

SetMe(MEMBER, 4)
check(not BT.Post({ target = TARGET, points = 1, days = 7 }), "members can't post bounties")
check(select(2, BT.Claim(ID, "")):find("where and when"), "a claim says where and when")
local claim = BT.Claim(ID, "Westfall, by the farm, about 8pm")
check(claim and claim.kind == "claim" and claim.status == "pending" and claim.hunter == MEMBER, "a member claims it")
check(select(2, BT.Claim(ID, "again")):find("already claimed"), "once")
check(BT.MyClaim(ID) == claim and BT.PendingCount(ID) == 1, "the claim waits for an officer")
check(not BT.Confirm(claim.id), "members can't confirm claims")
check(BT.Withdraw(claim.id) and not BT.MyClaim(ID), "a member can withdraw their claim")
claim = BT.Claim(ID, "Westfall, by the farm, about 8pm")
local CLAIM = claim.id
Sent("bt")
SetMe(OFFICER, 1)

-- Another member's claim arrives; so do forgeries.
local now = NOW
local other = { kind = "claim", bounty = ID, hunter = "Altylass Hart", note = "Goldshire", at = now, status = "pending",
  updated = now, updatedBy = "Altylass Hart", createdBy = "Altylass Hart" }
ClearPrints()
Receive(ns, "bounties", "altylass-1", other, "GUILD", "Altylass Hart-")
check(BT.GetClaim("altylass-1") and BT.PendingCount(ID) == 2, "a member's claim comes in")
check(Printed("Altylass Hart claims the bounty on Sneakyloot Fenn"), "officers are told")
check(BT.Waiting() == 2, "and it counts towards their badge")

local forged = { kind = "claim", bounty = ID, hunter = "Altylass Hart", note = "Not me", at = now, status = "pending",
  updated = now + 1, updatedBy = MEMBER, createdBy = MEMBER }
Receive(ns, "bounties", "forged-1", forged, "GUILD", "Memberlass Hart-")
check(not BT.GetClaim("forged-1"), "nobody can claim in someone else's name")

local fake = { kind = "bounty", target = "Innocent Bystander", gold = 99999, points = 10, status = "open", at = now,
  ends = now + 86400, updated = now, updatedBy = MEMBER, createdBy = MEMBER }
Receive(ns, "bounties", "fake-1", fake, "GUILD", "Memberlass Hart-")
check(not BT.Get("fake-1"), "members can't post bounties over the wire either")

local early = { kind = "claim", bounty = ID, hunter = "Altylass Hart", note = "Goldshire", at = now, status = "confirmed",
  updated = now + 2, updatedBy = "Altylass Hart", createdBy = "Altylass Hart" }
Receive(ns, "bounties", "altylass-1", early, "GUILD", "Altylass Hart-")
check(BT.GetClaim("altylass-1").status == "pending", "nobody can confirm their own claim")

---------------------------------------------------------------------------
-- Confirming and paying
---------------------------------------------------------------------------

ClearPrints()
local done = BT.Confirm(CLAIM)
check(done and done.status == "done" and done.hunter == MEMBER and done.confirmedBy == OFFICER, "an officer confirms a claim")
check(Printed("Send them 2,000g"), "and is reminded to pay the gold")
check(BT.GetClaim(CLAIM).status == "confirmed" and BT.GetClaim("altylass-1").status == "rejected",
  "the other claim is turned down")
check(BT.Waiting() == 0 and not BT.ForTarget(TARGET), "nothing's left to claim")
check(BT.StatusText(BT.Get(ID)) == "Collected by Memberlass Hart, not paid yet", "it shows who collected it")
check(not BT.Confirm("altylass-1"), "a claim can't be confirmed twice")
check(BT.MarkPaid(ID) and BT.Get(ID).paid and BT.StatusText(BT.Get(ID)):find("paid$"), "the officer marks it paid")

-- Too late to change a claim once it's settled.
local late = { kind = "claim", bounty = ID, hunter = "Altylass Hart", note = "Really, it was me", at = now, status = "pending",
  updated = NOW + 100, updatedBy = "Altylass Hart", createdBy = "Altylass Hart" }
Receive(ns, "bounties", "altylass-1", late, "GUILD", "Altylass Hart-")
check(BT.GetClaim("altylass-1").status == "rejected", "a turned-down claim stays turned down")

local hunters = BT.Hunters()
check(#hunters == 1 and hunters[1].name == MEMBER and hunters[1].points == 5 and hunters[1].bounties == 1
  and hunters[1].gold == 2000, "the bounty hunters' board")

-- The hunter hears about it.
SetMe(MEMBER, 4)
ClearPrints()
local open2 = { kind = "bounty", target = "Gankmaster Vex", gold = 0, points = 2, status = "open", at = NOW, ends = NOW + 86400,
  updated = NOW, updatedBy = "Otherofficer Quayle", createdBy = "Otherofficer Quayle" }
Receive(ns, "bounties", "quayle-1", open2, "GUILD", "Otherofficer Quayle-")
check(BT.Get("quayle-1") and Printed("Otherofficer Quayle has put a bounty of 2 points on"), "a new bounty is announced")
local done2 = {}
for k, v in pairs(open2) do done2[k] = v end
done2.status, done2.hunter, done2.doneAt, done2.confirmedBy, done2.updated = "done", MEMBER, NOW, "Otherofficer Quayle", NOW + 1
Receive(ns, "bounties", "quayle-1", done2, "GUILD", "Otherofficer Quayle-")
check(Printed("Your bounty on Gankmaster Vex is confirmed: 2 points"), "the hunter's told their claim's confirmed")
SetMe(OFFICER, 1)

---------------------------------------------------------------------------
-- Ending
---------------------------------------------------------------------------

BL.Submit({ name = "Griefer Mott", reasons = { grief = true }, text = "Pulled mobs onto us", severity = "avoid" })
local g = BT.Post({ target = "Griefer Mott", days = 1 })
check(g and g.points == 1 and g.gold == 0 and BT.RewardText(g) == "1 point", "a bounty with no gold")
BL.SetStatus(TLN.Key("Griefer Mott"), "cleared")
check(not BT.Get(g.id), "clearing a player calls off their bounty")

BL.Submit({ name = "Scammer Pike", reasons = { scam = true }, text = "Took the gold and ran", severity = "kos" })
local p = BT.Post({ target = "Scammer Pike", points = 2, days = 1 })
SetNow(NOW + 86400 + 1)
check(BT.StatusText(BT.Get(p.id)) == "Ended" and not BT.ForTarget("Scammer Pike"), "an ended bounty can't be claimed")
SetMe(MEMBER, 4)
check(select(2, BT.Claim(p.id, "Booty Bay")):find("ended"), "so claims are turned away")
SetMe(OFFICER, 1)
local def = Store.Def("bounties")
check(not def.expired(BT.Get(p.id), NOW), "an ended bounty is kept a while for claims already made")
check(def.expired(BT.Get(p.id), NOW + BT.GRACE_DAYS * 86400), "then it goes")
check(not def.expired(BT.Get(ID), NOW + 300 * 86400) and def.expired(BT.Get(ID), NOW + 366 * 86400),
  "collected bounties stay on the board for a year")
