-- The Lord Nelson – guild addon
-- Roster tab: guild members merged with their profiles, alts grouped under mains.

local ADDON, ns = ...
local TLN = ns.TLN
local W = ns.W
local UI = ns.UI

local Tab = {}
local PR, AT

local ROLE_FILTERS = { "all", "tank", "healer", "dps" }
local ROLE_FILTER_LABEL = { all = "All roles", tank = "Tanks", healer = "Healers", dps = "DPS" }
-- "Not attuned to" filter: filled in from the attunements in use each time the list is drawn.
local ATT_FILTERS, ATT_FILTER_LABEL = { "any" }, { any = "Any attunement" }

---------------------------------------------------------------------------
-- List
---------------------------------------------------------------------------

-- Tooltips for the columns that show icons.
local function TipLine(icon, text, right, muted)
  local c = muted and W.MUTED or W.WHITE
  GameTooltip:AddDoubleLine((icon and ("|T" .. icon .. ":14:14|t ") or "") .. text, right or "", 1, 1, 1, c[1], c[2], c[3])
end

-- Every profession, primary ones first, with skill.
local function ProfsTip(cell, name)
  local p = PR.Get(name)
  local primary, secondary = PR.PrimaryProfs(p), PR.SecondaryProfs(p)
  if #primary + #secondary == 0 then return end
  GameTooltip:SetOwner(cell, "ANCHOR_RIGHT")
  GameTooltip:AddLine("Professions", W.TECH[1], W.TECH[2], W.TECH[3])
  for _, list in ipairs({ primary, secondary }) do
    for _, x in ipairs(list) do
      TipLine(PR.ProfIcon(x), x.n, (x.s and x.s > 0) and (x.s .. (x.m and x.m > 0 and (" / " .. x.m) or "")) or "")
    end
  end
  GameTooltip:Show()
end

-- Every attunement in use, and whether they have it.
local function AttTip(cell, name)
  local list = AT.List()
  if #list == 0 then return end
  local known = AT.ShortText(name) ~= nil
  GameTooltip:SetOwner(cell, "ANCHOR_RIGHT")
  GameTooltip:AddLine("Attunements", W.TECH[1], W.TECH[2], W.TECH[3])
  for _, a in ipairs(list) do
    local yes = AT.Status(name, a.id) == true
    TipLine(AT.Icon(a), a.name, not known and "Not known" or yes and "Attuned" or "Not attuned", not yes)
  end
  if not known then GameTooltip:AddLine("Known once they log in with the addon.", W.MUTED[1], W.MUTED[2], W.MUTED[3], true) end
  GameTooltip:Show()
end

local function BuildMain(v)
  Tab.search = W.Input(v, 170, "Name, class, profession", 40)
  Tab.search:SetPoint("TOPLEFT", 0, 0)
  Tab.search.onChange = function() Tab.list.offset = 0 Tab:RefreshMain() end
  Tab.role = W.Dropdown(v, ROLE_FILTERS, ROLE_FILTER_LABEL, 100, nil, function()
    Tab.list.offset = 0
    Tab:RefreshMain()
  end)
  Tab.role:SetPoint("LEFT", Tab.search, "RIGHT", 8, 0)
  Tab.att = W.Dropdown(v, ATT_FILTERS, ATT_FILTER_LABEL, 124, nil, function()
    Tab.list.offset = 0
    Tab:RefreshMain()
  end)
  Tab.att:SetPoint("LEFT", Tab.role, "RIGHT", 8, 0)
  Tab.online = W.Toggle(v, "Online only", function() Tab.list.offset = 0 Tab:RefreshMain() end)
  Tab.online:SetPoint("LEFT", Tab.att, "RIGHT", 12, 0)
  local mine = W.Button(v, "Edit my profile", 120, function() Tab:OpenForm() end, true)
  mine:SetPoint("TOPRIGHT", 0, 0)
  local attune = W.Button(v, "Attunements", 100, function() Tab:Show("attune") end)
  attune:SetPoint("BOTTOMRIGHT", 0, 0)
  local export = W.Button(v, "Export", 70, function()
    TLN.Export.Show("Roster", function(fmt) return TLN.Export.Roster(fmt) end)
  end)
  export:SetPoint("RIGHT", attune, "LEFT", -8, 0)

  Tab.list = W.PagedList(v, {
    top = -38, rows = 15,
    columns = {
      { "Name", 8, 110 }, { "Rank", 122, 78, true }, { "Level and class", 204, 94, true },
      { "Role", 302, 44 }, { "Professions", 350, 100, true }, { "Attuned", 454, 88 }, { "Attends", 546, 46 },
      { "Last seen", 596, 60, true },
    },
    onClick = function(m) Tab:ShowDetail(m.key) end,
    onScroll = function() Tab:RefreshMain() end,
    -- Professions (primary ones) and Attuned show icons; hovering them lists everything in words.
    hotColumns = { [5] = true, [6] = true },
    onCellEnter = function(cell, it, n)
      if n == 5 then ProfsTip(cell, it.m.name) else AttTip(cell, it.m.name) end
    end,
  })
