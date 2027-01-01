-- The Lord Nelson – guild addon
-- Minimap button: click to open the guild window, drag to move it round the minimap's edge.
-- Shown or hidden with the "minimap" setting; its place is kept in TLN_DB.minimapAngle.

local ADDON, ns = ...
local TLN = ns.TLN
local W = ns.W

local MB = {}
ns.MinimapButton = MB

-- The guild's anchor, shipped with the addon (drawn by tools/make_icon.py). The TOC's icon is the same.
local ICON = "Interface\\AddOns\\" .. ADDON .. "\\Media\\anchor"
local DEFAULT_ANGLE = 200 -- degrees, measured anticlockwise from the right; 200 is lower left

-- Where on the minimap's edge the button sits for an angle in degrees.
function MB.Offset(angle, radius)
  local r = math.rad(angle or DEFAULT_ANGLE)
  return math.cos(r) * radius, math.sin(r) * radius
end

-- The angle in degrees (0 to 360) from the minimap's centre to a point.
function MB.AngleTo(dx, dy)
  local a = math.deg(math.atan2 and math.atan2(dy, dx) or math.atan(dy, dx))
  return a < 0 and a + 360 or a
end

local function Radius()
  return (Minimap:GetWidth() / 2) + 10
end

function MB.Place()
  local b = MB.button
  if not b then return end
  local x, y = MB.Offset(TLN_DB.minimapAngle, Radius())
  b:ClearAllPoints()
  b:SetPoint("CENTER", Minimap, "CENTER", x, y)
end

local function FollowCursor()
  local mx, my = Minimap:GetCenter()
  local scale = Minimap:GetEffectiveScale()
  local cx, cy = GetCursorPosition()
  TLN_DB.minimapAngle = MB.AngleTo(cx / scale - mx, cy / scale - my)
  MB.Place()
end

function MB.Build()
  if MB.button or not Minimap then return end
  local b = CreateFrame("Button", "TLNMinimapButton", Minimap)
  MB.button = b
  b:SetSize(31, 31)
  b:SetFrameStrata("MEDIUM")
  b:SetFrameLevel(8)
  b:RegisterForClicks("LeftButtonUp")
  b:RegisterForDrag("LeftButton")
  b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

  -- The anchor is the whole button, on its own: no dark disc or tracking border.
  local icon = b:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(ICON)
  icon:SetAllPoints()

  -- Shown when there's a newer version: the yellow dot the roster gives anyone who's out of date.
  b.mark = b:CreateTexture(nil, "OVERLAY")
  b.mark:SetTexture("Interface\\FriendsFrame\\StatusIcon-Away")
  b.mark:SetSize(16, 16)
  b.mark:SetPoint("BOTTOMRIGHT", 2, -2)

  b:SetScript("OnClick", function() ns.UI.Toggle() end)
  b:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", FollowCursor)
    GameTooltip:Hide()
  end)
  b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("The Lord Nelson", W.TECH[1], W.TECH[2], W.TECH[3])
    TLN.AddWaitingLines(GameTooltip)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Click to open the guild window. Drag to move this button.", 0.7, 0.7, 0.7, true)
    GameTooltip:AddLine("Hide it in Settings, or with /tln minimap.", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  MB.Place()
end

-- Shows or hides the mark for a newer version.
function MB.Mark()
  if MB.button then MB.button.mark:SetShown(TLN.Updates.Newest() ~= nil) end
end

-- Shows or hides the button to match the setting.
function MB.Update()
  if not TLN_DB then return end
  if TLN_DB.settings.minimap and TLN.Active() then -- only on characters in the guild
    MB.Build()
    if MB.button then MB.button:Show() end
    MB.Mark()
  elseif MB.button then
    MB.button:Hide()
  end
end

function MB.SetShown(on)
  TLN_DB.settings.minimap = on and true or false
  MB.Update()
end

-- Shown when the addon starts up for a guild member (TLN.UpdateGuildStatus in Core/Init.lua).

TLN.AddCommand({ "minimap" }, "minimap", "show or hide the minimap button", function()
  MB.SetShown(not TLN_DB.settings.minimap)
  TLN.Print(TLN_DB.settings.minimap and "Minimap button shown." or
    "Minimap button hidden. Open the window with /tln, or from the AddOns button by the minimap.")
  TLN.Changed()
end)
