-- The Lord Nelson – guild addon
-- Roster tab: guild members merged with their profiles, alts grouped under mains.

local ADDON, ns = ...
local TLN = ns.TLN
local W = ns.W
local UI = ns.UI

local Tab = {}
local PR, AT, SP

local ROLE_FILTERS = { "all", "tank", "healer", "dps" }
local ROLE_FILTER_LABEL = { all = "All roles", tank = "Tanks", healer = "Healers", dps = "DPS" }
-- Attunement filter: "has:<id>" shows who's attuned, "<id>" who isn't (or isn't known yet). Filled in
-- from the attunements in use each time the list is drawn.
local ATT_FILTERS, ATT_FILTER_LABEL = { "any" }, { any = "Any attunement" }

-- Sorting: click a column's heading to sort by it, click again to reverse. Each column, by its
-- number, has a key (saved in settings) and the direction its first click sorts in.
local SORTS = {
  { key = "name" }, { key = "rank" }, { key = "level", desc = true }, { key = "role" },
  { key = "profs" }, { key = "attuned", desc = true }, { key = "attends", desc = true }, { key = "seen" },
}
local SORT_COLUMN = {}
for n, s in ipairs(SORTS) do SORT_COLUMN[s.key] = n end
local ROLE_ORDER = { tank = 1, healer = 2, dps = 3 }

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
  Tab.search = W.Search(v, 170, "Name, class, profession", 40)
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
      -- Name is wide enough for a first name and surname, an alt's indent and the addon dot.
      { "Name", 8, 150 }, { "Rank", 162, 72, true }, { "Level and class", 238, 84, true },
      { "Role", 326, 44 }, { "Professions", 374, 64, true }, { "Attuned", 442, 82 }, { "Attends", 528, 48 },
      { "Last seen", 580, 70, true },
    },
    onClick = function(m) Tab:ShowDetail(m.key) end,
    onScroll = function() Tab:RefreshMain() end,
    sortable = { true, true, true, true, true, true, true, true },
    onSort = function(n)
      local s = TLN_DB.settings
      if s.rosterSort == SORTS[n].key then
        s.rosterSortDesc = not s.rosterSortDesc
      else
        s.rosterSort, s.rosterSortDesc = SORTS[n].key, SORTS[n].desc or false
      end
      Tab.list.offset = 0
      Tab:RefreshMain()
    end,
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

-- The attunement a filter value names, and whether it wants those who have it.
local function AttFilter(value)
  local id = value and value:match("^has:(.+)$")
  if id then return id, true end
  return value, false
end

