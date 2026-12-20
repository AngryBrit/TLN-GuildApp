-- The Lord Nelson – guild addon
-- Settings tab.

local ADDON, ns = ...
local TLN = ns.TLN
local W = ns.W
local UI = ns.UI

local Tab = { toggles = {} }

local GENERAL = {
  { key = "loginAnnouncements", label = "Tell me about new announcements and polls when I log in" },
  { key = "groupAlerts", label = "Tell me when a guildie posts in the group finder" },
  { key = "craftAlerts", label = "Tell me when someone asks for something I can make" },
  { key = "eventAlerts", label = "Tell me when events change, and about ones I haven't answered" },
}

local LOOT = {
  { key = "lootCapture", label = "Record good drops in raids" },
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
    y = y - 24
  end
  return y
end

function Tab:Refresh()
  for key, t in pairs(self.toggles) do t:SetChecked(TLN_DB.settings[key]) end
  -- the look in use: a saved EllesmereUI choice shows as the guild's while EllesmereUI isn't running
  self.theme:SetValue(W.theme)
  for setting, c in pairs(self.sounds) do
    local key = TLN_DB.settings[setting]
    c:SetValue(TLN.SOUND_LABEL[key] and key or TLN.DEFAULTS[setting])
  end
  self.quality:SetValue(TLN.Loot.QUALITY_LABEL[TLN_DB.settings.lootQuality] and TLN_DB.settings.lootQuality or 4)
  self.quietFrom:SetValue(tonumber(TLN_DB.settings.quietFrom) or 23)
  self.quietTo:SetValue(tonumber(TLN_DB.settings.quietTo) or 8)
  local officer = TLN.IAmOfficer()
  self.lootFrame:SetShown(officer)
  self.lootNote:SetShown(not officer)
  -- below the left column (a member's loot section is shorter), and below the quiet hours block on the right
  self.info:SetPoint("TOPLEFT", 0, math.min(officer and self.infoY or (self.infoY + 42), self.quietBottom))
  local update = TLN.newerVersion and (TLN.TECH .. "Version " .. TLN.newerVersion .. " is out. Update it in the CurseForge app, or get it from "
    .. TLN.DOWNLOAD .. ", then restart the game.|r\n") or ""
  -- With an update to mention, the line about syncing makes way for it, so the text still fits.
  self.info:SetText(update .. string.format(
    "Version %s.  Guild ranks 0 to %d count as officers (0 is the Guild Master). Change it with "
    .. TLN.TECH .. "/tln officerrank <n>|r. Everyone in the guild should use the same setting."
    .. (update == "" and "\nEverything syncs automatically when you log in and whenever someone makes a change. "
      .. "Use Sync now to fetch updates again." or ""),
    TLN.VERSION, TLN_DB.settings.officerRank))
end

function Tab:OnShow() self:Refresh() end

UI.RegisterTab("settings", {
  label = "Settings", order = 1000, bottom = 30,
  build = function(frame)
    local y = 0
    y = Section(frame, "General", y)
    y = AddToggles(frame, GENERAL, y) - 6

    -- Appearance, in a column on the right beside General
    local a = CreateFrame("Frame", nil, frame)
    a:SetPoint("TOPLEFT", 430, 0)
    a:SetSize(228, 100)
    Section(a, "Appearance", 0)
    Tab.theme = W.Dropdown(a, W.THEMES, W.THEME_LABEL, 210, "Theme: ", function(key) W.SwitchTheme(key) end)
    Tab.theme:SetPoint("TOPLEFT", 0, -24)
    local mm = W.Toggle(a, "Show the minimap button", function(on) ns.MinimapButton.SetShown(on) end)
    mm:SetPoint("TOPLEFT", 0, -56)
    Tab.toggles.minimap = mm

    -- Sounds, in the same column: one choice per kind of alert, with a button to hear it
    local snd = CreateFrame("Frame", nil, frame)
    snd:SetPoint("TOPLEFT", 430, -100)
    snd:SetSize(228, 210)
    Section(snd, "Sounds", 0)
    Tab.sounds = {}
    local choices = TLN.SoundChoices()
    for i, kind in ipairs(TLN.SOUND_KINDS) do
      local y = -24 - (i - 1) * 40
      local l = W.Label(snd, 11, W.MUTED)
      l:SetPoint("TOPLEFT", 0, y)
      l:SetText(kind.label)
      local c = W.Dropdown(snd, choices, TLN.SOUND_LABEL, 160, nil, function(key)
        TLN_DB.settings[kind.setting] = key
        TLN.PlaySoundChoice(key)
      end)
      c:SetPoint("TOPLEFT", 0, y - 14)
      local play = W.Button(snd, "Play", 46, function() TLN.PlaySoundChoice(c.value) end)
      play:SetPoint("LEFT", c, "RIGHT", 4, 0)
      Tab.sounds[kind.setting] = c
    end
    local gs = W.Toggle(snd, "Play sounds in games", function(on) TLN_DB.settings.gameSounds = on end)
    gs:SetPoint("TOPLEFT", 0, -24 - #TLN.SOUND_KINDS * 40)
    Tab.toggles.gameSounds = gs

    -- Quiet hours, under Sounds: no sounds or screen alerts at these times
    local q = CreateFrame("Frame", nil, frame)
    q:SetPoint("TOPLEFT", 430, -312)
    q:SetSize(228, 130)
    Section(q, "Quiet hours", 0)
    local function QuietToggle(key, label, y)
      local t = W.Toggle(q, label, function(on) TLN_DB.settings[key] = on end)
      t:SetPoint("TOPLEFT", 0, y)
      Tab.toggles[key] = t
    end
    QuietToggle("quietHours", "Every day between", -24)
    local hours, hourLabel = {}, {}
    for h = 0, 23 do hours[#hours + 1] = h; hourLabel[h] = string.format("%02d:00", h) end
    Tab.quietFrom = W.Dropdown(q, hours, hourLabel, 86, nil, function(h) TLN_DB.settings.quietFrom = h end)
    Tab.quietFrom:SetPoint("TOPLEFT", 24, -50)
    local to = W.Label(q, 11, W.MUTED)
    to:SetPoint("LEFT", Tab.quietFrom, "RIGHT", 6, 0)
    to:SetText("and")
    Tab.quietTo = W.Dropdown(q, hours, hourLabel, 86, nil, function(h) TLN_DB.settings.quietTo = h end)
    Tab.quietTo:SetPoint("LEFT", to, "RIGHT", 6, 0)
    QuietToggle("quietCombat", "In combat", -78)
    QuietToggle("quietInstance", "In dungeons and raids", -104)
    local note = W.Label(q, 11, W.MUTED)
    note:SetPoint("TOPRIGHT", 0, -2)
    note:SetJustifyH("RIGHT")
    note:SetText("Chat still shows")
    Tab.quietBottom = -312 - 130

    y = Section(frame, "Blacklist warnings", y)
    y = AddToggles(frame, TLN.Blacklist.SETTINGS, y) - 6

    -- Loot collection: everyone records drops in raids. Members record Epic and better straight away;
    -- officers choose how good, and whether to check each one first.
    y = Section(frame, "Loot", y)
    y = AddToggles(frame, LOOT, y)
    Tab.lootNote = W.Label(frame, 11, W.MUTED)
    Tab.lootNote:SetPoint("TOPLEFT", 24, y - 2)
    Tab.lootNote:SetText("Epic and better, straight into the guild's loot history.")
    Tab.lootFrame = CreateFrame("Frame", nil, frame)
    Tab.lootFrame:SetPoint("TOPLEFT", 0, y)
    Tab.lootFrame:SetSize(400, 60)
    Tab.quality = W.Dropdown(Tab.lootFrame, TLN.Loot.QUALITIES, TLN.Loot.QUALITY_LABEL, 200, "Record: ", function(q)
      TLN_DB.settings.lootQuality = q
    end)
    Tab.quality:SetPoint("TOPLEFT", 24, -2)
    local auto = W.Toggle(Tab.lootFrame, "Straight away (untick to check each one in Waiting first)",
      function(on) TLN_DB.settings.lootAuto = on end)
    auto:SetPoint("TOPLEFT", 24, -34)
    Tab.toggles.lootAuto = auto
    y = y - 66

    Tab.info = W.Label(frame, 11, W.MUTED)
    Tab.info:SetPoint("TOPLEFT", 0, y)
    Tab.infoY = y
    Tab.info:SetWidth(658)
    Tab.info:SetSpacing(3)
    return Tab
  end,
})
