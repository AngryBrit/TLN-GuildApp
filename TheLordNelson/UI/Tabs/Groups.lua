-- The Lord Nelson – guild addon
-- Group finder tab: open groups, asking to join, and posting your own.

local ADDON, ns = ...
local TLN = ns.TLN
local W = ns.W
local UI = ns.UI

local Tab = {}
local GF

---------------------------------------------------------------------------
-- List
---------------------------------------------------------------------------

local function BuildList(v)
  local intro = W.Label(v, 12, W.MUTED)
  intro:SetPoint("TOPLEFT", 0, -6)
  intro:SetWidth(420)
  intro:SetText("Guildies looking for people right now. Posts disappear when their time runs out.")
  Tab.post = W.Button(v, "Post a group", 120, function() Tab:OpenForm() end, true)
  Tab.post:SetPoint("TOPRIGHT", 0, 0)
  local keys = W.Button(v, "Keystones", 90, function() Tab:Show("keys") end)
  keys:SetPoint("RIGHT", Tab.post, "LEFT", -8, 0)

  Tab.list = W.PagedList(v, {
    top = -38, rows = 15,
    columns = { { "Who", 8, 110 }, { "Level and class", 122, 104, true }, { "Doing", 230, 186 },
      { "Needs", 420, 120 }, { "Time left", 546, 104, true } },
    onClick = function(r) Tab:ShowDetail(r.id) end,
    onScroll = function() Tab:RefreshList() end,
  })
end

