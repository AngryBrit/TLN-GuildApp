-- The Lord Nelson – guild addon
-- Blacklist tab: list, player or guild detail with officer controls, the report form, and bounties
-- (the list with the hunters' board, one bounty with its claims, and the officers' bounty form).

local ADDON, ns = ...
local TLN = ns.TLN
local W = ns.W
local UI = ns.UI

local Tab = {}
local BL, BT

local COIN = "|TInterface\\MoneyFrame\\UI-GoldIcon:12:12|t"

local FILTERS = { "current", "active", "review", "cleared", "all" }
local FILTER_LABEL = {
  current = "Current", active = "Blacklisted", review = "Reported",
  cleared = "Cleared", all = "Everyone",
}

local function SeverityText(sev)
  return BL.SEVERITY_ICON[sev] .. BL.SEVERITY_LABEL[sev]
end

local function TargetInfo() return BL.PlayerFromUnit("target") end

---------------------------------------------------------------------------
-- List
---------------------------------------------------------------------------

local function BuildList(v)
  Tab.search = W.Search(v, 160, "Search the blacklist", 40)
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
  local bounties = W.Button(v, "Bounties", 84, function() Tab:Show("bounties") end)
  bounties:SetPoint("RIGHT", addGuild, "LEFT", -8, 0)

  Tab.list = W.PagedList(v, {
    top = -38, rows = 15,
    columns = {
      { "Name", 8, 130 }, { "Offences", 146, 226, true }, { "Severity", 380, 110 },
      { "Status", 498, 86 }, { "Reports", 590, 60, true },
    },
    onClick = function(item) Tab:ShowDetail(item.key) end,
    onScroll = function() Tab:RefreshList() end,
  })
  Tab.list.empty:SetText("Nothing matches. Report a player or a guild with the buttons above, or right-click a player.")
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
    cells[1]:SetText(BL.Label(e) .. (not BL.IsGuild(e) and BT.ForTarget(e.name) and (" " .. COIN) or ""))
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
  -- "See the bounty" when there's one out; "Post a bounty" for officers on a confirmed player.
  d.bounty = W.Button(v, "Post a bounty", 120, function()
    local e = BL.All()[Tab.current]
    if not e then return end
    local b = BT.ForTarget(e.name)
    if b then Tab:ShowBounty(b.id) else Tab:OpenBountyForm(nil, e.name) end
  end)
  d.bounty:SetPoint("LEFT", warn, "RIGHT", 8, 0)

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
  local b = not BL.IsGuild(e) and BT.ForTarget(e.name)
  d.severity:SetText(TLN.TECH .. "Severity:|r " .. SeverityText(e.severity)
    .. "   " .. TLN.TECH .. "Last change:|r " .. (e.updatedBy or "?") .. ", " .. TLN.FormatDate(e.updated)
    .. (b and ("   " .. TLN.TECH .. "Bounty:|r " .. COIN .. " " .. BT.RewardText(b)) or ""))
  d.bounty:SetLabel(b and "See the bounty" or "Post a bounty")
  d.bounty:SetShown(b and true or (TLN.IAmOfficer() and not BL.IsGuild(e) and e.status == "active"))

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

  -- Players I've met lately. Picking one fills the form in; the field itself always says "Recent players".
  f.recentValues, f.recentLabels = {}, { [0] = "Recent players" }
  f.recent = W.Dropdown(v, f.recentValues, f.recentLabels, 270, nil, function(i)
    f.recent:SetValue(0)
    local p = f.recentPlayers[i]
    if not p then return end
    f.name:SetText(p.name)
    f.class:SetText(p.class or "")
    f.guild:SetText(p.guild or "")
    f.error:SetText("")
  end)
  f.recent:SetPoint("TOPRIGHT", 0, 0)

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
  f.recentPlayers = BL.Recent()
  wipe(f.recentValues)
  for i, p in ipairs(f.recentPlayers) do f.recentValues[i], f.recentLabels[i] = i, BL.RecentText(p) end
  f.recent:SetValue(0)
  f.recent:SetShown(not guildForm and #f.recentPlayers > 0)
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
-- Bounties: every bounty, and the bounty hunters' board
---------------------------------------------------------------------------

local BOUNTY_FILTERS = { "open", "done", "all" }
local BOUNTY_FILTER_LABEL = { open = "To collect", done = "Collected", all = "All bounties" }

local function BuildBounties(v)
  local title = W.Label(v, 16, W.TECH)
  title:SetPoint("TOPLEFT", 0, -2)
  title:SetText("Bounties")
  local back = W.Button(v, "Back to the blacklist", 150, function() Tab:Show("list") end)
  back:SetPoint("TOPRIGHT", 0, 0)
  Tab.bFilter = W.Dropdown(v, BOUNTY_FILTERS, BOUNTY_FILTER_LABEL, 140, nil, function()
    Tab.bList.offset = 0
    Tab:RefreshBounties()
  end)
  Tab.bFilter:SetPoint("RIGHT", back, "LEFT", -8, 0)
  local intro = W.Label(v, 12, W.MUTED)
  intro:SetPoint("TOPLEFT", 0, -30)
  intro:SetWidth(650)
  intro:SetText("Officers put bounties on players confirmed on the blacklist. Get one, then claim it, saying where"
    .. " and when, and an officer confirms it. Every bounty scores points; any gold is paid by the officer by mail or trade.")

  local top = CreateFrame("Frame", nil, v)
  top:SetPoint("TOPLEFT", 0, -66)
  top:SetPoint("RIGHT", v, "RIGHT")
  top:SetHeight(194)
  Tab.bList = W.PagedList(top, {
    rows = 6, emptyY = -70,
    columns = { { "Wanted", 8, 150 }, { "Reward", 166, 150 }, { "Where it's got to", 324, 230 }, { "Claims", 562, 88, true } },
    onClick = function(b) Tab:ShowBounty(b.id) end,
    onScroll = function() Tab:RefreshBounties() end,
  })

  local head = W.Label(v, 13, W.TECH)
  head:SetPoint("TOPLEFT", 0, -272)
  head:SetText("Bounty hunters")
  local lb = CreateFrame("Frame", nil, v)
  lb:SetPoint("TOPLEFT", 0, -296)
  lb:SetPoint("BOTTOMRIGHT")
  Tab.hunters = W.PagedList(lb, {
    rows = 5, emptyY = -56,
    columns = { { "", 8, 24, true }, { "Name", 36, 240 }, { "Points", 290, 90 }, { "Bounties", 390, 90 }, { "Gold", 490, 160 } },
    onScroll = function() Tab:RefreshBounties() end,
  })
end

function Tab:RefreshBounties()
  local filter = self.bFilter.value ~= "all" and self.bFilter.value or nil
  local officer = TLN.IAmOfficer()
  self.bList:SetItems(BT.List(filter), function(c, b)
    c[1]:SetText(b.target)
    c[2]:SetText(BT.RewardText(b))
    c[3]:SetText(BT.StatusText(b))
    local waiting = b.status == "open" and BT.PendingCount(b.id) or 0
    c[4]:SetText(waiting > 0 and ((officer and TLN.TECH or "") .. waiting .. " waiting|r") or "")
  end)
  self.bList.empty:SetText(filter == "open" and "No bounties to collect. Officers post them from a blacklisted player's page."
    or "No bounties yet.")
  local waiting = officer and BT.Waiting() or 0
  self.bList.footer:SetText((waiting > 0 and (waiting .. " claim(s) waiting for an officer") or "") .. self.bList:PageText())

  local rows, me = BT.Hunters(), TLN.MyKey()
  self.hunters:SetItems(rows, function(c, r)
    local place
    for i, x in ipairs(rows) do if x == r then place = i break end end
    c[1]:SetText(place)
    c[2]:SetText(r.key == me and (TLN.TECH .. r.name .. " (you)|r") or r.name)
    c[3]:SetText(r.points)
    c[4]:SetText(r.bounties)
    c[5]:SetText(r.gold > 0 and BT.GoldText(r.gold) or "")
  end)
  self.hunters.empty:SetText("Nobody's collected a bounty yet.")
  self.hunters.footer:SetText("Bounties collected in the last year" .. self.hunters:PageText())
end

---------------------------------------------------------------------------
-- One bounty, with its claims
---------------------------------------------------------------------------

local CLAIM_LABEL = { pending = "Waiting", confirmed = "Confirmed", rejected = "Not accepted" }

local function BuildBounty(v)
  local d = {}
  Tab.bd = d
  d.name = W.Label(v, 20)
  d.name:SetPoint("TOPLEFT", 0, -2)
  d.status = W.Label(v, 12, W.TECH)
  d.status:SetPoint("LEFT", d.name, "RIGHT", 12, -1)
  d.meta = W.Cell(v, 12, W.MUTED, 650)
  d.meta:SetPoint("TOPLEFT", 0, -32)
  d.reward = W.Cell(v, 12, W.WHITE, 650)
  d.reward:SetPoint("TOPLEFT", 0, -52)
  d.note = W.Cell(v, 12, W.WHITE, 650)
  d.note:SetPoint("TOPLEFT", 0, -72)

  local head = W.Label(v, 13, W.TECH)
  head:SetPoint("TOPLEFT", 0, -100)
  head:SetText("Claims")
  local box = CreateFrame("Frame", nil, v)
  box:SetPoint("TOPLEFT", 0, -122)
  box:SetPoint("RIGHT", v, "RIGHT")
  box:SetHeight(168)
  d.claims = W.PagedList(box, {
    rows = 5, emptyY = -50,
    columns = { { "Hunter", 8, 150 }, { "When", 166, 110, true }, { "Where and when they got them", 284, 270 },
      { "", 562, 88 } },
    onClick = function(c)
      if not TLN.IAmOfficer() or c.status ~= "pending" then return end
      Tab.claim = c.id
      Tab:ShowBounty(Tab.bounty)
    end,
    onScroll = function() Tab:ShowBounty(Tab.bounty) end,
  })

  -- Members: claim it, or take a claim back.
  d.claimBox = CreateFrame("Frame", nil, v)
  d.claimBox:SetPoint("TOPLEFT", 0, -300)
  d.claimBox:SetSize(658, 50)
  W.FieldLabel(d.claimBox, "Got them? Say where and when, and claim it", 0, 0)
  d.claimNote = W.Input(d.claimBox, 540, "e.g. Westfall, by the farm, about 8pm", 150)
  d.claimNote:SetPoint("TOPLEFT", 0, -16)
  local claim = W.Button(d.claimBox, "Claim it", 110, function()
    local c, err = BT.Claim(Tab.bounty, d.claimNote:GetText())
    d.error:SetText(c and "" or (err or ""))
    if c then
      d.claimNote:SetText("")
      TLN.Print("Claim sent. An officer will check it and confirm it.")
      Tab:ShowBounty(Tab.bounty)
    end
  end, true)
  claim:SetPoint("LEFT", d.claimNote, "RIGHT", 8, 0)
  d.error = W.Label(v, 12)
  d.error:SetPoint("TOPLEFT", 0, -356)
  d.error:SetWidth(650)

  local back = W.Button(v, "Back", 70, function() Tab:Show("bounties") end)
  back:SetPoint("BOTTOMLEFT", 0, 34)
  d.entry = W.Button(v, "Their blacklist entry", 150, function()
    local b = BT.Get(Tab.bounty)
    local _, k = b and BL.Find(b.target)
    if k then Tab:ShowDetail(k) end
  end)
  d.entry:SetPoint("LEFT", back, "RIGHT", 8, 0)
  d.withdraw = W.Button(v, "Withdraw my claim", 140, function()
    local c = BT.MyClaim(Tab.bounty)
    if c then BT.Withdraw(c.id) Tab:ShowBounty(Tab.bounty) end
  end)
  d.withdraw:SetPoint("LEFT", d.entry, "RIGHT", 8, 0)

  -- Officers: settle a claim, change or call off the bounty, and mark the gold paid.
  d.officer = CreateFrame("Frame", nil, v)
  d.officer:SetPoint("BOTTOMLEFT", 0, 0)
  d.officer:SetSize(658, 24)
  d.confirm = W.Button(d.officer, "Confirm claim", 120, function()
    local c = BT.GetClaim(Tab.claim)
    if not c then return end
    W.Confirm("Confirm " .. c.hunter .. "'s claim? They collect the bounty, and any other claims are turned down.", function()
      local ok, err = BT.Confirm(c.id)
      d.error:SetText(ok and "" or (err or ""))
      Tab.claim = nil
      Tab:ShowBounty(Tab.bounty)
    end)
  end, true)
  d.confirm:SetPoint("LEFT", 0, 0)
  d.reject = W.Button(d.officer, "Turn down", 90, function()
    if Tab.claim then BT.Reject(Tab.claim) end
    Tab.claim = nil
    Tab:ShowBounty(Tab.bounty)
  end)
  d.reject:SetPoint("LEFT", d.confirm, "RIGHT", 8, 0)
  d.edit = W.Button(d.officer, "Change it", 90, function() Tab:OpenBountyForm(Tab.bounty) end)
  d.paid = W.Button(d.officer, "Mark the gold paid", 140, function() BT.MarkPaid(Tab.bounty) Tab:ShowBounty(Tab.bounty) end)
  d.cancel = W.Button(d.officer, "Call it off", 90, function()
    local b = BT.Get(Tab.bounty)
    if not b then return end
    W.Confirm("Call off the bounty on " .. b.target .. " for everyone?", function()
      BT.Cancel(b.id)
      Tab:Show("bounties")
    end)
  end)
  d.hint = W.Label(v, 11, W.MUTED)
  d.hint:SetPoint("BOTTOMLEFT", 0, 6)
end

function Tab:ShowBounty(id)
  local b = id and BT.Get(id)
  if not b then self:Show("bounties") return end
  if self.bounty ~= id then self.claim = nil; self.bd.error:SetText("") end
  self.bounty = id
  local d = self.bd
  d.name:SetText(b.target)
  d.status:SetText(BT.StatusText(b))
  local e = BL.Find(b.target)
  d.meta:SetText("Posted by " .. (b.createdBy or "?") .. " on " .. TLN.FormatDate(b.at)
    .. (b.status == "open" and ("  ·  ends " .. TLN.FormatDate(b.ends)) or "")
    .. (b.status == "done" and ("  ·  confirmed by " .. (b.confirmedBy or "?") .. " on " .. TLN.FormatDate(b.doneAt)) or "")
    .. (e and ("  ·  " .. BL.SEVERITY_LABEL[e.severity]) or ""))
  d.reward:SetText(TLN.TECH .. "Reward:|r " .. COIN .. " " .. BT.RewardText(b))
  d.note:SetText(b.note ~= "" and (TLN.TECH .. "Note:|r " .. b.note) or "")

  local officer = TLN.IAmOfficer()
  local claims = BT.Claims(id)
  if self.claim and not BT.GetClaim(self.claim) then self.claim = nil end
  d.claims:SetItems(claims, function(c, cl)
    local picked = cl.id == self.claim
    c[1]:SetText(picked and (TLN.TECH .. "> " .. cl.hunter .. "|r") or cl.hunter)
    c[2]:SetText(TLN.FormatDate(cl.at))
    c[3]:SetText(cl.note)
    local colour = cl.status == "pending" and TLN.TECH or (cl.status == "confirmed" and "|cffffffff" or TLN.MUTED)
    c[4]:SetText(colour .. CLAIM_LABEL[cl.status] .. "|r")
  end)
  d.claims.empty:SetText(b.status == "open" and "No claims yet." or "Nobody claimed it.")
  d.claims.footer:SetText((officer and b.status == "open" and BT.PendingCount(id) > 0 and "Click a waiting claim to settle it" or "")
    .. d.claims:PageText())

  local mine = BT.MyClaim(id)
  d.claimBox:SetShown(BT.IsOpen(b) and not mine)
  d.withdraw:SetShown(mine ~= nil)
  d.entry:SetShown(e ~= nil)

  d.officer:SetShown(officer)
  local picked = self.claim and b.status == "open"
  d.confirm:SetEnabled(picked and true or false)
  d.reject:SetEnabled(picked and true or false)
  local prev = d.reject
  for _, pair in ipairs({ { d.edit, b.status == "open" }, { d.paid, b.status == "done" and (b.gold or 0) > 0 and not b.paid },
    { d.cancel, b.status == "open" } }) do
    local btn, show = pair[1], pair[2]
    btn:SetShown(show)
    if show then
      btn:ClearAllPoints()
      btn:SetPoint("LEFT", prev, "RIGHT", 8, 0)
      prev = btn
    end
  end
  d.hint:SetShown(not officer)
  d.hint:SetText(mine and "Your claim is waiting for an officer." or "Officers confirm claims and pay any gold.")
  self:Show("bounty")
end

---------------------------------------------------------------------------
-- Officers' bounty form
---------------------------------------------------------------------------

local KEEP = 0 -- "Keep the end date" when changing a bounty

local function BuildBountyForm(v)
  local f = {}
  Tab.bf = f
  f.title = W.Label(v, 16, W.TECH)
  f.title:SetPoint("TOPLEFT", 0, -2)

  W.FieldLabel(v, "Gold (you pay it yourself)", 0, -34)
  f.gold = W.Input(v, 150, "None", 9)
  f.gold:SetPoint("TOPLEFT", 0, -50)
  W.FieldLabel(v, "Points", 166, -34)
  f.points = W.Dropdown(v, BT.POINTS, BT.POINTS_LABEL, 120)
  f.points:SetPoint("TOPLEFT", 166, -50)
  W.FieldLabel(v, "Lasts", 302, -34)
  f.dayValues, f.dayLabels = {}, { [KEEP] = "Keep the end date" }
  for _, d in ipairs(BT.DAYS) do f.dayLabels[d] = BT.DAYS_LABEL[d] end
  f.days = W.Dropdown(v, f.dayValues, f.dayLabels, 170)
  f.days:SetPoint("TOPLEFT", 302, -50)

  W.FieldLabel(v, "Note", 0, -88)
  f.note = W.Input(v, 658, "Optional: where they're usually seen, or what to look out for", 150)
  f.note:SetPoint("TOPLEFT", 0, -104)

  f.hint = W.Label(v, 11, W.MUTED)
  f.hint:SetPoint("TOPLEFT", 0, -140)
  f.hint:SetWidth(658)
  f.hint:SetText("Members claim it once they've got them, saying where and when. You confirm the claim, which gives"
    .. " them the points; then send any gold by mail or trade and mark it paid. Clearing or removing the player"
    .. " from the blacklist calls the bounty off.")

  f.error = W.Label(v, 12)
  f.error:SetPoint("BOTTOMLEFT", 220, 6)
  f.save = W.Button(v, "Post the bounty", 130, function()
    local b, err = BT.Post({ id = f.id, target = f.target, gold = f.gold:GetText(), points = f.points.value,
      days = f.days.value ~= KEEP and f.days.value or nil, note = f.note:GetText() })
    if not b then f.error:SetText(err or "") return end
    Tab:ShowBounty(b.id)
  end, true)
  f.save:SetPoint("BOTTOMLEFT", 0, 0)
  local cancel = W.Button(v, "Cancel", 80, function()
    if f.id then Tab:ShowBounty(f.id) else Tab:Show(Tab.current and "detail" or "bounties") end
  end)
  cancel:SetPoint("LEFT", f.save, "RIGHT", 8, 0)
end

-- id changes a bounty; otherwise it posts a new one on target.
function Tab:OpenBountyForm(id, target)
  local f = self.bf
  local b = id and BT.Get(id)
  f.id, f.target = b and b.id or nil, b and b.target or target
  local e = f.target and BL.Find(f.target)
  f.title:SetText(b and ("Change the bounty on " .. b.target) or ("Post a bounty on " .. (e and e.name or f.target or "?")))
  f.gold:SetText(b and b.gold > 0 and tostring(b.gold) or "")
  f.points:SetValue(b and b.points or (e and BT.DEFAULT_POINTS[e.severity]) or 1)
  wipe(f.dayValues)
  if b then f.dayValues[1] = KEEP end
  for _, d in ipairs(BT.DAYS) do f.dayValues[#f.dayValues + 1] = d end
  f.days:SetValue(b and KEEP or 7)
  f.note:SetText(b and b.note or "")
  f.save:SetLabel(b and "Save" or "Post the bounty")
  f.error:SetText("")
  self:Show("bountyForm")
end

---------------------------------------------------------------------------

function Tab:Show(view)
  self.view = view
  W.ShowOnly(self.views, view)
  if view == "list" then self:RefreshList()
  elseif view == "bounties" then self:RefreshBounties() end
end

-- UI.Show("blacklist", "form", name) opens the report form; "guildform" opens it for a guild;
-- "bounties" the bounties, and "bounty" one of them by id.
function Tab:OnShow(view, arg)
  if view == "form" then self:OpenForm(arg)
  elseif view == "guildform" then self:OpenForm(arg, "guild")
  elseif view == "detail" and arg then self:ShowDetail(arg)
  elseif view == "bounties" then self:Show("bounties")
  elseif view == "bounty" and arg then self:ShowBounty(arg)
  else self:Show(self.view or "list") end
end

function Tab:Refresh()
  if self.view == "list" then self:RefreshList()
  elseif self.view == "detail" then self:ShowDetail(self.current)
  elseif self.view == "bounties" then self:RefreshBounties()
  elseif self.view == "bounty" then self:ShowBounty(self.bounty) end
end

UI.RegisterTab("blacklist", {
  label = "Blacklist", order = 80,
  badge = function()
    if not TLN.IAmOfficer() then return 0 end
    local _, reviewing = TLN.Blacklist.Counts()
    return reviewing + TLN.Bounties.Waiting()
  end,
  build = function(frame)
    BL, BT = TLN.Blacklist, TLN.Bounties
    Tab.views = { list = W.View(frame), detail = W.View(frame), form = W.View(frame),
      bounties = W.View(frame), bounty = W.View(frame), bountyForm = W.View(frame) }
    BuildList(Tab.views.list)
    BuildDetail(Tab.views.detail)
    BuildForm(Tab.views.form)
    BuildBounties(Tab.views.bounties)
    BuildBounty(Tab.views.bounty)
    BuildBountyForm(Tab.views.bountyForm)
    Tab:Show("list")
    return Tab
  end,
})
