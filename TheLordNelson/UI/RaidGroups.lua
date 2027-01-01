-- The Lord Nelson – guild addon
-- Raid groups: the page on the Events tab where officers and raid leaders split a raid's sign-ups into
-- raids and groups of five, and where members see them once they're published (Modules/RaidPlans.lua).
-- On the left, everyone still to place; on the right, each raid with its groups. Drag someone to a place,
-- or click them and then the place; right-click sends them back.
--
-- UI.BuildRaidGroups(view, back) builds it in a view and returns the page:
--   page:Open(eventId)  page:Refresh()  page:Save()

local ADDON, ns = ...
local TLN = ns.TLN
local W = ns.W
local UI = ns.UI

local POOL_WIDTH, GAP = 196, 14
local RAIDS_X = POOL_WIDTH + GAP
local RAIDS_WIDTH = 658 - RAIDS_X - 10 -- room for the scroll bar
local GROUP_WIDTH = math.floor((RAIDS_WIDTH - 10) / 2)
local ROW, ICON = 20, 15
local SAVE_AFTER = 5 -- seconds after the last change before the draft is shared

local SIZE_LABEL = {}

function UI.BuildRaidGroups(v, back)
  local RP, EV, SP = TLN.RaidPlans, TLN.Events, TLN.Specs
  for _, n in ipairs(RP.SIZES) do SIZE_LABEL[n] = n .. " players" end

  local page = { poolRows = {}, blocks = {}, changes = 0 }
  local Draw

  page.title = W.Cell(v, 16, W.TECH, 560)
  page.title:SetPoint("TOPLEFT", 0, -2)
  page.status = W.Cell(v, 11, W.MUTED, 658)
  page.status:SetPoint("TOPLEFT", 0, -28)
  local backButton = W.Button(v, "Back", 70, function() back(page.event) end)
  backButton:SetPoint("TOPRIGHT", 0, 0)
  W.Line(v, -46)

  page.poolTitle = W.Label(v, 12, W.TECH)
  page.poolTitle:SetPoint("TOPLEFT", 0, -56)
  page.pool = W.ScrollArea(v, POOL_WIDTH - 10)
  page.pool:SetPoint("TOPLEFT", 0, -74)
  page.pool:SetPoint("BOTTOMLEFT", 0, 34)
  page.pool:SetWidth(POOL_WIDTH)
  page.poolEmpty = W.Label(page.pool.child, 12, W.MUTED)
  page.poolEmpty:SetPoint("TOPLEFT", 0, -4)
  page.poolEmpty:SetWidth(POOL_WIDTH - 14)
  page.raids = W.ScrollArea(v, RAIDS_WIDTH)
  page.raids:SetPoint("TOPLEFT", RAIDS_X, -56)
  page.raids:SetPoint("BOTTOMRIGHT", 0, 34)

  ---------------------------------------------------------------------------
  -- Changing the draft
  ---------------------------------------------------------------------------

  -- Shares unsaved changes now. Called a few seconds after the last one, and on leaving the page.
  function page:Save()
    if not self.dirty then return end
    self.dirty = false
    local rec, err = RP.SaveDraft(self.event, self.plan)
    if not rec and err then TLN.Print(err) end
  end

  local function Changed()
    page.dirty = true
    page.changes = page.changes + 1
    local n = page.changes
    C_Timer.After(SAVE_AFTER, function()
      if page.changes == n then page:Save() end
    end)
    Draw(true)
  end

  local function PickUp(name)
    page.held = name
    Draw(true)
  end

  -- Puts whoever's picked up in a slot, or back with everyone still to place (no slot).
  local function Drop(raid, slot)
    local name = page.held
    page.held = nil
    if not name or not page.editing then Draw(true) return end
    local moved
    if slot then moved = RP.Place(page.plan, name, raid, slot) else moved = RP.Unplace(page.plan, name) end
    if moved then Changed() else Draw(true) end
  end

  -- Asks first. The answer only counts if the page is still on the same event and it can still be changed.
  local function Ask(text, fn)
    local id = page.event
    W.Confirm(text, function()
      if page.event == id and page.editing then fn() end
    end)
  end

  ---------------------------------------------------------------------------
  -- People: a row in the list, or a place in a group. Both work the same way.
  ---------------------------------------------------------------------------

  -- The name that follows the mouse while someone's being dragged.
  local ghost = CreateFrame("Frame", nil, v, "BackdropTemplate")
  ghost:SetFrameStrata("TOOLTIP")
  ghost:SetSize(GROUP_WIDTH, ROW)
  W.Paint(ghost, W.DARK2, 0.95, W.TECH, 1)
  ghost.text = W.Cell(ghost, 12, nil, GROUP_WIDTH - 12)
  ghost.text:SetPoint("LEFT", 6, 0)
  ghost:Hide()

  local function PersonText(name)
    local _, file = SP.Class(name)
    return SP.Colour(file, name)
  end

  local function Tooltip(row)
    local name, e = row.name, EV.Get(page.event)
    if not name or not e then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:AddLine(name, 1, 1, 1)
    local su = RP.SignUp(e.id, name)
    local about = SP.Text(name, su and su.role)
    if about ~= "" then GameTooltip:AddLine(about, 1, 1, 1) end
    if su then
      local switch = SP.SwitchText(name, su.role)
      GameTooltip:AddLine(EV.STATUS_LABEL[su.status] .. " as " .. TLN.Profiles.ROLE_LABEL[su.role], 0.72, 0.77, 0.81)
      if switch ~= "" then GameTooltip:AddLine("Can switch to " .. switch, 0.72, 0.77, 0.81) end
      if EV.NotAttuned(e, name) then GameTooltip:AddLine("Not attuned", 0.72, 0.77, 0.81) end
      if su.note ~= "" then GameTooltip:AddLine(su.note, 0.72, 0.77, 0.81, true) end
    end
    local problem = RP.Problem(e, name)
    if problem then GameTooltip:AddLine("Won't be invited: " .. problem, 1, 0.5, 0.4) end
    if page.editing then
      GameTooltip:AddLine(row.slot and "Drag to move, right-click to take out" or "Drag to a place, or click then click a place",
        0.5, 0.56, 0.6)
    end
    GameTooltip:Show()
  end

  -- The place under the mouse, if it's in view.
  local function SlotUnderMouse()
    if not page.raids:IsMouseOver() then return nil end
    for _, b in ipairs(page.blocks) do
      if b:IsShown() then
        for _, s in ipairs(b.slots) do
          if s:IsVisible() and s:IsMouseOver() then return s end
        end
      end
    end
    return nil
  end

  local function EndDrag()
    if not page.dragging then return end
    page.dragging = false
    ghost:Hide()
    local s = SlotUnderMouse()
    if s then Drop(s.raid, s.slot)
    elseif page.pool:IsMouseOver() then Drop()
    else PickUp(nil) end
  end
  ghost:SetScript("OnUpdate", function(self)
    -- The row being dragged can go away (someone changes their reply), and then its OnDragStop never comes.
    if not IsMouseButtonDown("LeftButton") then EndDrag() return end
    local x, y = GetCursorPosition()
    local scale = self:GetEffectiveScale()
    self:ClearAllPoints()
    self:SetPoint("LEFT", UIParent, "BOTTOMLEFT", x / scale + 12, y / scale)
  end)

  local function PersonRow(parent, width)
    local r = CreateFrame("Button", nil, parent, "BackdropTemplate")
    r:SetSize(width, ROW - 1)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:RegisterForDrag("LeftButton")
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(W.TECH[1], W.TECH[2], W.TECH[3], 0.22)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(ICON, ICON)
    r.icon:SetPoint("LEFT", 3, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.text = W.Cell(r, 12, nil, width - ICON - 12)
    r.text:SetPoint("LEFT", ICON + 8, 0)
    r:SetScript("OnEnter", Tooltip)
    r:SetScript("OnLeave", W.HideTooltip)
    r:SetScript("OnClick", function(self, button)
      if not page.editing then return end
      if button == "RightButton" then
        if page.held then PickUp(nil)
        elseif self.slot and self.name then page.held = self.name Drop() end
      elseif page.held and page.held ~= self.name then
        if self.slot then Drop(self.raid, self.slot) else PickUp(self.name) end
      else
        PickUp(not page.held and self.name or nil)
      end
    end)
    r:SetScript("OnDragStart", function(self)
      if not page.editing or not self.name then return end
      W.HideTooltip()
      ghost.text:SetText(PersonText(self.name))
      ghost:Show()
      page.dragging = true
      PickUp(self.name)
    end)
    r:SetScript("OnDragStop", EndDrag)
    return r
  end

  -- Fills a row with someone (or nobody). su: their sign-up, if they've one.
  local function Fill(r, e, name, su)
    r.name = name
    local held = name ~= nil and name == page.held
    W.Paint(r, held and W.TECH or W.DARK2, held and 0.45 or (name and 0.55 or 0.25))
    r.icon:SetShown(name ~= nil)
    if not name then
      r.text:SetText(page.editing and page.held and (TLN.MUTED .. "Put them here|r") or "")
      return
    end
    r.icon:SetTexture(SP.Icon(name, su and su.role))
    local problem = r.slot and RP.Problem(e, name)
    local extra = problem or (su and su.status == "tentative" and "maybe")
    r.text:SetText(PersonText(name) .. (extra and ("  " .. TLN.MUTED .. extra .. "|r") or ""))
    r.icon:SetAlpha(problem and 0.4 or 1)
  end

  ---------------------------------------------------------------------------
  -- A raid: its name and controls, its groups, and what it's missing
  ---------------------------------------------------------------------------

  local function Block(n)
    local b = page.blocks[n]
    if b then return b end
    b = CreateFrame("Frame", nil, page.raids.child)
    b:SetWidth(RAIDS_WIDTH)
    b.slots, b.heads = {}, {}
    b.name = W.Input(b, 130, "Raid " .. n, RP.NAME_LENGTH)
    b.name:SetPoint("TOPLEFT", 0, 0)
    b.name.onChange = function(self)
      local r = page.editing and page.plan.raids[n]
      if r then
        r.name = TLN.Clean(self:GetText(), RP.NAME_LENGTH)
        Changed()
      end
    end
    b.size = W.Dropdown(b, RP.SIZES, SIZE_LABEL, 104, nil, function(size)
      if page.editing and RP.SetSize(page.plan, n, size) then Changed() end
    end)
    b.size:SetPoint("LEFT", b.name, "RIGHT", 6, 0)
    b.invite = W.Button(b, "Invite this raid", 104, function() RP.Invite(page.event, n) end)
    b.invite:SetPoint("LEFT", b.size, "RIGHT", 6, 0)
    b.remove = W.Button(b, "Remove", 70, function()
      if not page.editing then return end
      local r = page.plan.raids[n]
      if not r then return end
      local name = r.name
      local function Remove() -- by name, in case another leader's change has moved the raids along since asking
        for i, x in ipairs(page.plan.raids) do
          if x.name == name and RP.RemoveRaid(page.plan, i) then Changed() return end
        end
      end
      if RP.CountPlaced(r) == 0 then Remove()
      else Ask("Remove " .. (r.name ~= "" and r.name or "this raid") .. "? Its people go back to be placed again.", Remove) end
    end)
    b.remove:SetPoint("LEFT", b.invite, "RIGHT", 6, 0)
    b.label = W.Cell(b, 14, W.TECH, RAIDS_WIDTH)
    b.label:SetPoint("TOPLEFT", 0, -4)
    b.counts = W.Cell(b, 12, W.MUTED, RAIDS_WIDTH)
    b.check = W.Label(b, 12)
    b.check:SetWidth(RAIDS_WIDTH)
    b.check:SetSpacing(3)
    page.blocks[n] = b
    return b
  end

  local function CheckText(e, c)
    local lines = {}
    if #c.missing > 0 then lines[1] = TLN.TECH .. "Missing|r  " .. table.concat(c.missing, "; ") end
    if #c.unsure > 0 then lines[#lines + 1] = TLN.TECH .. "Not sure|r  " .. table.concat(c.unsure, "; ") end
    for _, s in ipairs(c.swaps) do lines[#lines + 1] = TLN.TECH .. "Swap|r  " .. s end
    if c.coming > 0 and #lines == 0 then lines[1] = TLN.TECH .. "Buffs|r  Nothing missing" end
    return table.concat(lines, "\n")
  end

  -- Draws one raid at y and returns its height.
  local function DrawRaid(n, e, r, y)
    local b = Block(n)
    b:SetPoint("TOPLEFT", 0, y)
    for _, w in ipairs({ b.name, b.size, b.remove, b.invite }) do w:SetShown(page.editing) end
    b.label:SetShown(not page.editing)
    b.label:SetText(r.name .. "  " .. TLN.MUTED .. RP.CountPlaced(r) .. " of " .. r.size .. "|r")
    if not b.name:HasFocus() then b.name:SetText(r.name) end
    b.size:SetValue(r.size)
    b.remove:SetEnabled(#page.plan.raids > 1)
    b.invite:SetEnabled(not page.draft and page.published ~= nil)

    local c = RP.Check(e, r)
    b.counts:SetPoint("TOPLEFT", 0, -30)
    b.counts:SetText(c.coming .. " of " .. r.size .. " coming  ·  " .. EV.ROLE_PLURAL.tank .. " " .. c.roles.tank .. "  ·  "
      .. EV.ROLE_PLURAL.healer .. " " .. c.roles.healer .. "  ·  " .. EV.ROLE_PLURAL.dps .. " " .. c.roles.dps)

    local top, tall = -50, 16 + RP.GROUP * ROW + 8
    local groups = r.size / RP.GROUP
    for g = 1, math.max(groups, #b.heads) do
      local h = b.heads[g]
      if not h then
        h = W.Label(b, 11, W.TECH)
        h:SetText("Group " .. g)
        b.heads[g] = h
      end
      local x, gy = ((g - 1) % 2) * (GROUP_WIDTH + 10), top - math.floor((g - 1) / 2) * tall
      h:SetPoint("TOPLEFT", x, gy)
      h:SetShown(g <= groups)
      for i = 1, RP.GROUP do
        local slot = (g - 1) * RP.GROUP + i
        local s = b.slots[slot]
        if not s then
          s = PersonRow(b, GROUP_WIDTH)
          s.raid, s.slot = n, slot
          b.slots[slot] = s
        end
        s:SetPoint("TOPLEFT", x, gy - 16 - (i - 1) * ROW)
        s:SetShown(g <= groups)
        if g <= groups then
          local name = r.people[slot]
          Fill(s, e, name, name and RP.SignUp(e.id, name))
        else
          s.name = nil
        end
      end
    end
    local height = 50 + math.ceil(groups / 2) * tall
    b.check:SetPoint("TOPLEFT", 0, -height)
    b.check:SetText(page.leader and CheckText(e, c) or "")
    if page.leader and b.check:GetText() then height = height + b.check:GetStringHeight() + 4 end
    b:SetHeight(height)
    b:Show()
    return height
  end

  ---------------------------------------------------------------------------
  -- The foot of the page
  ---------------------------------------------------------------------------

  local function Try(fn)
    local ok, err = fn()
    if not ok and err then TLN.Print(err) end
    page:Reload()
  end
  page.publish = W.Button(v, "Publish", 90, function()
    Ask("Show these raid groups to the guild? Everyone who's been placed is told where they are.", function()
      Try(function()
        local rec, err = RP.Publish(page.event, page.plan)
        if rec then page.dirty = false end
        return rec, err
      end)
    end)
  end, true)
  page.publish:SetPoint("BOTTOMLEFT", 0, 0)
  page.discard = W.Button(v, "Discard draft", 110, function()
    Ask("Throw this draft away? It goes back to the groups last published, if there are any.", function()
      page.dirty = false
      Try(function() RP.Discard(page.event) return true end)
    end)
  end)
  page.discard:SetPoint("LEFT", page.publish, "RIGHT", 8, 0)
  page.takeDown = W.Button(v, "Take down", 90, function()
    Ask("Hide these raid groups from the guild? You keep them as a draft.", function()
      page:Save()
      Try(function() return RP.TakeDown(page.event) end)
    end)
  end)
  page.takeDown:SetPoint("LEFT", page.discard, "RIGHT", 8, 0)
  page.add = W.Button(v, "Add raid", 90, function()
    if page.editing and RP.AddRaid(page.plan, page.plan.raids[#page.plan.raids].size) then Changed() end
  end)
  page.add:SetPoint("LEFT", page.takeDown, "RIGHT", 8, 0)
  page.export = W.Button(v, "Export", 80, function()
    local e, plan = EV.Get(page.event), page.plan
    if e then TLN.Export.Show("Raid groups for " .. e.title, function(fmt) return TLN.Export.RaidGroups(fmt, e.id, plan) end) end
  end)
  page.export:SetPoint("BOTTOMRIGHT", 0, 0)

  local function StatusText()
    local pub, draft = page.published, page.draftRecord
    local published = pub and ("Published by " .. (pub.updatedBy or "?") .. ", " .. TLN.FormatDateTime(pub.updated)) or nil
    if not page.draft then return published or "Nobody's been placed yet. Only officers and raid leaders see this until it's published." end
    return "Draft" .. (page.dirty and ", saving soon" or draft and (", last changed by " .. (draft.updatedBy or "?") .. ", "
      .. TLN.FormatDateTime(draft.updated)) or "") .. ". "
      .. (pub and "The guild still sees the last published groups."
        or "Only officers and raid leaders see it until it's published.")
  end

  -- keepScroll: the same event again, so stay where the reader had scrolled to.
  function Draw(keepScroll)
    local e, plan = EV.Get(page.event), page.plan
    if not e or not plan then return end
    page.draft = page.leader and (page.dirty or page.draftRecord ~= nil) or false
    page.title:SetText("Raid groups for " .. e.title)
    page.status:SetText(StatusText())

    local pool = RP.Pool(e, plan)
    page.poolTitle:SetText((page.editing and "Still to place (" or "Not in a raid yet (") .. #pool .. ")")
    for i = 1, math.max(#pool, #page.poolRows) do
      local r, su = page.poolRows[i], pool[i]
      if su and not r then
        r = PersonRow(page.pool.child, POOL_WIDTH - 10)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
        page.poolRows[i] = r
      end
      r:SetShown(su ~= nil)
      if su then Fill(r, e, su.name, su) else r.name = nil end
    end
    page.poolEmpty:SetShown(#pool == 0)
    page.poolEmpty:SetText(#EV.SignUps(e.id) == 0 and "Nobody has replied yet." or "Everyone who's coming has a place.")
    page.pool:SetContentHeight(#pool == 0 and 40 or #pool * ROW, keepScroll)

    local y = 0
    for n, r in ipairs(plan.raids) do y = y - DrawRaid(n, e, r, y) - 16 end
    for n = #plan.raids + 1, #page.blocks do page.blocks[n]:Hide() end
    page.raids:SetContentHeight(-y, keepScroll)

    page.publish:SetShown(page.editing)
    page.discard:SetShown(page.editing)
    page.takeDown:SetShown(page.editing)
    page.add:SetShown(page.editing)
    page.publish:SetEnabled(page.draft)
    page.discard:SetEnabled(page.draft)
    page.takeDown:SetEnabled(page.published ~= nil)
    page.add:SetEnabled(#plan.raids < RP.MOST_RAIDS)
  end

  -- Reads the groups again. Changes of mine that aren't shared yet are kept. Returns false if there's nothing to show.
  function page:Reload(keepScroll)
    local e = EV.Get(self.event)
    self.leader = TLN.IAmRaidLeader()
    self.editing = RP.CanEdit(e)
    if not self.editing then self.dirty, self.held = false, nil end
    self.published = RP.PublishedRecord(self.event)
    self.draftRecord = RP.DraftRecord(self.event)
    if not e or (not self.leader and not self.published) then return false end
    if not self.dirty then self.plan = RP.Edit(self.event) end
    Draw(keepScroll)
    return true
  end

  -- Shows an event's groups. Returns false if there aren't any I can see.
  function page:Open(eventId)
    self:Save()
    self.event, self.held, self.dirty = eventId, nil, false
    return self:Reload(false)
  end

  function page:Refresh() return self:Reload(true) end

  v:SetScript("OnHide", function()
    ghost:Hide()
    page.held, page.dragging = nil, false
    page:Save()
  end)
  return page
end
