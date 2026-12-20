-- The Lord Nelson – guild addon
-- Home tab: welcome, guild summary and announcements.

local ADDON, ns = ...
local TLN = ns.TLN
local W = ns.W
local UI = ns.UI

local Tab = {}
local AN
local QUICK = { { "accept", "Coming" }, { "tentative", "Maybe" }, { "decline", "Can't" } }

local function BuildMain(v)
  Tab.welcome = W.Label(v, 16, W.TECH)
  Tab.welcome:SetPoint("TOPLEFT", 0, 0)
  Tab.summary = W.Label(v, 12, W.MUTED)
  Tab.summary:SetPoint("TOPLEFT", 0, -24)
  Tab.summary:SetWidth(658) Tab.summary:SetWordWrap(false)
  Tab.since = W.Label(v, 12, W.MUTED)
  Tab.since:SetPoint("TOPLEFT", 0, -42)
  Tab.since:SetWidth(658) Tab.since:SetWordWrap(false)

  local soon = W.Label(v, 13, W.WHITE)
  soon:SetPoint("TOPLEFT", 0, -74)
  soon:SetText("Coming up")
  local all = W.Button(v, "All events", 100, function() UI.Show("events") end)
  all:SetPoint("TOPRIGHT", 0, -68)
  Tab.events = W.PagedList(v, {
    top = -100, rows = 3, height = 100, emptyY = -40,
    columns = { { "When", 8, 140 }, { "Event", 152, 210 }, { "Replies", 368, 116, true }, { "Your reply", 492, 164 } },
    onClick = function(e) UI.Show("events", "detail", e.id) end,
  })
  Tab.events.empty:SetText("No events planned yet.")
  -- Quick reply: Coming / Maybe / Can't on each row, the current reply in the accent colour. The role
  -- is the one already given, or the profile's.
  for _, row in ipairs(Tab.events.rows) do
    row.quick = {}
    local x = 492
    for _, s in ipairs(QUICK) do
      local b = W.Button(row, s[2], 52, function()
        if not row.item then return end
        local r, err = TLN.Events.SignUp(row.item.id, s[1])
        if not r and err then TLN.Print(err) end
      end)
      b:SetHeight(20)
      b:SetPoint("LEFT", x, 0)
      b.status, b.text = s[1], s[2]
      row.quick[#row.quick + 1] = b
      x = x + 56
    end
  end

  local head = W.Label(v, 13, W.WHITE)
  head:SetPoint("TOPLEFT", 0, -214)
  head:SetText("Announcements")
  Tab.post = W.Button(v, "Post announcement", 150, function() Tab:OpenForm() end, true)
  Tab.post:SetPoint("TOPRIGHT", 0, -208)

  Tab.list = W.PagedList(v, {
    top = -242, rows = 8,
    columns = { { "Title", 8, 380 }, { "Posted by", 400, 120, true }, { "Date", 530, 110, true } },
    onClick = function(r) Tab:ShowDetail(r.id) end,
    onScroll = function() Tab:RefreshMain() end,
  })
  Tab.list.empty:SetText("No announcements yet.")
end

function Tab:RefreshMain()
  self.welcome:SetText("Welcome back, " .. (TLN.Me() or "friend"))
  local bits = {}
  if IsInGuild() then
    bits[#bits + 1] = string.format("%d of %d guild members online", TLN.OnlineCount(), #TLN.rosterList)
  else
    bits[#bits + 1] = "You're not in a guild"
  end
  local groups = #TLN.Groups.List()
  if groups > 0 then bits[#bits + 1] = groups .. (groups == 1 and " group" or " groups") .. " looking for people" end
  local crafts = TLN.Professions.ForMeCount()
  if crafts > 0 then bits[#bits + 1] = crafts .. (crafts == 1 and " craft request" or " craft requests") .. " you can make" end
  local total, reviewing = TLN.Blacklist.Counts()
  bits[#bits + 1] = string.format("%d on the blacklist, %d awaiting review", total, reviewing)
  self.summary:SetText(table.concat(bits, "  ·  "))
  local since = TLN.SinceLastOnText()
  self.since:SetText(since ~= "" and ("Since you were last on: " .. since) or "")
  self.post:SetShown(TLN.IAmOfficer())

  local EV = TLN.Events
  local upcoming = {}
  for _, e in ipairs(EV.Upcoming()) do
    if #upcoming < 3 then upcoming[#upcoming + 1] = e end
  end
  self.events:SetItems(upcoming, function(cells, e)
    cells[1]:SetText(TLN.ServerDate("%a %d %b, %H:%M", e.start))
    cells[2]:SetText(EV.TitleText(e))
    cells[3]:SetText(e.cancelled and "Cancelled" or EV.SummaryText(e.id))
    cells[4]:SetText("")
    local mine = EV.MySignUp(e.id)
    -- The game's buttons are gold already, so there the chosen one is white.
    local chosen = W.GameLook() and "|cffffffff" or TLN.TECH
    for _, b in ipairs(cells[1]:GetParent().quick) do
      b:SetShown(not e.cancelled)
      b:SetLabel((mine and mine.status == b.status) and (chosen .. b.text .. "|r") or b.text)
    end
  end)

  local list = AN.List()
  self.list:SetItems(list, function(cells, r)
    local tag = r.pinned and (TLN.TECH .. "Pinned|r  ") or ""
    if AN.IsUnread(r) then tag = tag .. TLN.TECH .. "New|r  " end
    cells[1]:SetText(tag .. r.title)
    cells[2]:SetText(r.author or "?")
    cells[3]:SetText(TLN.FormatDate(r.posted))
  end)
  local unread = AN.UnreadCount()
  self.list.footer:SetText(#list .. " announcement(s)" .. (unread > 0 and ("  ·  " .. unread .. " unread") or "") .. self.list:PageText())
end

---------------------------------------------------------------------------
-- Announcement detail
---------------------------------------------------------------------------

local function BuildDetail(v)
  local d = {}
  Tab.d = d
  d.title = W.Label(v, 18)
  d.title:SetPoint("TOPLEFT", 0, -2)
  d.title:SetWidth(650) d.title:SetWordWrap(false)
  d.meta = W.Label(v, 12, W.MUTED)
  d.meta:SetPoint("TOPLEFT", 0, -30)
  W.Line(v, -50)
  d.body = W.ScrollText(v, 650)
  d.body:SetPoint("TOPLEFT", 0, -60)
  d.body:SetPoint("BOTTOMRIGHT", 0, 36)

  local back = W.Button(v, "Back", 70, function() Tab:Show("main") end)
  back:SetPoint("BOTTOMLEFT", 0, 0)
  d.officer = CreateFrame("Frame", nil, v)
  d.officer:SetPoint("BOTTOMLEFT", 78, 0)
  d.officer:SetSize(400, 24)
  local edit = W.Button(d.officer, "Edit", 70, function() Tab:OpenForm(Tab.current) end)
  edit:SetPoint("LEFT", 0, 0)
  d.pin = W.Button(d.officer, "Pin", 80, function()
    local r = AN.Get(Tab.current)
    if r then AN.Save(r.id, r.title, r.body, not r.pinned) end
  end)
  d.pin:SetPoint("LEFT", edit, "RIGHT", 8, 0)
  local remove = W.Button(d.officer, "Remove", 80, function()
    local r = AN.Get(Tab.current)
    if r then
      W.Confirm("Remove the announcement \"" .. r.title .. "\" for everyone?", function()
        AN.Delete(r.id)
        Tab:Show("main")
      end)
    end
  end)
  remove:SetPoint("LEFT", d.pin, "RIGHT", 8, 0)
end

function Tab:ShowDetail(id)
  local r = AN.Get(id)
  if not r then self:Show("main") return end
  self.current = id
  AN.MarkRead(r)
  local d = self.d
  d.title:SetText(r.title)
  d.meta:SetText("Posted by " .. (r.author or "?") .. " on " .. TLN.FormatDate(r.posted)
    .. (r.pinned and "  ·  Pinned" or "")
    .. ((r.updated or 0) > (r.posted or 0) + 60 and ("  ·  Edited " .. TLN.FormatDate(r.updated)) or ""))
  d.body:SetText(r.body ~= "" and r.body or "No details.")
  d.officer:SetShown(TLN.IAmOfficer())
  d.pin:SetLabel(r.pinned and "Unpin" or "Pin")
  self:Show("detail")
end

---------------------------------------------------------------------------
-- Post / edit form
---------------------------------------------------------------------------

local function BuildForm(v)
  local f = {}
  Tab.f = f
  f.heading = W.Label(v, 16, W.TECH)
  f.heading:SetPoint("TOPLEFT", 0, -2)
  W.FieldLabel(v, "Title", 0, -34)
  f.title = W.Input(v, 658, "e.g. Raid times are changing", 80)
  f.title:SetPoint("TOPLEFT", 0, -50)
  W.FieldLabel(v, "Message", 0, -88)
  f.body = W.MultiInput(v, 658, 290, "Write the announcement here", 1000)
  f.body.box:SetPoint("TOPLEFT", 0, -104)
  f.pinned = W.Toggle(v, "Pin to the top of Home")
  f.pinned:SetPoint("TOPLEFT", 0, -406)

  f.error = W.Label(v, 12)
  f.error:SetPoint("BOTTOMLEFT", 220, 6)
  local save = W.Button(v, "Post", 120, function()
    local r, err = AN.Save(f.id, f.title:GetText(), f.body:GetText(), f.pinned:GetChecked())
    if not r then f.error:SetText(err or "") return end
    Tab:ShowDetail(r.id)
  end, true)
  save:SetPoint("BOTTOMLEFT", 0, 0)
  f.save = save
  local cancel = W.Button(v, "Cancel", 80, function() Tab:Show("main") end)
  cancel:SetPoint("LEFT", save, "RIGHT", 8, 0)
end

function Tab:OpenForm(id)
  local r = id and AN.Get(id)
  local f = self.f
  f.id = r and r.id or nil
  f.heading:SetText(r and "Edit announcement" or "Post an announcement")
  f.save:SetLabel(r and "Save changes" or "Post")
  f.title:SetText(r and r.title or "")
  f.body:SetText(r and r.body or "")
  f.pinned:SetChecked(r and r.pinned)
  f.error:SetText("")
  self:Show("form")
  if not r then f.title:SetFocus() end
end

---------------------------------------------------------------------------

function Tab:Show(view)
  self.view = view
  W.ShowOnly(self.views, view)
  if view == "main" then self:RefreshMain() end
end

function Tab:OnShow(view, id)
  if view == "detail" and id then self:ShowDetail(id) else self:Show(self.view or "main") end
end

function Tab:Refresh()
  if self.view == "main" then self:RefreshMain()
  elseif self.view == "detail" then self:ShowDetail(self.current) end
end

UI.RegisterTab("home", {
  label = "Home", order = 10,
  badge = function() return TLN.Announcements.UnreadCount() end,
  build = function(frame)
    AN = TLN.Announcements
    Tab.views = { main = W.View(frame), detail = W.View(frame), form = W.View(frame) }
    BuildMain(Tab.views.main)
    BuildDetail(Tab.views.detail)
    BuildForm(Tab.views.form)
    Tab:Show("main")
    return Tab
  end,
})
