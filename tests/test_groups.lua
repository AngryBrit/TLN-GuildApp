-- Group finder: posting, expiry, permissions and asking to join.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, GF = ns.TLN, ns.TLN.Groups
local T0 = NOW

local function post(owner, fields)
  local r = { owner = owner, name = owner, activity = "Scarlet Monastery", kind = "dungeon", need = { tank = true },
    expires = T0 + 3600, updated = T0, updatedBy = owner }
  for k, v in pairs(fields or {}) do r[k] = v end
  return r
end

-- Members post their own group
SetMe("Memberlass Hart", 4)
ClearSent()
local r = GF.Post({ activity = "Deadmines", kind = "dungeon", need = { healer = true }, note = "quick run", minutes = 30 })
check(r and r.id == "memberlass hart" and r.expires == T0 + 1800 and r.need.healer and not r.need.tank, "member posts a group")
RunTimers()
local sent = SentRecords(ns)
check(#sent == 1 and sent[1].code == "gf" and sent[1].channel == "GUILD", "post is shared with the guild")
check(GF.Mine() == r and GF.NeedsText(r) == "Healer" and GF.TimeLeft(r) == "30 min left", "my post, needs and time left")
check(select(2, GF.Post({ activity = "  " })) ~= nil, "activity is required")
GF.Post({ activity = "Stockades", minutes = 999 })
check(#GF.List() == 1 and GF.Mine().activity == "Stockades" and GF.Mine().expires == NOW + 3600,
  "posting again replaces my post; an unknown length means an hour")
check(GF.TimeLeft(GF.Mine()) == "1h left" and GF.NeedsText(GF.Mine()) == "Anyone", "hour format and no needs")

-- Other people's posts
ClearPrints()
Receive(ns, "groups", "altylass hart", post("Altylass Hart", { need = { tank = true, dps = true } }), "GUILD", "Altylass Hart-")
check(GF.Get("altylass hart") and GF.OthersCount() == 1, "guildie's post arrives")
check(Printed("Altylass Hart|r is looking for people") and Printed("needs tank, dps"), "new post is announced in chat")
ClearPrints()
Receive(ns, "groups", "altylass hart", post("Altylass Hart", { note = "edited", updated = T0 + 1 }), "GUILD", "Altylass Hart-")
check(GF.Get("altylass hart").note == "edited" and not Printed("looking for people"), "edits aren't announced again")
TLN_DB.settings.groupAlerts = false
Receive(ns, "groups", "otherofficer quayle", post("Otherofficer Quayle", { expires = T0 + 10 * 86400 }), "GUILD", "Otherofficer Quayle-")
check(not Printed("Otherofficer Quayle|r is looking"), "announcements can be turned off")
check(GF.Get("otherofficer quayle").expires <= T0 + 7260, "a post can't claim to last more than two hours")

Receive(ns, "groups", "officerguy steele", post("Officerguy Steele", { updatedBy = "Altylass Hart" }), "GUILD", "Altylass Hart-")
check(GF.Get("officerguy steele") == nil, "nobody can post for someone else")
Receive(ns, "groups", "officerguy steele", post("Altylass Hart"), "GUILD", "Altylass Hart-")
check(GF.Get("officerguy steele") == nil, "post filed under the wrong id is rejected")

-- Closing
check(GF.Close("altylass hart") == nil and GF.Get("altylass hart") ~= nil, "member can't close someone else's post")
SetMe("Officerguy Steele", 1)
check(GF.Close("altylass hart") and GF.Get("altylass hart") == nil, "officer can close any post")
SetMe("Memberlass Hart", 4)

-- Asking to join
RunTimers()
ClearSent()
check(GF.AskToJoin("otherofficer quayle") == true, "ask to join a group")
RunTimers()
check(#SENT == 1 and SENT[1].msg == "J" and SENT[1].channel == "WHISPER" and SENT[1].target == "Otherofficer Quayle",
  "join request is whispered to the poster")
check(GF.AskToJoin("otherofficer quayle") == false, "can't ask again straight away")
check(GF.AskToJoin("memberlass hart") == false, "can't ask to join my own group")

ClearPrints()
ns.Sync.OnAddonMessage("TLN", "Jhealer", "WHISPER", "Altylass Hart-Realm")
check(Printed("Altylass Hart %(level 60 Warrior, healer%) would like to join your group for Stockades"), "poster is told who wants to join")
local asked
ns.W = { Confirm = function(q, yes) asked = q yes() end }
ns.Sync.OnAddonMessage("TLN", "Jtank", "WHISPER", "Otherofficer Quayle")
check(asked and asked:find("Invite them%?") and INVITED[#INVITED] == "Otherofficer Quayle", "poster can invite them from the popup")
local n = #INVITED
ns.Sync.OnAddonMessage("TLN", "Jtank", "WHISPER", "Otherofficer Quayle")
check(#INVITED == n, "repeated requests are ignored for a minute")
ClearPrints()
ns.Sync.OnAddonMessage("TLN", "Jtank", "WHISPER", "Stranger Marsh")
ns.Sync.OnAddonMessage("TLN", "Jtank", "GUILD", "Altylass Hart")
check(not Printed("would like to join"), "requests from outside the guild, or not whispered, are ignored")

-- Expiry
SetNow(NOW + 3601)
check(GF.Mine() == nil and #GF.List() == 1 and GF.List()[1].owner == "otherofficer quayle", "posts disappear when they run out")
Receive(ns, "groups", "altylass hart", post("Altylass Hart", { expires = T0 + 3000, updated = T0 + 2 }), "GUILD", "Altylass Hart-")
check(GF.Get("altylass hart") == nil, "an expired post isn't accepted")
ns.Store.Prune()
check(ns.Store.All("groups")["memberlass hart"] == nil, "expired posts are cleared out")

-- /tln lfg
SlashCmdList.THELORDNELSON("lfg Gnomeregan, need a tank")
check(GF.Mine() and GF.Mine().activity == "Gnomeregan, need a tank", "/tln lfg posts a group")
SlashCmdList.THELORDNELSON("lfg off")
check(GF.Mine() == nil, "/tln lfg off closes it")