-- Fills the attunement choices from the attunements in use (they can change at any time).
local function FillAttFilter()
  wipe(ATT_FILTERS)
  ATT_FILTERS[1] = "any"
  for _, a in ipairs(AT.List()) do
    ATT_FILTERS[#ATT_FILTERS + 1] = "has:" .. a.id
    ATT_FILTER_LABEL["has:" .. a.id] = "Attuned: " .. a.short
    ATT_FILTERS[#ATT_FILTERS + 1] = a.id
    ATT_FILTER_LABEL[a.id] = "Not attuned: " .. a.short
  end
  if not AT.Get((AttFilter(Tab.att.value))) then Tab.att:SetValue("any") else Tab.att:SetValue(Tab.att.value) end
end

-- A dot after the name of someone online with the addon: green, or yellow for an older version.
local function AddonDot(name)
  local ver, older = TLN.Sync.UserVersion(name)
  if not ver then return "" end
  return " |TInterface\\FriendsFrame\\StatusIcon-" .. (older and "Away" or "Online") .. ":0|t"
end

-- What a member is sorted on for a column; nil (nothing known) always goes last.
local function SortValue(key, m)
  if key == "name" then return m.key end
  if key == "rank" then return m.rankIndex end
  if key == "level" then return m.level end
  if key == "seen" then return m.online and -1 or m.hours end
  if key == "attends" then
    local a, t = TLN.Events.AttendanceFor(m.name)
    return t > 0 and a / t or nil
  end
  local p = PR.Get(m.name)
  if key == "role" then return p and ROLE_ORDER[p.role] end
  if key == "profs" then
    local t = {}
    for _, x in ipairs(PR.PrimaryProfs(p)) do t[#t + 1] = strlower(x.n) end
    table.sort(t)
    return #t > 0 and table.concat(t, ",") or nil
  end
  if key == "attuned" then
    if not p or p.att == nil then return nil end
    local n = 0
    for _, a in ipairs(AT.List()) do
      if AT.Status(m.name, a.id) == true then n = n + 1 end
    end
    return n
  end
end

local function AttText(name)
  local t = AT.Icons(name)
  if t == nil then return "" end -- not known yet: left empty, and the tooltip says so
  return t
end

function Tab:RefreshMain()
  FillAttFilter()
  local q = strlower(self.search:GetText() or "")
  local role, onlineOnly = self.role.value, self.online:GetChecked()
  local att, wantAttuned = AttFilter(self.att.value)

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

  -- Groups sort on their main, except Last seen, which uses whoever in the group was on last.
  local s = TLN_DB.settings
  local col = SORT_COLUMN[s.rosterSort] or SORT_COLUMN.seen
  local key, desc = SORTS[col].key, s.rosterSortDesc and true or false
  local vals = {}
  for _, k in ipairs(order) do
    local g = groups[k]
    local v = SortValue(key, g.main)
    if key == "seen" then
      for _, a in ipairs(g.alts) do
        local av = SortValue(key, a)
        if av and (not v or av < v) then v = av end
      end
    end
    vals[k] = v
  end
  table.sort(order, function(a, b)
    local va, vb = vals[a], vals[b]
    if va ~= vb then
      if va == nil then return false end
      if vb == nil then return true end
      if desc then return va > vb end
      return va < vb
    end
    return a < b
  end)
  self.list:SetSort(col, desc)

  local items, shown, online = {}, 0, 0
  local function Keep(m)
    local p = PR.Get(m.name)
    if onlineOnly and not m.online then return false end
    if role ~= "all" and not (p and p.role == role) then return false end
    if att ~= "any" then
      local has = AT.Status(m.name, att) == true
      if has ~= wantAttuned then return false end -- "not attuned" also shows anyone not known yet
    end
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
    cells[1]:SetText((it.alt and ("   " .. TLN.MUTED .. m.name .. "|r") or m.name) .. (m.online and AddonDot(m.name) or ""))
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

  d.back = W.Button(v, "Back", 70, function() Tab:Show("main") end)
  d.back:SetPoint("BOTTOMLEFT", 0, 0)
  d.gear = W.Button(v, "Gear", 70, function() Tab:ShowGear(Tab.current) end)
  d.whisper = W.Button(v, "Whisper", 80, function() W.Whisper(Tab.currentName) end)
  d.invite = W.Button(v, "Invite to group", 120, function() W.Invite(Tab.currentName) end)
  d.edit = W.Button(v, "Edit my profile", 120, function() Tab:OpenForm() end, true)
  d.note = W.Button(v, "Officer note", 100, function() Tab:OpenNote() end)
  -- Officers: make a member a raid leader, or stop them being one
  d.leader = W.Button(v, "Make raid leader", 130, function()
    local name, on = Tab.currentName, not TLN.RaidLeaders.IsNamed(Tab.currentName)
    local question = on and ("Make " .. TLN.Pretty(name) .. " a raid leader? They'll be able to create, change "
      .. "and cancel events, invite sign-ups and take attendance.")
      or ("Stop " .. TLN.Pretty(name) .. " being a raid leader?")
    W.Confirm(question, function()
      local _, err = TLN.RaidLeaders.Set(name, on)
      if err then TLN.Print(err) end
      Tab:ShowDetail(Tab.current)
    end)
  end)
end

local function Field(label, value)
  if not value or value == "" then return nil end
  return TLN.TECH .. label .. "|r  " .. value
end

-- A character's specs with their icons, main one first; what they typed if it can't be matched.
local function SpecField(name, p)
  local t = {}
  for i, spec in ipairs(SP.Of(name)) do t[i] = W.Inline(SP.SpecIcon(spec)) .. " " .. spec.name end
  return Field(#t > 1 and "Specs" or "Spec", #t > 0 and table.concat(t, "   ") or p.spec)
end

-- An item's link from its id and enchant, or nil while the game is still loading it (GET_ITEM_INFO_RECEIVED
-- follows, and the profile is drawn again).
local function GearLink(g)
  local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  local _, link = TLN.Safe(get, "item:" .. g.item .. ":" .. g.enchant)
  if type(link) == "string" then return link end
  if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, g.item) end
  Tab.gearLoading = true
end

-- "Gear" with the average item level; the Gear button shows the items.
local function GearText(p)
  local n = 0
  for _, g in ipairs(TLN.Profiles.Gear(p)) do
    if not TLN.Profiles.COSMETIC_SLOTS[g.slot] then n = n + 1 end
  end
  if n == 0 then return nil end
  return Field("Gear", (p.ilvl and p.ilvl > 0 and ("item level " .. p.ilvl .. " on average, ") or "")
    .. n .. " item(s)  " .. TLN.MUTED .. "(press Gear to see them)|r")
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
  local leader = m and TLN.RaidLeaders.IsNamed(m.key)
  if m then
    meta[#meta + 1] = m.rank .. (leader and ", raid leader" or "")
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
  self.gearLoading = false
  if p then
    add(Field("Role", p.role ~= "" and PR.ROLE_LABEL[p.role] or nil))
    add(SpecField(self.currentName, p))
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
    att[#att + 1] = a.name .. ": " .. (st == true and (TLN.TECH .. "yes|r") or st == false and "no" or (TLN.MUTED .. "unknown|r"))
  end
  if #att > 0 then add(Field("Attunements", table.concat(att, "   "))) end
  add(GearText(p))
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
  local note = TLN.OfficerNotes.Get(self.currentName)
  if note then
    add(Field("Officer note", note.text .. "\n" .. TLN.MUTED .. "Only officers see this. Last changed by "
      .. (note.updatedBy or "?") .. " on " .. TLN.FormatDate(note.updated) .. ".|r"))
  end
  if p then
    add(TLN.MUTED .. "Profile updated " .. TLN.FormatDate(p.updated) .. "|r")
  else
    add(TLN.MUTED .. "No profile yet. Profiles appear once a member logs in with the addon.|r")
  end
  d.body:SetText(table.concat(lines, "\n\n"))

  local isMe = key == TLN.MyKey()
  d.leader:SetLabel(leader and "Not raid leader" or "Make raid leader")
  -- Lay out only the buttons that apply.
  local prev = d.back
  for _, pair in ipairs({ { d.gear, #TLN.Profiles.Gear(p) > 0 }, { d.whisper, not isMe }, { d.invite, not isMe }, { d.edit, isMe },
    { d.note, TLN.IAmOfficer() }, { d.leader, TLN.IAmOfficer() and m ~= nil and (leader or not TLN.IsOfficer(m.key)) } }) do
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
-- Officer note on a member (officers only)
---------------------------------------------------------------------------

local function BuildNote(v)
  local n = {}
  Tab.n = n
  n.heading = W.Label(v, 16, W.TECH)
  n.heading:SetPoint("TOPLEFT", 0, -2)
  W.FieldLabel(v, "Only officers see this. Keep it factual: every officer can read it.", 0, -34)
  n.text = W.MultiInput(v, 658, 300, "How they play, what they're working towards, anything officers should know",
    TLN.OfficerNotes.MAX)
  n.text.box:SetPoint("TOPLEFT", 0, -52)
  n.error = W.Label(v, 12)
  n.error:SetPoint("BOTTOMLEFT", 300, 6)
  n.save = W.Button(v, "Save note", 100, function()
    local _, err = TLN.OfficerNotes.Set(Tab.currentName, n.text:GetText())
    if err then n.error:SetText(err) return end
    Tab:ShowDetail(Tab.current)
  end, true)
  n.save:SetPoint("BOTTOMLEFT", 0, 0)
  local clear = W.Button(v, "Clear", 70, function()
    W.Confirm("Clear the officer note on " .. (Tab.currentName or "this member") .. "?", function()
      TLN.OfficerNotes.Set(Tab.currentName, "")
      Tab:ShowDetail(Tab.current)
    end)
  end)
  clear:SetPoint("LEFT", n.save, "RIGHT", 8, 0)
  local cancel = W.Button(v, "Cancel", 80, function() Tab:ShowDetail(Tab.current) end)
  cancel:SetPoint("LEFT", clear, "RIGHT", 8, 0)
end

function Tab:OpenNote()
  if not TLN.IAmOfficer() or not self.currentName then return end
  local n = self.n
  local note = TLN.OfficerNotes.Get(self.currentName)
  n.heading:SetText("Officer note on " .. TLN.Pretty(self.currentName))
  n.text:SetText(note and note.text or "")
  n.error:SetText("")
  self:Show("note")
  n.text:SetFocus()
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

  -- The class's three specs: tick up to two, as the game has dual spec. ShowSpecs names them.
  W.FieldLabel(v, "Your specs", 0, -88)
  f.ticks = {}
  for i = 1, 3 do
    f.ticks[i] = W.Toggle(v, "", function(on) Tab:TickSpec(i, on) end)
    f.ticks[i]:SetPoint("TOPLEFT", (i - 1) * 170, -105)
  end
  f.specHint = W.Label(v, 11, W.MUTED)
  f.specHint:SetPoint("TOPLEFT", 0, -131)

  W.FieldLabel(v, "When are you usually on?", 0, -156)
  f.availability = W.Input(v, 658, "e.g. Weeknights after 8pm, most of Sunday", 80)
  f.availability:SetPoint("TOPLEFT", 0, -172)
  W.FieldLabel(v, "About you", 0, -210)
  f.about = W.Input(v, 658, "Anything the guild should know", 200)
  f.about:SetPoint("TOPLEFT", 0, -226)

  W.FieldLabel(v, "Professions", 0, -264)
  f.profs = W.Label(v, 12)
  f.profs:SetPoint("TOPLEFT", 0, -282)
  f.profs:SetWidth(658)
  local note = W.Label(v, 11, W.MUTED)
  note:SetPoint("TOPLEFT", 0, -304)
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
      main = main, role = f.role.value, spec = f.specText,
      availability = f.availability:GetText(), about = f.about:GetText(),
    })
    if not r then f.error:SetText(err or "") return end
    Tab:ShowDetail(TLN.MyKey())
  end, true)
  save:SetPoint("BOTTOMLEFT", 0, 0)
  local cancel = W.Button(v, "Cancel", 80, function() Tab:Show("main") end)
  cancel:SetPoint("LEFT", save, "RIGHT", 8, 0)
end

-- Draws the spec boxes, and says which spec is the main one. problem: show this instead.
function Tab:ShowSpecs(problem)
  local f = self.f
  for i, t in ipairs(f.ticks) do
    local spec, on = f.class and f.class.specs[i], false
    for _, s in ipairs(f.specs) do on = on or s == spec end
    t:SetShown(spec ~= nil)
    t.text:SetShown(spec ~= nil)
    t.text:SetText(spec and (W.Inline(SP.SpecIcon(spec)) .. " " .. spec.name) or "")
    t:SetChecked(on)
  end
  local main, second = f.specs[1], f.specs[2]
  local hint = "Tick the specs you have, your main one first. You can have two."
  if not f.class then hint = "Your class hasn't loaded yet. Close this and try again in a moment."
  elseif second then hint = "Main spec: " .. main.name .. ". You can switch to " .. second.name .. "."
  elseif main then hint = "Main spec: " .. main.name .. ". If you have dual spec, tick your other one too."
  elseif f.specText ~= "" then hint = "You'd written \"" .. f.specText .. "\". Tick the specs you have, your main one first." end
  f.specHint:SetText(problem or hint)
end

function Tab:TickSpec(i, on)
  local f = self.f
  local specs = f.class and SP.Tick(f.specs, f.class.specs[i], on)
  if not specs then self:ShowSpecs("You can have two specs. Untick one first.") return end
  f.specs, f.specText = specs, SP.Names(specs)
  self:ShowSpecs()
end

function Tab:OpenForm()
  PR.RefreshFromGame()
  local p = PR.Mine() or {}
  local f = self.f
  f.main:SetText(p.main or "")
  f.role:SetValue(p.role or "")
  local _, file = SP.Class(TLN.Me())
  f.class = SP.CLASSES[file or ""]
  f.specs = SP.Parse(file, p.spec)
  f.specText = p.spec or "" -- kept as it is until a box is ticked or unticked
  self:ShowSpecs()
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
  elseif view == "gear" and key then self:ShowGear(key)
  elseif view == "attune" then self:Show("attune")
  elseif view == "form" then self:OpenForm()
  else self:Show(self.view == "attuneForm" and "attune" or (self.view or "main")) end
end

function Tab:Refresh()
  if self.view == "main" then self:RefreshMain()
  elseif self.view == "attune" then self:RefreshAttune()
  elseif self.view == "detail" then self:ShowDetail(self.current)
  elseif self.view == "gear" then self:ShowGear(self.current) end
end

---------------------------------------------------------------------------
-- Gear: a character sheet laid out like the game's character window
---------------------------------------------------------------------------

local SHEET_LEFT = { 1, 2, 3, 15, 5, 4, 19, 9 }
local SHEET_RIGHT = { 10, 6, 7, 8, 11, 12, 13, 14 }
local SHEET_BOTTOM = { 16, 17, 18 }
local ICON, PITCH, TOP = 34, 40, -62
local SLOT_FALLBACK = { -- the game's empty-slot pictures, if GetInventorySlotInfo can't say
  HeadSlot = "Head", NeckSlot = "Neck", ShoulderSlot = "Shoulder", BackSlot = "Chest", ChestSlot = "Chest",
  ShirtSlot = "Shirt", TabardSlot = "Tabard", WristSlot = "Wrists", HandsSlot = "Hands", WaistSlot = "Waist",
  LegsSlot = "Legs", FeetSlot = "Feet", Finger0Slot = "Finger", Finger1Slot = "Finger", Trinket0Slot = "Trinket",
  Trinket1Slot = "Trinket", MainHandSlot = "MainHand", SecondaryHandSlot = "SecondaryHand", RangedSlot = "Ranged",
}

local function EmptySlotTexture(slotName)
  if GetInventorySlotInfo then
    local ok, _, tex = pcall(GetInventorySlotInfo, slotName)
    if ok and tex then return tex end
  end
  return "Interface\\PaperDoll\\UI-PaperDoll-Slot-" .. (SLOT_FALLBACK[slotName] or "Chest")
end

local ItemIcon, QualityColour = W.ItemIcon, W.ItemQuality

local function SlotButton(parent, info)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(ICON, ICON)
  b.info = info -- { slot, label, slot name }
  b.edge = b:CreateTexture(nil, "BACKGROUND")
  b.edge:SetAllPoints()
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 2, -2)
  b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
  b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  b.level = b:CreateFontString(nil, "OVERLAY")
  b.level:SetFont(W.FONT, 10, "OUTLINE")
  b.level:SetPoint("BOTTOMRIGHT", -2, 3)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local g = self.g
    if g then
      pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. g.item .. ":" .. g.enchant)
      if g.level > 0 and not TLN.Profiles.COSMETIC_SLOTS[g.slot] then GameTooltip:AddLine("Item level " .. g.level .. " on them", W.TECH[1], W.TECH[2], W.TECH[3]) end
    else
      GameTooltip:AddLine(self.info[2])
      GameTooltip:AddLine("Nothing worn here", W.MUTED[1], W.MUTED[2], W.MUTED[3])
    end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  b:SetScript("OnClick", function(self) if self.link then W.LinkClick(self.link) end end)
  return b
