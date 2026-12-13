-- The Lord Nelson – guild addon
-- Blacklist tab: list, player or guild detail with officer controls, and the report form.

local ADDON, ns = ...
local TLN = ns.TLN
local W = ns.W
local UI = ns.UI

local Tab = {}
local BL

local FILTERS = { "current", "active", "review", "cleared", "all" }
local FILTER_LABEL = {
  current = "Current", active = "Blacklisted", review = "Reported",
  cleared = "Cleared", all = "Everyone",
}

local function SeverityText(sev)
  return BL.SEVERITY_ICON[sev] .. BL.SEVERITY_LABEL[sev]
end

local function TargetInfo()
  local name = TLN.SafeUnitName("target")
  if not name then return nil end
  return name, TLN.Safe(UnitClass, "target"), TLN.Safe(GetGuildInfo, "target")
end

---------------------------------------------------------------------------
-- List
---------------------------------------------------------------------------

local function BuildList(v)
  Tab.search = W.Search(v, 230, "Search name, guild or report", 40)
  Tab.search:SetPoint("TOPLEFT", 0, 0)
  Tab.search.onChange = function() Tab.list.offset = 0 Tab:RefreshList() end
  Tab.filter = W.Dropdown(v, FILTERS, FILTER_LABEL, 150, nil, function()
    Tab.list.offset = 0
    Tab:RefreshList()
  end)
  Tab.filter:SetPoint("LEFT", Tab.search, "RIGHT", 8, 0)
  local add = W.Button(v, "Report a player", 120, function() Tab:OpenForm() end, true)
  add:SetPoint("TOPRIGHT", 0, 0)
  local addGuild = W.Button(v, "Report a guild", 110, function() Tab:OpenForm(nil, "guild") end)
  addGuild:SetPoint("RIGHT", add, "LEFT", -8, 0)

  Tab.list = W.PagedList(v, {
    top = -38, rows = 15,
    columns = {
      { "Name", 8, 130 }, { "Offences", 146, 226, true }, { "Severity", 380, 110 },
      { "Status", 498, 86 }, { "Reports", 590, 60, true },
    },
    onClick = function(item) Tab:ShowDetail(item.key) end,
    onScroll = function() Tab:RefreshList() end,
  })
  Tab.list.empty:SetText("Nothing matches. Report a player or a guild with the buttons above, or target a player and type /tln add.")
end

local function Matches(e, q)
  if q == "" then return true end
  local function has(s) return s and strlower(s):find(q, 1, true) end
  if has(e.name) or has(e.guild) or has(e.class) then return true end
  for key in pairs(e.reasons or {}) do
    if has(BL.OFFENCE_LABEL[key]) then return true end
  end
  for _, r in ipairs(e.reports or {}) do
    if has(r.text) or has(r.by) then return true end
  end
  return false
end

