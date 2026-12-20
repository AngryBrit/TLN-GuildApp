-- The Lord Nelson – guild addon
-- Widgets: small, themed building blocks used by every tab.

local ADDON, ns = ...
local TLN = ns.TLN

local W = {}
ns.W = W

-- The colour tables below are filled in from the theme when the addon loads, before the window is
-- built. Code keeps references to them, so they're changed in place, never replaced.
W.DARK  = { 29/255, 37/255, 44/255 }   -- #1D252C dark blue: backgrounds
W.DARK2 = { 40/255, 50/255, 59/255 }   -- tint of the dark blue for inputs and rows
W.TECH  = { 50/255, 160/255, 177/255 } -- #32A0B1 tech blue: headings and accents
W.EDGE  = { 50/255, 160/255, 177/255 } -- borders and dividers
W.WHITE = { 1, 1, 1 }
W.MUTED = { 0.72, 0.77, 0.81 }
local BASE_FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
W.FONT  = BASE_FONT
W.FONT_FLAGS = ""

local DARK, DARK2, TECH, EDGE, WHITE = W.DARK, W.DARK2, W.TECH, W.EDGE, W.WHITE

---------------------------------------------------------------------------
-- Themes
---------------------------------------------------------------------------

-- The choices offered. "ellesmere" joins them only once EllesmereUI hands over its skinning (below).
W.THEMES = { "game", "nelson" } -- the default first
W.THEME_LABEL = { nelson = "The Lord Nelson", game = "Blizzard UI", ellesmere = "EllesmereUI" }

local PALETTES = {
  -- The guild's own look: dark blue and tech blue, flat.
  nelson = { dark = { 29/255, 37/255, 44/255 }, dark2 = { 40/255, 50/255, 59/255 }, accent = { 50/255, 160/255, 177/255 },
    edge = { 50/255, 160/255, 177/255 }, muted = { 0.72, 0.77, 0.81 }, hex = "32a0b1" },
  -- Matches the game's own windows: its dialog frame, red buttons, tick boxes and gold headings.
  game = { dark = { 0.05, 0.05, 0.05 }, dark2 = { 0.14, 0.14, 0.14 }, accent = { 1, 0.82, 0 },
    edge = { 0.8, 0.8, 0.8 }, muted = { 0.7, 0.7, 0.7 }, hex = "ffd100" },
}

W.theme = "nelson"
W.look = 0 -- counts colour changes, so the shared list and copy box know to build again

-- EllesmereUI's skinning functions, once it hands them over. EllesmereUI is a separate addon some
-- players use to restyle their whole game. It offers other addons its look through a published
-- skinning API: we pass it our frames and it paints them, following the player's own accent colour
-- and font. Nothing of EllesmereUI's is copied here, and without it this stays nil.
local skin

local function Fill(t, c) t[1], t[2], t[3] = c[1], c[2], c[3] end

local function Hex(c)
  return string.format("%02x%02x%02x", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5),
    math.floor(c[3] * 255 + 0.5))
end

-- EllesmereUI's colours as one of our palettes: its panel grey, its border grey and the player's accent.
local function EllesmerePalette()
  local ok, r, g, b = pcall(skin.GetAccentColor)
  if not (ok and type(r) == "number") then r, g, b = 0.047, 0.824, 0.616 end
  local ok2, pr, pg, pb = pcall(skin.GetPanelColor)
  if not (ok2 and type(pr) == "number") then pr, pg, pb = 0.08, 0.08, 0.08 end
  local accent = { r, g, b }
  return { dark = { pr, pg, pb }, dark2 = { pr + 0.06, pg + 0.06, pb + 0.06 }, accent = accent,
    edge = { 0.25, 0.25, 0.25 }, muted = { 0.7, 0.7, 0.7 }, hex = Hex(accent) }
end

-- true if the theme can be used now. EllesmereUI's needs EllesmereUI running, with its skinning on
-- for this addon.
function W.HasTheme(key)
  if key == "ellesmere" then return skin ~= nil end
  return PALETTES[key] ~= nil
end

-- Sets the colours for a theme. Takes effect for anything built afterwards: use W.SwitchTheme to
-- change an open window. A theme that can't be used falls back to the default, the game's own look.
function W.ApplyTheme(key)
  if not W.HasTheme(key) then key = TLN.DEFAULTS.theme end
  local p = key == "ellesmere" and EllesmerePalette() or PALETTES[key]
  W.theme = key
  W.look = W.look + 1
  Fill(DARK, p.dark)
  Fill(DARK2, p.dark2)
  Fill(TECH, p.accent)
  Fill(EDGE, p.edge)
  Fill(W.MUTED, p.muted)
  W.FONT, W.FONT_FLAGS = BASE_FONT, ""
  if key == "ellesmere" then
    local ok, path, flags = pcall(skin.GetFont)
    if ok and type(path) == "string" and path ~= "" then
      W.FONT, W.FONT_FLAGS = path, type(flags) == "string" and flags or ""
    end
  end
  TLN.TECH = "|cff" .. p.hex
  TLN.MUTED = string.format("|cff%02x%02x%02x", math.floor(p.muted[1] * 255 + 0.5), math.floor(p.muted[2] * 255 + 0.5),
    math.floor(p.muted[3] * 255 + 0.5))
  TLN.TAG = TLN.TECH .. "The Lord Nelson:|r "
end

local function RebuildSoon()
  C_Timer.After(0, function()
    if ns.UI and ns.UI.Rebuild then ns.UI.Rebuild() end
  end)
end

