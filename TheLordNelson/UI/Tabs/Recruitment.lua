-- The Lord Nelson – guild addon
-- Recruitment tab (officers only): applicants, trials, votes and notes.

local ADDON, ns = ...
local TLN = ns.TLN
local W = ns.W
local UI = ns.UI

local Tab = {}
local RC

local MUTED = "|cffb8c4ce"
local SHOW = { "active", "all" }
local SHOW_LABEL = { active = "Showing: active", all = "Showing: all" }

local function StatusText(r)
  local days = RC.TrialDays(r)
  if days then return "Trial, day " .. days end
  return RC.STATUS_LABEL[r.status]
end

local function VotesText(name)
  local v = RC.Votes(name)
  if #v.yes + #v.no == 0 then return "" end
  return #v.yes .. " yes, " .. #v.no .. " no"
end

local function ClassText(r)
  local t = {}
  if r.level > 0 then t[#t + 1] = r.level end
  if r.class ~= "" then t[#t + 1] = r.class end
  local s = table.concat(t, " ")
  if r.spec ~= "" then s = s .. (s ~= "" and ", " or "") .. r.spec end
  return s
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
  local note = W.Label(v, 11, W.MUTED)
  note:SetPoint("LEFT", Tab.show, "RIGHT", 12, 0)
  note:SetText("Only officers can see this tab.")
  local add = W.Button(v, "Add applicant", 120, function() Tab:OpenForm() end, true)
  add:SetPoint("TOPRIGHT", 0, 0)

  Tab.list = W.PagedList(v, {
    top = -38, rows = 15,
    columns = { { "Name", 8, 116 }, { "Level, class and spec", 128, 150, true }, { "Status", 282, 100 },
      { "Votes", 386, 80 }, { "Where from", 470, 180, true } },
    onClick = function(r) Tab:ShowDetail(r.id) end,
    onScroll = function() Tab:RefreshList() end,
  })
end

function Tab:RefreshList()
  local list = RC.List(self.show.value)
  self.list:SetItems(list, function(c, r)
    c[1]:SetText(r.name)
    c[2]:SetText(ClassText(r))
    c[3]:SetText(r.status == "applied" and (TLN.TECH .. "Applied|r") or StatusText(r))
    c[4]:SetText(VotesText(r.name))
    c[5]:SetText(r.source)
  end)
  self.list.empty:SetText(self.show.value == "all" and "Nobody has applied yet." or "No applicants waiting. Add one with the button above.")
  self.list.footer:SetText(#list .. " applicant(s)" .. self.list:PageText())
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
  W.Line(v, -54)
  d.body = W.ScrollText(v, 650)
  d.body:SetPoint("TOPLEFT", 0, -64)
  d.body:SetPoint("BOTTOMRIGHT", 0, 72)

  local function Current() return RC.Get(Tab.current) end
  local back = W.Button(v, "Back", 70, function() Tab:Show("list") end)
  back:SetPoint("BOTTOMLEFT", 0, 34)
  d.yes = W.Button(v, "Vote yes", 80, function() RC.Vote(Tab.current, "yes") end)
  d.yes:SetPoint("LEFT", back, "RIGHT", 16, 0)
  d.no = W.Button(v, "Vote no", 80, function() RC.Vote(Tab.current, "no") end)
  d.no:SetPoint("LEFT", d.yes, "RIGHT", 8, 0)
  local whisper = W.Button(v, "Whisper", 80, function() local r = Current() if r then W.Whisper(r.name) end end)
  whisper:SetPoint("LEFT", d.no, "RIGHT", 16, 0)
  local invite = W.Button(v, "Invite to guild", 120, function()
    local r = Current()
    if r then W.Confirm("Send " .. r.name .. " a guild invite?", function() RC.GuildInvite(r.name) end) end
  end)
  invite:SetPoint("LEFT", whisper, "RIGHT", 8, 0)

  local edit = W.Button(v, "Edit", 70, function() Tab:OpenForm(Tab.current) end)
  edit:SetPoint("BOTTOMLEFT", 0, 0)
  d.trial = W.Button(v, "Start trial", 100, function() RC.SetStatus(Tab.current, "trial") end, true)
  d.accept = W.Button(v, "Accept", 80, function() RC.SetStatus(Tab.current, "accepted") end)
  d.decline = W.Button(v, "Decline", 80, function() RC.SetStatus(Tab.current, "declined") end)
  d.reopen = W.Button(v, "Reopen", 80, function() RC.SetStatus(Tab.current, "applied") end)
  d.remove = W.Button(v, "Remove", 80, function()
    local r = Current()
    if r then
      W.Confirm("Remove " .. r.name .. " from recruitment for all officers?", function()
        RC.Delete(r.name)
        Tab:Show("list")
      end)
    end
  end)
  d.edit = edit
end

function Tab:ShowDetail(id)
  local r = id and RC.Get(id)
  if not r then self:Show("list") return end
  self.current = id
  local d = self.d
  d.name:SetText(r.name)
  d.status:SetText(StatusText(r))
  local meta = {}
  local cls = ClassText(r)
  if cls ~= "" then meta[#meta + 1] = (r.level > 0 and "Level " or "") .. cls end
  if r.source ~= "" then meta[#meta + 1] = "from " .. r.source end
  meta[#meta + 1] = "added by " .. (r.author ~= "" and r.author or "?") .. " on " .. TLN.FormatDate(r.added)
  d.meta:SetText(table.concat(meta, "  ·  "))

  local v = RC.Votes(r.name)
  local mine = RC.MyVote(r.name)
  local lines = {}
  if r.status == "trial" and r.trialStart then
    lines[#lines + 1] = TLN.TECH .. "Trial|r   started " .. TLN.FormatDate(r.trialStart) .. ", day " .. RC.TrialDays(r)
  end
  lines[#lines + 1] = TLN.TECH .. "Yes (" .. #v.yes .. ")|r   " .. (#v.yes > 0 and table.concat(v.yes, ", ") or (MUTED .. "none yet|r"))
  lines[#lines + 1] = TLN.TECH .. "No (" .. #v.no .. ")|r   " .. (#v.no > 0 and table.concat(v.no, ", ") or (MUTED .. "none yet|r"))
  lines[#lines + 1] = MUTED .. (mine and ("You voted " .. mine .. ".") or "You haven't voted.") .. "|r"
  local m = TLN.RosterEntry(r.name)
  if m then lines[#lines + 1] = TLN.TECH .. "In the guild|r   " .. m.rank .. (m.online and ", online now" or (", last seen " .. m.seen)) end
  lines[#lines + 1] = ""
  lines[#lines + 1] = TLN.TECH .. "Notes|r"
  lines[#lines + 1] = r.notes ~= "" and r.notes or (MUTED .. "No notes yet. Use Edit to add some.|r")
  d.body:SetText(table.concat(lines, "\n"))

  -- Status buttons depend on where they are in the process.
  local show = {
    trial = r.status == "applied",
    accept = r.status == "applied" or r.status == "trial",
    decline = r.status == "applied" or r.status == "trial",
    reopen = r.status == "accepted" or r.status == "declined",
    remove = true,
  }
  local prev = d.edit
  for _, key in ipairs({ "trial", "accept", "decline", "reopen", "remove" }) do
    local b = d[key]
    b:ClearAllPoints()
    b:SetShown(show[key])
    if show[key] then
      b:SetPoint("LEFT", prev, "RIGHT", 8, 0)
      prev = b
    end
  end
  self:Show("detail")
end

---------------------------------------------------------------------------
-- Add / edit
---------------------------------------------------------------------------

local function BuildForm(v)
  local f = {}
  Tab.f = f
  f.heading = W.Label(v, 16, W.TECH)
  f.heading:SetPoint("TOPLEFT", 0, -2)

  W.FieldLabel(v, "Character name", 0, -34)
  f.name = W.Input(v, 170, "e.g. Newrecruit", 48)
  f.name:SetPoint("TOPLEFT", 0, -50)
  W.FieldLabel(v, "Level", 186, -34)
  f.level = W.Input(v, 50, "", 3)
  f.level:SetNumeric(true)
  f.level:SetPoint("TOPLEFT", 186, -50)
  W.FieldLabel(v, "Class", 252, -34)
  f.class = W.Input(v, 140, "e.g. Priest", 30)
  f.class:SetPoint("TOPLEFT", 252, -50)
  W.FieldLabel(v, "Spec", 408, -34)
  f.spec = W.Input(v, 250, "e.g. Holy", 40)
  f.spec:SetPoint("TOPLEFT", 408, -50)

  W.FieldLabel(v, "Where did they come from?", 0, -88)
  f.source = W.Input(v, 400, "e.g. Trade chat, or a friend of Hardyy", 60)
  f.source:SetPoint("TOPLEFT", 0, -104)
  W.FieldLabel(v, "Status", 416, -88)
  f.status = W.Dropdown(v, { "applied", "trial", "accepted", "declined" },
    { applied = "Applied", trial = "On trial", accepted = "Accepted", declined = "Declined" }, 140)
  f.status:SetPoint("TOPLEFT", 416, -104)

  W.FieldLabel(v, "Notes (only officers see these)", 0, -142)
  f.notes = W.MultiInput(v, 658, 230, "How they play, who they know, how the trial is going", 800)
  f.notes.box:SetPoint("TOPLEFT", 0, -158)

  f.error = W.Label(v, 12)
  f.error:SetPoint("BOTTOMLEFT", 220, 6)
  f.save = W.Button(v, "Add applicant", 120, function()
    local r, err = RC.Save({ name = f.name:GetText(), level = f.level:GetText(), class = f.class:GetText(),
      spec = f.spec:GetText(), source = f.source:GetText(), status = f.status.value, notes = f.notes:GetText() })
    if not r then f.error:SetText(err or "") return end
    Tab:ShowDetail(r.id)
  end, true)
  f.save:SetPoint("BOTTOMLEFT", 0, 0)
  local cancel = W.Button(v, "Cancel", 80, function() Tab:Show("list") end)
  cancel:SetPoint("LEFT", f.save, "RIGHT", 8, 0)
end

-- id: edit an applicant; name: start a new one with this name filled in.
function Tab:OpenForm(id, name)
  local r = id and RC.Get(id)
  local f = self.f
  f.heading:SetText(r and ("Edit " .. r.name) or "Add an applicant")
  f.save:SetLabel(r and "Save changes" or "Add applicant")
  f.name:SetText(r and r.name or (name and TLN.Pretty(name)) or "")
  -- The name is the record's key, so it can't change once added.
  if f.name.SetEnabled then f.name:SetEnabled(not r) end
  f.level:SetText(r and r.level > 0 and tostring(r.level) or "")
  f.class:SetText(r and r.class or "")
  f.spec:SetText(r and r.spec or "")
  f.source:SetText(r and r.source or "")
  f.status:SetValue(r and r.status or "applied")
  f.notes:SetText(r and r.notes or "")
  f.error:SetText("")
  self:Show("form")
  if not r and not name then f.name:SetFocus() end
end

---------------------------------------------------------------------------

function Tab:Show(view)
  self.view = view
  W.ShowOnly(self.views, view)
  if view == "list" then self:RefreshList() end
end

function Tab:OnShow(view, arg)
  if not TLN.IAmOfficer() then return end
  if view == "detail" and arg then self:ShowDetail(arg)
  elseif view == "form" then self:OpenForm(nil, arg)
  else self:Show(self.view == "form" and "list" or (self.view or "list")) end
end

function Tab:Refresh()
  if self.view == "list" then self:RefreshList()
  elseif self.view == "detail" then self:ShowDetail(self.current) end
end

UI.RegisterTab("recruitment", {
  label = "Recruitment", order = 70,
  visible = function() return TLN.IAmOfficer() end,
  badge = function()
    local n = 0
    for _, r in ipairs(TLN.Recruitment.List("active")) do if r.status == "applied" then n = n + 1 end end
    return TLN.IAmOfficer() and n or 0
  end,
  build = function(frame)
    RC = TLN.Recruitment
    Tab.views = { list = W.View(frame), detail = W.View(frame), form = W.View(frame) }
    BuildList(Tab.views.list)
    BuildDetail(Tab.views.detail)
    BuildForm(Tab.views.form)
    Tab:Show("list")
    return Tab
  end,
})