function Tab:RefreshList()
  local q = strlower(self.search:GetText() or "")
  local filter = self.filter.value
  local items = {}
  for k, e in pairs(BL.All()) do
    if not e.deleted then
      local show = filter == "all" or (filter == "current" and e.status ~= "cleared") or e.status == filter
      if show and Matches(e, q) then items[#items + 1] = { key = k, e = e } end
    end
  end
  table.sort(items, function(a, b)
    local sa, sb = BL.STATUS_ORDER[a.e.status] or 9, BL.STATUS_ORDER[b.e.status] or 9
    if sa ~= sb then return sa < sb end
    local ra, rb = BL.SEVERITY_RANK[a.e.severity] or 0, BL.SEVERITY_RANK[b.e.severity] or 0
    if ra ~= rb then return ra > rb end
    return a.key < b.key
  end)
  self.list:SetItems(items, function(cells, it)
    local e = it.e
    cells[1]:SetText(BL.Label(e))
    cells[2]:SetText(BL.ReasonsText(e.reasons))
    cells[3]:SetText(SeverityText(e.severity))
    local c = e.status == "review" and W.TECH or (e.status == "cleared" and W.MUTED or W.WHITE)
    cells[4]:SetTextColor(c[1], c[2], c[3])
    cells[4]:SetText(BL.STATUS_LABEL[e.status])
    cells[5]:SetText(#(e.reports or {}))
  end)
  local total, reviewing = BL.Counts()
  self.list.footer:SetText(string.format("%d on the list  ·  %d awaiting officer review", total, reviewing) .. self.list:PageText())
end

---------------------------------------------------------------------------
-- Detail
---------------------------------------------------------------------------

local function BuildDetail(v)
  local d = {}
  Tab.d = d
  d.name = W.Label(v, 20)
  d.name:SetPoint("TOPLEFT", 0, -2)
  d.status = W.Label(v, 12, W.TECH)
  d.status:SetPoint("LEFT", d.name, "RIGHT", 12, -1)
  d.meta = W.Cell(v, 12, W.MUTED, 650)
  d.meta:SetPoint("TOPLEFT", 0, -32)
  d.offences = W.Cell(v, 12, W.WHITE, 650)
  d.offences:SetPoint("TOPLEFT", 0, -52)
  d.severity = W.Label(v, 12)
  d.severity:SetPoint("TOPLEFT", 0, -72)

  local head = W.Label(v, 13, W.TECH)
  head:SetPoint("TOPLEFT", 0, -100)
  head:SetText("Reports, newest first")
  W.Line(v, -118)
  d.reports = W.ScrollText(v, 650)
  d.reports:SetPoint("TOPLEFT", 0, -126)
  d.reports:SetPoint("BOTTOMRIGHT", 0, 72)

  local back = W.Button(v, "Back", 70, function() Tab:Show("list") end)
  back:SetPoint("BOTTOMLEFT", 0, 34)
  local add = W.Button(v, "Add a report", 110, function()
    local e = BL.All()[Tab.current]
    if e then Tab:OpenForm(e.name, e.kind) end
  end, true)
  add:SetPoint("LEFT", back, "RIGHT", 8, 0)
  local warn = W.Button(v, "Warn my group", 120, function() BL.WarnGroup(Tab.current) end)
  warn:SetPoint("LEFT", add, "RIGHT", 8, 0)

  d.officer = CreateFrame("Frame", nil, v)
  d.officer:SetPoint("BOTTOMLEFT", 0, 0)
  d.officer:SetSize(650, 24)
  d.sevBtn = W.Dropdown(d.officer, BL.SEVERITIES, BL.SEVERITY_LABEL, 190, "Severity: ", function(sev)
    if BL.All()[Tab.current] then BL.SetSeverity(Tab.current, sev) end
  end)
  d.sevBtn:SetPoint("LEFT", 0, 0)
  d.confirm = W.Button(d.officer, "Confirm blacklist", 130, function() BL.SetStatus(Tab.current, "active") end)
  d.clear = W.Button(d.officer, "Clear", 70, function() BL.SetStatus(Tab.current, "cleared") end)
  d.delete = W.Button(d.officer, "Remove", 80, function()
    local e = BL.All()[Tab.current]
    if e then
      W.Confirm("Remove " .. BL.Label(e) .. " from The Lord Nelson blacklist for everyone?", function()
        BL.Delete(Tab.current)
        Tab:Show("list")
      end)
    end
  end)

  d.memberNote = W.Label(v, 11, W.MUTED)
  d.memberNote:SetPoint("BOTTOMLEFT", 0, 6)
  d.memberNote:SetText("Officers confirm, clear or remove entries and set severity.")
end

function Tab:ShowDetail(k)
  local e = k and BL.All()[k]
  if not e or e.deleted then self:Show("list") return end
  self.current = k
  local d = self.d

  d.name:SetText(BL.Label(e))
  d.status:SetText(BL.STATUS_LABEL[e.status])
  local bits = {}
  if BL.IsGuild(e) then
    local members = BL.Members(e)
    bits[#bits + 1] = "Guild"
    bits[#bits + 1] = #members > 0 and ("Members listed too: " .. table.concat(members, ", "))
      or "No members listed on their own"
  else
    if (e.class or "") ~= "" then bits[#bits + 1] = e.class end
    if (e.guild or "") ~= "" then
      local g = BL.FindGuild(e.guild)
      local listed = g and not g.deleted and g.status ~= "cleared"
      bits[#bits + 1] = "<" .. e.guild .. ">" .. (listed and ", also on the blacklist" or "")
    else
      bits[#bits + 1] = "No guild recorded"
    end
  end
  bits[#bits + 1] = "First reported by " .. (e.addedBy or "?") .. " on " .. TLN.FormatDate(e.added)
  d.meta:SetText(table.concat(bits, "  ·  "))
  d.offences:SetText(TLN.TECH .. "Offences:|r " .. BL.ReasonsText(e.reasons))
  d.severity:SetText(TLN.TECH .. "Severity:|r " .. SeverityText(e.severity)
    .. "   " .. TLN.TECH .. "Last change:|r " .. (e.updatedBy or "?") .. ", " .. TLN.FormatDate(e.updated))

  local parts = {}
  local reports = e.reports or {}
  for i = #reports, 1, -1 do
    local r = reports[i]
    parts[#parts + 1] = string.format("%s%s|r  ·  %s  ·  %s\n%s", TLN.TECH,
      TLN.FormatDate(r.at), r.by or "?", BL.ReasonsText(BL.ParseReasons(r.r)), r.text or "")
  end
  d.reports:SetText(#parts > 0 and table.concat(parts, "\n\n") or "No reports yet.")

  local officer = TLN.IAmOfficer()
  d.officer:SetShown(officer)
  d.memberNote:SetShown(not officer)
  d.sevBtn:SetValue(e.severity)
  -- Lay out only the officer buttons that apply.
  local prev = d.sevBtn
  for _, pair in ipairs({ { d.confirm, e.status ~= "active" }, { d.clear, e.status ~= "cleared" }, { d.delete, true } }) do
    local b, show = pair[1], pair[2]
    b:SetShown(show)
    if show then
      b:ClearAllPoints()
      b:SetPoint("LEFT", prev, "RIGHT", 8, 0)
      prev = b
    end
  end
  self:Show("detail")
end

---------------------------------------------------------------------------
-- Report form
---------------------------------------------------------------------------

local function BuildForm(v)
  local f = {}
  Tab.f = f
  f.title = W.Label(v, 16, W.TECH)
  f.title:SetPoint("TOPLEFT", 0, -2)

  f.nameLabel = W.FieldLabel(v, "Character name", 0, -34)
  f.name = W.Input(v, 170, "e.g. Sneakyloot Fenn", 60)
  f.name:SetPoint("TOPLEFT", 0, -50)
  local useTarget = W.Button(v, "Use target", 90, function()
    local name, class, guild = TargetInfo()
    if not name then f.error:SetText("Target a player first.") return end
    if f.kind == "guild" then
      if not guild then f.error:SetText("Your target isn't in a guild.") return end
      f.name:SetText(guild)
    else
      f.name:SetText(name)
      if class then f.class:SetText(class) end
      if guild then f.guild:SetText(guild) end
    end
    f.error:SetText("")
  end)
  useTarget:SetPoint("LEFT", f.name, "RIGHT", 8, 0)

  -- Only for players: a guild report has just the guild's name.
  f.playerOnly = {
    W.FieldLabel(v, "Class", 284, -34), W.Input(v, 150, "Optional", 30),
    W.FieldLabel(v, "Their guild", 446, -34), W.Input(v, 212, "Optional", 60),
  }
  f.class, f.guild = f.playerOnly[2], f.playerOnly[4]
  f.class:SetPoint("TOPLEFT", 284, -50)
  f.guild:SetPoint("TOPLEFT", 446, -50)

  W.FieldLabel(v, "What did they do?", 0, -88)
  f.reasons = {}
  for i, o in ipairs(BL.OFFENCES) do
    local col, row = (i - 1) % 4, math.floor((i - 1) / 4)
    local t = W.Toggle(v, o.label)
    t:SetPoint("TOPLEFT", col * 165, -108 - row * 26)
    f.reasons[o.key] = t
  end

  W.FieldLabel(v, "Where", 0, -168)
  f.where = W.Input(v, 276, "Zone or dungeon", 60)
  f.where:SetPoint("TOPLEFT", 0, -184)
  f.sevLabel = W.FieldLabel(v, "Severity (officers)", 284, -168)
  f.sev = W.Dropdown(v, BL.SEVERITIES, BL.SEVERITY_LABEL, 170)
  f.sev:SetPoint("TOPLEFT", 284, -184)

  W.FieldLabel(v, "What happened", 0, -222)
  f.text = W.Input(v, 658, "Stick to the facts: what they did, and anything that backs it up", 200)
  f.text:SetPoint("TOPLEFT", 0, -238)

  f.hint = W.Label(v, 11, W.MUTED)
  f.hint:SetPoint("TOPLEFT", 0, -274)
  f.hint:SetWidth(658)

  f.error = W.Label(v, 12)
  f.error:SetPoint("BOTTOMLEFT", 220, 6)
  local submit = W.Button(v, "Submit report", 120, function()
    local reasons = {}
    for key, t in pairs(f.reasons) do
      if t:GetChecked() then reasons[key] = true end
    end
    local guild = f.kind == "guild"
    local e, k = BL.Submit({
      name = f.name:GetText(), class = not guild and f.class:GetText() or nil,
      guild = not guild and f.guild:GetText() or nil, kind = f.kind,
      reasons = reasons, where = f.where:GetText(), text = f.text:GetText(), severity = f.sev.value,
    })
    if not e then f.error:SetText(k) return end
    TLN.Print("Report on " .. BL.Label(e) .. " saved and shared with the guild.")
    Tab:ShowDetail(k)
  end, true)
  submit:SetPoint("BOTTOMLEFT", 0, 0)
  local cancel = W.Button(v, "Cancel", 80, function() Tab:Show("list") end)
  cancel:SetPoint("LEFT", submit, "RIGHT", 8, 0)
end

local HINT = "Reports from members show as Reported until an officer confirms them. Everyone in the guild "
  .. "with the addon sees reports, so keep them factual. Take a screenshot if you can."
local GUILD_HINT = "Everyone in a listed guild is flagged when you meet them: in your group, as your target, "
  .. "on nameplates and on tooltips. Members who've done something themselves can be reported as players too."

-- kind = "guild" reports a guild; with no name, it starts from the target's guild.
function Tab:OpenForm(name, kind)
  local f = self.f
  local guildForm = kind == "guild"
  f.kind = guildForm and "guild" or nil
  local class, guild, existing
  if guildForm then
    if not name then name = select(3, TargetInfo()) end
    existing = name and BL.FindGuild(name)
    f.name:SetText(name and BL.GuildName(name) or "")
  else
    if not name then name, class, guild = TargetInfo() end
    existing = name and BL.Find(name)
    f.name:SetText(name and TLN.Pretty(name) or "")
  end
  if existing and existing.deleted then existing = nil end
  f.nameLabel:SetText(guildForm and "Guild name" or "Character name")
  f.name.placeholder:SetText(guildForm and "e.g. Bad Company" or "e.g. Sneakyloot Fenn")
  for _, w in ipairs(f.playerOnly) do w:SetShown(not guildForm) end
  f.hint:SetText(guildForm and GUILD_HINT or HINT)
  f.class:SetText(class or (existing and existing.class) or "")
  f.guild:SetText(guild or (existing and existing.guild) or "")
  f.where:SetText(GetZoneText() or "")
  f.text:SetText("")
  f.error:SetText("")
  for _, t in pairs(f.reasons) do t:SetChecked(false) end
  f.title:SetText(existing and ("Add a report on " .. BL.Label(existing))
    or (guildForm and "Report a guild" or "Report a player"))
  f.sev:SetValue(existing and existing.severity or "watch")
  local officer = TLN.IAmOfficer()
  f.sev:SetShown(officer)
  f.sevLabel:SetShown(officer)
  self:Show("form")
  if f.name:GetText() == "" then f.name:SetFocus() end
end

---------------------------------------------------------------------------

function Tab:Show(view)
  self.view = view
  W.ShowOnly(self.views, view)
  if view == "list" then self:RefreshList() end
end

-- UI.Show("blacklist", "form", name) opens the report form; "guildform" opens it for a guild.
function Tab:OnShow(view, arg)
  if view == "form" then self:OpenForm(arg)
  elseif view == "guildform" then self:OpenForm(arg, "guild")
  elseif view == "detail" and arg then self:ShowDetail(arg)
  else self:Show(self.view or "list") end
end

function Tab:Refresh()
  if self.view == "list" then self:RefreshList()
  elseif self.view == "detail" then self:ShowDetail(self.current) end
end

UI.RegisterTab("blacklist", {
  label = "Blacklist", order = 80,
  badge = function()
    if not TLN.IAmOfficer() then return 0 end
    local _, reviewing = TLN.Blacklist.Counts()
    return reviewing
  end,
  build = function(frame)
    BL = TLN.Blacklist
    Tab.views = { list = W.View(frame), detail = W.View(frame), form = W.View(frame) }
    BuildList(Tab.views.list)
    BuildDetail(Tab.views.detail)
    BuildForm(Tab.views.form)
    Tab:Show("list")
    return Tab
  end,
})