-- Changes theme straight away: saves the choice, sets the colours and rebuilds the window.
-- Waits a moment first, so the button that asked isn't rebuilt while it's still being clicked.
function W.SwitchTheme(key)
  if not W.HasTheme(key) then key = TLN.DEFAULTS.theme end
  TLN_DB.settings.theme = key
  if key == W.theme then return end
  W.ApplyTheme(key)
  RebuildSoon()
end

TLN.AddCommand({ "theme" }, "theme [guild|blizzard|ellesmere]", "change the window's look", function(arg)
  arg = strlower(arg or "")
  local key = (arg == "game" or arg == "default" or arg == "blizzard") and "game"
    or (arg == "guild" or arg == "nelson") and "nelson"
    or (arg == "ellesmere" or arg == "ellesmereui" or arg == "eui") and "ellesmere"
    or (arg == "" and (W.theme == "nelson" and "game" or "nelson"))
  if not key then
    TLN.Print("Usage: /tln theme guild, /tln theme blizzard or /tln theme ellesmere. On its own, it swaps "
      .. "between the guild's look and the game's.")
    return
  end
  if not W.HasTheme(key) then
    TLN.Print("The EllesmereUI theme needs EllesmereUI running, with its skinning turned on for The Lord "
      .. "Nelson. You'll find that in EllesmereUI's options under Blizzard Skins+, Window Skins, "
      .. "Third-Party Addons.")
    return
  end
  W.SwitchTheme(key)
  TLN.Print("Theme: " .. W.THEME_LABEL[W.theme] .. ".")
end)

-- true when using the game's own look
function W.GameLook() return W.theme == "game" end

-- EllesmereUI's skinning functions while its theme is in use, otherwise nil.
function W.Skin() return W.theme == "ellesmere" and skin or nil end

-- Runs one of EllesmereUI's skinning functions on a frame. Its own errors are kept from breaking ours.
local function Skin(fn, ...)
  local S = W.Skin()
  if S and S[fn] then pcall(S[fn], ...) end
end
W.SkinFrame = Skin

TLN.On("ADDON_LOADED", function(name)
  if name == ADDON and TLN_DB and TLN_DB.settings then W.ApplyTheme(TLN_DB.settings.theme) end
end)

-- EllesmereUI calls this once, when the player logs in, if its skinning is on for this addon. It
-- loads first (OptionalDeps in the TOC). Changing its accent colour or font rebuilds our window to
-- match, a second later, so dragging a colour picker about rebuilds it once, not dozens of times.
if type(EllesmereUI) == "table" and type(EllesmereUI.RegisterSkin) == "function" then
  pcall(EllesmereUI.RegisterSkin, ADDON, function(S)
    skin = S
    tinsert(W.THEMES, "ellesmere")
    if TLN_DB and TLN_DB.settings and TLN_DB.settings.theme == "ellesmere" then
      W.ApplyTheme("ellesmere")
      RebuildSoon()
    end
    local pending
    if S.OnLooksChanged then
      S.OnLooksChanged(function()
        if W.theme ~= "ellesmere" or pending then return end
        pending = true
        C_Timer.After(1, function()
          pending = nil
          if W.theme ~= "ellesmere" then return end
          W.ApplyTheme("ellesmere")
          if ns.UI and ns.UI.Rebuild then ns.UI.Rebuild() end
        end)
      end)
    end
  end)
end

local FLAT = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 }
local GAME_EDGE = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
  edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } }
local GAME_WINDOW = { bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
  edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32, edgeSize = 32,
  insets = { left = 11, right = 11, top = 11, bottom = 11 } }

-- The main window's background and border. In EllesmereUI's theme, EllesmereUI draws them, and keeps
-- every texture on the frame itself faded out: anything we draw goes on a child frame (W.Chrome).
function W.PaintWindow(f)
  if W.Skin() then return Skin("Shell", f, { noTopBar = true }) end
  if not W.GameLook() then return W.Paint(f, DARK, 0.97, TECH, 1) end
  if not f.SetBackdrop then Mixin(f, BackdropTemplateMixin) end
  f:SetBackdrop(GAME_WINDOW)
  f:SetBackdropColor(1, 1, 1, 1)
  f:SetBackdropBorderColor(1, 1, 1, 1)
end

-- A frame over the whole of f, for lines and other textures that belong to f's look. Needed in
-- EllesmereUI's theme, which fades out textures drawn on a window it skins; harmless in the others.
function W.Chrome(f)
  local c = CreateFrame("Frame", nil, f)
  c:SetAllPoints()
  return c
end

function W.Paint(f, bg, alpha, border, borderAlpha)
  if not f.SetBackdrop then Mixin(f, BackdropTemplateMixin) end
  f:SetBackdrop(border and W.GameLook() and GAME_EDGE or FLAT)
  f:SetBackdropColor(bg[1], bg[2], bg[3], alpha or 1)
  if border then
    f:SetBackdropBorderColor(border[1], border[2], border[3], borderAlpha or 1)
  else
    f:SetBackdropBorderColor(0, 0, 0, 0)
  end
end

