-- The Lord Nelson – guild addon
-- Loot tab: the guild's loot history grouped into raid nights, plus (for officers) recording loot and
-- pending drops. Searching lists matching items from every night.

local ADDON, ns = ...
local TLN = ns.TLN
local W = ns.W
local UI = ns.UI

local Tab = {}
local Loot

local DAY = 86400

local function ShowItemTip(row, r) W.ItemTooltip(row, r.link) end

-- Who wants a drop: just my group or raid while I'm in one, unless that's turned off on the form.
Tab.groupOnly = true
local function WantedBy()
  return Tab.groupOnly and TLN.Wishlist.GroupKeys() or nil
end

local function EventTitle(id)
  local e = id and id ~= "" and TLN.Events.Get(id)
  return e and e.title or nil
end

---------------------------------------------------------------------------
-- List
---------------------------------------------------------------------------

local function BuildList(v)
  Tab.search = W.Search(v, 220, "Search item, name or place", 40)
  Tab.search:SetPoint("TOPLEFT", 0, 0)
  Tab.search.onChange = function()
    Tab.list.offset = 0
    Tab:RefreshList()
  end
  Tab.record = W.Button(v, "Record loot", 110, function() Tab:OpenForm() end, true)
  Tab.record:SetPoint("TOPRIGHT", 0, 0)
  Tab.pendingBtn = W.Button(v, "Waiting (0)", 110, function() Tab:Show("pending") end)
  Tab.pendingBtn:SetPoint("RIGHT", Tab.record, "LEFT", -8, 0)
  Tab.export = W.Button(v, "Export", 70, function()
    local search = Tab.search:GetText()
    TLN.Export.Show(search ~= "" and ("Loot matching \"" .. TLN.Clean(search, 40) .. "\"") or "Loot history",
      function(fmt) return TLN.Export.Loot(fmt, search) end)
  end)
  Tab.export:SetPoint("LEFT", Tab.search, "RIGHT", 8, 0)
  local wish = W.Button(v, "My wishlist", 100, function() Tab:Show("wishlist") end)
  wish:SetPoint("LEFT", Tab.export, "RIGHT", 8, 0)

  -- Raid nights, shown when not searching
  Tab.nights = W.PagedList(v, {
    top = -38, rows = 15,
    columns = { { "Night", 8, 100, true }, { "Raid", 112, 230 }, { "Items", 346, 50 }, { "Who got loot", 400, 252, true } },
    onClick = function(n) Tab:ShowNight(n.key) end,
    onScroll = function() Tab:RefreshList() end,
  })
  -- Matching items, shown while searching
  Tab.list = W.PagedList(v, {
    top = -38, rows = 15,
    columns = { { "When", 8, 74, true }, { "Item", 86, 214 }, { "Who got it", 304, 104 }, { "From", 412, 140, true },
      { "Note", 556, 96, true } },
    onClick = function(r) Tab:ShowDetail(r.id, "list") end,
    onScroll = function() Tab:RefreshList() end,
    onEnter = ShowItemTip, onLeave = W.HideTooltip,
  })
end

