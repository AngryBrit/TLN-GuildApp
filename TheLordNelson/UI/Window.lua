-- The Lord Nelson – guild addon
-- Window: the main frame with a tab rail down the left.
--
-- Tabs register with UI.RegisterTab(key, {
--   label = "Home", order = 10,
--   visible = function() return true end,     optional (e.g. officers only)
--   badge = function() return 2 end,          optional count shown on the tab
--   bottom = 0,                               optional: pinned this many pixels up from the rail's foot
--                                             (Sync now 0, Settings 30, Games 60) instead of in the list
--   build = function(frame) return tab end,   tab:OnShow(...), tab:Refresh()
-- })

local ADDON, ns = ...
local TLN = ns.TLN
local W = ns.W

local UI = {}
ns.UI = UI

local WIDTH, HEIGHT = 820, 560
local RAIL_W = 120

local tabs, tabOrder = {}, {}

function UI.RegisterTab(key, def)
  def.key = key
  tabs[key] = def
  tabOrder[#tabOrder + 1] = def
  table.sort(tabOrder, function(a, b) return a.order < b.order end)
end

local function Visible(def)
  return not def.visible or def.visible()
end

local function UpdateRail()
  local update = TLN.Updates.Short()
  if update then UI.update:SetLabel(update) end
  UI.update:SetShown(update ~= nil)
  local y = 0
  for _, def in ipairs(tabOrder) do
    local b = def.button
    if def.bottom then
      b:SetShown(Visible(def))
    elseif Visible(def) then
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", UI.rail, "TOPLEFT", 0, y)
      b:Show()
      y = y - 30
    else
      b:Hide()
    end
    local n = def.badge and def.badge() or 0
    local on = UI.current == def.key
    -- The guild look paints the open tab in the accent colour, so its count would vanish: it takes the
    -- label's dark colour there instead.
    local plain = on and not W.Skin() and not W.GameLook()
    local colour = plain and string.format("|cff%02x%02x%02x", math.floor(W.DARK[1] * 255 + 0.5),
      math.floor(W.DARK[2] * 255 + 0.5), math.floor(W.DARK[3] * 255 + 0.5)) or TLN.TECH
    b.label:SetText(def.label .. (n > 0 and ("  " .. colour .. n .. "|r") or ""))
    if b.mark then b.mark:SetShown(on) end
    if W.Skin() then
      -- EllesmereUI look: a lighter plate and an accent bar on the open tab, the others dimmed
      W.Paint(b, W.DARK2, on and 1 or 0)
      b.label:SetTextColor(1, 1, 1, on and 1 or 0.7)
    elseif W.GameLook() then
      -- Game look: the open tab gets a bordered panel and a gold label, like the game's own side tabs.
      W.Paint(b, W.DARK2, on and 1 or 0, on and W.EDGE or nil, 1)
      if on then b.label:SetTextColor(W.TECH[1], W.TECH[2], W.TECH[3]) else b.label:SetTextColor(1, 1, 1) end
    else
      W.Paint(b, on and W.TECH or W.DARK, on and 1 or 0, on and W.TECH or nil)
      if on then b.label:SetTextColor(W.DARK[1], W.DARK[2], W.DARK[3])
      else b.label:SetTextColor(1, 1, 1) end
    end
  end
end

-- The game's own window sounds, as the character window makes them, on the game's sound effects volume.
local function GameSound(kit)
  local id = SOUNDKIT and SOUNDKIT[kit]
  if id and PlaySound then PlaySound(id) end
end

local function WindowSound(open) GameSound(open and "IG_CHARACTER_INFO_OPEN" or "IG_CHARACTER_INFO_CLOSE") end

function UI.Build()
  if UI.frame then return end
  local f = CreateFrame("Frame", "TLNMainFrame", UIParent, "BackdropTemplate")
  UI.frame = f
  f:SetSize(WIDTH, HEIGHT)
  f:SetFrameStrata("HIGH")
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    TLN_DB.pos = { p, rp, x, y }
  end)
  local pos = TLN_DB.pos
  if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint("CENTER") end
  W.PaintWindow(f)
  f:Hide()
  tinsert(UISpecialFrames, "TLNMainFrame")
  -- Sounds when it's opened and closed, however that's done (the button, Escape, /tln). Not when the
  -- whole interface is hidden and shown again (Alt+Z, a cut scene): the window stays open through that.
  -- Hooked rather than set, so a skin's own scripts on the window still run.
  f:HookScript("OnShow", function(self)
    if self.open then return end
    self.open = true
    WindowSound(true)
  end)
  f:HookScript("OnHide", function(self)
    -- Still shown: only the interface around it was hidden. Replaced: UI.Rebuild is swapping windows.
    if self:IsShown() or self.replaced then return end
    self.open = false
    WindowSound(false)
  end)

  local chrome = W.Chrome(f) -- the window's lines (see W.Chrome)
  local accent = chrome:CreateTexture(nil, "ARTWORK")
  accent:SetColorTexture(W.TECH[1], W.TECH[2], W.TECH[3], 1)
  accent:SetPoint("TOPLEFT", 1, -1)
  accent:SetPoint("TOPRIGHT", -1, -1)
  accent:SetHeight(3)
  accent:SetShown(not W.GameLook() and not W.Skin()) -- the game's frame and EllesmereUI's have their own border

  local title = W.Label(f, 18, W.TECH)
  title:SetPoint("TOPLEFT", 14, -16)
  title:SetText("The Lord Nelson")
  local sub = W.Label(f, 13, W.WHITE)
  sub:SetPoint("BOTTOMLEFT", title, "BOTTOMRIGHT", 10, 1)
  sub:SetText("Guild")

  UI.role = W.Label(f, 11, W.MUTED, "RIGHT")
  UI.role:SetPoint("TOPRIGHT", -40, -20)

  -- Only there when a guildie has a newer version (Modules/Updates.lua): says how to get it.
  UI.update = W.Button(f, "", 170, function() ns.ShowUpdateNotice(true) end, true)
  UI.update:SetPoint("TOP", 0, -14)
  UI.update:Hide()

  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", W.GameLook() and -5 or -2, W.GameLook() and -5 or -2)
  W.SkinFrame("CloseButton", close)

  local divider = chrome:CreateTexture(nil, "ARTWORK")
  divider:SetColorTexture(W.EDGE[1], W.EDGE[2], W.EDGE[3], 0.45)
  divider:SetHeight(1)
  divider:SetPoint("TOPLEFT", 14, -44)
  divider:SetPoint("TOPRIGHT", -14, -44)

  -- Tab rail
  UI.rail = CreateFrame("Frame", nil, f)
  UI.rail:SetPoint("TOPLEFT", 14, -56)
  UI.rail:SetPoint("BOTTOMLEFT", 14, 14)
  UI.rail:SetWidth(RAIL_W)
  local railLine = chrome:CreateTexture(nil, "ARTWORK")
  railLine:SetColorTexture(W.EDGE[1], W.EDGE[2], W.EDGE[3], 0.25)
  railLine:SetWidth(1)
  railLine:SetPoint("TOPLEFT", 14 + RAIL_W + 7, -52)
  railLine:SetPoint("BOTTOMLEFT", 14 + RAIL_W + 7, 14)

  local syncBtn = W.Button(UI.rail, "Sync now", RAIL_W, function() ns.Sync.Request(true) end)
  syncBtn:SetPoint("BOTTOMLEFT", 0, 0) -- at the foot, below the pinned tabs: it does something, not opens a page

  -- Content area
  UI.content = CreateFrame("Frame", nil, f)
  UI.content:SetPoint("TOPLEFT", 14 + RAIL_W + 14, -56)
  UI.content:SetPoint("BOTTOMRIGHT", -14, 14)

  for _, def in ipairs(tabOrder) do
    local b = CreateFrame("Button", nil, UI.rail, "BackdropTemplate")
    b:SetSize(RAIL_W, 26)
    b.label = W.Label(b, 12)
    b.label:SetPoint("LEFT", 10, 0)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    if W.Skin() then
      hl:SetColorTexture(1, 1, 1, 0.05)
      b.mark = b:CreateTexture(nil, "OVERLAY")
      b.mark:SetColorTexture(W.TECH[1], W.TECH[2], W.TECH[3], 1)
      b.mark:SetPoint("TOPLEFT")
      b.mark:SetPoint("BOTTOMLEFT")
      b.mark:SetWidth(2)
      b.mark:Hide()
    else
      hl:SetColorTexture(W.TECH[1], W.TECH[2], W.TECH[3], 0.2)
    end
    b:SetScript("OnClick", function()
      GameSound("IG_CHARACTER_INFO_TAB") -- the character window's tab sound
      -- Straight to the page's main view, not the record, form or list it was last left on.
      if def.tab then def.tab.view = nil end
      UI.Show(def.key)
    end)
    if def.bottom then b:SetPoint("BOTTOMLEFT", 0, def.bottom) end
    def.button = b

    def.frame = CreateFrame("Frame", nil, UI.content)
    def.frame:SetAllPoints()
    def.frame:Hide()
    def.tab = def.build(def.frame)
  end
