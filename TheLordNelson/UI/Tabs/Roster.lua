-- The Lord Nelson – guild addon
-- Roster tab: guild members merged with their profiles, alts grouped under mains.

local ADDON, ns = ...
local TLN = ns.TLN
local W = ns.W
local UI = ns.UI

local Tab = {}
local PR

local ROLE_FILTERS = { "all", "tank", "healer", "dps" }
local ROLE_FILTER_LABEL = { all = "All roles", tank = "Tanks", healer = "Healers", dps = "DPS" }

---------------------------------------------------------------------------
-- List
---------------------------------------------------------------------------

local function BuildMain(v)
  Tab.search = W.Input(v, 200, "Search name, class, profession", 40)
  Tab.search:SetPoint("TOPLEFT", 0, 0)
  Tab.search.onChange = function() Tab.list.offset = 0 Tab:RefreshMain() end
  Tab.role = W.Cycle(v, ROLE_FILTERS, ROLE_FILTER_LABEL, 110, nil, function()
    Tab.list.offset = 0
    Tab:RefreshMain()
  end)
  Tab.role:SetPoint("LEFT", Tab.search, "RIGHT", 8, 0)
  Tab.online = W.Toggle(v, "Online only", function() Tab.list.offset = 0 Tab:RefreshMain() end)
  Tab.online:SetPoint("LEFT", Tab.role, "RIGHT", 12, 0)
  local mine = W.Button(v, "Edit my profile", 120, function() Tab:OpenForm() end, true)
  mine:SetPoint("TOPRIGHT", 0, 0)
  local export = W.Button(v, "Export", 70, function()
    TLN.Export.Show("Roster", function(fmt) return TLN.Export.Roster(fmt) end)
  end)
  export:SetPoint("RIGHT", mine, "LEFT", -8, 0)

  Tab.list = W.PagedList(v, {
    top = -38, rows = 15,
    columns = {
      { "Name", 8, 122 }, { "Rank", 134, 90, true }, { "Level and class", 228, 104, true },
      { "Role", 336, 58 }, { "Professions", 398, 122, true }, { "Attends", 524, 50 }, { "Last seen", 578, 76, true },
    },
    onClick = function(m) Tab:ShowDetail(m.key) end,
    onScroll = function() Tab:RefreshMain() end,
  })
end

local function Matches(m, p, q)
  if q == "" then return true end
  local function has(s) return s and s ~= "" and strlower(s):find(q, 1, true) end
  return has(m.name) or has(m.class) or has(m.rank) or has(m.zone)
    or (p and (has(p.spec) or has(p.main) or has(PR.ProfsText(p))))
end