function W.Label(parent, size, colour, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  fs:SetFont(W.FONT, size or 12, W.FONT_FLAGS)
  local c = colour or WHITE
  fs:SetTextColor(c[1], c[2], c[3])
  fs:SetJustifyH(justify or "LEFT")
  return fs
end

-- A game icon to put in text, with its own border trimmed off.
function W.Inline(path, size)
  size = size or 14
  return "|T" .. path .. ":" .. size .. ":" .. size .. ":0:0:64:64:5:59:5:59|t"
end

-- Single-line label with a fixed width that truncates.
function W.Cell(parent, size, colour, width)
  local fs = W.Label(parent, size, colour)
  fs:SetWidth(width)
  fs:SetWordWrap(false)
  return fs
end

-- Our own buttons look faded while they can't be pressed, as the game's do.
local function FadeWhenDisabled(b)
  b:HookScript("OnDisable", function(self) self:SetAlpha(0.45) end)
  b:HookScript("OnEnable", function(self) self:SetAlpha(1) end)
end

function W.Button(parent, text, width, onClick, primary)
  if W.GameLook() then
    -- The game's red button. Primary buttons look the same, as they do in the game's own windows.
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 100, 24)
    b:SetText(text)
    b.label = b:GetFontString()
    b:SetScript("OnClick", onClick)
    function b:SetLabel(t) self:SetText(t) end
    return b
  end
  if W.Skin() then
    -- EllesmereUI's flat button, with its own hover. A primary button's label takes the accent colour.
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or 100, 24)
    b.label = W.Label(b, 12, primary and TECH or WHITE, "CENTER")
    b.label:SetPoint("CENTER")
    b.label:SetText(text)
    b:SetScript("OnClick", onClick)
    function b:SetLabel(t) self.label:SetText(t) end
    Skin("Button", b)
    FadeWhenDisabled(b)
    return b
  end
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
  b:SetScript("OnEnter", function() Draw(b:IsEnabled()) end)
  b:SetScript("OnLeave", function() Draw(false) end)
  b:SetScript("OnClick", onClick)
  function b:SetLabel(t) self.label:SetText(t) end
  FadeWhenDisabled(b)
  return b
end

---------------------------------------------------------------------------
-- Dropdown: a field showing the current choice; clicking it opens a list to pick from. Every choice
-- in the window uses one. labels[value] gives the text, after an optional prefix ("As: ").
-- onChange runs only when the choice changes.
---------------------------------------------------------------------------

local ARROW = "Interface\\AddOns\\" .. ADDON .. "\\Media\\arrow" -- white, tinted to the theme
local LIST_ROWS, LIST_ROW_H = 10, 20
local menu -- the open list: one, shared by every dropdown

-- A small frame over everything else, opened from a field (m.owner): a dropdown's list, or the
-- calendar. A click anywhere else closes it, as does Esc or the field going away.
local function Popup()
  local m = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
  m.look = W.look
  m:SetFrameStrata("FULLSCREEN_DIALOG")
  m:SetClampedToScreen(true)
  m:EnableMouse(true)
  m:Hide()
  if W.Skin() then Skin("Panel", m) else W.Paint(m, DARK, 0.98, EDGE, 1) end

  -- A see-through cover over the rest of the screen, under the popup: a click anywhere else closes it.
  local cover = CreateFrame("Button", nil, m)
  cover:SetFrameStrata("FULLSCREEN")
  cover:SetAllPoints(UIParent)
  cover:RegisterForClicks("AnyUp")
  cover:SetScript("OnClick", function() m:Hide() end)

  -- Esc closes just the popup, not the window under it. The game doesn't let addons hold the
  -- keyboard like this in combat, so there Esc closes both, as it would anyway.
  m:SetScript("OnKeyDown", function(self, key)
    if InCombatLockdown() then return end
    self:SetPropagateKeyboardInput(key ~= "ESCAPE")
    if key == "ESCAPE" then self:Hide() end
  end)
  -- Close if the field that opened it goes away (its tab or the window closes).
  m:SetScript("OnUpdate", function(self)
    if not (self.owner and self.owner:IsVisible()) then self:Hide() end
  end)
  m:SetScript("OnHide", function(self) self.owner = nil end)
  return m
end

-- Shows a popup under the field that opened it, at the field's scale.
local function ShowPopup(m, owner, width, height)
  m.owner = owner
  m:SetScale(owner:GetEffectiveScale() / UIParent:GetEffectiveScale())
  m:SetSize(width, height)
  m:ClearAllPoints()
  m:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
  m:Show()
  if not InCombatLockdown() then
    m:EnableKeyboard(true)
    m:SetPropagateKeyboardInput(true)
  end
end

-- The field a dropdown or the calendar opens from: a box showing the choice, with an arrow.
local function Field(parent, width)
  local skinned = W.Skin() ~= nil
  local d = CreateFrame("Button", nil, parent, not skinned and "BackdropTemplate" or nil)
  d:SetSize(width or 160, 24)
  d.text = W.Label(d, 12)
  d.text:SetPoint("LEFT", 8, 0)
  d.text:SetPoint("RIGHT", -24, 0)
  d.text:SetWordWrap(false)
  if skinned then
    -- EllesmereUI's dropdown field: its fill, border, hover and arrow
    Skin("Dropdown", d)
  else
    local arrow = d:CreateTexture(nil, "ARTWORK")
    arrow:SetTexture(ARROW)
    arrow:SetSize(10, 10)
    arrow:SetPoint("RIGHT", -9, 0)
    arrow:SetVertexColor(TECH[1], TECH[2], TECH[3])
    local function Draw(hover)
      W.Paint(d, DARK2, 1, hover and TECH or EDGE, hover and 1 or 0.45)
    end
    Draw(false)
    d:SetScript("OnEnter", function() Draw(true) end)
    d:SetScript("OnLeave", function() Draw(false) end)
  end
  return d
end

