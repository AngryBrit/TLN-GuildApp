-- The Lord Nelson – guild addon
-- Events tab: upcoming and past events, the line-up, sign-ups and tools for officers and raid leaders.

local ADDON, ns = ...
local TLN = ns.TLN
local W = ns.W
local UI = ns.UI

local Tab = {}
local EV

local SHOW = { "upcoming", "past" }
local SHOW_LABEL = { upcoming = "Upcoming", past = "Past" }
local DURATION_LABEL = { [60] = "1 hour", [90] = "1.5 hours", [120] = "2 hours", [180] = "3 hours", [240] = "4 hours" }
-- the start time's hours, and how hours and minutes are shown ("08", "30")
local HOURS, TWO_DIGITS = {}, {}
for n = 0, 59 do
  if n < 24 then HOURS[#HOURS + 1] = n end
  TWO_DIGITS[n] = string.format("%02d", n)
end

local ART_SIZE, ART_GAP = 96, 12 -- a raid's picture on an event's page, and the space after it
local PICK_WIDTH = 220 -- the form's raid or dungeon picker ("Scarlet Monastery – Cathedral" fits)

local function When(e)
  return TLN.ServerDate("%a %d %b, %H:%M", e.start)
end

---------------------------------------------------------------------------
-- List
---------------------------------------------------------------------------

local function BuildList(v)
  Tab.show = W.Dropdown(v, SHOW, SHOW_LABEL, 150, nil, function()
    Tab.list.offset = 0
    Tab:RefreshList()
  end)
  Tab.show:SetPoint("TOPLEFT", 0, 0)
  Tab.create = W.Button(v, "Create event", 120, function() Tab:OpenForm() end, true)
  Tab.create:SetPoint("TOPRIGHT", 0, 0)

  Tab.list = W.PagedList(v, {
    top = -38, rows = 15,
    columns = { { "When", 8, 128 }, { "Event", 142, 200 }, { "Type", 348, 66, true }, { "Replies", 420, 120, true }, { "You", 546, 104 } },
    onClick = function(e) Tab:ShowDetail(e.id) end,
    onScroll = function() Tab:RefreshList() end,
  })
end

function Tab:RefreshList()
  local past = self.show.value == "past"
  local list = past and EV.Past() or EV.Upcoming()
  self.create:SetShown(TLN.IAmRaidLeader())
  self.list:SetItems(list, function(cells, e)
    cells[1]:SetText(When(e))
    cells[2]:SetText(EV.TitleText(e))
    cells[3]:SetText(EV.KIND_LABEL[e.kind])
    if e.cancelled then
      cells[4]:SetText("Cancelled")
      cells[5]:SetText("")
    elseif past then
      cells[4]:SetText(e.attendanceAt and (#e.attended .. " attended") or "No attendance taken")
      local attended = false
      local me = TLN.MyKey()
      for _, n in ipairs(e.attended or {}) do if TLN.Key(n) == me then attended = true end end
      cells[5]:SetText(e.attendanceAt and (attended and "Attended" or "Missed") or "")
    else
      cells[4]:SetText((EV.IsNow(e) and "Now  ·  " or "") .. EV.SummaryText(e.id))
      local mine = EV.MySignUp(e.id)
      cells[5]:SetText(mine and EV.STATUS_LABEL[mine.status] or (TLN.TECH .. "Reply|r"))
    end
  end)
  self.list.empty:SetText(past and "No past events in the last few months." or
    (TLN.IAmRaidLeader() and "No upcoming events. Create one with the button above." or "No upcoming events yet."))
  self.list.footer:SetText(#list .. " event(s)" .. self.list:PageText())
end

---------------------------------------------------------------------------
-- Detail
---------------------------------------------------------------------------

local function BuildDetail(v)
  local d = {}
  Tab.d = d
  -- A raid's picture, top left, with the title and details beside it (see ShowDetail)
  d.art = v:CreateTexture(nil, "ARTWORK")
  d.art:SetSize(ART_SIZE, ART_SIZE)
  d.art:SetPoint("TOPLEFT", 0, 0)
  d.title = W.Label(v, 20)
  d.title:SetPoint("TOPLEFT", 0, -2)
  d.export = W.Button(v, "Export line-up", 110, function()
    local e = EV.Get(Tab.current)
    if e then TLN.Export.Show(e.title, function(fmt) return TLN.Export.Event(fmt, e.id) end) end
  end)
  d.export:SetPoint("TOPRIGHT", 0, 0)
  d.stop = W.Button(v, "Stop repeating", 110, function()
    local e = EV.Get(Tab.current)
    if not (e and EV.Series(e.series)) then return end
    W.Confirm("Stop " .. e.title .. " repeating? Dates that haven't started yet are removed.", function()
      EV.StopSeries(e.series)
      Tab:ShowDetail(Tab.current)
    end)
  end)
  d.stop:SetPoint("RIGHT", d.export, "LEFT", -8, 0)
  d.state = W.Label(v, 12, W.TECH)
  d.state:SetPoint("LEFT", d.title, "RIGHT", 12, -1)
  d.meta = W.Cell(v, 12, W.MUTED, 650)
  d.meta:SetPoint("TOPLEFT", 0, -32)
  d.desc = W.Label(v, 12)
  d.desc:SetPoint("TOPLEFT", 0, -54)
  d.desc:SetWidth(650)
  if d.desc.SetMaxLines then d.desc:SetMaxLines(3) end
  W.Line(v, -104)
  d.lineup = W.ScrollArea(v, 650)
  d.counts = W.Label(d.lineup.child, 12)
  d.counts:SetPoint("TOPLEFT", 0, 0)
  d.rows = {} -- the line-up's headings and people, made as they're needed (see LineUpRow)
  d.rest = W.Label(d.lineup.child, 12)
  d.rest:SetWidth(650)
  d.rest:SetJustifyV("TOP")
  d.rest:SetSpacing(5)
  d.lineup:SetPoint("BOTTOMRIGHT", 0, 72) -- its top is set by ShowPlan

  -- A raid's groups: where I am, and the way to the page (UI/RaidGroups.lua)
  d.plan = CreateFrame("Frame", nil, v)
  d.plan:SetPoint("TOPLEFT", 0, -110)
  d.plan:SetSize(650, 24)
  d.plan.text = W.Cell(d.plan, 12, nil, 520)
  d.plan.text:SetPoint("LEFT", 0, 0)
  local groups = W.Button(d.plan, "Raid groups", 110, function() Tab:ShowRaidGroups(Tab.current) end)
  groups:SetPoint("RIGHT", 0, 0)

  -- Everyone: reply
  local back = W.Button(v, "Back", 70, function() Tab:Show("list") end)
  back:SetPoint("BOTTOMLEFT", 0, 34)
  local function Reply(status)
    return function()
      local r, err = EV.SignUp(Tab.current, status, d.role.value)
      if not r and err then TLN.Print(err) end
    end
  end
  d.coming = W.Button(v, "Coming", 80, Reply("accept"), true)
  d.coming:SetPoint("LEFT", back, "RIGHT", 16, 0)
  d.maybe = W.Button(v, "Maybe", 70, Reply("tentative"))
  d.maybe:SetPoint("LEFT", d.coming, "RIGHT", 8, 0)
  d.cant = W.Button(v, "Can't come", 90, Reply("decline"))
  d.cant:SetPoint("LEFT", d.maybe, "RIGHT", 8, 0)
  d.role = W.Dropdown(v, EV.ROLES, { tank = "Tank", healer = "Healer", dps = "DPS" }, 116, "As: ", function(role)
    local mine = EV.MySignUp(Tab.current)
    if mine then EV.SignUp(Tab.current, mine.status, role) end
  end)
  d.role:SetPoint("LEFT", d.cant, "RIGHT", 16, 0)
  d.mine = W.Label(v, 12, W.TECH)
  d.mine:SetPoint("LEFT", d.role, "RIGHT", 12, 0)

  -- Officers and raid leaders
  d.officer = CreateFrame("Frame", nil, v)
  d.officer:SetPoint("BOTTOMLEFT", 0, 0)
  d.officer:SetSize(650, 24)
  local edit = W.Button(d.officer, "Edit", 60, function() Tab:OpenForm(Tab.current) end)
  edit:SetPoint("LEFT", 0, 0)
  local invite = W.Button(d.officer, "Invite everyone coming", 160, function()
    local id, plan = Tab.current, TLN.RaidPlans.Published(Tab.current)
    if plan and #plan.raids > 1 then
      W.Confirm("This event is split into " .. #plan.raids .. " raids, and this invites everyone into one group. To invite "
        .. "one raid, use Raid groups. Invite everyone anyway?", function() EV.InviteSignedUp(id) end)
    else
      EV.InviteSignedUp(id)
    end
  end)
  invite:SetPoint("LEFT", edit, "RIGHT", 8, 0)
  local attendance = W.Button(d.officer, "Take attendance", 120, function() EV.TakeAttendance(Tab.current) end)
  attendance:SetPoint("LEFT", invite, "RIGHT", 8, 0)
  local standby = W.Button(d.officer, "Standby...", 80, function() Tab:ShowStandby(Tab.current) end)
  standby:SetPoint("LEFT", attendance, "RIGHT", 8, 0)
  d.cancel = W.Button(d.officer, "Cancel event", 100, function()
    local e = EV.Get(Tab.current)
    if not e then return end
    if e.cancelled then
      EV.SetCancelled(e.id, false)
    else
      W.Confirm("Cancel " .. e.title .. "? Everyone will see it as cancelled.", function() EV.SetCancelled(e.id, true) end)
    end
  end)
  d.cancel:SetPoint("LEFT", standby, "RIGHT", 8, 0)
  local remove = W.Button(d.officer, "Remove", 80, function()
    local e = EV.Get(Tab.current)
    if e then
      W.Confirm("Remove " .. e.title .. " and its sign-ups for everyone?", function()
        EV.Delete(e.id)
        Tab:Show("list")
      end)
    end
  end)
  remove:SetPoint("LEFT", d.cancel, "RIGHT", 8, 0)
end

---------------------------------------------------------------------------
-- The line-up: blocks in three columns (tanks, healers, then the DPS by class), each with a heading
-- and a row per person: their spec's icon, the order they first replied in, their name, and their other
-- spec's icon if they have two.
---------------------------------------------------------------------------

local COLUMNS, COLUMN_WIDTH, ROW_HEIGHT, ICON = 3, 216, 19, 16
local FLEX_LABEL = { tank = "Could tank", healer = "Could heal", dps = "Could DPS" }

-- What whoever runs it should know about a reply: late, not attuned, and their note.
local function Remarks(e, su)
  local t = {}
  if EV.IsLate(e, su) then t[#t + 1] = "late" end
  if su.status ~= "decline" and EV.NotAttuned(e, su.name) then t[#t + 1] = "not attuned" end
  if su.note ~= "" then t[#t + 1] = su.note end
  return table.concat(t, ", ")
end

local function Coloured(su)
  local _, file = TLN.Specs.Class(su.name)
  return TLN.Specs.Colour(file, su.name)
end

local function PersonTooltip(row)
  local su, e = row.su, EV.Get(Tab.current)
  if not (su and e) then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:AddLine(su.name, 1, 1, 1)
  local about, switch = TLN.Specs.Text(su.name, su.role), TLN.Specs.SwitchText(su.name, su.role)
  if about ~= "" then GameTooltip:AddLine(about, 1, 1, 1) end
  if switch ~= "" then GameTooltip:AddLine("Can switch to " .. switch, 1, 1, 1) end
  GameTooltip:AddLine("Replied as " .. TLN.Profiles.ROLE_LABEL[su.role] .. ", " .. TLN.FormatDateTime(EV.FirstReply(su)), 0.72, 0.77, 0.81)
  if su.updated > EV.FirstReply(su) then
    GameTooltip:AddLine("Last changed " .. TLN.FormatDateTime(su.updated), 0.72, 0.77, 0.81)
  end
  local remarks = Remarks(e, su)
  if remarks ~= "" then GameTooltip:AddLine(remarks, 0.72, 0.77, 0.81, true) end
  GameTooltip:Show()
end

-- The nth row of the line-up, made the first time it's needed.
local function LineUpRow(n)
  local d = Tab.d
  local row = d.rows[n]
  if row then return row end
  row = CreateFrame("Frame", nil, d.lineup.child)
  row:SetSize(COLUMN_WIDTH - 8, ROW_HEIGHT)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(ICON, ICON)
  row.icon:SetPoint("LEFT", 0, 0)
  row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) -- trims the icon's own border
  row.text = W.Cell(row, 12, nil, COLUMN_WIDTH - 8 - ICON - 6)
  row.text:SetPoint("LEFT", ICON + 6, 0)
  row:EnableMouse(true)
  row:SetScript("OnEnter", PersonTooltip)
  row:SetScript("OnLeave", W.HideTooltip)
  d.rows[n] = row
  return row
end

-- A group on one wrapped line: "Maybe (2)  [icon] 4 Name (DPS), ...". withRole adds each one's role.
-- as: show the spec they'd use for that role, not the one they signed up as.
local function Group(label, list, number, withRole, as)
  local t = {}
  for _, su in ipairs(list) do
    t[#t + 1] = W.Inline(TLN.Specs.Icon(su.name, as or su.role)) .. " " .. TLN.MUTED .. number[su.owner] .. "|r " .. Coloured(su)
      .. (withRole and (" " .. TLN.MUTED .. "(" .. TLN.Profiles.ROLE_LABEL[su.role] .. ")|r") or "")
  end
  return TLN.TECH .. label .. " (" .. #list .. ")|r   " .. (#t > 0 and table.concat(t, ",  ") or (TLN.MUTED .. "Nobody|r"))
end

-- Draws an event's line-up. updating: the same event again, so don't scroll back to the top.
local function ShowLineUp(e, updating)
  local d = Tab.d
  local s = EV.Summary(e.id)
  local lineup = EV.LineUp(e.id, s)

  local raid = EV.RaidOf(e)
  -- Out of the raid's size, or of all its raids' sizes once it's been split into some.
  local room, plan = raid and raid.size, TLN.RaidPlans.Published(e.id)
  if plan then
    room = 0
    for _, r in ipairs(plan.raids) do room = room + r.size end
  end
  local counts = { TLN.TECH .. s.accept .. (room and (" of " .. room) or "") .. " coming|r" }
  for _, role in ipairs(EV.ROLES) do
    local need = e.need[role] or 0
    counts[#counts + 1] = EV.ROLE_PLURAL[role] .. " " .. s.roles[role] .. (need > 0 and (" of " .. need) or "")
  end
  d.counts:SetText(table.concat(counts, "  ·  "))

  local used = 0
  local function Place(x, y, icon, text, su)
    used = used + 1
    local row = LineUpRow(used)
    row:SetPoint("TOPLEFT", x, y)
    row.icon:SetTexture(icon)
    row.icon:SetShown(icon ~= nil)
    row.text:SetText(text)
    row.su = su
    row:Show()
  end
  local y, tallest = -24, 0
  for i, b in ipairs(lineup.blocks) do
    local column = (i - 1) % COLUMNS
    if column == 0 and i > 1 then y, tallest = y - tallest * ROW_HEIGHT - 10, 0 end
    local x = column * COLUMN_WIDTH
    Place(x, y, b.icon, TLN.TECH .. b.title .. " (" .. b.count .. ")|r")
    for n, su in ipairs(b.people) do
      local other = TLN.Specs.Other(su.name, su.role)
      Place(x, y - n * ROW_HEIGHT, TLN.Specs.Icon(su.name, su.role), TLN.MUTED .. lineup.number[su.owner] .. "|r  " .. Coloured(su)
        .. (other and ("  " .. TLN.MUTED .. "+|r " .. W.Inline(TLN.Specs.SpecIcon(other), 12)) or ""), su)
    end
    if #b.people == 0 then Place(x, y - ROW_HEIGHT, nil, TLN.MUTED .. "Nobody yet|r") end
    tallest = math.max(tallest, 1 + math.max(1, #b.people))
  end
  for i = used + 1, #d.rows do d.rows[i]:Hide() end
  y = y - tallest * ROW_HEIGHT - 12

  local lines = {}
  for _, role in ipairs(EV.ROLES) do
    if #lineup.flex[role] > 0 then
      lines[#lines + 1] = Group(FLEX_LABEL[role], lineup.flex[role], lineup.number, true, role)
    end
  end
  if #s.standby > 0 then lines[#lines + 1] = Group("Standby", s.standby, lineup.number, true) end
  lines[#lines + 1] = Group("Maybe", s.byStatus.tentative, lineup.number, true)
  lines[#lines + 1] = Group("Can't come", s.byStatus.decline, lineup.number)
  local notes = {}
  for _, su in ipairs(EV.SignUps(e.id)) do
    local remarks = Remarks(e, su)
    if remarks ~= "" then notes[#notes + 1] = su.name .. " " .. TLN.MUTED .. "(" .. remarks .. ")|r" end
  end
  if #notes > 0 then
    table.sort(notes)
    lines[#lines + 1] = TLN.TECH .. "Notes|r   " .. table.concat(notes, ", ")
  end
  if e.attendanceAt then
    lines[#lines + 1] = TLN.TECH .. "Attended (" .. #e.attended .. ")|r  " .. TLN.MUTED .. "taken by " .. (e.attendanceBy or "?")
      .. " at " .. TLN.ServerDate("%H:%M", e.attendanceAt) .. "|r\n" .. table.concat(e.attended, ", ")
  end
  d.rest:SetPoint("TOPLEFT", 0, y)
  d.rest:SetText(table.concat(lines, "\n"))
  d.lineup:SetContentHeight(-y + d.rest:GetStringHeight() + 8, updating)
end

-- The strip above a raid's line-up: where I am in its groups. Members see it once they're published.
local function ShowPlan(e)
  local d, RP = Tab.d, TLN.RaidPlans
  local plan, draft = RP.Published(e.id), RP.DraftRecord(e.id)
  local shown = e.kind == "raid" and (plan ~= nil or draft ~= nil or RP.CanEdit(e))
  d.plan:SetShown(shown)
  d.lineup:SetPoint("TOPLEFT", 0, shown and -142 or -114)
  if not shown then return end
  local where, mine = RP.WhereText(plan, TLN.Me()), EV.MySignUp(e.id)
  local text
  if where then text = "You're in " .. TLN.TECH .. where .. "|r"
  elseif plan and mine and mine.status ~= "decline" then
    text = EV.OnStandby(e, TLN.Me()) and "You're on standby" or "You're not in a raid yet"
  elseif plan then text = "Raid groups are up"
  else text = TLN.MUTED .. "Split everyone who's coming into raids and groups|r" end
  if draft then
    text = (plan and (text .. "  ·  ") or "") .. TLN.MUTED .. "There's a draft that isn't published yet|r"
  end
  d.plan.text:SetText(text)
end

function Tab:ShowRaidGroups(id)
  self.current = id
  if not self.raidGroups:Open(id) then self:ShowDetail(id) return end
  self:Show("raidgroups")
end

function Tab:ShowDetail(id)
  local e = id and EV.Get(id)
  if not e then self:Show("list") return end
  local updating = self.view == "detail" and self.current == id
  self.current = id
  local d = self.d
  -- A raid's picture pushes the title, details and description to the right of it.
  local art = EV.RaidArt(e)
  d.art:SetTexture(art)
  d.art:SetShown(art ~= nil)
  local x = art and (ART_SIZE + ART_GAP) or 0
  d.title:SetPoint("TOPLEFT", x, -2)
  -- The time has a line to itself when it has the player's own time after it, and the description
  -- moves down a line to make room.
  local span, yours = TLN.FormatEventSpan(e.start, EV.Ends(e))
  d.meta:SetPoint("TOPLEFT", x, -32)
  d.meta:SetWidth(650 - x)
  d.desc:SetPoint("TOPLEFT", x, yours and -70 or -54)
  d.desc:SetWidth(650 - x)
  if d.desc.SetMaxLines then d.desc:SetMaxLines(yours and 2 or 3) end
  d.title:SetText(e.title)
  d.state:SetText(e.cancelled and "Cancelled" or (EV.IsNow(e) and "Happening now" or EV.KIND_LABEL[e.kind]))
  local series = EV.Series(e.series)
  local closes = EV.ClosesAt(e)
  local needs = TLN.Attunements.Get(e.attune)
  local dungeon = EV.DungeonOf(e)
  d.meta:SetText(span .. (yours and "\n" or "  ·  ") .. EV.KIND_LABEL[e.kind]
    .. (dungeon and ("  ·  Levels " .. dungeon.levels .. ", " .. dungeon.zone) or "")
    .. (series and not series.ended and ("  ·  Repeats " .. strlower(EV.REPEAT_LABEL[series.every])) or "")
    .. (closes and ("  ·  Sign-ups close " .. TLN.ServerDate("%a %H:%M", closes)) or "")
    .. (needs and ("  ·  Needs " .. needs.short) or "")
    .. "  ·  Posted by " .. (e.author or "?"))
  d.desc:SetText(e.desc ~= "" and e.desc or TLN.MUTED .. "No description.|r")

  ShowPlan(e)
  ShowLineUp(e, updating)

  local mine = EV.MySignUp(id)
  local p = TLN.Profiles.Mine()
  -- Before replying, a role picked here is kept while the page updates (someone else signing up).
  if mine then d.role:SetValue(mine.role)
  elseif not updating then d.role:SetValue((p and p.role ~= "" and p.role) or "dps") end
  d.mine:SetText(mine and ("You: " .. EV.STATUS_LABEL[mine.status]) or "You haven't replied")
  local open = not e.cancelled and EV.Ends(e) >= GetServerTime()
  d.coming:SetShown(open)
  d.maybe:SetShown(open)
  d.cant:SetShown(open)
  d.role:SetShown(open)
  d.mine:SetShown(open)
  d.officer:SetShown(TLN.IAmRaidLeader())
  d.stop:SetShown(TLN.IAmRaidLeader() and series ~= nil and not series.ended)
  d.cancel:SetLabel(e.cancelled and "Reinstate" or "Cancel event")
  self:Show("detail")
end

---------------------------------------------------------------------------
-- Standby (officers and raid leaders): click someone who's coming or maybe to put them on standby, or take them off
---------------------------------------------------------------------------

local function BuildStandby(v)
  local heading = W.Label(v, 16, W.TECH)
  heading:SetPoint("TOPLEFT", 0, -2)
  Tab.standbyHeading = heading
  local note = W.Label(v, 11, W.MUTED)
  note:SetPoint("TOPLEFT", 0, -24)
  note:SetText("Click someone to put them on standby, or take them off. Standby isn't invited, and counts as attending.")
  local back = W.Button(v, "Back", 70, function() Tab:ShowDetail(Tab.current) end)
  back:SetPoint("TOPRIGHT", 0, 0)
  Tab.standbyList = W.PagedList(v, {
    top = -50, rows = 14,
    columns = { { "Name", 8, 180 }, { "Reply", 192, 110, true }, { "Role", 306, 90, true }, { "Standby", 400, 120 } },
    onClick = function(su)
      local e = EV.Get(Tab.current)
      if e then EV.SetStandby(e.id, su.name, not EV.OnStandby(e, su.name)) end
    end,
    onScroll = function() Tab:RefreshStandby() end,
  })
end

function Tab:ShowStandby(id)
  local e = id and EV.Get(id)
  if not e then self:Show("list") return end
  self.current = id
  self.standbyHeading:SetText("Standby for " .. e.title)
  self:Show("standby")
  self:RefreshStandby()
end

function Tab:RefreshStandby()
  local e = EV.Get(self.current)
  if not e then self:Show("list") return end
  local list = {}
  for _, su in ipairs(EV.SignUps(e.id)) do
    if su.status ~= "decline" then list[#list + 1] = su end
  end
  table.sort(list, function(a, b)
    if a.status ~= b.status then return a.status == "accept" end
    return a.owner < b.owner
  end)
  self.standbyList:SetItems(list, function(c, su)
    c[1]:SetText(su.name)
    c[2]:SetText(EV.STATUS_LABEL[su.status])
    c[3]:SetText(EV.ROLE_PLURAL[su.role])
    c[4]:SetText(EV.OnStandby(e, su.name) and (TLN.TECH .. "On standby|r") or "")
  end)
  self.standbyList.empty:SetText("Nobody has said they're coming yet.")
  self.standbyList.footer:SetText(#list .. " coming or maybe" .. self.standbyList:PageText())
end

---------------------------------------------------------------------------
-- Create / edit
---------------------------------------------------------------------------

local function NumberInput(v, x, y, text)
  local e = W.Input(v, 46, "0", 2)
  e:SetNumeric(true)
  e:SetPoint("TOPLEFT", x, y)
  local l = W.Label(v, 12)
  l:SetPoint("LEFT", e, "RIGHT", 6, 0)
  l:SetText(text)
  return e
end

local function BuildForm(v)
  local f = {}
  Tab.f = f
  f.heading = W.Label(v, 16, W.TECH)
  f.heading:SetPoint("TOPLEFT", 0, -2)

  -- Type, then (for a raid or a dungeon) which one, then the title: picking one fills in the title,
  -- and a raid's attunement and numbers. Typing a title the picker knows moves the picker to match.
  W.FieldLabel(v, "Type", 0, -34)
  f.kind = W.Dropdown(v, EV.KINDS, EV.KIND_LABEL, 120, nil, function() Tab:ShowPicker() end)
  f.kind:SetPoint("TOPLEFT", 0, -50)
  f.pickLabel = W.FieldLabel(v, "Raid", 136, -34)
  -- filled with the raids or the dungeons by ShowPicker; the dropdown keeps these tables
  f.pickValues, f.pickLabels = { "" }, { [""] = "Something else" }
  f.pick = W.Dropdown(v, f.pickValues, f.pickLabels, PICK_WIDTH, nil, function(id) Tab:Pick(id) end)
  f.pick:SetPoint("TOPLEFT", 136, -50)
  f.titleLabel = W.FieldLabel(v, "Title", 0, -34)
  f.title = W.Input(v, 336, "e.g. Onyxia's Lair", 60)
  f.title.onChange = function() Tab:MatchPicker() end

  -- Start, in server time: a day from the calendar, then an hour and minutes from two lists. The
  -- player's own time shows under them when it's different.
  f.minutes = {}
  local function ShowYourTime()
    local server, mine = TLN.ServerDate("%a %H:%M", f.start), date("%a %H:%M", f.start)
    f.yours:SetText(server == mine and "" or
      ("That's " .. (server:sub(1, 3) ~= mine:sub(1, 3) and mine or mine:sub(5)) .. " your time"))
  end
  local function ShowTime()
    local t = TLN.ServerDate("*t", f.start)
    f.day:SetValue(f.start)
    ShowYourTime()
    -- quarter hours, and an existing event's own minutes if they're something else
    wipe(f.minutes)
    for m = 0, 45, 15 do f.minutes[#f.minutes + 1] = m end
    if t.min % 15 ~= 0 then
      f.minutes[#f.minutes + 1] = t.min
      table.sort(f.minutes)
    end
    f.hour:SetValue(t.hour)
    f.minute:SetValue(t.min)
  end
  local function SetTime(hour, minute)
    local t = TLN.ServerDate("*t", f.start)
    t.hour, t.min, t.sec = hour or t.hour, minute or t.min, 0
    f.start = TLN.ServerTime(t)
    ShowYourTime()
  end
  W.FieldLabel(v, "Day", 0, -88)
  f.day = W.DayPicker(v, 216, function(at)
    f.start = at
    ShowYourTime()
  end)
  f.day:SetPoint("TOPLEFT", 0, -104)
  W.FieldLabel(v, "Start (server time)", 236, -88)
  f.yours = W.Label(v, 10, W.MUTED)
  f.yours:SetPoint("TOPLEFT", 236, -130)
  f.hour = W.Dropdown(v, HOURS, TWO_DIGITS, 62, nil, function(h) SetTime(h, nil) end)
  f.hour:SetPoint("TOPLEFT", 236, -104)
  local colon = W.Label(v, 14)
  colon:SetPoint("LEFT", f.hour, "RIGHT", 3, 0)
  colon:SetText(":")
  f.minute = W.Dropdown(v, f.minutes, TWO_DIGITS, 62, nil, function(m) SetTime(nil, m) end)
  f.minute:SetPoint("LEFT", f.hour, "RIGHT", 12, 0)
  W.FieldLabel(v, "Length", 390, -88)
  f.duration = W.Dropdown(v, EV.DURATIONS, DURATION_LABEL, 110)
  f.duration:SetPoint("TOPLEFT", 390, -104)
  f.ShowTime = ShowTime
  -- Repeating: only when creating an event (a repeating event's dates are changed with "Apply to")
  f.everyLabel = W.FieldLabel(v, "Repeat", 516, -88)
  f.every = W.Dropdown(v, EV.REPEATS, EV.REPEAT_LABEL, 142)
  f.every:SetPoint("TOPLEFT", 516, -104)

  W.FieldLabel(v, "How many do you need? Leave at 0 if it doesn't matter.", 0, -142)
  f.tank = NumberInput(v, 0, -158, "tanks")
  f.healer = NumberInput(v, 120, -158, "healers")
  f.dps = NumberInput(v, 250, -158, "DPS")
  W.FieldLabel(v, "Sign-ups close", 390, -142)
  f.closes = W.Dropdown(v, EV.CLOSES, EV.CLOSES_LABEL, 130)
  f.closes:SetPoint("TOPLEFT", 390, -158)
  -- Attunement needed: filled in from the attunements in use when the form opens.
  W.FieldLabel(v, "Needs attunement", 530, -142)
  f.attuneValues, f.attuneLabels = { "" }, { [""] = "Nothing" }
  f.attune = W.Dropdown(v, f.attuneValues, f.attuneLabels, 128)
  f.attune:SetPoint("TOPLEFT", 530, -158)

  W.FieldLabel(v, "Details", 0, -196)
  f.desc = W.MultiInput(v, 658, 200, "What to bring, where to meet, anything else", 500)
  f.desc.box:SetPoint("TOPLEFT", 0, -212)

  f.error = W.Label(v, 12)
  f.error:SetPoint("BOTTOMLEFT", 430, 6)
  f.save = W.Button(v, "Create event", 120, function()
    local fields = {
      title = f.title:GetText(), kind = f.kind.value, start = f.start, duration = f.duration.value,
      desc = f.desc:GetText(), closes = f.closes.value, attune = f.attune.value,
      need = { tank = tonumber(f.tank:GetText()), healer = tonumber(f.healer:GetText()), dps = tonumber(f.dps:GetText()) },
    }
    local e, err
    if not f.id and f.every.value > 0 then
      -- a new repeating event: the series makes its dates
      fields.every = f.every.value
      local s, firstId = EV.SaveSeries(nil, fields)
      if not s then f.error:SetText(firstId or "") return end
      Tab:ShowDetail(firstId)
      return
    elseif f.series and f.apply.value == "later" then
      local s, firstId = EV.SaveSeries(f.series, fields, f.originalStart)
      if not s then f.error:SetText(firstId or "") return end
      Tab:ShowDetail(EV.Get(firstId) and firstId or nil)
      return
    end
    e, err = EV.Save(f.id, fields)
    if not e then f.error:SetText(err or "") return end
    Tab:ShowDetail(e.id)
  end, true)
  f.save:SetPoint("BOTTOMLEFT", 0, 0)
  local cancel = W.Button(v, "Cancel", 80, function() Tab:Show("list") end)
  cancel:SetPoint("LEFT", f.save, "RIGHT", 8, 0)
  f.apply = W.Dropdown(v, { "one", "later" }, { one = "Change this date only", later = "Change this and later dates" }, 200)
  f.apply:SetPoint("LEFT", cancel, "RIGHT", 8, 0)
end

-- What the picker offers for a type: the raids or the dungeons, or nil for other types.
local function Places(kind)
  return (kind == "raid" and EV.RAIDS) or (kind == "dungeon" and EV.DUNGEONS) or nil
end

-- The picker shows only for a Raid or Dungeon event, listing those; the title moves left into its
-- place otherwise.
function Tab:ShowPicker()
  local f = self.f
  local places = Places(f.kind.value)
  if places then
    wipe(f.pickValues)
    f.pickValues[1] = ""
    for _, p in ipairs(places) do
      f.pickValues[#f.pickValues + 1] = p.id
      f.pickLabels[p.id] = p.name
    end
    f.pickLabel:SetText(f.kind.value == "raid" and "Raid" or "Dungeon")
    self:MatchPicker()
  end
  f.pick:SetShown(places ~= nil)
  f.pickLabel:SetShown(places ~= nil)
  local x = places and (136 + PICK_WIDTH + 16) or 136
  f.titleLabel:SetPoint("TOPLEFT", x, -34)
  f.title:SetPoint("TOPLEFT", x, -50)
  f.title:SetWidth(658 - x)
end

-- Picking one fills in its name as the title, and a raid's attunement and numbers (or clears another raid's).
-- "Something else" clears a title that was just a raid's or dungeon's name, ready for a new one.
function Tab:Pick(id)
  local f = self.f
  local picked, attuneOfARaid = nil, false
  for _, p in ipairs(Places(f.kind.value) or {}) do
    if p.id == id then picked = p end
  end
  for _, raid in ipairs(EV.RAIDS) do
    if raid.attune and raid.attune == f.attune.value then attuneOfARaid = true end
  end
  if picked then
    f.title:SetText(picked.name)
    if picked.attune and TLN.Attunements.Get(picked.attune) then f.attune:SetValue(picked.attune)
    elseif attuneOfARaid then f.attune:SetValue("") end
  else
    local title = f.title:GetText()
    for _, list in ipairs({ EV.RAIDS, EV.DUNGEONS }) do
      for _, p in ipairs(list) do
        if title == p.name then f.title:SetText("") end
      end
    end
    if attuneOfARaid then f.attune:SetValue("") end
    f.title:SetFocus()
  end
  local need = EV.NeedFor(picked, { tank = tonumber(f.tank:GetText()) or 0, healer = tonumber(f.healer:GetText()) or 0,
    dps = tonumber(f.dps:GetText()) or 0 })
  for _, role in ipairs(need and EV.ROLES or {}) do f[role]:SetText(need[role] > 0 and need[role] or "") end
end

-- Keeps the picker on the raid or dungeon the title names (for a raid, the picture it'll get).
function Tab:MatchPicker()
  local f = self.f
  local e = { kind = f.kind.value, title = f.title:GetText(), attune = f.attune.value }
  local found = EV.RaidOf(e) or EV.DungeonOf(e)
  f.pick:SetValue(found and found.id or "")
end

function Tab:OpenForm(id)
  local e = id and EV.Get(id)
  local f = self.f
  f.id = e and e.id or nil
  f.heading:SetText(e and "Edit event" or "Create an event")
  f.save:SetLabel(e and "Save changes" or "Create event")
  f.title:SetText(e and e.title or "")
  f.kind:SetValue(e and e.kind or "raid")
  if e then
    f.start = e.start
  else
    local t = TLN.ServerDate("*t", GetServerTime() + 86400)
    t.hour, t.min, t.sec = 20, 0, 0
    f.start = TLN.ServerTime(t)
  end
  f.ShowTime()
  f.duration:SetValue(e and e.duration or 180)
  if not DURATION_LABEL[f.duration.value] then f.duration:SetValue(180) end
  f.tank:SetText(e and e.need.tank > 0 and e.need.tank or "")
  f.healer:SetText(e and e.need.healer > 0 and e.need.healer or "")
  f.dps:SetText(e and e.need.dps > 0 and e.need.dps or "")
  f.desc:SetText(e and e.desc or "")
  f.closes:SetValue(e and EV.CLOSES_LABEL[e.closes] and e.closes or 0)
  wipe(f.attuneValues)
  f.attuneValues[1] = ""
  for _, a in ipairs(TLN.Attunements.List()) do
    f.attuneValues[#f.attuneValues + 1] = a.id
    f.attuneLabels[a.id] = #a.name <= 16 and a.name or a.short
  end
  local needs = e and TLN.Attunements.Get(e.attune)
  f.attune:SetValue(needs and needs.id or "")
  self:ShowPicker()
  f.every:SetValue(0)
  f.everyLabel:SetShown(not e)
  f.every:SetShown(not e)
  f.series = e and EV.Series(e.series) and e.series or nil
  f.originalStart = e and e.start
  f.apply:SetValue("one")
  f.apply:SetShown(f.series ~= nil)
  f.error:SetText("")
  self:Show("form")
  if not e then f.title:SetFocus() end
end

---------------------------------------------------------------------------

function Tab:Show(view)
  self.view = view
  W.ShowOnly(self.views, view)
  if view == "list" then self:RefreshList() end
end

function Tab:OnShow(view, id)
  if view == "detail" and id then self:ShowDetail(id)
  elseif view == "form" then self:OpenForm(id)
  elseif self.view == "raidgroups" then self:ShowRaidGroups(self.current) -- the window's been opened again
  else self:Show(self.view == "form" and "list" or (self.view or "list")) end
end

function Tab:Refresh()
  if self.view == "list" then self:RefreshList()
  elseif self.view == "detail" then self:ShowDetail(self.current)
  elseif self.view == "standby" then self:RefreshStandby()
  elseif self.view == "raidgroups" and not self.raidGroups:Refresh() then self:ShowDetail(self.current) end
end

UI.RegisterTab("events", {
  label = "Events", order = 20,
  badge = function() return TLN.Events.UnansweredCount() end,
  build = function(frame)
    EV = TLN.Events
    Tab.views = { list = W.View(frame), detail = W.View(frame), form = W.View(frame), standby = W.View(frame),
      raidgroups = W.View(frame) }
    BuildList(Tab.views.list)
    BuildDetail(Tab.views.detail)
    BuildStandby(Tab.views.standby)
    BuildForm(Tab.views.form)
    Tab.raidGroups = UI.BuildRaidGroups(Tab.views.raidgroups, function(id) Tab:ShowDetail(id) end)
    Tab:Show("list")
    return Tab
  end,
})