function Tab:RefreshMain()
  local q = strlower(self.search:GetText() or "")
  local role, onlineOnly = self.role.value, self.online:GetChecked()

  -- Group alts under their main when the main is in the guild.
  local byKey, groups, order = {}, {}, {}
  for _, m in ipairs(TLN.rosterList) do byKey[m.key] = m end
  for _, m in ipairs(TLN.rosterList) do
    local mk = PR.MainKey(m.name)
    -- Only group under a main that is itself a main (ignores alt-of-an-alt chains).
    if mk ~= m.key and byKey[mk] and PR.MainKey(byKey[mk].name) == mk then
      groups[mk] = groups[mk] or { alts = {} }
      table.insert(groups[mk].alts, m)
    else
      groups[m.key] = groups[m.key] or { alts = {} }
      groups[m.key].main = m
      order[#order + 1] = m.key
    end
  end

  local function GroupOnline(g)
    if g.main.online then return true end
    for _, a in ipairs(g.alts) do if a.online then return true end end
    return false
  end
  table.sort(order, function(a, b)
    local ga, gb = groups[a], groups[b]
    local oa, ob = GroupOnline(ga), GroupOnline(gb)
    if oa ~= ob then return oa end
    return a < b
  end)

  local items, shown, online = {}, 0, 0
  local function Keep(m)
    local p = PR.Get(m.name)
    if onlineOnly and not m.online then return false end
    if role ~= "all" and not (p and p.role == role) then return false end
    return Matches(m, p, q)
  end
  for _, k in ipairs(order) do
    local g = groups[k]
    table.sort(g.alts, function(a, b) return a.key < b.key end)
    local keepMain = Keep(g.main)
    local alts = {}
    for _, a in ipairs(g.alts) do if Keep(a) then alts[#alts + 1] = a end end
    if keepMain or #alts > 0 then
      items[#items + 1] = { m = g.main, key = g.main.key }
      for _, a in ipairs(alts) do items[#items + 1] = { m = a, key = a.key, alt = true } end
    end
  end
  for _, m in ipairs(TLN.rosterList) do if m.online then online = online + 1 end end

  self.list:SetItems(items, function(cells, it)
    local m, p = it.m, PR.Get(it.m.name)
    cells[1]:SetText(it.alt and ("   |cffb8c4ce" .. m.name .. "|r") or m.name)
    cells[2]:SetText(m.rank)
    cells[3]:SetText((m.level > 0 and (m.level .. " ") or "") .. m.class)
    cells[4]:SetText(p and p.role ~= "" and PR.ROLE_LABEL[p.role] or "")
    cells[5]:SetText(PR.ProfsText(p))
    cells[6]:SetText(it.alt and "" or TLN.Events.AttendanceText(m.name))
    cells[7]:SetText(m.seen)
    if m.online then cells[7]:SetTextColor(W.TECH[1], W.TECH[2], W.TECH[3]) end
  end)
  if not IsInGuild() then
    self.list.empty:SetText("You're not in a guild.")
  elseif #TLN.rosterList == 0 then
    self.list.empty:SetText("Loading the guild roster...")
  else
    self.list.empty:SetText("Nobody matches.")
  end
  self.list.footer:SetText(string.format("%d members  ·  %d online", #TLN.rosterList, online) .. self.list:PageText())
end

---------------------------------------------------------------------------
-- Member detail
---------------------------------------------------------------------------

local function BuildDetail(v)
  local d = {}
  Tab.d = d
  d.name = W.Label(v, 20)
  d.name:SetPoint("TOPLEFT", 0, -2)
  d.meta = W.Label(v, 12, W.MUTED)
  d.meta:SetPoint("TOPLEFT", 0, -32)
  W.Line(v, -52)
  d.body = W.ScrollText(v, 650)
  d.body:SetPoint("TOPLEFT", 0, -62)
  d.body:SetPoint("BOTTOMRIGHT", 0, 36)

  local back = W.Button(v, "Back", 70, function() Tab:Show("main") end)
  back:SetPoint("BOTTOMLEFT", 0, 0)
  d.whisper = W.Button(v, "Whisper", 80, function() W.Whisper(Tab.currentName) end)
  d.whisper:SetPoint("LEFT", back, "RIGHT", 8, 0)
  d.invite = W.Button(v, "Invite to group", 120, function() W.Invite(Tab.currentName) end)
  d.invite:SetPoint("LEFT", d.whisper, "RIGHT", 8, 0)
  d.edit = W.Button(v, "Edit my profile", 120, function() Tab:OpenForm() end, true)
  d.edit:SetPoint("LEFT", d.invite, "RIGHT", 8, 0)
end

local function Field(label, value)
  if not value or value == "" then return nil end
  return TLN.TECH .. label .. "|r  " .. value
end

function Tab:ShowDetail(key)
  local m
  for _, x in ipairs(TLN.rosterList) do if x.key == key then m = x end end
  local p = PR.Get(key)
  if not m and not p then self:Show("main") return end
  self.current = key
  self.currentName = (m and m.full) or (p and p.name)
  local d = self.d
  d.name:SetText((m and m.name) or p.name)

  local meta = {}
  if m then
    meta[#meta + 1] = m.rank
    meta[#meta + 1] = "Level " .. m.level .. " " .. m.class
    meta[#meta + 1] = m.online and ("Online" .. (m.zone ~= "" and (" in " .. m.zone) or "")) or ("Last seen " .. m.seen)
  else
    meta[#meta + 1] = "Not in the guild roster"
  end
  d.meta:SetText(table.concat(meta, "  ·  "))

  local lines = {}
  local function add(s) if s then lines[#lines + 1] = s end end
  if p then
    add(Field("Role", p.role ~= "" and PR.ROLE_LABEL[p.role] or nil))
    add(Field("Spec", p.spec))
    if p.main ~= "" then add(Field("Alt of", p.main)) end
    local alts = PR.AltsOf(p.main ~= "" and p.main or p.name)
    if p.main == "" and #alts > 0 then add(Field("Alts", table.concat(alts, ", "))) end
    add(Field("Available", p.availability))
    add(Field("Professions", PR.ProfsText(p)))
    add(Field("About", p.about))
  end
  local attended, total = TLN.Events.AttendanceFor(self.currentName, TLN.Events.ATTENDANCE_DAYS)
  if total > 0 then
    add(Field("Attendance", string.format("%d of %d events in the last %d days (%d%%), alts included",
      attended, total, TLN.Events.ATTENDANCE_DAYS, math.floor(attended / total * 100 + 0.5))))
  end
  local loot = TLN.Loot.ForPlayer(self.currentName)
  if #loot > 0 then
    local items = {}
    for i = 1, math.min(4, #loot) do items[i] = TLN.Loot.ItemText(loot[i]) end
    add(Field("Loot", string.format("%d item(s) in the last %d days, alts included: %s%s", #loot, TLN.Loot.HISTORY_DAYS,
      table.concat(items, ", "), #loot > 4 and ", ..." or "")))
  end
  local rec = TLN.IAmOfficer() and TLN.Recruitment.Get(self.currentName)
  if rec then
    local days = TLN.Recruitment.TrialDays(rec)
    add(Field("Recruitment", (days and ("On trial, day " .. days) or TLN.Recruitment.STATUS_LABEL[rec.status])
      .. " (officers only, see the Recruitment tab)"))
  end
  if p then
    add("|cffb8c4ceProfile updated " .. TLN.FormatDate(p.updated) .. "|r")
  else
    add("|cffb8c4ceNo profile yet. Profiles appear once a member logs in with the addon.|r")
  end
  d.body:SetText(table.concat(lines, "\n\n"))

  local isMe = key == TLN.MyKey()
  d.whisper:SetShown(not isMe)
  d.invite:SetShown(not isMe)
  d.edit:SetShown(isMe)
  self:Show("detail")
end

---------------------------------------------------------------------------
-- Edit my profile
---------------------------------------------------------------------------

local function BuildForm(v)
  local f = {}
  Tab.f = f
  local heading = W.Label(v, 16, W.TECH)
  heading:SetPoint("TOPLEFT", 0, -2)
  heading:SetText("Your profile")

  W.FieldLabel(v, "Is this an alt? Main's name", 0, -34)
  f.main = W.Input(v, 200, "Leave blank if this is your main", 24)
  f.main:SetPoint("TOPLEFT", 0, -50)
  W.FieldLabel(v, "Role", 216, -34)
  f.role = W.Cycle(v, PR.ROLES, PR.ROLE_LABEL, 110)
  f.role:SetPoint("TOPLEFT", 216, -50)
  W.FieldLabel(v, "Spec", 342, -34)
  f.spec = W.Input(v, 316, "e.g. Holy, Feral tank", 40)
  f.spec:SetPoint("TOPLEFT", 342, -50)

  W.FieldLabel(v, "When are you usually on?", 0, -88)
  f.availability = W.Input(v, 658, "e.g. Weeknights after 8pm, most of Sunday", 80)
  f.availability:SetPoint("TOPLEFT", 0, -104)
  W.FieldLabel(v, "About you", 0, -142)
  f.about = W.Input(v, 658, "Anything the guild should know", 200)
  f.about:SetPoint("TOPLEFT", 0, -158)

  W.FieldLabel(v, "Professions", 0, -196)
  f.profs = W.Label(v, 12)
  f.profs:SetPoint("TOPLEFT", 0, -214)
  f.profs:SetWidth(658)
  local note = W.Label(v, 11, W.MUTED)
  note:SetPoint("TOPLEFT", 0, -236)
  note:SetWidth(658)
  note:SetText("Class, level and professions update from the game automatically. Your profile is shared with the guild.")

  f.error = W.Label(v, 12)
  f.error:SetPoint("BOTTOMLEFT", 220, 6)
  local save = W.Button(v, "Save profile", 120, function()
    local main = f.main:GetText()
    if main ~= "" and not TLN.IsGuildMember(main) then
      f.error:SetText(TLN.Pretty(main) .. " isn't in the guild roster.")
      return
    end
    local r, err = PR.SaveMine({
      main = main, role = f.role.value, spec = f.spec:GetText(),
      availability = f.availability:GetText(), about = f.about:GetText(),
    })
    if not r then f.error:SetText(err or "") return end
    Tab:ShowDetail(TLN.MyKey())
  end, true)
  save:SetPoint("BOTTOMLEFT", 0, 0)
  local cancel = W.Button(v, "Cancel", 80, function() Tab:Show("main") end)
  cancel:SetPoint("LEFT", save, "RIGHT", 8, 0)
end

function Tab:OpenForm()
  PR.RefreshFromGame()
  local p = PR.Mine() or {}
  local f = self.f
  f.main:SetText(p.main or "")
  f.role:SetValue(p.role or "")
  f.spec:SetText(p.spec or "")
  f.availability:SetText(p.availability or "")
  f.about:SetText(p.about or "")
  local profs = PR.ProfsText(p)
  f.profs:SetText(profs ~= "" and profs or "None found yet")
  f.error:SetText("")
  self:Show("form")
end

---------------------------------------------------------------------------

function Tab:Show(view)
  self.view = view
  W.ShowOnly(self.views, view)
  if view == "main" then self:RefreshMain() end
end

function Tab:OnShow(view, key)
  if IsInGuild() and C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() end
  if view == "detail" and key then self:ShowDetail(key) else self:Show(self.view or "main") end
end

function Tab:Refresh()
  if self.view == "main" then self:RefreshMain()
  elseif self.view == "detail" then self:ShowDetail(self.current) end
end

UI.RegisterTab("roster", {
  label = "Roster", order = 40,
  build = function(frame)
    PR = TLN.Profiles
    Tab.views = { main = W.View(frame), detail = W.View(frame), form = W.View(frame) }
    BuildMain(Tab.views.main)
    BuildDetail(Tab.views.detail)
    BuildForm(Tab.views.form)
    Tab:Show("main")
    return Tab
  end,
})
