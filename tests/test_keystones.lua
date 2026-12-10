-- Keystone board: each character's Mythic+ key, shared automatically and cleared at the weekly reset.

local ns = LoadAddon()
local DAY = 86400
KEYSTONE = { map = 375, level = 12 }
Boot({})
RunTimers()
local TLN, KS, Store = ns.TLN, ns.TLN.Keystones, ns.Store

-- Shared after login
local mine = KS.Mine()
check(mine and mine.level == 12 and mine.dungeon == "Mists of Tirna Scithe", "my key is shared after login")
check(KS.Text(mine) == "+12 Mists of Tirna Scithe", "shown as +level dungeon")
local codes = {}
for _, r in ipairs(SentRecords(ns)) do codes[r.code] = (codes[r.code] or 0) + 1 end
check(codes.ks == 1, "sent to the guild once")

-- Not sent again when nothing changed
RunTimers()
ClearSent()
FireEvent("BAG_UPDATE_DELAYED")
RunTimers()
check(#SentRecords(ns) == 0, "an unchanged key isn't sent again")

-- A new key after a run
KEYSTONE = { map = 376, level = 13 }
FireEvent("CHALLENGE_MODE_COMPLETED")
RunTimers()
check(KS.Mine().level == 13 and KS.Mine().dungeon == "The Necrotic Wake", "a new key after a run is shared")

-- Other people's keys
Receive(ns, "keystones", "memberlass", { owner = "Memberlass", name = "Memberlass", map = 375, level = 15,
  dungeon = "Mists of Tirna Scithe", updated = NOW, updatedBy = "Memberlass" }, "GUILD", "Memberlass-")
local list = KS.List()
check(#list == 2 and list[1].name == "Memberlass", "the board lists the highest key first")
Receive(ns, "keystones", "memberlass", { owner = "Memberlass", name = "Memberlass", map = 375, level = 30,
  dungeon = "Mists", updated = NOW + 5, updatedBy = "Altylass" }, "GUILD", "Altylass-")
check(KS.List()[1].level == 15, "nobody can change someone else's key")
Receive(ns, "keystones", "altylass", { owner = "Altylass", name = "Altylass", map = 0, level = 1,
  updated = NOW, updatedBy = "Altylass" }, "GUILD", "Altylass-")
check(#KS.List() == 2, "a key with no dungeon or level is refused")

-- Posting a group for my key
local post = KS.PostGroup()
check(post and post.activity == "+13 The Necrotic Wake" and post.kind == "dungeon", "post a group for my key")

-- Key used up: taken off the board
KEYSTONE = nil
FireEvent("BAG_UPDATE_DELAYED")
RunTimers()
check(KS.Mine() == nil and #KS.List() == 1, "no key, nothing on the board")

-- The weekly reset clears the board
SetNow(NOW + RESET_IN + 60)
RESET_IN = 7 * DAY - 60
check(#KS.List() == 0, "last week's keys are gone after the reset")
Receive(ns, "keystones", "otherofficer", { owner = "Otherofficer", name = "Otherofficer", map = 375, level = 10,
  dungeon = "Mists", updated = NOW - 2 * DAY, updatedBy = "Otherofficer" }, "GUILD", "Otherofficer-")
check(Store.Get("keystones", "otherofficer") == nil, "a key from before the reset isn't taken in")

-- No Mythic+ on this client: nothing happens
C_MythicPlus = nil
KEYSTONE = { map = 375, level = 5 }
ClearSent()
FireEvent("BAG_UPDATE_DELAYED")
RunTimers()
check(#SentRecords(ns) == 0 and KS.Mine() == nil, "without the Mythic+ API, nothing is shared")
ClearPrints()
SlashCmdList.THELORDNELSON("keys")
check(Printed("No keys shared yet"), "/tln keys with an empty board")