end

local function BuildGear(v)
  local s = { slots = {} }
  Tab.s = s
  s.name = W.Label(v, 20)
  s.name:SetPoint("TOPLEFT", 0, -2)
  s.meta = W.Label(v, 12, W.MUTED)
  s.meta:SetPoint("TOPLEFT", 0, -32)
  W.Line(v, -52)

  local info = {}
  for _, x in ipairs(TLN.Profiles.GEAR_SLOTS) do info[x[1]] = x end
  local function Place(slot, side, i)
    local b = SlotButton(v, info[slot])
    if side == "left" then
      b:SetPoint("TOPLEFT", 0, TOP - (i - 1) * PITCH)
    elseif side == "right" then
      b:SetPoint("TOPRIGHT", 0, TOP - (i - 1) * PITCH)
    else
      b:SetPoint("TOPLEFT", (i - 1) * 224, TOP - 8 * PITCH - 6)
    end
    -- The slot's name above the item's, as a label.
    local width = side == "bottom" and 166 or 236
    b.label = W.Cell(v, 10, W.MUTED, width)
    b.label:SetText(info[slot][2])
    b.name = W.Cell(v, 12, W.WHITE, width)
    if side == "right" then
      b.label:SetJustifyH("RIGHT")
      b.label:SetPoint("TOPRIGHT", b, "TOPLEFT", -8, -2)
      b.name:SetJustifyH("RIGHT")
      b.name:SetPoint("BOTTOMRIGHT", b, "BOTTOMLEFT", -8, 3)
    else
      b.label:SetPoint("TOPLEFT", b, "TOPRIGHT", 8, -2)
      b.name:SetPoint("BOTTOMLEFT", b, "BOTTOMRIGHT", 8, 3)
    end
    s.slots[slot] = b
  end
  for i, slot in ipairs(SHEET_LEFT) do Place(slot, "left", i) end
  for i, slot in ipairs(SHEET_RIGHT) do Place(slot, "right", i) end
  for i, slot in ipairs(SHEET_BOTTOM) do Place(slot, "bottom", i) end

  -- The average item level in the middle, where the game shows the character.
  s.avg = W.Label(v, 28, W.TECH, "CENTER")
  s.avg:SetPoint("TOP", v, "TOP", 0, TOP - 3 * PITCH)
  s.avgLabel = W.Label(v, 11, W.MUTED, "CENTER")
  s.avgLabel:SetPoint("TOP", s.avg, "BOTTOM", 0, -4)
  s.avgLabel:SetText("item level")

  local back = W.Button(v, "Back", 70, function() Tab:ShowDetail(Tab.current) end)
  back:SetPoint("BOTTOMLEFT", 0, 0)
  local note = W.Label(v, 11, W.MUTED)
  note:SetPoint("LEFT", back, "RIGHT", 12, 0)
  note:SetText("Hover over an item for details, shift-click to link it in chat.")
