-- The Lord Nelson – guild addon
-- Widgets: small, brand-styled building blocks used by every tab.

local ADDON, ns = ...
local TLN = ns.TLN

local W = {}
ns.W = W

W.DARK  = { 29/255, 37/255, 44/255 }   -- #1D252C dark blue
W.DARK2 = { 40/255, 50/255, 59/255 }   -- tint of the dark blue for inputs and rows
W.TECH  = { 50/255, 160/255, 177/255 } -- #32A0B1 tech blue
W.WHITE = { 1, 1, 1 }
W.MUTED = { 0.72, 0.77, 0.81 }
W.FONT  = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

local DARK, DARK2, TECH, WHITE = W.DARK, W.DARK2, W.TECH, W.WHITE

function W.Paint(f, bg, alpha, border, borderAlpha)
  if not f.SetBackdrop then Mixin(f, BackdropTemplateMixin) end
  f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
  f:SetBackdropColor(bg[1], bg[2], bg[3], alpha or 1)
  if border then
    f:SetBackdropBorderColor(border[1], border[2], border[3], borderAlpha or 1)
  else
    f:SetBackdropBorderColor(0, 0, 0, 0)
  end
end

function W.Label(parent, size, colour, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  fs:SetFont(W.FONT, size or 12, "")
  local c = colour or WHITE
  fs:SetTextColor(c[1], c[2], c[3])
  fs:SetJustifyH(justify or "LEFT")
  return fs
end

-- Single-line label with a fixed width that truncates.
function W.Cell(parent, size, colour, width)
  local fs = W.Label(parent, size, colour)
  fs:SetWidth(width)
  fs:SetWordWrap(false)
  return fs
end

function W.Button(parent, text, width, onClick, primary)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetSize(width or 100, 24)
  b.label = W.Label(b, 12, primary and DARK or WHITE, "CENTER")
  b.label:SetPoint("CENTER")
  b.label:SetText(text)
  local function Draw(hover)
    if primary then
      W.Paint(b, TECH, 1, hover and WHITE or TECH, 1)
    else
      W.Paint(b, hover and DARK2 or DARK, 1, hover and WHITE or TECH, 1)
    end
  end
  Draw(false)
  b:SetScript("OnEnter", function() Draw(true) end)
  b:SetScript("OnLeave", function() Draw(false) end)
  b:SetScript("OnClick", onClick)
  function b:SetLabel(t) self.label:SetText(t) end
  return b
end

-- A button that steps through a list of values. labels[value] gives the text.
function W.Cycle(parent, values, labels, width, prefix, onChange)
  local b
  b = W.Button(parent, "", width, function()
    local i = 1
    for n, v in ipairs(values) do if v == b.value then i = n end end
    b:SetValue(values[i % #values + 1])
    if onChange then onChange(b.value) end
  end)
  function b:SetValue(v)
    self.value = v
    self:SetLabel((prefix or "") .. (labels[v] or tostring(v)))
  end
  b:SetValue(values[1])
  return b
end

function W.Input(parent, width, placeholder, maxLetters)
  local e = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
  e:SetSize(width, 24)
  W.Paint(e, DARK2, 1, TECH, 0.45)
  e:SetFont(W.FONT, 12, "")
  e:SetTextColor(1, 1, 1)
  e:SetTextInsets(7, 7, 0, 0)
  e:SetAutoFocus(false)
  e:SetMaxLetters(maxLetters or 60)
  local ph = W.Label(e, 12, { 0.5, 0.56, 0.6 })
  ph:SetPoint("LEFT", 7, 0)
  ph:SetText(placeholder or "")
  e:SetScript("OnEscapePressed", e.ClearFocus)
  e:SetScript("OnEnterPressed", e.ClearFocus)
  e:SetScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(TECH[1], TECH[2], TECH[3], 1) end)
  e:SetScript("OnEditFocusLost", function(self) self:SetBackdropBorderColor(TECH[1], TECH[2], TECH[3], 0.45) end)
  e:SetScript("OnTextChanged", function(self, user)
    ph:SetShown(self:GetText() == "")
    if user and self.onChange then self.onChange(self) end
  end)
  return e
end

-- Multi-line text box with its own scrolling. Returns the edit box.
function W.MultiInput(parent, width, height, placeholder, maxLetters)
  local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  box:SetSize(width, height)
  W.Paint(box, DARK2, 1, TECH, 0.45)
  local sf = CreateFrame("ScrollFrame", nil, box)
  sf:SetPoint("TOPLEFT", 7, -6)
  sf:SetPoint("BOTTOMRIGHT", -7, 6)
  local e = CreateFrame("EditBox", nil, sf)
  e:SetMultiLine(true)
  e:SetWidth(width - 14)
  e:SetFont(W.FONT, 12, "")
  e:SetTextColor(1, 1, 1)
  e:SetAutoFocus(false)
  e:SetMaxLetters(maxLetters or 1000)
  sf:SetScrollChild(e)
  local ph = W.Label(box, 12, { 0.5, 0.56, 0.6 })
  ph:SetPoint("TOPLEFT", 7, -7)
  ph:SetText(placeholder or "")
  e:SetScript("OnEscapePressed", e.ClearFocus)
  e:SetScript("OnTextChanged", function(self) ph:SetShown(self:GetText() == "") end)
  e:SetScript("OnEditFocusGained", function() box:SetBackdropBorderColor(TECH[1], TECH[2], TECH[3], 1) end)
  e:SetScript("OnEditFocusLost", function() box:SetBackdropBorderColor(TECH[1], TECH[2], TECH[3], 0.45) end)
  e:SetScript("OnCursorChanged", function(_, _, y, _, h)
    local top, view = -y, sf:GetHeight()
    local scroll = sf:GetVerticalScroll()
    if top < scroll then sf:SetVerticalScroll(top)
    elseif top + h > scroll + view then sf:SetVerticalScroll(top + h - view) end
  end)
  box:EnableMouse(true)
  box:SetScript("OnMouseDown", function() e:SetFocus() end)
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function(self, delta)
    local range = math.max(0, e:GetHeight() - self:GetHeight())
    self:SetVerticalScroll(math.max(0, math.min(range, self:GetVerticalScroll() - delta * 28)))
  end)
  e.box = box
  return e
end

function W.Toggle(parent, text, onChange)
  local t = CreateFrame("Button", nil, parent, "BackdropTemplate")
  t:SetSize(16, 16)
  W.Paint(t, DARK2, 1, TECH, 1)
  local fill = t:CreateTexture(nil, "ARTWORK")
  fill:SetPoint("TOPLEFT", 3, -3)
  fill:SetPoint("BOTTOMRIGHT", -3, 3)
  fill:SetColorTexture(TECH[1], TECH[2], TECH[3], 1)
  local fs = W.Label(parent, 12)
  fs:SetPoint("LEFT", t, "RIGHT", 7, 0)
  fs:SetText(text)
  t.text = fs
  function t:SetChecked(v) self.checked = v and true or false fill:SetShown(self.checked) end
  function t:GetChecked() return self.checked end
  t:SetScript("OnClick", function(self)
    self:SetChecked(not self.checked)
    if onChange then onChange(self.checked) end
  end)
  t:SetChecked(false)
  return t
end

function W.Line(parent, y, alpha)
  local tex = parent:CreateTexture(nil, "ARTWORK")
  tex:SetColorTexture(TECH[1], TECH[2], TECH[3], alpha or 0.45)
  tex:SetHeight(1)
  tex:SetPoint("TOPLEFT", 0, y)
  tex:SetPoint("TOPRIGHT", 0, y)
  return tex
end

function W.FieldLabel(parent, text, x, y)
  local l = W.Label(parent, 11, TECH)
  l:SetPoint("TOPLEFT", x, y)
  l:SetText(text)
  return l
end

function W.View(parent)
  local v = CreateFrame("Frame", nil, parent)
  v:SetAllPoints()
  v:Hide()
  return v
end

-- Shows one view of a set and hides the rest.
function W.ShowOnly(views, name)
  for key, v in pairs(views) do v:SetShown(key == name) end
end

-- Scrolling block of text. Returns an object with :SetText(text).
function W.ScrollText(parent, width)
  local sf = CreateFrame("ScrollFrame", nil, parent)
  local child = CreateFrame("Frame", nil, sf)
  child:SetSize(width, 10)
  sf:SetScrollChild(child)
  local fs = W.Label(child, 12)
  fs:SetPoint("TOPLEFT")
  fs:SetWidth(width)
  fs:SetJustifyV("TOP")
  fs:SetSpacing(3)
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function(self, delta)
    local range = math.max(0, child:GetHeight() - self:GetHeight())
    self:SetVerticalScroll(math.max(0, math.min(range, self:GetVerticalScroll() - delta * 36)))
  end)
  function sf:SetText(t)
    fs:SetText(t)
    child:SetHeight(fs:GetStringHeight() + 8)
    self:SetVerticalScroll(0)
  end
  return sf
