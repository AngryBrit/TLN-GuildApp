-- The Lord Nelson – guild addon
-- Polls tab: open and closed polls, voting with a bar per answer, and the officers' form.

local ADDON, ns = ...
local TLN = ns.TLN
local W = ns.W
local UI = ns.UI

local Tab = {}
local PO

local MUTED = "|cffb8c4ce"
local BAR_W = 300

local function Percent(n, total)
  if total == 0 then return 0 end
  return math.floor(n / total * 100 + 0.5)
end

local function StatusText(p)
  if PO.IsOpen(p) then return "Open until " .. TLN.FormatDateTime(p.closes) end
  return "Closed " .. TLN.FormatDate(p.closes)
end

---------------------------------------------------------------------------
-- List
---------------------------------------------------------------------------

local function BuildList(v)
  local intro = W.Label(v, 12, W.MUTED)
  intro:SetPoint("TOPLEFT", 0, -5)
  intro:SetWidth(500)
  intro:SetText("Questions from the officers. Pick an answer; you can change it until the poll closes.")
  Tab.new = W.Button(v, "New poll", 100, function() Tab:OpenForm() end, true)
  Tab.new:SetPoint("TOPRIGHT", 0, 0)

  Tab.list = W.PagedList(v, {
    top = -38, rows = 15,
    columns = { { "Question", 8, 330 }, { "Status", 344, 170, true }, { "Votes", 518, 50 }, { "You", 572, 80 } },
    onClick = function(p) Tab:ShowDetail(p.id) end,
    onScroll = function() Tab:RefreshList() end,
  })
end

