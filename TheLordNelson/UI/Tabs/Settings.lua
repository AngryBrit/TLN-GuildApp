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
  self.theme:SetValue(W.THEME_LABEL[TLN_DB.settings.theme] and TLN_DB.settings.theme or "nelson")
  for setting, c in pairs(self.sounds) do
    local key = TLN_DB.settings[setting]
    c:SetValue(TLN.SOUND_LABEL[key] and key or TLN.DEFAULTS[setting])
  end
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

    -- Appearance, in a column on the right beside General
    local a = CreateFrame("Frame", nil, frame)
    a:SetPoint("TOPLEFT", 430, 0)
    a:SetSize(228, 100)
    Section(a, "Appearance", 0)
    Tab.theme = W.Cycle(a, W.THEMES, W.THEME_LABEL, 210, "Theme: ", function(key) W.SwitchTheme(key) end)
    Tab.theme:SetPoint("TOPLEFT", 0, -24)
    local mm = W.Toggle(a, "Show the minimap button", function(on) ns.MinimapButton.SetShown(on) end)
    mm:SetPoint("TOPLEFT", 0, -56)
    Tab.toggles.minimap = mm

    -- Sounds, in the same column: one choice per kind of alert, with a button to hear it
    local snd = CreateFrame("Frame", nil, frame)
    snd:SetPoint("TOPLEFT", 430, -100)
    snd:SetSize(228, 160)
    Section(snd, "Sounds", 0)
    Tab.sounds = {}
    local choices = TLN.SoundChoices()
    for i, kind in ipairs(TLN.SOUND_KINDS) do
      local y = -24 - (i - 1) * 44
      local l = W.Label(snd, 11, W.MUTED)
      l:SetPoint("TOPLEFT", 0, y)
      l:SetText(kind.label)
      local c = W.Cycle(snd, choices, TLN.SOUND_LABEL, 160, nil, function(key)
        TLN_DB.settings[kind.setting] = key
        TLN.PlaySoundChoice(key)
      end)
      c:SetPoint("TOPLEFT", 0, y - 14)
      local play = W.Button(snd, "Play", 46, function() TLN.PlaySoundChoice(c.value) end)
      play:SetPoint("LEFT", c, "RIGHT", 4, 0)
      Tab.sounds[kind.setting] = c
    end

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
