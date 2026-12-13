-- Guild only: the addon runs for members of The Lord Nelson and stays dormant on any other character.

local ns = LoadAddon()
local TLN, AN = ns.TLN, ns.TLN.Announcements
local function SentKinds()
  local k = {}
  for _, s in ipairs(SENT) do k[#k + 1] = s.msg:sub(1, 1) end
  return table.concat(k)
end
local function Announce(id)
  Receive(ns, "announcements", id, { title = "Raid night", body = "Thursday", posted = NOW, author = "Otherofficer Quayle",
    updated = NOW, updatedBy = "Otherofficer Quayle" }, "GUILD", "Otherofficer Quayle-")
end

-- A character in another guild: nothing runs
GUILD_NAME = "The Shire"
Boot({})
RunTimers()
check(TLN.GuildStatus() == "outsider" and not TLN.Active(), "another guild: not active")
check(#SENT == 0, "another guild: nothing is sent, not even the version")
check(not Printed("Loaded"), "another guild: no message at login")
Announce("a0")
check(AN.Get("a0") == nil, "another guild: incoming records are ignored")
ClearPrints()
SlashCmdList.THELORDNELSON("")
check(Printed("only works for members of The Lord Nelson"), "/tln explains it's for members")
SlashCmdList.THELORDNELSON("list")
check(not Printed("blacklist"), "commands don't run")
ClearPrints()
TLN.Notify("Gankmaster is nearby.", "Blacklist: Gankmaster")
check(#PRINTS == 0 and #PLAYED == 0, "no alerts")
TheLordNelson_OnCompartmentClick()
check(Printed("only works for members"), "the AddOns menu says the same")

-- No guild at all
GUILD_NAME = nil
FireEvent("PLAYER_GUILD_UPDATE")
check(TLN.GuildStatus() == "outsider" and not TLN.Active(), "no guild: not active")
ClearPrints()
ns.Sync.Request(true)
RunTimers()
check(#SENT == 0 and Printed("only works for members"), "no guild: sync explains and sends nothing")

-- Just logged in: the guild's name hasn't loaded yet
GUILD_NAME = ""
FireEvent("PLAYER_GUILD_UPDATE")
check(TLN.GuildStatus() == "unknown" and not TLN.Active(), "while the guild loads: not active yet")
ClearPrints()
SlashCmdList.THELORDNELSON("")
check(Printed("Still checking your guild"), "while the guild loads: /tln asks you to wait")

-- The name arrives: starts up, whatever the case and spacing
GUILD_NAME = "  the lord nelson "
ClearPrints()
FireEvent("GUILD_ROSTER_UPDATE")
check(TLN.GuildStatus() == "member" and TLN.Active(), "member once the guild's name loads")
check(Printed("Loaded"), "says it's loaded")
RunTimers()
check(SentKinds():find("V", 1, true) and SentKinds():find("Q", 1, true), "sends its version and asks for updates")
Announce("a1")
check(AN.Get("a1") ~= nil, "member: records are accepted")

-- Removed from the guild while playing
ClearSent()
ns.Sync.Request(false) -- queued, not yet sent
GUILD_NAME = nil
ClearPrints()
FireEvent("PLAYER_GUILD_UPDATE")
check(TLN.Active() and not Printed("no longer in"), "it waits a moment before believing you've left")
RunTimers()
check(not TLN.Active() and Printed("no longer in The Lord Nelson"), "leaving the guild stops the addon, and says so")
check(#SENT == 0, "messages waiting to go out are dropped")
check(AN.Get("a1") ~= nil and TLN_DB.data.announcements.a1, "saved data is kept")
ClearPrints()
FireEvent("PLAYER_GUILD_UPDATE")
check(not Printed("no longer in"), "the notice is only given once")

-- Back in the guild
GUILD_NAME = "The Lord Nelson"
ClearPrints()
ClearSent()
FireEvent("PLAYER_GUILD_UPDATE")
check(TLN.Active() and Printed("Welcome back") and not Printed("Loaded"), "rejoining starts it again without a second login message")
RunTimers()
check(SentKinds():find("Q", 1, true), "and catches up with the guild")

-- A loading screen briefly reports no guild, then the guild comes back
ClearPrints()
GUILD_NAME = nil
FireEvent("PLAYER_GUILD_UPDATE")
GUILD_NAME = "The Lord Nelson"
FireEvent("PLAYER_GUILD_UPDATE")
RunTimers()
check(TLN.Active() and not Printed("no longer in") and not Printed("Welcome back"),
  "zoning doesn't stop and restart the addon")