function Tab:RefreshList()
  self.new:SetShown(TLN.IAmOfficer())
  local list = PO.List()
  self.list:SetItems(list, function(c, p)
    local open = PO.IsOpen(p)
    c[1]:SetText(open and p.question or (MUTED .. p.question .. "|r"))
    c[2]:SetText(StatusText(p))
    c[3]:SetText(PO.Results(p.id).total)
    local mine = PO.MyVote(p.id)
    if mine then c[4]:SetText("Voted")
    elseif open then c[4]:SetText(TLN.TECH .. "Not voted|r")
    else c[4]:SetText("") end
  end)
  self.list.empty:SetText(TLN.IAmOfficer() and "No polls yet. Start one with New poll." or "No polls yet.")
  self.list.footer:SetText(#list .. " poll(s)" .. self.list:PageText())
end

---------------------------------------------------------------------------
-- Detail
---------------------------------------------------------------------------

local function BuildDetail(v)
  local d = {}
  Tab.d = d
  d.question = W.Label(v, 16, W.TECH)
  d.question:SetPoint("TOPLEFT", 0, -2)
  d.question:SetWidth(658)
  d.meta = W.Cell(v, 12, W.MUTED, 658)
  d.meta:SetPoint("TOPLEFT", 0, -46)
  W.Line(v, -66)

  d.rows = {}
  for i = 1, PO.MAX_OPTIONS do
    local y = -80 - (i - 1) * 36
    local row = {}
    row.button = W.Button(v, "", 220, function()
      local ok, err = PO.Vote(Tab.current, i)
      d.error:SetText(ok and "" or (err or ""))
    end)
    row.button:SetPoint("TOPLEFT", 0, y)
    row.button.label:SetWidth(206)
    row.button.label:SetWordWrap(false)
    row.text = W.Cell(v, 12, nil, 220)
    row.text:SetPoint("TOPLEFT", 6, y - 6)
    row.track = v:CreateTexture(nil, "ARTWORK")
    row.track:SetColorTexture(W.EDGE[1], W.EDGE[2], W.EDGE[3], 0.2)
    row.track:SetSize(BAR_W, 12)
    row.track:SetPoint("TOPLEFT", 236, y - 6)
    row.fill = v:CreateTexture(nil, "OVERLAY")
    row.fill:SetColorTexture(W.TECH[1], W.TECH[2], W.TECH[3], 1)
    row.fill:SetHeight(12)
    row.fill:SetPoint("TOPLEFT", row.track, "TOPLEFT", 0, 0)
    row.count = W.Cell(v, 12, nil, 110)
    row.count:SetPoint("TOPLEFT", 548, y - 6)
    d.rows[i] = row
  end

  d.status = W.Label(v, 12, W.MUTED)
  d.status:SetWidth(658)
  d.error = W.Label(v, 12)
  d.error:SetPoint("TOPLEFT", d.status, "BOTTOMLEFT", 0, -8)

  local back = W.Button(v, "Back", 70, function() Tab:Show("list") end)
  back:SetPoint("BOTTOMLEFT", 0, 0)
  d.export = W.Button(v, "Export results", 120, function()
    local p = PO.Get(Tab.current)
    if p then TLN.Export.Show("Poll: " .. p.question, function(fmt) return TLN.Export.Poll(fmt, p.id) end) end
  end)
  d.export:SetPoint("LEFT", back, "RIGHT", 8, 0)
  d.close = W.Button(v, "Close poll now", 120, function()
    local p = PO.Get(Tab.current)
    if p then W.Confirm("Close \"" .. p.question .. "\" now? Nobody can vote after that.", function() PO.Close(p.id) end) end
  end)
  d.close:SetPoint("BOTTOMRIGHT", -88, 0)
  d.remove = W.Button(v, "Remove", 80, function()
    local p = PO.Get(Tab.current)
    if p then
      W.Confirm("Remove this poll and its votes for everyone?", function()
        PO.Delete(p.id)
        Tab:Show("list")
      end)
    end
  end)
  d.remove:SetPoint("BOTTOMRIGHT", 0, 0)
end

function Tab:ShowDetail(id)
  local p = id and PO.Get(id)
  if not p then self:Show("list") return end
  if self.current ~= id then self.d.error:SetText("") end
  self.current = id
  local d = self.d
  local open = PO.IsOpen(p)
  local res = PO.Results(id)
  local mine = PO.MyVote(id)
  d.question:SetText(p.question)
  d.meta:SetText("Asked by " .. (p.author ~= "" and p.author or "?") .. " on " .. TLN.FormatDate(p.opened)
    .. "  ·  " .. StatusText(p) .. "  ·  " .. res.total .. " vote(s)")

  for i, row in ipairs(d.rows) do
    local option = p.options[i]
    local shown = option ~= nil
    row.button:SetShown(shown and open)
    row.text:SetShown(shown and not open)
    row.track:SetShown(shown)
    row.count:SetShown(shown)
    row.fill:SetShown(shown and (res.counts[i] or 0) > 0)
    if shown then
      local label = option .. (mine == i and "  (yours)" or "")
      row.button:SetLabel(label)
      row.text:SetText(mine == i and (TLN.TECH .. label .. "|r") or label)
      local n = res.counts[i] or 0
      local pct = Percent(n, res.total)
      row.fill:SetWidth(math.max(1, BAR_W * pct / 100))
      row.count:SetText(n .. "  " .. MUTED .. "(" .. pct .. "%)|r")
    end
  end

  d.status:ClearAllPoints()
  d.status:SetPoint("TOPLEFT", 0, -80 - #p.options * 36 - 4)
  if open then
    d.status:SetText(mine and ("You voted " .. p.options[mine] .. ". You can change your vote until " .. TLN.FormatDateTime(p.closes) .. ".")
      or "Pick an answer to vote. Everyone sees how many votes each answer has, not who voted.")
  else
    d.status:SetText("This poll has closed." .. (mine and (" You voted " .. p.options[mine] .. ".") or ""))
  end

  local officer = TLN.IAmOfficer()
  d.close:SetShown(officer and open)
  d.remove:SetShown(officer)
  self:Show("detail")
end

---------------------------------------------------------------------------
-- New poll (officers)
---------------------------------------------------------------------------

local function BuildForm(v)
  local f = {}
  Tab.f = f
  local heading = W.Label(v, 16, W.TECH)
  heading:SetPoint("TOPLEFT", 0, -2)
  heading:SetText("Start a poll")

  W.FieldLabel(v, "Question", 0, -34)
  f.question = W.Input(v, 658, "e.g. Which night suits you for Blackwing Lair?", 120)
  f.question:SetPoint("TOPLEFT", 0, -50)

  W.FieldLabel(v, "Answers (2 to " .. PO.MAX_OPTIONS .. "; leave the rest blank)", 0, -88)
  f.options = {}
  for i = 1, PO.MAX_OPTIONS do
    local box = W.Input(v, 321, "Answer " .. i, 40)
    box:SetPoint("TOPLEFT", (i - 1) % 2 * 337, -104 - math.floor((i - 1) / 2) * 32)
    f.options[i] = box
  end

  W.FieldLabel(v, "Closes in", 0, -206)
  f.days = W.Dropdown(v, PO.LENGTHS, PO.LENGTH_LABEL, 120)
  f.days:SetPoint("TOPLEFT", 0, -222)
  f.days:SetValue(3)

  local note = W.Label(v, 12, W.MUTED)
  note:SetPoint("TOPLEFT", 0, -262)
  note:SetWidth(658)
  note:SetText("Everyone sees how many votes each answer has, not who voted. Votes are shared with the guild "
    .. "like sign-ups, so they aren't secret. You can't change the answers once the poll starts.")

  f.error = W.Label(v, 12)
  f.error:SetPoint("BOTTOMLEFT", 200, 6)
  local save = W.Button(v, "Start poll", 100, function()
    local options = {}
    for i, box in ipairs(f.options) do options[i] = box:GetText() end
    local p, err = PO.Save({ question = f.question:GetText(), options = options, days = f.days.value })
    if not p then f.error:SetText(err or "") return end
    Tab:ShowDetail(p.id)
  end, true)
  save:SetPoint("BOTTOMLEFT", 0, 0)
  local cancel = W.Button(v, "Cancel", 80, function() Tab:Show("list") end)
  cancel:SetPoint("LEFT", save, "RIGHT", 8, 0)
end

function Tab:OpenForm()
  if not TLN.IAmOfficer() then return end
  local f = self.f
  f.question:SetText("")
  for _, box in ipairs(f.options) do box:SetText("") end
  f.days:SetValue(3)
  f.error:SetText("")
  self:Show("form")
  f.question:SetFocus()
end

---------------------------------------------------------------------------

function Tab:Show(view)
  self.view = view
  W.ShowOnly(self.views, view)
  if view == "list" then self:RefreshList() end
end

function Tab:OnShow(view, arg)
  if view == "detail" and arg then self:ShowDetail(arg)
  elseif view == "form" then self:OpenForm()
  else self:Show(self.view == "form" and "list" or (self.view or "list")) end
  if self.view == "detail" then self:ShowDetail(self.current) end
end

function Tab:Refresh()
  if self.view == "list" then self:RefreshList()
  elseif self.view == "detail" then self:ShowDetail(self.current) end
end

UI.RegisterTab("polls", {
  label = "Polls", order = 15,
  badge = function() return TLN.Polls.UnvotedCount() end,
  build = function(frame)
    PO = TLN.Polls
    Tab.views = { list = W.View(frame), detail = W.View(frame), form = W.View(frame) }
    BuildList(Tab.views.list)
    BuildDetail(Tab.views.detail)
    BuildForm(Tab.views.form)
    Tab:Show("list")
    return Tab
  end,
})
