-- The Lord Nelson – guild addon
-- Professions tab: who can make what, each crafter's recipes, and crafting requests.

local ADDON, ns = ...
local TLN = ns.TLN
local W = ns.W
local UI = ns.UI

local Tab = {}
local PROF

local MUTED = "|cffb8c4ce"
local SHOW = { "open", "mine", "all" }
local SHOW_LABEL = { open = "Showing: open", mine = "Showing: mine", all = "Showing: all" }

local function Searching() return #TLN.Clean(Tab.search:GetText(), 40) >= 2 end

---------------------------------------------------------------------------
-- Directory
---------------------------------------------------------------------------

local function BuildMain(v)
  Tab.search = W.Input(v, 240, "Search recipes, e.g. Lionheart", 40)
  Tab.search:SetPoint("TOPLEFT", 0, 0)
  Tab.search.onChange = function()
    Tab.crafters.offset, Tab.results.offset = 0, 0
    Tab:RefreshMain()
  end
  local ask = W.Button(v, "Ask for something", 140, function() Tab:OpenForm() end, true)
  ask:SetPoint("TOPRIGHT", 0, 0)
  Tab.requestsBtn = W.Button(v, "Requests", 120, function() Tab:Show("requests") end)
  Tab.requestsBtn:SetPoint("RIGHT", ask, "LEFT", -8, 0)

  Tab.crafters = W.PagedList(v, {
    top = -38, rows = 15,
    columns = { { "Profession", 8, 140 }, { "Who", 152, 130 }, { "Skill", 286, 80, true }, { "Recipes", 370, 80, true },
      { "Shared", 454, 196, true } },
    onClick = function(c) Tab:ShowMember(c.id) end,
    onScroll = function() Tab:RefreshMain() end,
  })
  Tab.results = W.PagedList(v, {
    top = -38, rows = 15,
    columns = { { "Recipe", 8, 250 }, { "Profession", 262, 120, true }, { "Who can make it", 386, 264 } },
    hotColumns = { [1] = true },
    onCellEnter = function(cell, f) W.LinkTooltip(cell, PROF.RecipeLink(f.id)) end,
    onCellClick = function(f) return W.LinkClick(PROF.RecipeLink(f.id)) end,
    onClick = function(f) Tab:OpenForm(nil, Tab.Prefill(f.id, f.name)) end,
    onScroll = function() Tab:RefreshMain() end,
  })
end

-- What the request form starts with for a recipe: the item it makes, as a link if the game has it.
function Tab.Prefill(recipe, name)
  return { recipe = recipe, item = PROF.ItemLink(PROF.CraftedItem(recipe)) or name or PROF.RecipeName(recipe) or "" }
end

