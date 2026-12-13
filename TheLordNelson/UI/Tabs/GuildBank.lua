-- The Lord Nelson – guild addon
-- Guild bank tab: the guild vault's tabs as an officer last saw them, laid out like the game's
-- (14 columns of 7 slots), with a search across every tab. Officers choose which tabs members see.

local ADDON, ns = ...
local TLN = ns.TLN
local W = ns.W
local UI = ns.UI

local Tab = {}
local GB

local COLS, ROWS = 14, 7
local ICON, PITCH, GRID_TOP = 36, 40, -72
local GRID_LEFT = math.floor((658 - ((COLS - 1) * PITCH + ICON)) / 2)

local function ItemName(it)
  local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  local name, link = TLN.Safe(get, GB.ItemString(it))
  if type(name) ~= "string" then
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, it.item) end
    Tab.loading = true
    return nil
  end
  return name, link
end

local function Matches(it, search)
  if search == "" then return true end
  local name = ItemName(it)
  return name ~= nil and TLN.Lower(name):find(search, 1, true) ~= nil
end

local function SlotButton(parent, slot)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(ICON, ICON)
  -- Slots go down each column, as in the game: 1 to 7 in the first column, 8 to 14 in the next.
  local col, row = math.floor((slot - 1) / ROWS), (slot - 1) % ROWS
  b:SetPoint("TOPLEFT", GRID_LEFT + col * PITCH, GRID_TOP - row * PITCH)
  b.edge = b:CreateTexture(nil, "BACKGROUND")
  b.edge:SetAllPoints()
  b.bg = b:CreateTexture(nil, "BORDER")
  b.bg:SetPoint("TOPLEFT", 1, -1)
  b.bg:SetPoint("BOTTOMRIGHT", -1, 1)
  b.bg:SetColorTexture(0, 0, 0, 0.35)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 2, -2)
  b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
  b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  b.count = b:CreateFontString(nil, "OVERLAY")
  b.count:SetFont(W.FONT, 11, "OUTLINE")
  b.count:SetPoint("BOTTOMRIGHT", -2, 3)
  b:SetScript("OnEnter", function(self)
    if not self.it then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    pcall(GameTooltip.SetHyperlink, GameTooltip, GB.ItemString(self.it))
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  b:SetScript("OnClick", function(self)
    if not self.it then return end
    local _, link = ItemName(self.it)
    if link then W.LinkClick(link) end
  end)
  return b
end

local function Build(v)
  Tab.search = W.Search(v, 220, "Search every tab", 40)
  Tab.search:SetPoint("TOPLEFT", 0, 0)
  Tab.search.onChange = function()
    Tab.jump = true
    Tab:Refresh()
  end
  Tab.gold = W.Label(v, 12, W.WHITE, "RIGHT")
  Tab.gold:SetPoint("TOPRIGHT", 0, -6)

  Tab.tabs = {}
  for i = 1, GB.MAX_TABS do
    local b = W.Button(v, "", 80, function(self)
      Tab.selected = self.id
      Tab:Refresh()
    end)
    b:HookScript("OnEnter", function(self)
      if not self.tip then return end
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine(self.tip)
      GameTooltip:Show()
    end)
    b:HookScript("OnLeave", function() GameTooltip:Hide() end)
    Tab.tabs[i] = b
  end
  Tab.marker = v:CreateTexture(nil, "ARTWORK")
  Tab.marker:SetHeight(2)
  Tab.marker:SetColorTexture(W.TECH[1], W.TECH[2], W.TECH[3], 1)

  Tab.slots = {}
  for slot = 1, GB.SLOTS do Tab.slots[slot] = SlotButton(v, slot) end

  local below = GRID_TOP - (ROWS - 1) * PITCH - ICON
  Tab.seen = W.Label(v, 11, W.MUTED)
  Tab.seen:SetPoint("TOPLEFT", GRID_LEFT, below - 10)
  Tab.found = W.Label(v, 12, W.WHITE)
  Tab.found:SetPoint("TOPLEFT", GRID_LEFT, below - 32)
  Tab.found:SetWidth(658 - GRID_LEFT * 2)
  Tab.share = W.Toggle(v, "Members can see this tab", function(on)
    if Tab.selected then GB.SetShared(Tab.selected, on) end
    Tab:Refresh()
  end)
  Tab.share:SetPoint("TOPLEFT", GRID_LEFT, below - 60)

  Tab.empty = W.Label(v, 12, W.MUTED, "CENTER")
  Tab.empty:SetPoint("TOP", 0, -180)
  Tab.empty:SetWidth(460)

  Tab.note = W.Label(v, 11, W.MUTED)
  Tab.note:SetPoint("BOTTOMLEFT", 0, 0)
  Tab.note:SetWidth(658)
end

-- Total of the items in a tab that match the search.
local function MatchCount(t, search)
  local n = 0
  for _, it in ipairs(GB.Items(t)) do
    if Matches(it, search) then n = n + it.count end
  end
  return n
end

function Tab:Refresh()
  self.loading = false
  local officer = TLN.IAmOfficer()
  local search = TLN.Lower(TLN.Clean(self.search:GetText(), 40))
  local tabs = GB.Tabs()

  local money = GB.Gold()
  if money then
    local coins = GetCoinTextureString and TLN.Safe(GetCoinTextureString, money)
    self.gold:SetText(TLN.TECH .. "Gold|r  " .. (coins or GB.MoneyText(money)))
  else
    self.gold:SetText("")
  end

  self.note:SetText(officer
    and "Click through the vault's tabs in game to update this. New tabs are hidden from members until you tick the box."
    or "The vault as an officer last saw it. Hover over an item for details, shift-click to link it in chat.")

  -- A new search opens the first tab with a match, if the open one has none.
  if self.jump and search ~= "" then
    local open
    for _, t in ipairs(tabs) do if t.id == self.selected then open = t end end
    if not open or MatchCount(open, search) == 0 then
      for _, t in ipairs(tabs) do
        if MatchCount(t, search) > 0 then self.selected = t.id break end
      end
    end
  end
  self.jump = false

  -- Pick the open tab: the one chosen, or the first.
  local current
  for _, t in ipairs(tabs) do if t.id == self.selected then current = t end end
  current = current or tabs[1]
  self.selected = current and current.id

  -- Tab buttons, sized to fit, with the number of matches while searching.
  local n, found = #tabs, {}
  local width = n > 0 and math.min(110, math.floor((658 - (n - 1) * 6) / n)) or 80
  for i, b in ipairs(self.tabs) do
    local t = tabs[i]
    b:SetShown(t ~= nil)
    if t then
      b.id = t.id
      b:SetWidth(width)
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", (i - 1) * (width + 6), -34)
      local label = t.name
      if search ~= "" then
        local m = MatchCount(t, search)
        if m > 0 then found[#found + 1] = m .. " in " .. t.name end
        label = label .. " (" .. m .. ")"
      end
      b:SetLabel(label)
      local c = (officer and not t.shared) and W.MUTED or W.WHITE
      if b.label then b.label:SetTextColor(c[1], c[2], c[3]) end
      b.tip = officer and (t.shared and "Members can see this tab" or "Only officers can see this tab") or nil
    end
  end
  -- A line under the open tab's button.
  local b
  for _, x in ipairs(self.tabs) do if current and x:IsShown() and x.id == current.id then b = x end end
  self.marker:SetShown(b ~= nil)
  if b then
    self.marker:ClearAllPoints()
    self.marker:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -2)
    self.marker:SetPoint("TOPRIGHT", b, "BOTTOMRIGHT", 0, -2)
  end

  -- The grid.
  local bySlot, used = {}, 0
  for _, it in ipairs(GB.Items(current)) do bySlot[it.slot] = it used = used + 1 end
  for slot, b in ipairs(self.slots) do
    b:SetShown(current ~= nil)
    local it = bySlot[slot]
    b.it = it
    if it then
      b.icon:SetTexture(W.ItemIcon(it.item))
      b.icon:Show()
      b.count:SetText(it.count > 1 and it.count or "")
      local r, g, bl = W.ItemQuality(it.item)
      if r then b.edge:SetColorTexture(r, g, bl, 1) else b.edge:SetColorTexture(W.EDGE[1], W.EDGE[2], W.EDGE[3], 0.8) end
      b:SetAlpha(Matches(it, search) and 1 or 0.25)
    else
      b.icon:Hide()
      b.count:SetText("")
      b.edge:SetColorTexture(W.EDGE[1], W.EDGE[2], W.EDGE[3], 0.35)
      b:SetAlpha(search ~= "" and 0.4 or 1)
    end
  end

  if current then
    self.seen:SetText("Seen by " .. TLN.Pretty(current.updatedBy or "?") .. ", " .. TLN.FormatDateTime(current.updated)
      .. "  ·  " .. used .. " of " .. GB.SLOTS .. " slots used")
  else
    self.seen:SetText("")
  end
  if search ~= "" then
    self.found:SetText(#found > 0 and (TLN.TECH .. "Found|r  " .. table.concat(found, ", "))
      or (self.loading and "Looking..." or "Nothing in the bank matches that."))
  else
    self.found:SetText("")
  end
  self.share:SetShown(officer and current ~= nil)
  self.share.text:SetShown(officer and current ~= nil)
  if current then self.share:SetChecked(current.shared) end

  self.empty:SetShown(current == nil)
  self.empty:SetText(officer
    and "Nothing yet. Open the guild vault and click through its tabs, and they'll show here."
    or "Nothing to show yet. Officers choose which guild bank tabs members can see here.")
end

-- Opened with a search, from /tln bank <item>.
function Tab:OnShow(search)
  if type(search) == "string" then
    self.search:SetText(search)
    self.jump = true
  end
  self:Refresh()
end

-- Item names arrive from the server a moment after they're first asked for: search again.
local itemTimer
TLN.On("GET_ITEM_INFO_RECEIVED", function()
  if itemTimer or not Tab.loading or not Tab.search or not Tab.search:IsVisible() then return end
  itemTimer = C_Timer.NewTimer(0.3, function()
    itemTimer = nil
    if Tab.search:IsVisible() then Tab:Refresh() end
  end)
end)

UI.RegisterTab("bank", {
  label = "Guild bank", order = 65,
  build = function(frame)
    GB = TLN.GuildBank
    Build(frame)
    return Tab
  end,
})