end

---------------------------------------------------------------------------
-- Paged list: column headings, clickable rows, mouse-wheel paging, footer.
--   opts = { top = y, rows = n, columns = { {title, x, width, muted}, … }, onClick = fn(item),
--            onEnter = fn(row, item), onLeave = fn(row, item) }
--   list:SetItems(items, fill)   fill(cells, item) sets each cell's text
---------------------------------------------------------------------------

function W.PagedList(parent, opts)
  local ROW_H = opts.rowHeight or 24
  local list = CreateFrame("Frame", nil, parent)
  list:SetPoint("TOPLEFT", 0, opts.top or 0)
  if opts.height then
    list:SetPoint("TOPRIGHT", 0, opts.top or 0)
    list:SetHeight(opts.height)
  else
    list:SetPoint("BOTTOMRIGHT", 0, 0)
  end
  list.offset, list.items = 0, {}

  for _, c in ipairs(opts.columns) do
    local h = W.Label(list, 11, TECH)
    h:SetPoint("TOPLEFT", c[2], 0)
    h:SetText(c[1])
  end
  W.Line(list, -14)

  list.rows = {}
  for i = 1, opts.rows do
    local r = CreateFrame("Button", nil, list, "BackdropTemplate")
    r:SetHeight(ROW_H)
    r:SetPoint("TOPLEFT", 0, -20 - (i - 1) * (ROW_H + 2))
    r:SetPoint("RIGHT", list, "RIGHT", 0, 0)
    W.Paint(r, DARK2, i % 2 == 0 and 0.55 or 0.3)
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(TECH[1], TECH[2], TECH[3], 0.22)
    r.cells = {}
    for n, c in ipairs(opts.columns) do
      local cell = W.Cell(r, 12, c[4] and W.MUTED or WHITE, c[3])
      cell:SetPoint("LEFT", c[2], 0)
      r.cells[n] = cell
    end
    r:SetScript("OnClick", function(self)
      if self.item and opts.onClick then opts.onClick(self.item) end
    end)
    if opts.onEnter then
      r:SetScript("OnEnter", function(self) if self.item then opts.onEnter(self, self.item) end end)
      r:SetScript("OnLeave", function(self) if opts.onLeave then opts.onLeave(self, self.item) end end)
    end
    list.rows[i] = r
  end

  list.footer = W.Label(list, 11, W.MUTED)
  list.footer:SetPoint("BOTTOMLEFT", 0, 2)
  list.empty = W.Label(list, 13, W.MUTED, "CENTER")
  list.empty:SetPoint("TOP", 0, opts.emptyY or -110)
  list.empty:SetWidth(480)

  local function Draw()
    local items = list.items
    list.offset = math.max(0, math.min(list.offset, #items - opts.rows))
    for i, r in ipairs(list.rows) do
      local item = items[list.offset + i]
      r.item = item
      if item then
        for _, cell in ipairs(r.cells) do cell:SetTextColor(1, 1, 1) end
        for n, c in ipairs(opts.columns) do
          if c[4] then r.cells[n]:SetTextColor(W.MUTED[1], W.MUTED[2], W.MUTED[3]) end
        end
        list.fill(r.cells, item)
        r:Show()
      else
        r:Hide()
      end
    end
    list.empty:SetShown(#items == 0)
  end

  function list:SetItems(items, fill)
    self.items, self.fill = items, fill
    Draw()
  end

  -- " · showing 1-12 of 30, scroll for more" when the list is longer than the page
  function list:PageText()
    if #self.items <= opts.rows then return "" end
    return string.format("  ·  showing %d-%d of %d, scroll for more",
      self.offset + 1, math.min(self.offset + opts.rows, #self.items), #self.items)
  end

  list:EnableMouseWheel(true)
  list:SetScript("OnMouseWheel", function(self, delta)
    self.offset = self.offset - delta * 3
    Draw()
    if opts.onScroll then opts.onScroll() end
  end)
  return list
end

---------------------------------------------------------------------------
-- Stepper: "<  value  >" buttons. Returns the value label; onStep(-1 or 1).
---------------------------------------------------------------------------

function W.Stepper(parent, x, y, width, onStep)
  local prev = W.Button(parent, "<", 24, function() onStep(-1) end)
  prev:SetPoint("TOPLEFT", x, y)
  local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  box:SetSize(width, 24)
  box:SetPoint("LEFT", prev, "RIGHT", 4, 0)
  W.Paint(box, DARK2, 1, TECH, 0.45)
  local label = W.Label(box, 12, WHITE, "CENTER")
  label:SetPoint("CENTER")
  local nextBtn = W.Button(parent, ">", 24, function() onStep(1) end)
  nextBtn:SetPoint("LEFT", box, "RIGHT", 4, 0)
  return label
end

---------------------------------------------------------------------------
-- Item links: tooltips, and shift-clicking an item into one of our boxes
---------------------------------------------------------------------------

function W.ItemTooltip(owner, link)
  if type(link) ~= "string" or not link:find("|Hitem:", 1, true) then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  pcall(GameTooltip.SetHyperlink, GameTooltip, link)
  GameTooltip:Show()
end

function W.HideTooltip() GameTooltip:Hide() end

local linkBoxes = {}

-- While this edit box has focus, shift-clicking an item (bags, chat, loot window) puts its link in it.
function W.AcceptLinks(box)
  linkBoxes[box] = true
end

local function OnInsertLink(link)
  if type(link) ~= "string" or not link:find("|Hitem:", 1, true) then return end
  for box in pairs(linkBoxes) do
    if box:IsVisible() and box:HasFocus() then
      box:SetText(link)
      if box.onChange then box.onChange(box) end
      return
    end
  end
end

if ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", OnInsertLink) end
if ChatFrameUtil and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", OnInsertLink) end

---------------------------------------------------------------------------
-- Yes/no confirmation
---------------------------------------------------------------------------

StaticPopupDialogs["TLN_CONFIRM"] = {
  text = "%s",
  button1 = YES,
  button2 = NO,
  OnAccept = function(_, data) if data then data() end end,
  timeout = 0,
  whileDead = true,
  hideOnEscape = true,
  preferredIndex = 3,
}

function W.Confirm(text, onAccept)
  StaticPopup_Show("TLN_CONFIRM", text, nil, onAccept)
end

-- Opens a whisper to someone in the chat box.
function W.Whisper(name)
  local tell = ChatFrame_SendTell or (ChatFrameUtil and ChatFrameUtil.SendTell)
  if tell then pcall(tell, name) end
end

function W.Invite(name)
  TLN.Invite(name)
end
