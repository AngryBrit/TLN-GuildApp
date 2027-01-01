-- The Lord Nelson – guild addon
-- Quick report: the small window behind "Add details..." on a player's right-click menu. The menu and
-- the reports themselves are in Modules/Blacklist.lua.

local ADDON, ns = ...
local TLN = ns.TLN
local W = ns.W

local WIDTH, HEIGHT, MARGIN = 440, 312, 22

local frame

local function Build()
  local BL = TLN.Blacklist
  local f = CreateFrame("Frame", "TLNReport", UIParent, "BackdropTemplate")
  f.look = W.look
  f:SetSize(WIDTH, HEIGHT)
  f:SetPoint("CENTER", 0, 80)
  f:SetFrameStrata("DIALOG")
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  W.PaintWindow(f)
  f:Hide()
  if not tContains(UISpecialFrames, "TLNReport") then tinsert(UISpecialFrames, "TLNReport") end -- Esc closes it

  f.title = W.Label(f, 16, W.TECH)
  f.title:SetPoint("TOPLEFT", MARGIN, -20)
  f.title:SetWidth(WIDTH - 2 * MARGIN)
  f.title:SetWordWrap(false)
  f.about = W.Cell(f, 12, W.MUTED, WIDTH - 2 * MARGIN)
  f.about:SetPoint("TOPLEFT", MARGIN, -44)

  f.reasons = {}
  for i, o in ipairs(BL.OFFENCES) do
    local t = W.Toggle(f, o.label)
    t:SetPoint("TOPLEFT", MARGIN + (i - 1) % 2 * 200, -72 - math.floor((i - 1) / 2) * 26)
    f.reasons[o.key] = t
  end

  W.FieldLabel(f, "What happened", MARGIN, -182)
  f.note = W.Input(f, WIDTH - 2 * MARGIN, "Optional: stick to the facts", 200)
  f.note:SetPoint("TOPLEFT", MARGIN, -198)

  f.error = W.Label(f, 12)
  f.error:SetPoint("TOPLEFT", MARGIN, -228)
  f.error:SetWidth(WIDTH - 2 * MARGIN)

  local function Save()
    local reasons = {}
    for key, t in pairs(f.reasons) do if t:GetChecked() then reasons[key] = true end end
    local e, err = BL.QuickReport(f.who, reasons, f.note:GetText())
    if e then f:Hide() else f.error:SetText(err) end
  end
  local save = W.Button(f, "Save report", 120, Save, true)
  save:SetPoint("BOTTOMLEFT", MARGIN, 18)
  local cancel = W.Button(f, "Cancel", 80, function() f:Hide() end)
  cancel:SetPoint("LEFT", save, "RIGHT", 8, 0)
  return f
end

-- who = { name, class, guild }
function ns.ShowReport(who)
  if not TLN.Active() then return end
  -- Built in the current theme; a theme change since last time builds it again.
  if frame and frame.look ~= W.look then frame:Hide() frame = nil end
  frame = frame or Build()
  frame.who = who
  frame.title:SetText("Report " .. who.name)
  local about = {}
  if (who.class or "") ~= "" then about[#about + 1] = who.class end
  if (who.guild or "") ~= "" then about[#about + 1] = "<" .. who.guild .. ">" end
  about[#about + 1] = TLN.Safe(GetZoneText)
  frame.about:SetText(table.concat(about, "  ·  "))
  for _, t in pairs(frame.reasons) do t:SetChecked(false) end
  frame.note:SetText("")
  frame.error:SetText("")
  frame:Show()
end