function Tab:RefreshList()
  local list = GF.List()
  local me = TLN.MyKey()
  self.post:SetLabel(GF.Mine() and "Edit my post" or "Post a group")
  self.list:SetItems(list, function(c, r)
    c[1]:SetText(r.owner == me and (TLN.TECH .. r.name .. " (you)|r") or r.name)
    c[2]:SetText(r.level > 0 and (r.level .. " " .. r.class) or r.class)
    c[3]:SetText(r.activity)
    c[4]:SetText(GF.NeedsText(r))
    c[5]:SetText(GF.TimeLeft(r))
  end)
  self.list.empty:SetText("Nobody's looking for a group right now.\nPost one and guildies can ask to join.")
  self.list.footer:SetText(#list .. " open group(s)" .. self.list:PageText())
end

---------------------------------------------------------------------------
-- Keystones this week
---------------------------------------------------------------------------

local function BuildKeys(v)
  local heading = W.Label(v, 16, W.TECH)
  heading:SetPoint("TOPLEFT", 0, -2)
  heading:SetText("Keystones this week")
  local intro = W.Label(v, 11, W.MUTED)
  intro:SetPoint("TOPLEFT", 0, -24)
  intro:SetText("Everyone's Mythic+ key, shared by the addon. Click yours to post a group for it, or someone else's to whisper them.")
  local back = W.Button(v, "Back", 70, function() Tab:Show("list") end)
  back:SetPoint("TOPRIGHT", 0, 0)
  Tab.keys = W.PagedList(v, {
    top = -50, rows = 14,
    columns = { { "Dungeon", 8, 240 }, { "Level", 252, 60 }, { "Who", 316, 200 }, { "Class", 520, 130, true } },
    onClick = function(r)
      local KS = TLN.Keystones
      if r.owner == TLN.MyKey() then
        W.Confirm("Post a group in the group finder for your " .. KS.Text(r) .. "?", function()
          local ok, err = KS.PostGroup()
          if ok then Tab:Show("list") else TLN.Print(err or "") end
        end)
      else
        W.Whisper(r.name)
      end
    end,
    onScroll = function() Tab:RefreshKeys() end,
  })
end

function Tab:RefreshKeys()
  local list = TLN.Keystones.List()
  local me = TLN.MyKey()
  self.keys:SetItems(list, function(c, r)
    c[1]:SetText(r.dungeon)
    c[2]:SetText("+" .. r.level)
    local p = TLN.Profiles.Get(r.name)
    local alt = p and p.main ~= "" and (" |cffb8c4ce(" .. TLN.Pretty(p.main) .. ")|r") or ""
    c[3]:SetText((r.owner == me and (TLN.TECH .. r.name .. " (you)|r") or r.name) .. alt)
    local m = TLN.RosterEntry(r.name)
    c[4]:SetText(m and m.class or "")
  end)
  self.keys.empty:SetText("No keys shared yet. Keys show here when guildies have one.")
  self.keys.footer:SetText(#list .. " key(s) this week" .. self.keys:PageText())
end

---------------------------------------------------------------------------
-- Detail
---------------------------------------------------------------------------

local function BuildDetail(v)
  local d = {}
  Tab.d = d
  d.title = W.Label(v, 20)
  d.title:SetPoint("TOPLEFT", 0, -2)
  d.kind = W.Label(v, 12, W.TECH)
  d.kind:SetPoint("LEFT", d.title, "RIGHT", 12, -1)
  d.meta = W.Cell(v, 12, W.MUTED, 650)
  d.meta:SetPoint("TOPLEFT", 0, -32)
  W.Line(v, -54)
  d.body = W.Label(v, 12)
  d.body:SetPoint("TOPLEFT", 0, -66)
  d.body:SetWidth(650)
  d.body:SetSpacing(6)

  local back = W.Button(v, "Back", 70, function() Tab:Show("list") end)
  back:SetPoint("BOTTOMLEFT", 0, 0)
  d.ask = W.Button(v, "Ask to join", 110, function() GF.AskToJoin(Tab.current) end, true)
  d.ask:SetPoint("LEFT", back, "RIGHT", 16, 0)
  d.whisper = W.Button(v, "Whisper", 80, function()
    local r = GF.Get(Tab.current)
    if r then W.Whisper(r.name) end
  end)
  d.whisper:SetPoint("LEFT", d.ask, "RIGHT", 8, 0)
  d.edit = W.Button(v, "Edit my post", 110, function() Tab:OpenForm() end, true)
  d.edit:SetPoint("LEFT", back, "RIGHT", 16, 0)
  d.close = W.Button(v, "Close post", 100, function()
    local r = GF.Get(Tab.current)
    if not r then return end
    if r.owner == TLN.MyKey() then
      GF.Close()
      Tab:Show("list")
    else
      W.Confirm("Close " .. r.name .. "'s group post?", function()
        GF.Close(r.id)
        Tab:Show("list")
      end)
    end
  end)
end

function Tab:ShowDetail(id)
  local r = id and GF.Get(id)
  if not r or not GF.IsOpen(r) then self:Show("list") return end
  self.current = id
  local d = self.d
  local mine = r.owner == TLN.MyKey()
  d.title:SetText(r.activity)
  d.kind:SetText(GF.KIND_LABEL[r.kind])
  local who = r.name .. (r.level > 0 and (", level " .. r.level .. " " .. r.class) or "")
  d.meta:SetText("Posted by " .. who .. "  ·  " .. GF.TimeLeft(r)
    .. (r.size > 1 and ("  ·  group of " .. r.size) or ""))
  local lines = { TLN.TECH .. "Needs|r   " .. GF.NeedsText(r) }
  if r.note ~= "" then lines[#lines + 1] = TLN.TECH .. "Note|r   " .. r.note end
  local m = TLN.RosterEntry(r.name)
  if m then lines[#lines + 1] = TLN.TECH .. "Guild rank|r   " .. m.rank .. (m.online and "" or "  |cffb8c4ce(offline now)|r") end
  if not mine then
    lines[#lines + 1] = ""
    lines[#lines + 1] = "|cffb8c4ceAsk to join sends " .. r.name .. " a popup with your name and role, so they can invite you.|r"
  end
  d.body:SetText(table.concat(lines, "\n"))

  d.ask:SetShown(not mine)
  d.whisper:SetShown(not mine)
  d.edit:SetShown(mine)
  d.close:ClearAllPoints()
  d.close:SetPoint("LEFT", mine and d.edit or d.whisper, "RIGHT", 8, 0)
  d.close:SetShown(mine or TLN.IAmOfficer())
  self:Show("detail")
end

---------------------------------------------------------------------------
-- Post / edit
---------------------------------------------------------------------------

local function BuildForm(v)
  local f = {}
  Tab.f = f
  f.heading = W.Label(v, 16, W.TECH)
  f.heading:SetPoint("TOPLEFT", 0, -2)

  W.FieldLabel(v, "What are you doing?", 0, -34)
  f.activity = W.Input(v, 400, "e.g. Deadmines, or Hogger for the quest", 50)
  f.activity:SetPoint("TOPLEFT", 0, -50)
  W.FieldLabel(v, "Type", 416, -34)
  f.kind = W.Cycle(v, GF.KINDS, GF.KIND_LABEL, 120)
  f.kind:SetPoint("TOPLEFT", 416, -50)

  W.FieldLabel(v, "Who do you need? Leave them all off if anyone's welcome.", 0, -90)
  f.need = {}
  for i, role in ipairs(GF.ROLES) do
    local t = W.Toggle(v, GF.ROLE_LABEL[role])
    t:SetPoint("TOPLEFT", (i - 1) * 110, -110)
    f.need[role] = t
  end

  W.FieldLabel(v, "Note", 0, -144)
  f.note = W.Input(v, 658, "Anything else, e.g. need the key, or starting from Sentinel Hill", 100)
  f.note:SetPoint("TOPLEFT", 0, -160)

  W.FieldLabel(v, "List it for", 0, -198)
  f.minutes = W.Cycle(v, GF.LENGTHS, GF.LENGTH_LABEL, 120)
  f.minutes:SetPoint("TOPLEFT", 0, -214)

  f.error = W.Label(v, 12)
  f.error:SetPoint("BOTTOMLEFT", 220, 6)
  f.save = W.Button(v, "Post group", 120, function()
    local need = {}
    for role, t in pairs(f.need) do need[role] = t:GetChecked() end
    local r, err = GF.Post({ activity = f.activity:GetText(), kind = f.kind.value, need = need,
      note = f.note:GetText(), minutes = f.minutes.value })
    if not r then f.error:SetText(err or "") return end
    Tab:ShowDetail(r.id)
  end, true)
  f.save:SetPoint("BOTTOMLEFT", 0, 0)
  local cancel = W.Button(v, "Cancel", 80, function() Tab:Show("list") end)
  cancel:SetPoint("LEFT", f.save, "RIGHT", 8, 0)
end

function Tab:OpenForm()
  local r = GF.Mine()
  local f = self.f
  f.heading:SetText(r and "Edit my group post" or "Post a group")
  f.save:SetLabel(r and "Save and relist" or "Post group")
  f.activity:SetText(r and r.activity or "")
  f.kind:SetValue(r and r.kind or "dungeon")
  for role, t in pairs(f.need) do t:SetChecked(r and r.need[role]) end
  f.note:SetText(r and r.note or "")
  f.minutes:SetValue(60)
  f.error:SetText("")
  self:Show("form")
  if not r then f.activity:SetFocus() end
end

---------------------------------------------------------------------------

function Tab:Show(view)
  self.view = view
  W.ShowOnly(self.views, view)
  if view == "list" then self:RefreshList()
  elseif view == "keys" then self:RefreshKeys() end
end

function Tab:OnShow(view, id)
  if view == "detail" and id then self:ShowDetail(id)
  elseif view == "form" then self:OpenForm()
  else self:Show(self.view == "form" and "list" or (self.view or "list")) end
end

function Tab:Refresh()
  if self.view == "list" then self:RefreshList()
  elseif self.view == "keys" then self:RefreshKeys()
  elseif self.view == "detail" then self:ShowDetail(self.current) end
end

UI.RegisterTab("groups", {
  label = "Group finder", order = 30,
  badge = function() return TLN.Groups.OthersCount() end,
  build = function(frame)
    GF = TLN.Groups
    Tab.views = { list = W.View(frame), detail = W.View(frame), form = W.View(frame), keys = W.View(frame) }
    BuildKeys(Tab.views.keys)
    BuildList(Tab.views.list)
    BuildDetail(Tab.views.detail)
    BuildForm(Tab.views.form)
    Tab:Show("list")
    return Tab
  end,
})
