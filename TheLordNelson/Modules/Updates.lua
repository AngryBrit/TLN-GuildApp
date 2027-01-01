-- The Lord Nelson – guild addon
-- Updates: tells you when your copy of the addon is out of date. Addons can't look online, so this goes by
-- the versions guildies say they're running (V and H in Core/Sync.lua). UI/UpdateNotice.lua draws the window.
--
-- Anyone behind gets a line of chat, a button at the top of the guild window and a mark on the minimap
-- button. Two or more versions behind, or a week after first hearing of a newer one, a window explains how to
-- update, once a day until they have.
--
-- TLN_DB.update = { v = newest version, since = when a newer one was first heard of, heard = when v was last
-- heard of, later = the server day the window was last put off }, for the whole account. It's kept so the
-- notice doesn't depend on someone newer being online.

local ADDON, ns = ...
local TLN = ns.TLN
local Sync = ns.Sync

local UP = TLN.RegisterModule("Updates", {})

UP.LOGIN_DELAY = 20         -- after the login messages, so guildies have said their versions
UP.HEARD_DELAY = 5          -- after hearing of a newer version, so several at once count together
UP.RETRY = 5                -- how often to look again while the window has to wait
UP.WINDOW_BEHIND = 2        -- this many versions behind gets the window...
UP.WINDOW_AFTER = 7 * 86400 -- ...as does being behind at all for this long
UP.FORGET = 30 * 86400      -- a version nobody's been seen on for this long is forgotten

local function Today() return TLN.ServerDate("%Y-%m-%d") end

local function Newer(v) return Sync.VersionNumber(v) > Sync.VersionNumber(TLN.VERSION) end

-- What's remembered, or nil if we're up to date. Clears it once we are, or if it's too old or makes no sense.
local function State()
  local s = TLN_DB and TLN_DB.update
  if s == nil then return nil end
  local now = GetServerTime()
  local since, heard = type(s) == "table" and TLN.Time(s.since), type(s) == "table" and TLN.Time(s.heard)
  if not since or not heard or type(s.v) ~= "string" or not s.v:match("^%d+%.%d+") or not Newer(s.v)
    or now - heard > UP.FORGET then
    TLN_DB.update = nil
    return nil
  end
  s.since, s.heard = math.min(since, now), math.min(heard, now)
  return s
end

-- The version to update to, or nil if we're up to date.
function UP.Newest()
  local s = State()
  return s and s.v
end

-- How many versions behind `v` we are, going by the middle number. A fix release on its own counts as one. The
-- second result is true for a new first number: syncing with the guild may have stopped.
function UP.Behind(v, mine)
  local a, b = tostring(v or ""):match("^(%d+)%.(%d+)")
  local ma, mb = tostring(mine or TLN.VERSION):match("^(%d+)%.(%d+)")
  if not a or not ma or Sync.VersionNumber(v) <= Sync.VersionNumber(mine or TLN.VERSION) then return 0, false end
  if a ~= ma then return 1, true end
  return math.max(1, tonumber(b) - tonumber(mb)), false
end

-- True if the window's due today.
function UP.NeedsWindow()
  local s = State()
  if not s or s.later == Today() then return false end
  local n, major = UP.Behind(s.v)
  return major or n >= UP.WINDOW_BEHIND or GetServerTime() - s.since >= UP.WINDOW_AFTER
end

-- Not again until tomorrow.
function UP.Later()
  local s = State()
  if s then s.later = Today() end
end

---------------------------------------------------------------------------
-- Wording
---------------------------------------------------------------------------

-- The chat line. Settings has its own, short enough for one line.
function UP.Line(v)
  return "Version " .. v .. " is out (you have " .. TLN.VERSION .. "). Update it in the CurseForge app, or get it from "
    .. TLN.TECH .. TLN.DOWNLOAD .. "|r" .. ", then restart the game."
end

-- For the button at the top of the window, and the start of the tooltip's line.
function UP.Short()
  local v = UP.Newest()
  return v and ("Version " .. v .. " is out")
end

-- The window's first lines: what's out, how far behind we are and why it matters.
function UP.Explain()
  local v = UP.Newest()
  if not v then return "You're up to date, with version " .. TLN.VERSION .. ".", "" end
  local n, major = UP.Behind(v)
  return "Version " .. v .. " is out. You have " .. TLN.VERSION
      .. (major and "." or n == 1 and ", one version behind." or (", " .. n .. " versions behind.")),
    major and "It's a big update. You and the rest of the guild may not see each other's changes until you have it."
      or "Until you update, you may miss things other guildies share, as well as new features and fixes."
end

---------------------------------------------------------------------------
-- Hearing and telling
---------------------------------------------------------------------------

-- Says so in chat, once a session, and keeps the newest version heard of.
function UP.Tell(v)
  local told = TLN.newerVersion
  if not told or Sync.VersionNumber(v) > Sync.VersionNumber(told) then TLN.newerVersion = v end
  if told then return end
  TLN.Print(UP.Line(v))
  TLN.Changed()
end

local function ShowMark()
  if ns.MinimapButton then ns.MinimapButton.Mark() end
end

local checkSoon, waiting = false, false

-- Someone's said which version they run. Only a version an officer runs, or two members do, is remembered
-- (Sync.ConfirmedVersion), so one person with an edited copy can't nag the whole guild.
function UP.Heard()
  local v = Sync.ConfirmedVersion()
  if not v or not Newer(v) then return end
  local s, now = State(), GetServerTime()
  if not s then
    s = { v = v, since = now, heard = now }
    TLN_DB.update = s
    TLN.Changed()
    ShowMark()
  elseif Sync.VersionNumber(v) >= Sync.VersionNumber(s.v) then
    if s.v ~= v then TLN.Changed() end
    s.v, s.heard = v, now
  end
  if checkSoon then return end
  checkSoon = true
  C_Timer.After(UP.HEARD_DELAY, function()
    checkSoon = false
    UP.Check()
  end)
end

-- Shows the window if it's due. Waits for the end of a fight, a dungeon or quiet hours, and for the welcome
-- screen to be closed.
function UP.Check()
  if waiting or not TLN.Active() then return end
  local v = UP.Newest()
  if not v then return end
  if not TLN.newerVersion then UP.Tell(v) end
  if not UP.NeedsWindow() then return end
  if TLN.Welcome.Busy() or TLN.Quiet() or (ns.WelcomeShown and ns.WelcomeShown()) then
    waiting = true
    C_Timer.After(UP.RETRY, function()
      waiting = false
      UP.Check()
    end)
    return
  end
  if ns.ShowUpdateNotice then ns.ShowUpdateNotice() end
end

function UP.OnLogin()
  C_Timer.After(UP.LOGIN_DELAY, UP.Check)
end
