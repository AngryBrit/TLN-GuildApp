-- The Lord Nelson – guild addon
-- Officer log tab (officers only): the changes this copy of the addon has seen, newest first.

local ADDON, ns = ...
local TLN = ns.TLN
local W = ns.W
local UI = ns.UI

local Tab = {}
local AU

local function Build(v)
  Tab.search = W.Search(v, 220, "Search who or what", 40)
  Tab.search:SetPoint("TOPLEFT", 0, 0)
  Tab.search.onChange = function()
    Tab.list.offset = 0
    Tab:Refresh()
  end
  local export = W.Button(v, "Export", 70, function()
    local search = Tab.search:GetText()
    TLN.Export.Show(search ~= "" and ("Officer log matching \"" .. TLN.Clean(search, 40) .. "\"") or "Officer log",
      function(fmt) return TLN.Export.Log(fmt, search) end)
  end)
  export:SetPoint("LEFT", Tab.search, "RIGHT", 8, 0)
  local note = W.Label(v, 11, W.MUTED)
  note:SetPoint("TOPLEFT", Tab.search, "TOPRIGHT", 90, 2)
  note:SetWidth(658 - 220 - 90)
  note:SetText("Changes this copy of the addon has seen, kept for " .. AU.KEEP_DAYS .. " days. "
    .. "Several changes made while you were offline show as one.")

  Tab.list = W.PagedList(v, {
    top = -38, rows = 15,
    columns = { { "When", 8, 120, true }, { "Who", 132, 110 }, { "What", 246, 410 } },
    onScroll = function() Tab:Refresh() end,
  })
end

function Tab:Refresh()
  if not TLN.IAmOfficer() then return end
  local list = AU.List(self.search:GetText())
  self.list:SetItems(list, function(c, e)
    c[1]:SetText(TLN.FormatDateTime(e.at))
    c[2]:SetText(e.who)
    c[3]:SetText(AU.Text(e))
  end)
  local searching = self.search:GetText() ~= ""
  self.list.empty:SetText(searching and "Nothing matches that search."
    or "Nothing yet. Changes show here as they reach you.")
  self.list.footer:SetText(#list .. " change(s)" .. self.list:PageText())
end

function Tab:OnShow() self:Refresh() end

UI.RegisterTab("log", {
  label = "Officer log", order = 75,
  visible = function() return TLN.IAmOfficer() end,
  build = function(frame)
    AU = TLN.Audit
    Build(frame)
    return Tab
  end,
})
