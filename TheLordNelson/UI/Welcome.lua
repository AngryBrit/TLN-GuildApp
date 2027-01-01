-- The Lord Nelson – guild addon
-- Welcome screen: what the addon does, and a button to set up your profile. Modules/Welcome.lua
-- decides when it's shown.

local ADDON, ns = ...
local TLN = ns.TLN
local W = ns.W
local UI = ns.UI

local WIDTH, HEIGHT, MARGIN = 480, 340, 22

local FEATURES = {
  { "Events", "sign up for raids, dungeons and PvP nights." },
  { "Group finder", "find guildies for a dungeon or a quest." },
  { "Professions", "see who can make something, and ask them." },
  { "Blacklist", "be warned about known ninja looters and griefers." },
}

local frame

local function Build()
  local f = CreateFrame("Frame", "TLNWelcome", UIParent, "BackdropTemplate")
  f.look = W.look
  f:SetSize(WIDTH, HEIGHT)
  f:SetPoint("CENTER")
  f:SetFrameStrata("DIALOG")
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  W.PaintWindow(f)
  f:Hide()
  tinsert(UISpecialFrames, "TLNWelcome") -- Esc closes it

  local title = W.Label(f, 18, W.TECH)
  title:SetPoint("TOPLEFT", MARGIN, -20)
  title:SetText("Welcome to The Lord Nelson")

  f.hello = W.Label(f, 12)
  f.hello:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -12)
  f.hello:SetWidth(WIDTH - 2 * MARGIN)

  local lines = {}
  for i, x in ipairs(FEATURES) do lines[i] = TLN.TECH .. x[1] .. "|r: " .. x[2] end
  local features = W.Label(f, 12)
  features:SetPoint("TOPLEFT", f.hello, "BOTTOMLEFT", 0, -12)
  features:SetWidth(WIDTH - 2 * MARGIN)
  features:SetSpacing(6)
  features:SetText(table.concat(lines, "\n"))

  local heading = W.Label(f, 14, W.TECH)
  heading:SetPoint("TOPLEFT", features, "BOTTOMLEFT", 0, -20)
  heading:SetText("Tell us about your character")
  local ask = W.Label(f, 12)
  ask:SetPoint("TOPLEFT", heading, "BOTTOMLEFT", 0, -8)
  ask:SetWidth(WIDTH - 2 * MARGIN)
  ask:SetSpacing(3)
  ask:SetText("Set up your profile with your role, your specs and when you're usually on. It takes a minute, "
    .. "and it helps us plan who tanks, heals and does damage.")

  f.setUp = W.Button(f, "Set up my profile", 140, function()
    f:Hide()
    UI.Show("roster", "form")
  end, true)
  f.setUp:SetPoint("BOTTOMLEFT", MARGIN, 20)
  local later = W.Button(f, "Later", 80, function()
    f:Hide()
    TLN.Print("You can set up your profile any time: type " .. TLN.TECH .. "/tln|r, then Roster and Edit my profile.")
  end)
  later:SetPoint("LEFT", f.setUp, "RIGHT", 8, 0)
  f.never = W.Toggle(f, "Don't show this again", function(on) TLN_DB.welcomed = on or nil end)
  f.never:SetPoint("LEFT", later, "RIGHT", 24, 0)
  return f
end

function ns.HideWelcome()
  if frame then frame:Hide() end
end

function ns.WelcomeShown() return frame ~= nil and frame:IsShown() end

function ns.ShowWelcome()
  if not TLN.Active() then return end
  -- Built in the current theme; a theme change since last time builds it again.
  if frame and frame.look ~= W.look then frame:Hide() frame = nil end
  frame = frame or Build()
  local first = (TLN.Me() or ""):match("^%S+")
  frame.hello:SetText((first and ("Hello, " .. first .. ". ") or "") .. "This is our guild's addon. Everyone who has it shares:")
  frame.setUp:SetLabel(TLN.Welcome.IsSetUp(TLN.Profiles.Mine()) and "Edit my profile" or "Set up my profile")
  frame.never:SetChecked(TLN_DB.welcomed == true)
  frame:Show()
end