end

function Tab:ShowGear(key)
  local p = key and PR.Get(key)
  if not p then self:Show("main") return end
  self.current = key
  self.gearLoading = false
  local s, m = self.s, TLN.RosterEntry(key)
  s.name:SetText((m and m.name) or p.name)
  local level = (m and m.level > 0 and m.level) or p.level or 0
  local class = (m and m.class ~= "" and m.class) or p.class or ""
  local bits = {}
  if level > 0 then bits[#bits + 1] = "Level " .. level .. " " .. class end
  bits[#bits + 1] = "As worn when their profile was last shared, " .. TLN.FormatDate(p.updated)
  s.meta:SetText(table.concat(bits, "  ·  "))
  s.avg:SetText((p.ilvl and p.ilvl > 0) and p.ilvl or "?")

  local by = {}
  for _, g in ipairs(PR.Gear(p)) do by[g.slot] = g end
  for slot, b in pairs(s.slots) do
    local g = by[slot]
    b.g = g
    if g then
      b.icon:SetTexture(ItemIcon(g.item))
      b.icon:SetDesaturated(false)
      b.icon:SetAlpha(1)
      local r, gr, bl = QualityColour(g.item)
      if r then b.edge:SetColorTexture(r, gr, bl, 1) else b.edge:SetColorTexture(W.EDGE[1], W.EDGE[2], W.EDGE[3], 0.8) end
      -- A shirt or tabard's item level means nothing, so leave it off.
      b.level:SetText((g.level > 0 and not TLN.Profiles.COSMETIC_SLOTS[g.slot]) and g.level or "")
      b.link = GearLink(g)
      b.name:SetTextColor(W.WHITE[1], W.WHITE[2], W.WHITE[3])
      b.name:SetText(b.link or (TLN.MUTED .. "Loading...|r"))
    else
      b.icon:SetTexture(EmptySlotTexture(b.info[3]))
      b.icon:SetDesaturated(true)
      b.icon:SetAlpha(0.45)
      b.edge:SetColorTexture(W.EDGE[1], W.EDGE[2], W.EDGE[3], 0.35)
      b.level:SetText("")
      b.link = nil
      b.name:SetTextColor(W.MUTED[1], W.MUTED[2], W.MUTED[3])
      b.name:SetText("Nothing worn")
    end
  end
  self:Show("gear")
end

-- Item names arrive from the server a moment after they're first asked for: draw the profile again.
local itemTimer
TLN.On("GET_ITEM_INFO_RECEIVED", function()
  if itemTimer or not Tab.gearLoading or not Tab.views then return end
  if not (Tab.views.detail:IsVisible() or Tab.views.gear:IsVisible()) then return end
  itemTimer = C_Timer.NewTimer(0.3, function()
    itemTimer = nil
    if not Tab.current then return end
    if Tab.views.gear:IsVisible() then Tab:ShowGear(Tab.current)
    elseif Tab.views.detail:IsVisible() then Tab:ShowDetail(Tab.current) end
  end)
end)

UI.RegisterTab("roster", {
  label = "Roster", order = 40,
  build = function(frame)
    PR, AT, SP = TLN.Profiles, TLN.Attunements, TLN.Specs
    Tab.views = { main = W.View(frame), detail = W.View(frame), form = W.View(frame), attune = W.View(frame),
      attuneForm = W.View(frame), gear = W.View(frame), note = W.View(frame) }
    BuildMain(Tab.views.main)
    BuildDetail(Tab.views.detail)
    BuildNote(Tab.views.note)
    BuildForm(Tab.views.form)
    BuildAttune(Tab.views.attune)
    BuildAttuneForm(Tab.views.attuneForm)
    BuildGear(Tab.views.gear)
    Tab:Show("main")
    return Tab
  end,
})
