-- The Lord Nelson – guild addon
-- Update notice: says a newer version is out and how to get it. Modules/Updates.lua decides when it's shown
-- and what it says; the button at the top of the guild window opens it too.

local ADDON, ns = ...
local TLN = ns.TLN
local W = ns.W

local WIDTH, HEIGHT, MARGIN = 460, 350, 22

local frame

local function Build()
  local f = CreateFrame("Frame", "TLNUpdateNotice", UIParent, "BackdropTemplate")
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
  tinsert(UISpecialFrames, "TLNUpdateNotice") -- Esc closes it

  local function Text(size, colour, above, gap)
    local t = W.Label(f, size, colour)
    t:SetPoint("TOPLEFT", above, "BOTTOMLEFT", 0, -gap)
    t:SetWidth(WIDTH - 2 * MARGIN)
    t:SetSpacing(4)
    return t
  end

  local title = W.Label(f, 18, W.TECH)
  title:SetPoint("TOPLEFT", MARGIN, -20)
  title:SetText("Time to update The Lord Nelson")
  f.what = Text(13, W.WHITE, title, 12)
  f.why = Text(12, W.WHITE, f.what, 6)

  local heading = Text(14, W.TECH, f.why, 16)
  heading:SetText("How to update")
  local steps = Text(12, W.WHITE, heading, 8)
  steps:SetText("1.  Open the CurseForge app and find The Lord Nelson in your addons.\n"
    .. "2.  Press Update.\n3.  Close the game and start it again. A /reload isn't enough.")
  local tip = Text(12, W.MUTED, steps, 8)
  tip:SetText("Look in the app's settings for automatic updates, so you don't have to remember.")

  local where = Text(12, W.WHITE, tip, 14)
  where:SetText("Or download it here. Click the link, then press Ctrl+C to copy it:")
  f.link = W.Input(f, WIDTH - 2 * MARGIN, nil, 100)
  f.link:SetPoint("TOPLEFT", where, "BOTTOMLEFT", 0, -6)
  f.link:SetText(TLN.DOWNLOAD)
  f.link:SetCursorPosition(0)
  -- Selected whenever it's clicked, and it can't be changed by typing.
  f.link:HookScript("OnEditFocusGained", function(self) self:HighlightText() end)
  f.link:HookScript("OnMouseUp", function(self) self:HighlightText() end)
  f.link:HookScript("OnTextChanged", function(self, user)
    if user then self:SetText(TLN.DOWNLOAD) self:HighlightText() end
  end)
  f.link:SetScript("OnEscapePressed", function() f:Hide() end)

  local later = W.Button(f, "Later", 80, function() f:Hide() end, true)
  later:SetPoint("BOTTOMLEFT", MARGIN, 20)

  -- However it's closed, that's it until tomorrow. Still shown: only the interface around it was hidden (Alt+Z).
  f:SetScript("OnHide", function(self)
    if self:IsShown() or self.replaced then return end
    self.link:ClearFocus()
    TLN.Updates.Later()
  end)
  return f
end

-- asked: opened by the player, so the link can be selected ready to copy. When it opens by itself it must
-- leave the keyboard alone, as they may be running somewhere.
function ns.ShowUpdateNotice(asked)
  if not TLN.Active() then return end
  -- Built in the current theme; a theme change since last time builds it again.
  if frame and frame.look ~= W.look then
    frame.replaced = true
    frame:Hide()
    frame = nil
  end
  frame = frame or Build()
  local what, why = TLN.Updates.Explain()
  frame.what:SetText(what)
  frame.why:SetText(why)
  frame:Show()
  if asked then
    frame:Raise()
    frame.link:SetFocus()
  end
end
