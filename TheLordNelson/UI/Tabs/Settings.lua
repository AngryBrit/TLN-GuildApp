-- The Lord Nelson – guild addon
-- Settings tab.

local ADDON, ns = ...
local TLN = ns.TLN
local W = ns.W
local UI = ns.UI

local Tab = { toggles = {} }

local GENERAL = {
  { key = "loginAnnouncements", label = "Tell me about new announcements when I log in" },
  { key = "groupAlerts", label = "Tell me when a guildie posts in the group finder" },
  { key = "craftAlerts", label = "Tell me when someone asks for something I can make" },
}

local LOOT = {
  { key = "lootCapture", label = "Collect good drops while I'm in a group, so I can record them" },
}

local function Section(v, text, y)
  local l = W.Label(v, 13, W.TECH)
  l:SetPoint("TOPLEFT", 0, y)
  l:SetText(text)
  return y - 24
end

local function AddToggles(v, list, y)
  for _, s in ipairs(list) do
    local t = W.Toggle(v, s.label, function(on) TLN_DB.settings[s.key] = on end)
    t:SetPoint("TOPLEFT", 0, y)
    Tab.toggles[s.key] = t
    y = y - 26
  end
  return y
end

function Tab:Refresh()
  for key, t in pairs(self.toggles) do t:SetChecked(TLN_DB.settings[key]) end
  self.quality:SetValue(TLN.Loot.QUALITY_LABEL[TLN_DB.settings.lootQuality] and TLN_DB.settings.lootQuality or 4)
  local officer = TLN.IAmOfficer()
  self.lootHeading:SetShown(officer)
  self.lootFrame:SetShown(officer)
  self.info:SetPoint("TOPLEFT", 0, officer and self.infoY or (self.infoY + 86))
  local update = TLN.newerVersion and (TLN.TECH .. "Version " .. TLN.newerVersion .. " is out. Get it from "
    .. TLN.DOWNLOAD .. ", then restart the game.|r\n") or ""
  self.info:SetText(update .. string.format(
    "Version %s.  Guild ranks 0 to %d count as officers (0 is the Guild Master). Change it with "
    .. TLN.TECH .. "/tln officerrank <n>|r. Everyone in the guild should use the same setting.\n"
    .. "Everything syncs automatically when you log in and whenever someone makes a change. "
    .. "Use Sync now to fetch updates again.",
    TLN.VERSION, TLN_DB.settings.officerRank))
end

function Tab:OnShow() self:Refresh() end

UI.RegisterTab("settings", {
  label = "Settings", order = 1000, bottom = true,
  build = function(frame)
    local y = 0
    y = Section(frame, "General", y)
    y = AddToggles(frame, GENERAL, y) - 10
    y = Section(frame, "Blacklist warnings", y)
    y = AddToggles(frame, TLN.Blacklist.SETTINGS, y) - 10

    -- Officers only: loot collection
    Tab.lootHeading = W.Label(frame, 13, W.TECH)
    Tab.lootHeading:SetPoint("TOPLEFT", 0, y)
    Tab.lootHeading:SetText("Loot (officers)")
    y = y - 24
    Tab.lootFrame = CreateFrame("Frame", nil, frame)
    Tab.lootFrame:SetPoint("TOPLEFT", 0, y)
    Tab.lootFrame:SetSize(658, 56)
    AddToggles(Tab.lootFrame, LOOT, 0)
    Tab.quality = W.Cycle(Tab.lootFrame, TLN.Loot.QUALITIES, TLN.Loot.QUALITY_LABEL, 200, "Collect: ", function(q)
      TLN_DB.settings.lootQuality = q
    end)
    Tab.quality:SetPoint("TOPLEFT", 24, -26)
    y = y - 62

    Tab.info = W.Label(frame, 11, W.MUTED)
    Tab.info:SetPoint("TOPLEFT", 0, y)
    Tab.infoY = y
    Tab.info:SetWidth(658)
    Tab.info:SetSpacing(3)
    return Tab
  end,
})