local function BuildMenu()
  local m = Popup()

  m.rows = {}
  for i = 1, LIST_ROWS do
    local r = CreateFrame("Button", nil, m)
    r:SetHeight(LIST_ROW_H)
    r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * LIST_ROW_H)
    r:SetPoint("RIGHT", m, "RIGHT", -4, 0)
    r.chosen = r:CreateTexture(nil, "BACKGROUND")
    r.chosen:SetAllPoints()
    r.chosen:SetColorTexture(TECH[1], TECH[2], TECH[3], 0.15)
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(TECH[1], TECH[2], TECH[3], 0.3)
    r.text = W.Label(r, 12)
    r.text:SetPoint("LEFT", 6, 0)
    r.text:SetPoint("RIGHT", -6, 0)
    r.text:SetWordWrap(false)
    r:SetScript("OnClick", function(self)
      local owner, value = m.owner, self.value
      m:Hide()
      if owner then owner:Choose(value) end
    end)
    m.rows[i] = r
  end
  m.more = W.Label(m, 10, W.MUTED)
  m.more:SetPoint("BOTTOMLEFT", 10, 5)
  m.more:SetText("Scroll for more")

  function m:Draw()
    local d = self.owner
    self.offset = math.max(0, math.min(self.offset, #d.values - LIST_ROWS))
    for i, r in ipairs(self.rows) do
      local v = d.values[self.offset + i]
      r.value = v
      if v ~= nil then
        local on = v == d.value
        local c = on and TECH or WHITE
        r.text:SetText(d.labels[v] or tostring(v))
        r.text:SetTextColor(c[1], c[2], c[3])
        r.chosen:SetShown(on)
        r:Show()
      else
        r:Hide()
      end
    end
  end

  m:EnableMouseWheel(true)
  m:SetScript("OnMouseWheel", function(self, delta)
    self.offset = self.offset - delta * 2
    self:Draw()
  end)
  return m
end

local function OpenMenu(d)
  -- built in the current theme; a theme or colour change since last time builds it again
  if menu and menu.look ~= W.look then menu:Hide() menu = nil end
  menu = menu or BuildMenu()
  menu.owner = d
  local n = #d.values
  local rows = math.min(n, LIST_ROWS)
  menu.more:SetShown(n > LIST_ROWS)
  -- open with the current choice in view, in the middle where there's room
  local at = 1
  for i, v in ipairs(d.values) do if v == d.value then at = i end end
  menu.offset = at - math.floor(rows / 2) - 1
  menu:Draw()
  ShowPopup(menu, d, math.max(d:GetWidth(), 120), rows * LIST_ROW_H + 8 + (n > LIST_ROWS and 16 or 0)) -- room for "Scroll for more"
end

function W.Dropdown(parent, values, labels, width, prefix, onChange)
  local d = Field(parent, width)
  d.values, d.labels = values, labels
  -- While the list is open, the cover takes clicks, so clicking the field again closes it.
  d:SetScript("OnClick", function(self) OpenMenu(self) end)
  function d:SetValue(v)
    self.value = v
    self.text:SetText((prefix or "") .. (self.labels[v] or tostring(v)))
  end
  function d:Choose(v)
    if v == nil or v == self.value then return end
    self:SetValue(v)
    if onChange then onChange(v) end
  end
  d:SetValue(values[1])
  return d
end

---------------------------------------------------------------------------
-- Day picker: a field showing a date, in server time; clicking it opens a month calendar to pick a day
-- from. Its value is a time, and picking a day keeps the time of day. onChange(newTime) runs on a change.
---------------------------------------------------------------------------

-- The 42 days a month calendar shows: six weeks, Monday first, starting with the week of the 1st.
-- Each is { year, month, day }.
function W.MonthDays(year, month)
  local first = date("*t", time({ year = year, month = month, day = 1, hour = 12 }))
  local back = (first.wday + 5) % 7 -- days since Monday (wday 1 is Sunday)
  local days = {}
  for i = 1, 42 do
    local t = date("*t", time({ year = year, month = month, day = i - back, hour = 12 }))
    days[i] = { t.year, t.month, t.day }
  end
  return days
end

-- The clocks a day picker can show its days in: the player's own (the default), or the server's.
W.LOCAL_CLOCK = { date = function(fmt, t) return date(fmt, t) end, time = function(f) return time(f) end }
W.SERVER_CLOCK = { date = function(fmt, t) return TLN.ServerDate(fmt, t) end, time = function(f) return TLN.ServerTime(f) end }

-- The time at, moved to another day at the same time of day on the clock given (the player's own by
-- default), even across a clock change.
function W.OnDay(at, year, month, day, clock)
  clock = clock or W.LOCAL_CLOCK
  local t = clock.date("*t", at)
  t.year, t.month, t.day, t.isdst = year, month, day, nil
  return clock.time(t)
end

local CAL_W, CAL_H = 30, 22 -- one day's square
local cal -- the open calendar: one, shared by every day picker

local function BuildCalendar()
  local m = Popup()
  local prev = W.Button(m, "<", 24, function() m:Step(-1) end)
  prev:SetHeight(20)
  prev:SetPoint("TOPLEFT", 6, -6)
  local nextBtn = W.Button(m, ">", 24, function() m:Step(1) end)
  nextBtn:SetHeight(20)
  nextBtn:SetPoint("TOPRIGHT", -6, -6)
  m.title = W.Label(m, 12, WHITE, "CENTER")
  m.title:SetPoint("TOP", 0, -10)
  for i, name in ipairs({ "Mo", "Tu", "We", "Th", "Fr", "Sa", "Su" }) do
    local l = W.Label(m, 10, W.MUTED, "CENTER")
    l:SetWidth(CAL_W)
    l:SetPoint("TOPLEFT", 6 + (i - 1) * CAL_W, -32)
    l:SetText(name)
  end

  m.cells = {}
  for i = 1, 42 do
    local c = CreateFrame("Button", nil, m)
    c:SetSize(CAL_W, CAL_H)
    c:SetPoint("TOPLEFT", 6 + ((i - 1) % 7) * CAL_W, -46 - math.floor((i - 1) / 7) * CAL_H)
    c.chosen = c:CreateTexture(nil, "BACKGROUND")
    c.chosen:SetAllPoints()
    c.chosen:SetColorTexture(TECH[1], TECH[2], TECH[3], 0.35)
    local hl = c:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(TECH[1], TECH[2], TECH[3], 0.25)
    c.text = W.Label(c, 12, WHITE, "CENTER")
    c.text:SetPoint("CENTER")
    c:SetScript("OnClick", function(self)
      local owner, day = m.owner, self.day
      m:Hide()
      if owner and day then owner:Choose(W.OnDay(owner.value, day[1], day[2], day[3], owner.clock)) end
    end)
    m.cells[i] = c
  end

  -- Today in the accent colour, the chosen day filled, days from the months either side dimmed.
  function m:Draw()
    local clock = self.owner.clock
    local picked, today = clock.date("*t", self.owner.value), clock.date("*t", GetServerTime())
    self.title:SetText(date("%B %Y", time({ year = self.year, month = self.month, day = 1, hour = 12 })))
    for i, d in ipairs(W.MonthDays(self.year, self.month)) do
      local c = self.cells[i]
      c.day = d
      c.text:SetText(d[3])
      local inMonth = d[2] == self.month
      local isToday = d[1] == today.year and d[2] == today.month and d[3] == today.day
      local col = isToday and TECH or inMonth and WHITE or W.MUTED
      c.text:SetTextColor(col[1], col[2], col[3], (inMonth or isToday) and 1 or 0.5)
      c.chosen:SetShown(d[1] == picked.year and d[2] == picked.month and d[3] == picked.day)
    end
  end

  -- Another month: -1 for the one before, 1 for the next. The mouse wheel does it too.
  function m:Step(n)
    local t = date("*t", time({ year = self.year, month = self.month + n, day = 1, hour = 12 }))
    self.year, self.month = t.year, t.month
    self:Draw()
  end
  m:EnableMouseWheel(true)
  m:SetScript("OnMouseWheel", function(self, delta) self:Step(-delta) end)
  return m
end

local function OpenCalendar(d)
  -- built in the current theme; a theme or colour change since last time builds it again
  if cal and cal.look ~= W.look then cal:Hide() cal = nil end
  cal = cal or BuildCalendar()
  cal.owner = d
  local t = d.clock.date("*t", d.value)
  cal.year, cal.month = t.year, t.month -- opens on the chosen day's month
  cal:Draw()
  ShowPopup(cal, d, 12 + 7 * CAL_W, 52 + 6 * CAL_H)
end

-- format: how the field shows the day (default "Sat 13 Dec 2026"). clock: the clock its days are in,
-- W.SERVER_CLOCK (the default) or W.LOCAL_CLOCK.
function W.DayPicker(parent, width, onChange, format, clock)
  local d = Field(parent, width)
  d.clock = clock or W.SERVER_CLOCK
  -- While the calendar is open, its cover takes clicks, so clicking the field again closes it.
  d:SetScript("OnClick", function(self) OpenCalendar(self) end)
  function d:SetValue(at)
    self.value = at
    self.text:SetText(self.clock.date(format or "%a %d %b %Y", at))
  end
  function d:Choose(at)
    if at == self.value then return end
    self:SetValue(at)
    if onChange then onChange(at) end
  end
  d:SetValue(GetServerTime())
  return d
end

-- The border of a box we draw, lit while you type in it. EllesmereUI's boxes keep their own border.
local function FocusEdge(box, on)
  if not box.SetBackdropBorderColor then return end
  local c = on and TECH or EDGE
  box:SetBackdropBorderColor(c[1], c[2], c[3], on and 1 or 0.45)
end

function W.Input(parent, width, placeholder, maxLetters)
  local skinned = W.Skin() ~= nil
  local e = CreateFrame("EditBox", nil, parent, not skinned and "BackdropTemplate" or nil)
  e:SetSize(width, 24)
  if skinned then Skin("EditBox", e) else W.Paint(e, DARK2, 1, EDGE, 0.45) end
  e:SetFont(W.FONT, 12, W.FONT_FLAGS)
  e:SetTextColor(1, 1, 1)
  e:SetTextInsets(7, 7, 0, 0)
  e:SetAutoFocus(false)
  e:SetMaxLetters(maxLetters or 60)
  local ph = W.Label(e, 12, { 0.5, 0.56, 0.6 })
  -- Held inside the box, so a hint that's too long is cut short rather than spilling out.
  ph:SetPoint("LEFT", 7, 0)
  ph:SetPoint("RIGHT", -7, 0)
  ph:SetJustifyH("LEFT")
  ph:SetWordWrap(false)
  ph:SetText(placeholder or "")
  e.placeholder = ph
  e:SetScript("OnEscapePressed", e.ClearFocus)
  e:SetScript("OnEnterPressed", e.ClearFocus)
  e:SetScript("OnEditFocusGained", function(self) FocusEdge(self, true) end)
  e:SetScript("OnEditFocusLost", function(self) FocusEdge(self, false) end)
  e:SetScript("OnTextChanged", function(self, user)
    ph:SetShown(self:GetText() == "")
    if user and self.onChange then self.onChange(self) end
  end)
  return e
end

-- A search box: an input with a clear button at its right end while there's text to clear. Clearing
-- calls onChange, as typing does. The button is the game's own (the one in its search boxes).
function W.Search(parent, width, placeholder, maxLetters)
  local e = W.Input(parent, width, placeholder, maxLetters)
  e:SetTextInsets(7, 24, 0, 0)
  e.placeholder:SetPoint("RIGHT", -24, 0)
  local x = CreateFrame("Button", nil, e)
  x:SetSize(16, 16)
  x:SetPoint("RIGHT", -5, 0)
  x:SetFrameLevel(e:GetFrameLevel() + 2)
  local icon = x:CreateTexture(nil, "ARTWORK")
  icon:SetAllPoints()
  icon:SetTexture("Interface\\FriendsFrame\\ClearBroadcastIcon")
  icon:SetAlpha(0.6)
  x:SetScript("OnEnter", function(self)
    icon:SetAlpha(1)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Clear search")
    GameTooltip:Show()
  end)
  x:SetScript("OnLeave", function() icon:SetAlpha(0.6) GameTooltip:Hide() end)
  x:SetScript("OnClick", function()
    e:SetText("")
    e:ClearFocus()
    if e.onChange then e.onChange(e) end
  end)
  x:Hide()
  e:HookScript("OnTextChanged", function(self) x:SetShown(self:GetText() ~= "") end)
  e.clear = x
  return e
end

-- Multi-line text box with its own scrolling. Returns the edit box.
function W.MultiInput(parent, width, height, placeholder, maxLetters)
  local skinned = W.Skin() ~= nil
  local box = CreateFrame("Frame", nil, parent, not skinned and "BackdropTemplate" or nil)
  box:SetSize(width, height)
  if skinned then Skin("EditBox", box) else W.Paint(box, DARK2, 1, EDGE, 0.45) end
  local sf = CreateFrame("ScrollFrame", nil, box)
  sf:SetPoint("TOPLEFT", 7, -6)
  sf:SetPoint("BOTTOMRIGHT", -7, 6)
  local e = CreateFrame("EditBox", nil, sf)
  e:SetMultiLine(true)
  e:SetWidth(width - 14)
  e:SetFont(W.FONT, 12, W.FONT_FLAGS)
  e:SetTextColor(1, 1, 1)
  e:SetAutoFocus(false)
  e:SetMaxLetters(maxLetters or 1000)
  sf:SetScrollChild(e)
  local ph = W.Label(box, 12, { 0.5, 0.56, 0.6 })
  ph:SetPoint("TOPLEFT", 7, -7)
  ph:SetText(placeholder or "")
  e:SetScript("OnEscapePressed", e.ClearFocus)
  e:SetScript("OnTextChanged", function(self) ph:SetShown(self:GetText() == "") end)
  e:SetScript("OnEditFocusGained", function() FocusEdge(box, true) end)
  e:SetScript("OnEditFocusLost", function() FocusEdge(box, false) end)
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
  if W.GameLook() or W.Skin() then
    -- The game's tick box, which EllesmereUI's theme then restyles. It has its own SetChecked and GetChecked.
    local t = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    t:SetSize(22, 22)
    Skin("Checkbox", t)
    local fs = W.Label(parent, 12)
    fs:SetPoint("LEFT", t, "RIGHT", 4, 0)
    fs:SetText(text)
    t.text = fs
    t:SetScript("OnClick", function(self)
      if onChange then onChange(self:GetChecked() and true or false) end
    end)
    t:SetChecked(false)
    return t
  end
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
  tex:SetColorTexture(EDGE[1], EDGE[2], EDGE[3], alpha or 0.45)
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

-- Scrolling area, moved with the mouse wheel or by dragging the bar on its right edge, which shows
-- only when there's more than fits. Put things on .child, then call :SetContentHeight(h).
-- keepScroll: stay where the reader had scrolled to, for contents that have only been updated.
local BAR_WIDTH, BAR_SHORTEST = 4, 24

function W.ScrollArea(parent, width)
  local sf = CreateFrame("ScrollFrame", nil, parent)
  local child = CreateFrame("Frame", nil, sf)
  child:SetSize(width, 10)
  sf:SetScrollChild(child)
  sf.child = child

  local track = sf:CreateTexture(nil, "BACKGROUND")
  track:SetColorTexture(EDGE[1], EDGE[2], EDGE[3], 0.2)
  track:SetWidth(BAR_WIDTH)
  track:SetPoint("TOPRIGHT")
  track:SetPoint("BOTTOMRIGHT")
  local thumb = CreateFrame("Frame", nil, sf)
  thumb:SetWidth(BAR_WIDTH)
  thumb:EnableMouse(true)
  thumb:SetHitRectInsets(-6, -4, 0, 0) -- easier to grab than it looks
  local colour = thumb:CreateTexture(nil, "ARTWORK")
  colour:SetAllPoints()
  colour:SetColorTexture(TECH[1], TECH[2], TECH[3], 1)
  sf.thumb = thumb

  local function Range() return math.max(0, child:GetHeight() - sf:GetHeight()) end
  local function ScrollTo(at)
    local range, height = Range(), sf:GetHeight()
    at = math.max(0, math.min(at, range))
    sf:SetVerticalScroll(at)
    local more = range > 1 and height > BAR_SHORTEST
    track:SetShown(more)
    thumb:SetShown(more)
    if more then
      local long = math.max(BAR_SHORTEST, height * height / child:GetHeight())
      thumb:SetHeight(long)
      thumb:SetPoint("TOPRIGHT", 0, -(height - long) * at / range)
    end
  end

  local function CursorY()
    local _, y = GetCursorPosition()
    return y / sf:GetEffectiveScale()
  end
  local function Drop(self) self:SetScript("OnUpdate", nil) end
  thumb:SetScript("OnMouseDown", function(self)
    local from, at = CursorY(), sf:GetVerticalScroll()
    self:SetScript("OnUpdate", function()
      local room = sf:GetHeight() - self:GetHeight() -- how far the bar can move
      if room > 0 then ScrollTo(at + (from - CursorY()) * Range() / room) end
    end)
  end)
  thumb:SetScript("OnMouseUp", Drop)
  thumb:SetScript("OnHide", Drop)

  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function(self, delta) ScrollTo(self:GetVerticalScroll() - delta * 36) end)
  sf:SetScript("OnSizeChanged", function(self) ScrollTo(self:GetVerticalScroll()) end) -- its height isn't known until it's laid out
  function sf:SetContentHeight(h, keepScroll)
    child:SetHeight(h)
    ScrollTo(keepScroll and self:GetVerticalScroll() or 0)
  end
  return sf
end

-- Scrolling block of text. Returns an object with :SetText(text).
function W.ScrollText(parent, width)
  local sf = W.ScrollArea(parent, width)
  local child = sf.child
  -- Links in the text (items, spells) show their tooltip on hover; shift-click puts one in chat.
  if child.SetHyperlinksEnabled then
    child:SetHyperlinksEnabled(true)
    child:SetScript("OnHyperlinkEnter", function(self, link)
      GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
      pcall(GameTooltip.SetHyperlink, GameTooltip, link)
      GameTooltip:Show()
    end)
    child:SetScript("OnHyperlinkLeave", function() GameTooltip:Hide() end)
    child:SetScript("OnHyperlinkClick", function(_, link) W.LinkClick(link) end)
  end
  local fs = W.Label(child, 12)
  fs:SetPoint("TOPLEFT")
  fs:SetWidth(width)
  fs:SetJustifyV("TOP")
  fs:SetSpacing(3)
  -- A redraw with the same text (another change somewhere, or the roster updating) keeps the
  -- reader's place; new text starts at the top unless keepScroll says otherwise.
  function sf:SetText(t, keepScroll)
    local same = t == self.shownText
    self.shownText = t
    fs:SetText(t)
    self:SetContentHeight(fs:GetStringHeight() + 8, keepScroll or same)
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

  -- Headings. With opts.sortable = { [n] = true, ... }, those headings can be clicked: onSort(n) is
  -- called, and list:SetSort(n, descending) shows which one is in use, in white with an arrow.
  list.heads = {}
  for n, c in ipairs(opts.columns) do
    local h = W.Label(list, 11, TECH)
    h:SetPoint("TOPLEFT", c[2], 0)
    h:SetText(c[1])
    list.heads[n] = h
    if opts.sortable and opts.sortable[n] then
      local b = CreateFrame("Button", nil, list)
      b:SetPoint("TOPLEFT", c[2] - 2, 3)
      b:SetSize(c[3], 16)
      b:SetScript("OnClick", function() if opts.onSort then opts.onSort(n) end end)
      b:SetScript("OnEnter", function() h:SetTextColor(1, 1, 1) end)
      b:SetScript("OnLeave", function() list:SetSort(list.sortColumn, list.sortDesc) end)
    end
  end
  list.arrow = list:CreateTexture(nil, "OVERLAY")
  list.arrow:SetTexture("Interface\\Buttons\\UI-SortArrow")
  list.arrow:SetSize(9, 8)
  list.arrow:Hide()
  W.Line(list, -14)

  function list:SetSort(n, desc)
    self.sortColumn, self.sortDesc = n, desc and true or false
    for i, h in ipairs(self.heads) do
      local c = i == n and WHITE or TECH
      h:SetTextColor(c[1], c[2], c[3])
    end
    local h = n and self.heads[n]
    self.arrow:SetShown(h ~= nil)
    if not h then return end
    self.arrow:ClearAllPoints()
    self.arrow:SetPoint("LEFT", h, "RIGHT", 3, 0)
    -- The texture points down: flip it for ascending.
    if desc then self.arrow:SetTexCoord(0, 0.5625, 0, 1) else self.arrow:SetTexCoord(0, 0.5625, 1, 0) end
    self.arrow:SetVertexColor(TECH[1], TECH[2], TECH[3])
  end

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
    -- Columns with their own tooltip and click (links): onCellEnter(cell, item, n), and
    -- onCellClick(item, n), which returns true if it dealt with the click (or the row's onClick runs).
    for n in pairs(opts.hotColumns or {}) do
      local c = opts.columns[n]
      local hot = CreateFrame("Button", nil, r)
      hot:SetPoint("LEFT", c[2], 0)
      hot:SetSize(c[3], ROW_H)
      hot:SetScript("OnEnter", function(self)
        r:LockHighlight()
        if r.item and opts.onCellEnter then opts.onCellEnter(self, r.item, n) end
      end)
      hot:SetScript("OnLeave", function()
        r:UnlockHighlight()
        GameTooltip:Hide()
      end)
      hot:SetScript("OnClick", function()
        if not r.item then return end
        if opts.onCellClick and opts.onCellClick(r.item, n) then return end
        if opts.onClick then opts.onClick(r.item) end
      end)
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
-- Item links: tooltips, and shift-clicking an item into one of our boxes
---------------------------------------------------------------------------

function W.ItemTooltip(owner, link)
  if type(link) ~= "string" or not link:find("|Hitem:", 1, true) then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  pcall(GameTooltip.SetHyperlink, GameTooltip, link)
  GameTooltip:Show()
end

function W.HideTooltip() GameTooltip:Hide() end

-- An item's icon by id, or the question mark.
function W.ItemIcon(item)
  local get = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
  return get and TLN.Safe(get, item) or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- An item's quality colour (r, g, b), or nil while the game is still loading it.
function W.ItemQuality(item)
  local q
  if C_Item and C_Item.GetItemQualityByID then q = TLN.Safe(C_Item.GetItemQualityByID, item) end
  if not q then q = select(3, TLN.Safe((C_Item and C_Item.GetItemInfo) or GetItemInfo, item)) end
  local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
  if c then return c.r, c.g, c.b end
end

-- Tooltip for any game link: an item, a spell or a recipe.
function W.LinkTooltip(owner, link)
  if type(link) ~= "string" or not link:find("|H", 1, true) then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  pcall(GameTooltip.SetHyperlink, GameTooltip, link)
  GameTooltip:Show()
end

-- A click on a link with a modifier, as in the game's own windows: shift-click puts it in chat,
-- ctrl-click tries an item on. Returns true if the click was one of those.
function W.LinkClick(link)
  if type(link) ~= "string" then return false end
  if link:find("|Hitem:", 1, true) and HandleModifiedItemClick then
    local ok, done = pcall(HandleModifiedItemClick, link)
    if ok and done then return true end
  end
  if IsModifiedClick and IsModifiedClick("CHATLINK") then
    local insert = (ChatFrameUtil and ChatFrameUtil.InsertLink) or ChatEdit_InsertLink
    if insert then pcall(insert, link) end
    return true
  end
  return false
end

local linkBoxes = {}

-- While this edit box has focus, shift-clicking an item (bags, chat, loot window) puts its link in it.
-- kinds: which links it takes, e.g. { quest = true, achievement = true } (default: items).
-- onLink(box, kind, id, link): optional, to do something else with it, such as add the id to a list.
function W.AcceptLinks(box, kinds, onLink)
  linkBoxes[box] = { kinds = kinds or { item = true }, onLink = onLink }
end

local function OnInsertLink(link)
  if type(link) ~= "string" then return end
  local kind, id = link:match("|H(%a+):(%d+)")
  if not kind then return end
  for box, opts in pairs(linkBoxes) do
    if opts.kinds[kind] and box:IsVisible() and box:HasFocus() then
      if opts.onLink then opts.onLink(box, kind, tonumber(id), link) else box:SetText(link) end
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

---------------------------------------------------------------------------
-- Copy box: shows exported text, selected and ready for Ctrl+C
---------------------------------------------------------------------------

local copy

-- build(format) returns the text; it's built again when the format changes.
function W.CopyBox(title, build)
  -- Built in the current theme; a theme change since last time builds it again.
  if copy and copy.look ~= W.look then copy:Hide() copy = nil end
  if not copy then
    local EX = TLN.Export
    copy = CreateFrame("Frame", "TLNCopyBox", UIParent, "BackdropTemplate")
    copy.look = W.look
    copy:SetSize(580, 420)
    copy:SetPoint("CENTER")
    copy:SetFrameStrata("DIALOG")
    copy:EnableMouse(true)
    copy:SetMovable(true)
    copy:RegisterForDrag("LeftButton")
    copy:SetScript("OnDragStart", copy.StartMoving)
    copy:SetScript("OnDragStop", copy.StopMovingOrSizing)
    W.PaintWindow(copy)
    tinsert(UISpecialFrames, "TLNCopyBox") -- Esc closes it
    copy.title = W.Label(copy, 16, TECH)
    copy.title:SetPoint("TOPLEFT", 18, -16)
    local hint = W.Label(copy, 11, W.MUTED)
    hint:SetPoint("TOPLEFT", 18, -38)
    hint:SetText("It's all selected. Press Ctrl+C to copy, then Esc to close.")
    local box = W.MultiInput(copy, 544, 300, nil, 0)
    box.box:SetPoint("TOPLEFT", 18, -58)
    -- Read-only: typing puts the text back and selects it again.
    box:HookScript("OnTextChanged", function(self, user)
      if user then self:SetText(copy.text or "") self:HighlightText() end
    end)
    box:SetScript("OnEscapePressed", function() copy:Hide() end)
    copy.box = box
    copy.format = W.Dropdown(copy, EX.FORMATS, EX.FORMAT_LABEL, 170, nil, function() copy:Fill() end)
    copy.format:SetPoint("BOTTOMLEFT", 18, 18)
    local close = W.Button(copy, "Close", 80, function() copy:Hide() end)
    close:SetPoint("BOTTOMRIGHT", -18, 18)
    function copy:Fill()
      self.text = self.build(self.format.value) or ""
      self.box:SetText(self.text)
      self.box:SetCursorPosition(0)
      self.box:SetFocus()
      self.box:HighlightText()
    end
  end
  copy.build = build
  copy.title:SetText(title)
  copy:Show()
  copy:Fill()
end

-- Opens a whisper to someone in the chat box.
function W.Whisper(name)
  local tell = ChatFrame_SendTell or (ChatFrameUtil and ChatFrameUtil.SendTell)
  if tell then pcall(tell, name) end
end

function W.Invite(name)
  TLN.Invite(name)
end