end

local function Matches(m, p, q)
  if q == "" then return true end
  local function has(s) return s and s ~= "" and strlower(s):find(q, 1, true) end
  return has(m.name) or has(m.class) or has(m.rank) or has(m.zone)
    or (p and (has(p.spec) or has(p.main) or has(PR.ProfsText(p))))
end

-- Fills the "Not attuned to" choices from the attunements in use (they can change at any time).
local function FillAttFilter()
  wipe(ATT_FILTERS)
  ATT_FILTERS[1] = "any"
  for _, a in ipairs(AT.List()) do
    ATT_FILTERS[#ATT_FILTERS + 1] = a.id
    ATT_FILTER_LABEL[a.id] = "Not attuned: " .. a.short
  end
  if not AT.Get(Tab.att.value) then Tab.att:SetValue("any") else Tab.att:SetValue(Tab.att.value) end
end

-- A dot after the name of someone online with the addon: green, or yellow for an older version.
local function AddonDot(name)
  local ver, older = TLN.Sync.UserVersion(name)
  if not ver then return "" end
  return " |TInterface\\FriendsFrame\\StatusIcon-" .. (older and "Away" or "Online") .. ":0|t"
end

local function AttText(name)
  local t = AT.Icons(name)
  if t == nil then return "|cffb8c4ceUnknown|r" end
  return t
end

function Tab:RefreshMain()
  FillAttFilter()
  local q = strlower(self.search:GetText() or "")
  local role, onlineOnly, att = self.role.value, self.online:GetChecked(), self.att.value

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
    if att ~= "any" and AT.Status(m.name, att) == true then return false end -- shows no and unknown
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
  local withAddon = 0
  for _, m in ipairs(TLN.rosterList) do
    if m.online then online = online + 1 end
    if m.online and TLN.Sync.UserVersion(m.name) then withAddon = withAddon + 1 end
  end

  self.list:SetItems(items, function(cells, it)
    local m, p = it.m, PR.Get(it.m.name)
    cells[1]:SetText((it.alt and ("   |cffb8c4ce" .. m.name .. "|r") or m.name) .. (m.online and AddonDot(m.name) or ""))
    cells[2]:SetText(m.rank)
    cells[3]:SetText((m.level > 0 and (m.level .. " ") or "") .. m.class)
    cells[4]:SetText(p and p.role ~= "" and PR.ROLE_LABEL[p.role] or "")
    cells[5]:SetText(PR.ProfIcons(p)) -- primary professions only: no cooking, fishing or first aid
    cells[6]:SetText(AttText(m.name))
    cells[7]:SetText(it.alt and "" or TLN.Events.AttendanceText(m.name))
    cells[8]:SetText(m.seen)
    if m.online then cells[8]:SetTextColor(W.TECH[1], W.TECH[2], W.TECH[3]) end
  end)
  if not IsInGuild() then
    self.list.empty:SetText("You're not in a guild.")
  elseif #TLN.rosterList == 0 then
    self.list.empty:SetText("Loading the guild roster...")
  else
    self.list.empty:SetText("Nobody matches.")
  end
  self.list.footer:SetText(string.format("%d members  ·  %d online  ·  %d running the addon", #TLN.rosterList, online, withAddon)
    .. self.list:PageText())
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
    local ver, older = TLN.Sync.UserVersion(m.name)
    if m.online and ver then meta[#meta + 1] = "Addon " .. ver .. (older and ", older than yours" or "") .. AddonDot(m.name) end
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
  local att = {}
  for _, a in ipairs(AT.List()) do
    local st = AT.Status(self.currentName, a.id)
    att[#att + 1] = a.name .. ": " .. (st == true and (TLN.TECH .. "yes|r") or st == false and "no" or "|cffb8c4ceunknown|r")
  end
  if #att > 0 then add(Field("Attunements", table.concat(att, "   "))) end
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
  f.main = W.Input(v, 200, "Leave blank for your main", 24)
  f.main:SetPoint("TOPLEFT", 0, -50)
  W.FieldLabel(v, "Role", 216, -34)
  f.role = W.Dropdown(v, PR.ROLES, PR.ROLE_LABEL, 110)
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
-- Attunements: what's checked. Everyone can look; officers change it.
---------------------------------------------------------------------------

local function BuildAttune(v)
  local intro = W.Label(v, 12, W.MUTED)
  intro:SetPoint("TOPLEFT", 0, -2)
  intro:SetWidth(658)
  intro:SetText("Each member's addon checks their own character for a completed quest, an item in their bags, "
    .. "or an achievement. Any one is enough. Click a raid to change what's checked.")
  Tab.attList = W.PagedList(v, {
    top = -44, rows = 12, height = 356,
    columns = { { "Raid", 8, 170 }, { "Short", 182, 56 }, { "What's checked", 242, 340, true }, { "You", 586, 70 } },
    onClick = function(a) if TLN.IAmOfficer() then Tab:OpenAttuneForm(a.id) end end,
    onScroll = function() Tab:RefreshAttune() end,
  })
  local back = W.Button(v, "Back", 70, function() Tab:Show("main") end)
  back:SetPoint("BOTTOMLEFT", 0, 0)
  Tab.attAdd = W.Button(v, "Add a raid", 100, function() Tab:OpenAttuneForm() end, true)
  Tab.attAdd:SetPoint("BOTTOMRIGHT", 0, 0)
  Tab.attRestore = W.Button(v, "Bring back built-in raids", 180, function()
    AT.RestoreBuiltIn()
  end)
  Tab.attRestore:SetPoint("RIGHT", Tab.attAdd, "LEFT", -8, 0)
end

function Tab:RefreshAttune()
  local list = AT.List()
  self.attList:SetItems(list, function(c, a)
    c[1]:SetText(a.name)
    c[2]:SetText(a.short)
    c[3]:SetText(AT.ChecksText(a))
    c[4]:SetText(AT.Check(a) and (TLN.TECH .. "Attuned|r") or "Not yet")
  end)
  self.attList.empty:SetText("No raids are checked. Officers can add one.")
  local officer = TLN.IAmOfficer()
  self.attList.footer:SetText(officer and "Click a raid to change it." or "Only officers can change these.")
  self.attAdd:SetShown(officer)
  self.attRestore:SetShown(officer and #AT.Hidden() > 0)
end

-- Adds a shift-clicked quest or item's id to a box's list.
local function AddId(max)
  return function(box, _, id) box:SetText(AT.IdList(box:GetText() .. "," .. id, max)) end
end

local function BuildAttuneForm(v)
  local f = {}
  Tab.af = f
  f.heading = W.Label(v, 16, W.TECH)
  f.heading:SetPoint("TOPLEFT", 0, -2)

  W.FieldLabel(v, "Raid", 0, -34)
  f.name = W.Input(v, 300, "e.g. Blackwing Lair", 40)
  f.name:SetPoint("TOPLEFT", 0, -50)
  W.FieldLabel(v, "Short name", 316, -34)
  f.short = W.Input(v, 90, "e.g. BWL", 8)
  f.short:SetPoint("TOPLEFT", 316, -50)

  W.FieldLabel(v, "Quests: any one completed counts (ids, separated by commas)", 0, -88)
  f.quests = W.Input(v, 658, "e.g. 7761", 200)
  f.quests:SetPoint("TOPLEFT", 0, -104)
  W.AcceptLinks(f.quests, { quest = true }, AddId(AT.MAX_QUESTS))
  W.FieldLabel(v, "Items: carrying any one in your bags counts", 0, -142)
  f.items = W.Input(v, 400, "e.g. 16309", 120)
  f.items:SetPoint("TOPLEFT", 0, -158)
  W.AcceptLinks(f.items, { item = true }, AddId(AT.MAX_ITEMS))
  W.FieldLabel(v, "Achievement", 416, -142)
  f.achievement = W.Input(v, 120, "id", 10)
  f.achievement:SetPoint("TOPLEFT", 416, -158)
  W.AcceptLinks(f.achievement, { achievement = true }, function(box, _, id) box:SetText(tostring(id)) end)

  local note = W.Label(v, 12, W.MUTED)
  note:SetPoint("TOPLEFT", 0, -198)
  note:SetWidth(658)
  note:SetText("Click in a box, then shift-click a quest in your quest log, an item or an achievement to add its id. "
    .. "Type " .. TLN.TECH .. "/tln attune quests|r to list the ids of the quests in your log, and "
    .. TLN.TECH .. "/tln attune|r to see which check passes for you.")

  f.error = W.Label(v, 12)
  f.error:SetPoint("BOTTOMLEFT", 200, 6)
  local save = W.Button(v, "Save", 100, function()
    local r, err = AT.Save(Tab.attEditing, { name = f.name:GetText(), short = f.short:GetText(), quests = f.quests:GetText(),
      items = f.items:GetText(), achievement = f.achievement:GetText() })
    if not r then f.error:SetText(err or "") return end
    Tab:Show("attune")
  end, true)
  save:SetPoint("BOTTOMLEFT", 0, 0)
  local cancel = W.Button(v, "Cancel", 80, function() Tab:Show("attune") end)
  cancel:SetPoint("LEFT", save, "RIGHT", 8, 0)
  f.remove = W.Button(v, "Remove", 80, function()
    local a = AT.Get(Tab.attEditing)
    if a then
      W.Confirm("Stop checking " .. a.name .. " for everyone?", function()
        AT.Remove(a.id)
        Tab:Show("attune")
      end)
    end
  end)
  f.remove:SetPoint("BOTTOMRIGHT", 0, 0)
end

function Tab:OpenAttuneForm(id)
  if not TLN.IAmOfficer() then return end
  local a = id and AT.Get(id)
  self.attEditing = a and a.id or nil
  local f = self.af
  f.heading:SetText(a and ("Change " .. a.name) or "Add a raid")
  f.name:SetText(a and a.name or "")
  f.short:SetText(a and a.short or "")
  f.quests:SetText(a and a.quests or "")
  f.items:SetText(a and a.items or "")
  f.achievement:SetText(a and a.achievement > 0 and tostring(a.achievement) or "")
  f.remove:SetShown(a ~= nil)
  f.error:SetText("")
  self:Show("attuneForm")
  if not a then f.name:SetFocus() end
end

---------------------------------------------------------------------------

function Tab:Show(view)
  self.view = view
  W.ShowOnly(self.views, view)
  if view == "main" then self:RefreshMain()
  elseif view == "attune" then self:RefreshAttune() end
end

function Tab:OnShow(view, key)
  if IsInGuild() and C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() end
  if view == "detail" and key then self:ShowDetail(key)
  elseif view == "attune" then self:Show("attune")
  else self:Show(self.view == "attuneForm" and "attune" or (self.view or "main")) end
end

function Tab:Refresh()
  if self.view == "main" then self:RefreshMain()
  elseif self.view == "attune" then self:RefreshAttune()
  elseif self.view == "detail" then self:ShowDetail(self.current) end
end

UI.RegisterTab("roster", {
  label = "Roster", order = 40,
  build = function(frame)
    PR, AT = TLN.Profiles, TLN.Attunements
    Tab.views = { main = W.View(frame), detail = W.View(frame), form = W.View(frame), attune = W.View(frame),
      attuneForm = W.View(frame) }
    BuildMain(Tab.views.main)
    BuildDetail(Tab.views.detail)
    BuildForm(Tab.views.form)
    BuildAttune(Tab.views.attune)
    BuildAttuneForm(Tab.views.attuneForm)
    Tab:Show("main")
    return Tab
  end,
})