function Tab:RefreshMain()
  local n = PROF.ForMeCount()
  self.requestsBtn:SetLabel("Requests" .. (n > 0 and ("  " .. TLN.TECH .. n .. "|r") or ""))
  local searching = Searching()
  self.crafters:SetShown(not searching)
  self.results:SetShown(searching)
  if searching then
    local found = PROF.Search(self.search:GetText())
    self.results:SetItems(found, function(c, f)
      c[1]:SetText(f.name)
      c[2]:SetText(f.prof)
      c[3]:SetText(table.concat(f.crafters, ", "))
    end)
    self.results.empty:SetText("No guildie has shared a recipe matching that.\nRecipes are shared when members open their profession windows.")
    self.results.footer:SetText(#found .. " recipe(s). Click one to ask for it." .. self.results:PageText())
  else
    local list = PROF.Crafters()
    self.crafters:SetItems(list, function(c, x)
      c[1]:SetText(x.prof)
      c[2]:SetText(x.owner == TLN.MyKey() and (TLN.TECH .. x.name .. "|r") or x.name)
      c[3]:SetText(x.max > 0 and (x.skill .. " / " .. x.max) or tostring(x.skill))
      c[4]:SetText(tostring(x.count))
      c[5]:SetText(TLN.FormatDate(x.updated))
    end)
    self.crafters.empty:SetText("No recipes shared yet.\nThey appear when members open their profession windows with the addon.")
    self.crafters.footer:SetText(#list .. " crafter(s). Type in the search box to find who can make something."
      .. self.crafters:PageText())
  end
end

---------------------------------------------------------------------------
-- One crafter's recipes
---------------------------------------------------------------------------

local MEMBER_ROWS = 13

local function BuildMember(v)
  local m = { folded = {} }
  Tab.m = m
  m.title = W.Label(v, 20)
  m.title:SetPoint("TOPLEFT", 0, -2)
  m.meta = W.Cell(v, 12, W.MUTED, 650)
  m.meta:SetPoint("TOPLEFT", 0, -32)
  -- Grouped by the game's own categories; a heading folds its recipes away, as in the profession window.
  m.list = W.PagedList(v, {
    top = -56, rows = MEMBER_ROWS, height = 20 + MEMBER_ROWS * 26 + 18,
    columns = { { "Recipe", 8, 300 }, { "Makes", 316, 334 } },
    hotColumns = { [1] = true, [2] = true },
    onCellEnter = function(cell, x, n)
      if not x.header then W.LinkTooltip(cell, n == 2 and x.itemLink or x.link) end
    end,
    onCellClick = function(x, n)
      return not x.header and W.LinkClick(n == 2 and x.itemLink or x.link)
    end,
    onClick = function(x)
      if x.header then
        m.folded[x.name] = not m.folded[x.name] or nil
        Tab:ShowMember(m.id, true)
      elseif m.owner ~= TLN.MyKey() then
        Tab:OpenForm(nil, Tab.Prefill(x.id, x.itemLink))
      end
    end,
    onScroll = function() Tab:MemberFooter() end,
  })
  local back = W.Button(v, "Back", 70, function() Tab:Show("main") end)
  back:SetPoint("BOTTOMLEFT", 0, 0)
  m.whisper = W.Button(v, "Whisper", 80, function() if m.name then W.Whisper(m.name) end end)
  m.whisper:SetPoint("LEFT", back, "RIGHT", 16, 0)
end

-- keep: redraw in place (a heading folded, or an item loaded) instead of starting at the top.
function Tab:ShowMember(id, keep)
  local r = PROF.GetList(id)
  if not r then self:Show("main") return end
  local m = self.m
  if m.id ~= id then m.folded = {} end
  m.id, m.name, m.owner, m.count = id, r.name, r.owner, #PROF.Ids(r)
  m.title:SetText(r.name .. "  " .. TLN.TECH .. r.prof .. "|r")
  m.meta:SetText((r.max > 0 and ("Skill " .. r.skill .. " / " .. r.max) or ("Skill " .. r.skill)) .. "  ·  "
    .. m.count .. " recipes  ·  shared " .. TLN.FormatDate(r.updated))
  local items = {}
  for _, g in ipairs(PROF.Groups(r)) do
    if g.name then items[#items + 1] = { header = true, name = g.name, count = #g.ids } end
    if not (g.name and m.folded[g.name]) then
      for _, rid in ipairs(g.ids) do
        items[#items + 1] = { id = rid, name = PROF.RecipeName(rid), link = PROF.RecipeLink(rid),
          itemLink = PROF.ItemLink(PROF.CraftedItem(rid)), indent = g.name ~= nil }
      end
    end
  end
  if not keep then m.list.offset = 0 end
  m.list:SetItems(items, function(c, x)
    if x.header then
      c[1]:SetText(TLN.TECH .. (m.folded[x.name] and "[+]  " or "[-]  ") .. x.name .. "|r  " .. MUTED .. x.count .. "|r")
      c[2]:SetText("")
    else
      c[1]:SetText((x.indent and "     " or "") .. (x.name or (MUTED .. "Recipe " .. x.id .. "|r")))
      c[2]:SetText(x.itemLink or "")
    end
  end)
  m.list.empty:SetText("No recipes in this list.")
  m.whisper:SetShown(r.owner ~= TLN.MyKey())
  self:MemberFooter()
  if not keep then self:Show("member") end
end

function Tab:MemberFooter()
  local m = self.m
  m.list.footer:SetText((m.owner == TLN.MyKey() and "Hover for details, shift-click to link it in chat."
    or "Hover for details, shift-click to link it in chat, click to ask for one.") .. m.list:PageText())
end

-- Item names arrive from the server a moment after they're first asked for.
local itemTimer
TLN.On("GET_ITEM_INFO_RECEIVED", function()
  if itemTimer or not (Tab.views and Tab.views.member:IsVisible()) then return end
  itemTimer = C_Timer.NewTimer(0.3, function()
    itemTimer = nil
    if Tab.views.member:IsVisible() and Tab.m.id then Tab:ShowMember(Tab.m.id, true) end
  end)
end)

---------------------------------------------------------------------------
-- Requests
---------------------------------------------------------------------------

local function StatusText(r)
  if r.status == "claimed" then return "Being made by " .. r.crafterName end
  if r.status == "done" then return "Done" .. (r.crafterName ~= "" and (" by " .. r.crafterName) or "") end
  return TLN.TECH .. "Open|r"
end

local function BuildRequests(v)
  Tab.show = W.Dropdown(v, SHOW, SHOW_LABEL, 150, nil, function()
    Tab.requests.offset = 0
    Tab:RefreshRequests()
  end)
  Tab.show:SetPoint("TOPLEFT", 0, 0)
  local dir = W.Button(v, "Directory", 100, function() Tab:Show("main") end)
  dir:SetPoint("TOPRIGHT", 0, 0)
  local ask = W.Button(v, "Ask for something", 140, function() Tab:OpenForm() end, true)
  ask:SetPoint("RIGHT", dir, "LEFT", -8, 0)

  Tab.requests = W.PagedList(v, {
    top = -38, rows = 15,
    columns = { { "Item", 8, 210 }, { "Asked by", 222, 100 }, { "How many", 326, 64, true }, { "Status", 394, 160 },
      { "Note", 558, 92, true } },
    onClick = function(r) Tab:ShowRequest(r.id) end,
    onScroll = function() Tab:RefreshRequests() end,
    onEnter = function(row, r) W.ItemTooltip(row, r.link) end, onLeave = W.HideTooltip,
  })
end

function Tab:RefreshRequests()
  local list = PROF.Requests(self.show.value)
  local me = TLN.MyKey()
  self.requests:SetItems(list, function(c, r)
    local canMake = r.status == "open" and r.owner ~= me and PROF.ICanMake(r)
    c[1]:SetText(PROF.ItemText(r))
    c[2]:SetText(r.owner == me and (TLN.TECH .. "You|r") or r.name)
    c[3]:SetText(tostring(r.qty))
    c[4]:SetText(StatusText(r) .. (canMake and "  ·  you can make it" or ""))
    c[5]:SetText(r.note)
  end)
  self.requests.empty:SetText(self.show.value == "mine" and "You haven't asked for anything or claimed anything."
    or "No crafting requests. Use Ask for something to post one.")
  self.requests.footer:SetText(#list .. " request(s)" .. self.requests:PageText())
end

local function BuildRequest(v)
  local d = {}
  Tab.d = d
  d.item = CreateFrame("Button", nil, v)
  d.item:SetPoint("TOPLEFT", 0, 0)
  d.item:SetSize(650, 26)
  d.itemText = W.Label(d.item, 18)
  d.itemText:SetPoint("LEFT")
  d.item:SetScript("OnEnter", function(self)
    local r = PROF.GetRequest(Tab.current)
    if r then W.ItemTooltip(self, r.link) end
  end)
  d.item:SetScript("OnLeave", W.HideTooltip)
  d.meta = W.Cell(v, 12, W.MUTED, 650)
  d.meta:SetPoint("TOPLEFT", 0, -32)
  W.Line(v, -54)
  d.body = W.Label(v, 12)
  d.body:SetPoint("TOPLEFT", 0, -66)
  d.body:SetWidth(650)
  d.body:SetSpacing(6)

  local function Act(fn)
    return function()
      local r, err = fn(Tab.current)
      if not r and err then TLN.Print(err) end
    end
  end
  d.buttons = {
    back = W.Button(v, "Back", 70, function() Tab:Show("requests") end),
    claim = W.Button(v, "I'll make it", 100, Act(PROF.Claim), true),
    done = W.Button(v, "Mark as done", 110, Act(PROF.MarkDone)),
    giveBack = W.Button(v, "Give it back", 100, Act(PROF.GiveBack)),
    whisper = W.Button(v, "Whisper", 80, function()
      local r = PROF.GetRequest(Tab.current)
      if r then W.Whisper(r.name) end
    end),
    edit = W.Button(v, "Edit", 70, function() Tab:OpenForm(Tab.current) end),
    remove = W.Button(v, "Remove", 80, function()
      local r = PROF.GetRequest(Tab.current)
      if r then
        W.Confirm("Remove the request for " .. r.item .. "?", function()
          PROF.RemoveRequest(r.id)
          Tab:Show("requests")
        end)
      end
    end),
  }
  d.order = { "back", "claim", "done", "giveBack", "whisper", "edit", "remove" }
end

function Tab:ShowRequest(id)
  local r = id and PROF.GetRequest(id)
  if not r then self:Show("requests") return end
  self.current = id
  local d = self.d
  local me = TLN.MyKey()
  local mine, making = r.owner == me, r.crafter == me
  d.itemText:SetText(PROF.ItemText(r))
  local meta = { "Asked for by " .. (mine and "you" or r.name) .. " on " .. TLN.FormatDate(r.created) }
  if r.qty > 1 then meta[#meta + 1] = r.qty .. " wanted" end
  meta[#meta + 1] = r.mats and "materials provided" or "materials not provided"
  d.meta:SetText(table.concat(meta, "  ·  "))

  local lines = { TLN.TECH .. "Status|r   " .. StatusText(r) }
  if r.note ~= "" then lines[#lines + 1] = TLN.TECH .. "Note|r   " .. r.note end
  local who = PROF.WhoCanMake(r.recipe, r.item)
  lines[#lines + 1] = TLN.TECH .. "Who can make it|r   "
    .. (#who > 0 and table.concat(who, ", ") or (MUTED .. "Nobody has shared this recipe yet.|r"))
  d.body:SetText(table.concat(lines, "\n"))

  local show = {
    back = true,
    claim = r.status == "open" and not mine,
    done = r.status == "claimed" and (making or mine),
    giveBack = r.status == "claimed" and making,
    whisper = not mine,
    edit = mine and r.status ~= "done",
    remove = mine or TLN.IAmOfficer(),
  }
  local prev
  for _, key in ipairs(d.order) do
    local b = d.buttons[key]
    b:ClearAllPoints()
    b:SetShown(show[key])
    if show[key] then
      if prev then b:SetPoint("LEFT", prev, "RIGHT", prev == d.buttons.back and 16 or 8, 0)
      else b:SetPoint("BOTTOMLEFT", 0, 0) end
      prev = b
    end
  end
  self:Show("request")
end

---------------------------------------------------------------------------
-- Ask for something
---------------------------------------------------------------------------

local function BuildForm(v)
  local f = {}
  Tab.f = f
  f.heading = W.Label(v, 16, W.TECH)
  f.heading:SetPoint("TOPLEFT", 0, -2)

  W.FieldLabel(v, "What do you need made?", 0, -34)
  f.item = W.Input(v, 400, "Shift-click an item into this box, or type its name", 400)
  f.item:SetPoint("TOPLEFT", 0, -50)
  W.AcceptLinks(f.item)
  f.item.onChange = function() f.recipe = nil end
  W.FieldLabel(v, "How many", 416, -34)
  f.qty = W.Input(v, 60, "1", 3)
  f.qty:SetNumeric(true)
  f.qty:SetPoint("TOPLEFT", 416, -50)

  f.mats = W.Toggle(v, "I'll provide the materials")
  f.mats:SetPoint("TOPLEFT", 0, -92)

  W.FieldLabel(v, "Note", 0, -126)
  f.note = W.Input(v, 658, "e.g. any time this week, or I'll tip", 120)
  f.note:SetPoint("TOPLEFT", 0, -142)
  local hint = W.Label(v, 11, W.MUTED)
  hint:SetPoint("TOPLEFT", 0, -178)
  hint:SetWidth(658)
  hint:SetText("Everyone in the guild sees your request. Guildies who know the recipe are told, and one of them can claim it.")

  f.error = W.Label(v, 12)
  f.error:SetPoint("BOTTOMLEFT", 220, 6)
  f.save = W.Button(v, "Post request", 120, function()
    local r, err = PROF.Request(f.id, { item = f.item:GetText(), recipe = f.recipe, qty = f.qty:GetText(),
      note = f.note:GetText(), mats = f.mats:GetChecked() })
    if not r then f.error:SetText(err or "") return end
    Tab:ShowRequest(r.id)
  end, true)
  f.save:SetPoint("BOTTOMLEFT", 0, 0)
  local cancel = W.Button(v, "Cancel", 80, function() Tab:Show(f.id and "requests" or "main") end)
  cancel:SetPoint("LEFT", f.save, "RIGHT", 8, 0)
end

-- id: edit my request; prefill: { recipe, item } from the directory.
function Tab:OpenForm(id, prefill)
  local r = id and PROF.GetRequest(id)
  local f = self.f
  f.id = r and r.id or nil
  f.heading:SetText(r and "Edit my request" or "Ask for something to be made")
  f.save:SetLabel(r and "Save changes" or "Post request")
  f.item:SetText(r and (r.link ~= "" and r.link or r.item) or (prefill and prefill.item) or "")
  f.recipe = (r and r.recipe) or (prefill and prefill.recipe) or nil
  f.qty:SetText(r and tostring(r.qty) or "")
  f.mats:SetChecked(r and r.mats)
  f.note:SetText(r and r.note or "")
  f.error:SetText("")
  self:Show("form")
  if not r and not prefill then f.item:SetFocus() end
end

---------------------------------------------------------------------------

function Tab:Show(view)
  self.view = view
  W.ShowOnly(self.views, view)
  if view == "main" then self:RefreshMain()
  elseif view == "requests" then self:RefreshRequests() end
end

function Tab:OnShow(view, id)
  if view == "request" and id then self:ShowRequest(id)
  elseif view == "requests" then self:Show("requests")
  else self:Show(self.view == "form" and "main" or (self.view or "main")) end
end

function Tab:Refresh()
  if self.view == "main" then self:RefreshMain()
  elseif self.view == "requests" then self:RefreshRequests()
  elseif self.view == "member" and self.m.id then self:ShowMember(self.m.id, true)
  elseif self.view == "request" then self:ShowRequest(self.current) end
end

UI.RegisterTab("professions", {
  label = "Professions", order = 50,
  badge = function() return TLN.Professions.ForMeCount() end,
  build = function(frame)
    PROF = TLN.Professions
    Tab.views = { main = W.View(frame), member = W.View(frame), requests = W.View(frame), request = W.View(frame),
      form = W.View(frame) }
    BuildMain(Tab.views.main)
    BuildMember(Tab.views.member)
    BuildRequests(Tab.views.requests)
    BuildRequest(Tab.views.request)
    BuildForm(Tab.views.form)
    Tab:Show("main")
    return Tab
  end,
})