function Tab:RefreshList()
  local officer = TLN.IAmOfficer()
  local searching = self.search:GetText() ~= ""
  self.record:SetShown(officer)
  self.pendingBtn:SetShown(officer)
  self.pendingBtn:SetLabel("Waiting (" .. Loot.PendingCount() .. ")")
  self.nights:SetShown(not searching)
  self.list:SetShown(searching)
  if not searching then
    local nights, items = Loot.Nights(), 0
    for _, n in ipairs(nights) do items = items + #n.items end
    self.nights:SetItems(nights, function(c, n)
      c[1]:SetText(TLN.ServerDate("%a %d %b", n.night))
      c[2]:SetText(Loot.NightText(n))
      c[3]:SetText(#n.items)
      c[4]:SetText(table.concat(n.players, ", "))
    end)
    self.nights.empty:SetText(officer and "No loot recorded yet. Drops in raids are recorded as they happen, or use Record loot."
      or "No loot recorded yet. Epic drops in raids are recorded as they happen.")
    self.nights.footer:SetText(#nights .. " raid night(s), " .. items .. " item(s)  ·  click one to see its loot"
      .. self.nights:PageText())
    return
  end
  local list = Loot.List(self.search:GetText())
  self.list:SetItems(list, function(c, r)
    c[1]:SetText(TLN.ServerDate("%d %b", r.at))
    c[2]:SetText(Loot.ItemText(r))
    c[3]:SetText(r.player)
    c[4]:SetText(Loot.PlaceText(r))
    c[5]:SetText(r.note)
  end)
  self.list.empty:SetText("Nothing matches that search.")
  self.list.footer:SetText(#list .. " item(s)" .. self.list:PageText())
end

---------------------------------------------------------------------------
-- One raid night
---------------------------------------------------------------------------

local NIGHT_ART = 38 -- the raid's picture beside a night's title and date

local function BuildNight(v)
  -- The picture is its own texture on the left: inline in the title it would run into the date below.
  Tab.nightArt = v:CreateTexture(nil, "ARTWORK")
  Tab.nightArt:SetSize(NIGHT_ART, NIGHT_ART)
  Tab.nightArt:SetPoint("TOPLEFT", 0, 0)
  Tab.nightTitle = W.Label(v, 16, W.TECH)
  Tab.nightMeta = W.Cell(v, 11, W.MUTED, 520)
  local back = W.Button(v, "Back", 70, function() Tab:Show("list") end)
  back:SetPoint("TOPRIGHT", 0, 0)
  Tab.nightList = W.PagedList(v, {
    top = -50, rows = 14,
    columns = { { "Time", 8, 50, true }, { "Item", 62, 236 }, { "Who got it", 302, 110 }, { "From", 416, 136, true },
      { "Note", 556, 96, true } },
    onClick = function(r) Tab:ShowDetail(r.id, "night") end,
    onScroll = function() Tab:ShowNight(Tab.night) end,
    onEnter = ShowItemTip, onLeave = W.HideTooltip,
  })
end

function Tab:ShowNight(key)
  local n = key and Loot.Night(key)
  if not n then self:Show("list") return end
  if self.night ~= key then self.nightList.offset = 0 end -- another night starts at its top
  self.night = key
  local art = Loot.NightArt(n, true)
  self.nightArt:SetTexture(art)
  self.nightArt:SetShown(art ~= nil)
  local x = art and (NIGHT_ART + 8) or 0
  self.nightTitle:ClearAllPoints()
  self.nightTitle:SetPoint("TOPLEFT", x, -2)
  self.nightMeta:ClearAllPoints()
  self.nightMeta:SetPoint("TOPLEFT", x, -24)
  self.nightTitle:SetText(Loot.NightTitle(n))
  local meta = { TLN.ServerDate("%A %d %B %Y", n.night), #n.items .. " item(s)", #n.players .. " player(s)" }
  local ev = EventTitle(n.event)
  if ev and ev ~= n.instance and ev ~= Loot.NightTitle(n) then table.insert(meta, 2, ev) end
  self.nightMeta:SetText(table.concat(meta, "  ·  "))
  self.nightList:SetItems(n.items, function(c, r)
    c[1]:SetText(TLN.ServerDate("%H:%M", r.at))
    c[2]:SetText(Loot.ItemText(r))
    c[3]:SetText(r.player)
    c[4]:SetText(r.source ~= "" and r.source or Loot.PlaceText(r))
    c[5]:SetText(r.note)
  end)
  self.nightList.footer:SetText(#n.items .. " item(s)  ·  click one for its details" .. self.nightList:PageText())
  self:Show("night")
end

---------------------------------------------------------------------------
-- Detail
---------------------------------------------------------------------------

local function BuildDetail(v)
  local d = {}
  Tab.d = d
  -- The item name is a button so hovering it shows the game's item tooltip.
  d.item = CreateFrame("Button", nil, v)
  d.item:SetPoint("TOPLEFT", 0, 0)
  d.item:SetSize(650, 26)
  d.itemText = W.Label(d.item, 18)
  d.itemText:SetPoint("LEFT")
  d.item:SetScript("OnEnter", function(self)
    local r = Loot.Get(Tab.current)
    if r then W.ItemTooltip(self, r.link) end
  end)
  d.item:SetScript("OnLeave", W.HideTooltip)
  d.meta = W.Cell(v, 12, W.MUTED, 650)
  d.meta:SetPoint("TOPLEFT", 0, -32)
  d.note = W.Label(v, 12)
  d.note:SetPoint("TOPLEFT", 0, -54)
  d.note:SetWidth(650)
  W.Line(v, -80)
  d.history = W.ScrollText(v, 650)
  d.history:SetPoint("TOPLEFT", 0, -90)
  d.history:SetPoint("BOTTOMRIGHT", 0, 34)

  local back = W.Button(v, "Back", 70, function()
    if Tab.from == "night" then Tab:ShowNight(Tab.night) else Tab:Show("list") end
  end)
  back:SetPoint("BOTTOMLEFT", 0, 0)
  d.edit = W.Button(v, "Edit", 70, function() Tab:OpenForm(Tab.current) end)
  d.edit:SetPoint("LEFT", back, "RIGHT", 16, 0)
  d.remove = W.Button(v, "Remove", 80, function()
    local r = Loot.Get(Tab.current)
    if r then
      W.Confirm("Remove " .. r.item .. " (" .. r.player .. ") from the loot history for everyone?", function()
        Loot.Delete(r.id)
        if Tab.from == "night" then Tab:ShowNight(Tab.night) else Tab:Show("list") end
      end)
    end
  end)
  d.remove:SetPoint("LEFT", d.edit, "RIGHT", 8, 0)
  d.wish = W.Button(v, "Add to my wishlist", 140, function()
    local r = Loot.Get(Tab.current)
    if not r then return end
    local ok, err = TLN.Wishlist.Add(r.link)
    TLN.Print(ok and (r.link .. " is on your wishlist.") or err)
    Tab:ShowDetail(Tab.current)
  end)
  d.wish:SetPoint("BOTTOMRIGHT", 0, 0)
end

-- from: "night" when opened from a raid night, so Back goes there; otherwise kept as it was.
function Tab:ShowDetail(id, from)
  local r = id and Loot.Get(id)
  if not r then self:Show("list") return end
  self.current = id
  if from then self.from = from end
  local d = self.d
  d.itemText:SetText(Loot.ItemText(r))
  local meta = { "Went to " .. r.player .. " on " .. TLN.ServerDate("%a %d %b %Y", r.at) }
  local place = Loot.PlaceText(r, true)
  if place ~= "" then meta[#meta + 1] = "from " .. place end
  local ev = EventTitle(r.event)
  if ev then meta[#meta + 1] = ev end
  meta[#meta + 1] = "recorded by " .. (r.author ~= "" and r.author or r.updatedBy or "?")
  d.meta:SetText(table.concat(meta, "  ·  "))
  d.note:SetText(r.note ~= "" and r.note or (TLN.MUTED .. "No note.|r"))

  local list = Loot.ForPlayer(r.player)
  local lines = { TLN.TECH .. r.player .. "'s loot in the last " .. Loot.HISTORY_DAYS .. " days (" .. #list .. ")|r  "
    .. TLN.MUTED .. "alts included|r" }
  for i = 1, math.min(20, #list) do
    local x = list[i]
    local from = Loot.PlaceText(x)
    lines[#lines + 1] = TLN.MUTED .. TLN.ServerDate("%d %b", x.at) .. "|r   " .. Loot.ItemText(x)
      .. (x.player ~= r.player and (TLN.MUTED .. "  on " .. x.player .. "|r") or "")
      .. (from ~= "" and (TLN.MUTED .. "  ·  " .. from .. "|r") or "")
  end
  local wanted = TLN.Wishlist.WantedText(r.itemId)
  if wanted ~= "" then
    lines[#lines + 1] = ""
    lines[#lines + 1] = TLN.TECH .. "On wishlists|r  " .. wanted
  end
  d.history:SetText(table.concat(lines, "\n"))
  local officer = TLN.IAmOfficer()
  d.edit:SetShown(officer)
  d.remove:SetShown(officer)
  d.wish:SetShown(r.itemId > 0 and r.link ~= "" and not TLN.Wishlist.Wants(TLN.Me(), r.itemId))
  self:Show("detail")
end

---------------------------------------------------------------------------
-- My wishlist
---------------------------------------------------------------------------

local function BuildWishlist(v)
  local heading = W.Label(v, 16, W.TECH)
  heading:SetPoint("TOPLEFT", 0, -2)
  heading:SetText("My wishlist")
  local intro = W.Label(v, 11, W.MUTED)
  intro:SetPoint("TOPLEFT", 0, -24)
  intro:SetText("Items you'd like from raids. Officers see who wants each drop. An item comes off when you get it.")
  local back = W.Button(v, "Back", 70, function() Tab:Show("list") end)
  back:SetPoint("TOPRIGHT", 0, 0)

  local WL = TLN.Wishlist
  Tab.wishInput = W.Input(v, 360, "Shift-click an item into this box", 400)
  Tab.wishInput:SetPoint("TOPLEFT", 0, -50)
  W.AcceptLinks(Tab.wishInput)
  Tab.wishPriority = W.Dropdown(v, WL.PRIORITIES, WL.PRIORITY_LABEL, 140)
  Tab.wishPriority:SetPoint("LEFT", Tab.wishInput, "RIGHT", 8, 0)
  Tab.wishPriority:SetValue("u")
  local function Add()
    local ok, err = WL.Add(Tab.wishInput:GetText(), Tab.wishPriority.value)
    Tab.wishError:SetText(ok and "" or (err or ""))
    if ok then Tab.wishInput:SetText("") end
  end
  Tab.wishInput:SetScript("OnEnterPressed", function(self) Add() self:ClearFocus() end)
  local add = W.Button(v, "Add", 70, Add, true)
  add:SetPoint("LEFT", Tab.wishPriority, "RIGHT", 8, 0)
  Tab.wishError = W.Label(v, 12)
  Tab.wishError:SetPoint("TOPLEFT", 0, -80)

  -- Clicking an item's priority moves it on: best in slot, upgrade, off-spec, and round again.
  local NEXT = { b = "u", u = "o", o = "b" }
  Tab.wishList = W.PagedList(v, {
    top = -104, rows = 13,
    columns = { { "Item", 8, 300 }, { "How much", 316, 100 }, { "Also wanted by", 424, 230, true } },
    hotColumns = { [2] = true },
    onCellEnter = function(cell, it)
      GameTooltip:SetOwner(cell, "ANCHOR_RIGHT")
      GameTooltip:AddLine(WL.PRIORITY_LABEL[WL.Priority(it)], 1, 1, 1)
      GameTooltip:AddLine("Click to change how much you want it.", 0.7, 0.7, 0.7, true)
      GameTooltip:Show()
    end,
    onCellClick = function(it)
      WL.SetPriority(it.i, NEXT[WL.Priority(it)])
      return true
    end,
    onClick = function(it)
      W.Confirm("Take " .. WL.ItemText(it) .. " off your wishlist?", function() WL.Remove(it.i) end)
    end,
    onScroll = function() Tab:RefreshWishlist() end,
    onEnter = function(row, it) W.ItemTooltip(row, it.l) end, onLeave = W.HideTooltip,
  })
end

function Tab:RefreshWishlist()
  local items = TLN.Wishlist.MyItems()
  local me = TLN.MyKey()
  self.wishList:SetItems(items, function(c, it)
    c[1]:SetText(TLN.Wishlist.ItemText(it))
    local p = TLN.Wishlist.Priority(it)
    c[2]:SetText((p == "b" and TLN.TECH or "") .. TLN.Wishlist.PRIORITY_LABEL[p] .. (p == "b" and "|r" or ""))
    local others = {}
    for _, w in ipairs(TLN.Wishlist.WhoWants(it.i)) do
      if TLN.Key(w.name) ~= me then others[#others + 1] = w.name end
    end
    c[3]:SetText(table.concat(others, ", "))
  end)
  self.wishList.empty:SetText("Nothing on your wishlist yet. Shift-click an item into the box above.")
  self.wishList.footer:SetText(#items .. " of " .. TLN.Wishlist.MAX .. " items  ·  click how much to change it, or an item to remove it"
    .. self.wishList:PageText())
end

---------------------------------------------------------------------------
-- Waiting (pending drops on this client)
---------------------------------------------------------------------------

local function BuildPending(v)
  local heading = W.Label(v, 16, W.TECH)
  heading:SetPoint("TOPLEFT", 0, -2)
  heading:SetText("Drops waiting to be recorded")
  local intro = W.Label(v, 11, W.MUTED)
  intro:SetPoint("TOPLEFT", 0, -24)
  intro:SetText("Collected while you're in a raid. Only you can see these. Click one to check it and record it.")
  local back = W.Button(v, "Back", 70, function() Tab:Show("list") end)
  back:SetPoint("TOPRIGHT", 0, 0)
  local clear = W.Button(v, "Dismiss all", 100, function()
    W.Confirm("Dismiss every drop waiting to be recorded?", function() Loot.ClearPending() end)
  end)
  clear:SetPoint("RIGHT", back, "LEFT", -8, 0)

  Tab.pending = W.PagedList(v, {
    top = -50, rows = 14,
    columns = { { "When", 8, 84, true }, { "Item", 96, 214 }, { "Who got it", 314, 106 }, { "From", 424, 150, true },
      { "Wanted", 578, 72 } },
    onClick = function(p) Tab:OpenForm(nil, p.pid) end,
    onScroll = function() Tab:RefreshPending() end,
    onEnter = ShowItemTip, onLeave = W.HideTooltip,
  })
end

function Tab:RefreshPending()
  local list = Loot.Pending()
  self.pending:SetItems(list, function(c, p)
    c[1]:SetText(TLN.ServerDate("%a %H:%M", p.at))
    c[2]:SetText(p.link)
    c[3]:SetText(p.player)
    -- one someone else's copy has recorded already: recording it here updates that record
    c[4]:SetText(Loot.RecordedAs(p) and (TLN.TECH .. "Already recorded|r") or Loot.PlaceText(p))
    local n = #TLN.Wishlist.WhoWants(p.itemId, WantedBy())
    c[5]:SetText(n > 0 and (TLN.TECH .. n .. "|r") or "")
  end)
  local q = Loot.QUALITY_LABEL[TLN_DB.settings.lootQuality] or "Epic and better"
  local s = TLN_DB.settings
  self.pending.empty:SetText(not s.lootCapture and "Recording drops is turned off in Settings."
    or s.lootAuto and "Nothing waiting. Drops are recorded straight away. Untick that in Settings to check each one here first."
    or ("Nothing waiting. " .. q .. " drops in raids show up here."))
  self.pending.footer:SetText(#list .. " waiting" .. self.pending:PageText())
end

---------------------------------------------------------------------------
-- Record / edit
---------------------------------------------------------------------------

local eventValues, eventLabels = { "" }, { [""] = "None" }

local function FillEvents(keep)
  wipe(eventValues)
  wipe(eventLabels)
  eventValues[1], eventLabels[""] = "", "None"
  local now = GetServerTime()
  for _, e in ipairs(TLN.Events.Past()) do
    if e.start >= now - 14 * DAY and not e.cancelled then
      eventValues[#eventValues + 1] = e.id
      eventLabels[e.id] = e.title .. " (" .. TLN.ServerDate("%d %b", e.start) .. ")"
    end
  end
  for _, e in ipairs(TLN.Events.Upcoming()) do
    if e.start <= now + DAY and not e.cancelled then
      table.insert(eventValues, 2, e.id)
      eventLabels[e.id] = e.title .. " (" .. TLN.ServerDate("%d %b", e.start) .. ")"
    end
  end
  if keep and keep ~= "" and not eventLabels[keep] then
    eventValues[#eventValues + 1] = keep
    eventLabels[keep] = EventTitle(keep) or "An older event"
  end
end

local function BuildForm(v)
  local f = {}
  Tab.f = f
  f.heading = W.Label(v, 16, W.TECH)
  f.heading:SetPoint("TOPLEFT", 0, -2)

  W.FieldLabel(v, "Item", 0, -34)
  f.item = W.Input(v, 400, "Shift-click an item into this box, or type its name", 400)
  f.item:SetPoint("TOPLEFT", 0, -50)
  W.AcceptLinks(f.item)
  f.item:SetScript("OnEnter", function(self) W.ItemTooltip(self, self:GetText()) end)
  f.item:SetScript("OnLeave", W.HideTooltip)
  W.FieldLabel(v, "Who got it", 416, -34)
  f.player = W.Input(v, 242, "Character name", 48)
  f.player:SetPoint("TOPLEFT", 416, -50)

  W.FieldLabel(v, "From (boss or mob)", 0, -90)
  f.source = W.Input(v, 240, "e.g. Ragnaros", 60)
  f.source:SetPoint("TOPLEFT", 0, -106)
  W.FieldLabel(v, "Instance", 256, -90)
  f.instance = W.Input(v, 402, "e.g. Molten Core", 60)
  f.instance:SetPoint("TOPLEFT", 256, -106)

  W.FieldLabel(v, "Event", 0, -146)
  f.event = W.Dropdown(v, eventValues, eventLabels, 342)
  f.event:SetPoint("TOPLEFT", 0, -162)
  W.FieldLabel(v, "Day", 358, -146)
  f.day = W.DayPicker(v, 216, function(at) f.at = at end)
  f.day:SetPoint("TOPLEFT", 358, -162)

  W.FieldLabel(v, "Note", 0, -202)
  f.note = W.Input(v, 658, "e.g. off-spec, or first one for the guild", 100)
  f.note:SetPoint("TOPLEFT", 0, -218)
  f.groupOnly = W.Toggle(v, "Only people in my group", function(on)
    Tab.groupOnly = on
    Tab:ShowWanted()
  end)
  f.groupOnly:SetPoint("TOPLEFT", 0, -254)
  f.wanted = W.Label(v, 12)
  f.wanted:SetWidth(658)
  f.wanted:SetSpacing(3)

  f.error = W.Label(v, 12)
  f.error:SetPoint("BOTTOMLEFT", 300, 6)
  f.save = W.Button(v, "Record", 110, function()
    local fields = { item = f.item:GetText(), player = f.player:GetText(), source = f.source:GetText(),
      instance = f.instance:GetText(),
      event = f.event.value, at = f.at, note = f.note:GetText() }
    local r, err
    if f.pid then r, err = Loot.ConfirmPending(f.pid, fields)
    else r, err = Loot.Save(f.id, fields) end
    if not r then f.error:SetText(err or "") return end
    if f.pid then Tab:Show(#Loot.Pending() > 0 and "pending" or "list")
    else Tab:ShowDetail(r.id) end
  end, true)
  f.save:SetPoint("BOTTOMLEFT", 0, 0)
  local cancel = W.Button(v, "Cancel", 80, function() Tab:Show(f.pid and "pending" or "list") end)
  cancel:SetPoint("LEFT", f.save, "RIGHT", 8, 0)
  f.dismiss = W.Button(v, "Dismiss", 80, function()
    Loot.DismissPending(f.pid)
    Tab:Show("pending")
  end)
  f.dismiss:SetPoint("LEFT", cancel, "RIGHT", 8, 0)
end

-- Who wants the form's item, under "Only people in my group" while I'm in one.
function Tab:ShowWanted()
  local f = self.f
  local inGroup = IsInGroup()
  f.groupOnly:SetShown(inGroup)
  f.groupOnly.text:SetShown(inGroup) -- the label isn't part of the box
  f.groupOnly:SetChecked(self.groupOnly)
  f.wanted:ClearAllPoints()
  f.wanted:SetPoint("TOPLEFT", 0, inGroup and -284 or -256)
  local only = WantedBy()
  local wanted = TLN.Wishlist.WantedText(f.itemId, only)
  if wanted ~= "" then
    f.wanted:SetText(TLN.TECH .. "Wanted by|r  " .. wanted)
  elseif only and TLN.Wishlist.WantedText(f.itemId) ~= "" then
    f.wanted:SetText(TLN.MUTED .. "Nobody in your group has it on their wishlist. Untick the box to see who else does.|r")
  else
    f.wanted:SetText("")
  end
end

-- id: edit a record; pid: record a pending drop; neither: record something new.
function Tab:OpenForm(id, pid)
  local r = id and Loot.Get(id)
  local p = pid and Loot.GetPending(pid)
  local src = r or p
  local f = self.f
  f.id, f.pid = r and r.id or nil, p and p.pid or nil
  f.heading:SetText(r and "Edit loot" or (p and "Record this drop" or "Record loot"))
  f.save:SetLabel(r and "Save changes" or "Record")
  f.item:SetText(src and (src.link ~= "" and src.link or src.item) or "")
  f.player:SetText(src and src.player or "")
  f.source:SetText(src and src.source or "")
  f.instance:SetText(src and src.instance or "")
  FillEvents(src and src.event)
  local current = TLN.Events.Current()
  f.event:SetValue(src and src.event or (current and current.id) or "")
  f.at = src and src.at or GetServerTime()
  f.day:SetValue(f.at)
  f.note:SetText(r and r.note or "")
  f.dismiss:SetShown(p ~= nil)
  local _, itemId = Loot.ParseLink(src and src.link or "")
  f.itemId = itemId
  self:ShowWanted()
  f.error:SetText("")
  self:Show("form")
  if not src then f.item:SetFocus() end
end

---------------------------------------------------------------------------

function Tab:Show(view)
  self.view = view
  W.ShowOnly(self.views, view)
  if view == "list" then self:RefreshList()
  elseif view == "pending" then self:RefreshPending()
  elseif view == "wishlist" then self:RefreshWishlist() end
end

function Tab:OnShow(view, id)
  if view == "detail" and id then self:ShowDetail(id, "list")
  elseif view == "night" and id then self:ShowNight(id)
  elseif view == "pending" and TLN.IAmOfficer() then self:Show("pending")
  elseif view == "form" then self:OpenForm(id)
  else self:Show(self.view == "form" and "list" or (self.view or "list")) end
end

function Tab:Refresh()
  if self.view == "list" then self:RefreshList()
  elseif self.view == "pending" then self:RefreshPending()
  elseif self.view == "wishlist" then self:RefreshWishlist()
  elseif self.view == "night" then self:ShowNight(self.night)
  elseif self.view == "detail" then self:ShowDetail(self.current) end
end

UI.RegisterTab("loot", {
  label = "Loot", order = 60,
  badge = function() return TLN.Loot.PendingCount() end,
  build = function(frame)
    Loot = TLN.Loot
    Tab.views = { list = W.View(frame), detail = W.View(frame), form = W.View(frame), pending = W.View(frame),
      wishlist = W.View(frame), night = W.View(frame) }
    BuildWishlist(Tab.views.wishlist)
    BuildList(Tab.views.list)
    BuildNight(Tab.views.night)
    BuildDetail(Tab.views.detail)
    BuildPending(Tab.views.pending)
    BuildForm(Tab.views.form)
    Tab:Show("list")
    return Tab
  end,
})
