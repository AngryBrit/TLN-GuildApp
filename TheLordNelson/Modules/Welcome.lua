-- The Lord Nelson – guild addon
-- Welcome: greets someone new to the addon and asks them to set up their profile. UI/Welcome.lua
-- draws the screen; this decides when it's shown.
--
-- It shows as soon as they log in, until their profile is set up or they ask not to see it again. Either is kept as
-- TLN_DB.welcomed, for the whole account, so each new alt isn't asked as well.

local ADDON, ns = ...
local TLN = ns.TLN
local Store = ns.Store

local WE = TLN.RegisterModule("Welcome", {})

WE.RETRY = 1 -- how often to look again while it has to wait

-- Class, level and gear fill in by themselves, so a profile counts once its owner has said something.
function WE.IsSetUp(p)
  return p ~= nil and ((p.role or "") ~= "" or (p.spec or "") ~= "" or (p.main or "") ~= "")
end

-- True in a fight, a dungeon or a raid: no time for a window to open by itself.
function WE.Busy()
  return (InCombatLockdown and InCombatLockdown()) or (IsInInstance and TLN.Safe(IsInInstance)) or false
end

-- Shows the welcome if it's due. Waits for the roster (a moment after login), and for the end of a
-- fight or a dungeon.
function WE.Check()
  if not TLN.Active() or TLN_DB.welcomed then return end
  if not TLN.RosterLoaded() or WE.Busy() then C_Timer.After(WE.RETRY, WE.Check) return end
  if WE.IsSetUp(TLN.Profiles.Mine()) then TLN_DB.welcomed = true return end
  if ns.ShowWelcome then ns.ShowWelcome() end
end

function WE.OnLogin()
  C_Timer.After(0, WE.Check) -- once every module has started
end

-- Setting up my profile, on this character or another of mine, is all the welcome asks for. Someone
-- who's reinstalled gets theirs back from the guild soon after login, which closes the welcome.
Store.OnRecorded(function(col, id, rec)
  if TLN_DB.welcomed or col ~= "profiles" or id ~= TLN.MyKey() or not WE.IsSetUp(rec) then return end
  TLN_DB.welcomed = true
  if ns.HideWelcome then ns.HideWelcome() end
end)

TLN.AddCommand({ "welcome" }, "welcome", "show the welcome screen again", function()
  if ns.ShowWelcome then ns.ShowWelcome() end
end)