end

-- Shows a tab. Extra arguments go to the tab's OnShow (e.g. a view name and record).
function UI.Show(key, ...)
  if not TLN.Active() then return end -- only for members of the guild (see Core/Init.lua)
  UI.Build()
  local def = tabs[key]
  if not def or not Visible(def) then def = tabs.home end
  UI.current = def.key
  for _, d in pairs(tabs) do d.frame:SetShown(d == def) end
  if def.tab.OnShow then def.tab:OnShow(...) end
  local guild = IsInGuild() and GetGuildInfo("player")
  local role = guild and (TLN.IAmOfficer() and "Officer" or TLN.IAmRaidLeader() and "Raid leader" or "Member")
    or "Not in a guild"
  UI.role:SetText((guild and (guild .. "  ·  ") or "") .. role)
  UpdateRail()
  UI.frame:Show()
end

function UI.Toggle()
  if not TLN.Active() then TLN.Print(TLN.InactiveMessage()) return end
  UI.Build()
  if UI.frame:IsShown() then
    UI.frame:Hide()
  else
    UI.Show(UI.current or "home")
  end
end

-- Builds the window again, for example after a theme change, keeping its place, its open tab and
-- whether it's showing. Buttons and tick boxes are different kinds of frame in each theme, so they
-- can't just be recoloured. The game can't delete frames, so the old window is hidden and left alone.
function UI.Rebuild()
  local old = UI.frame
  if not old then return end -- not built yet: the next open uses the current theme anyway
  local wasShown, current = old:IsShown(), UI.current
  old.replaced = true -- swapping windows shouldn't sound like closing and opening one
  old:Hide()
  old:SetScript("OnDragStart", nil)
  old:SetScript("OnDragStop", nil)
  old:SetParent(nil)
  UI.frame = nil
  for _, def in ipairs(tabOrder) do def.button, def.frame, def.tab = nil, nil, nil end
  UI.Build()
  if wasShown then
    UI.frame.open = true
    UI.Show(current or "home")
  end
end

-- Called by Core when data changes.
function UI.Refresh()
  if not UI.frame or not UI.frame:IsShown() then return end
  local def = tabs[UI.current]
  if def and def.tab.Refresh then def.tab:Refresh() end
  UpdateRail()
end
