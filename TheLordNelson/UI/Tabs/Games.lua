-- The Lord Nelson – guild addon
-- Games tab: challenge a guildie, play noughts and crosses, Connect four or Battleships, and the
-- guild's leaderboard.

local ADDON, ns = ...
local TLN = ns.TLN
local W = ns.W
local UI = ns.UI

local Tab = {}
local GM, R

-- Game marks. Player 1 (the challenger) has the theme's accent; player 2 is gold, or blue in the
-- Blizzard look, whose accent is already gold.
local GOLD = { 0.96, 0.76, 0.26 }
local BLUE = { 0.35, 0.65, 1.0 }
local HIT = { 0.86, 0.33, 0.28 }
local SUNK = { 0.55, 0.16, 0.14 }
local function PlayerColour(p)
  if p == 1 then return W.TECH end
  return W.GameLook() and BLUE or GOLD
end
local function ColourName(p)
  if W.GameLook() then return p == 1 and "gold" or "blue" end
  if p == 2 then return "gold" end
  return W.Skin() and "the accent colour" or "blue"
end
local function Hex(c) return string.format("|cff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end

-- A square on a board: a flat button with a mark texture and a hover tint.
local function Square(parent, size, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(size, size)
  W.Paint(b, W.DARK2, 0.95)
  b.mark = b:CreateTexture(nil, "ARTWORK")
  b.mark:SetPoint("CENTER")
  b.mark:Hide()
  b.glow = b:CreateTexture(nil, "OVERLAY")
  b.glow:SetAllPoints()
  b.glow:SetColorTexture(W.TECH[1], W.TECH[2], W.TECH[3], 0.35)
  b.glow:Hide()
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  hl:SetColorTexture(W.TECH[1], W.TECH[2], W.TECH[3], 0.2)
  b:SetScript("OnClick", onClick)
  -- Shows a mark of colour c, `inset` pixels in from each side (or a dot of that size if dot).
  function b:Mark(c, inset, alpha)
    if not c then self.mark:Hide() return end
    self.mark:SetColorTexture(c[1], c[2], c[3], alpha or 1)
    self.mark:SetSize(size - 2 * inset, size - 2 * inset)
    self.mark:Show()
  end
  return b
end

---------------------------------------------------------------------------
-- Lobby: challenge someone, your games, the leaderboard
---------------------------------------------------------------------------

local NOBODY = "-"

local function BuildLobby(v)
  local intro = W.Label(v, 12, W.MUTED)
  intro:SetPoint("TOPLEFT", 0, -6)
  intro:SetWidth(650)
  intro:SetText("Challenge a guildie to a game. You both need this version of the addon, and moves may not get"
    .. " through in dungeons and raids, so play in the open world or a city.")

  W.FieldLabel(v, "Challenge", 0, -44)
  Tab.whoValues, Tab.whoLabels = { NOBODY }, { [NOBODY] = "Nobody online with games yet" }
  Tab.who = W.Dropdown(v, Tab.whoValues, Tab.whoLabels, 240)
  Tab.who:SetPoint("TOPLEFT", 0, -60)
  Tab.game = W.Dropdown(v, R.GAMES, R.LABEL, 190)
  Tab.game:SetPoint("LEFT", Tab.who, "RIGHT", 8, 0)
  Tab.challenge = W.Button(v, "Challenge", 100, function()
    if Tab.who.value == NOBODY then return end
    local s, err = GM.Challenge(Tab.who.value, Tab.game.value)
    Tab.error:SetText(s and "" or (err or ""))
    if s then Tab:Open(s.id) end
  end, true)
  Tab.challenge:SetPoint("LEFT", Tab.game, "RIGHT", 8, 0)
  Tab.error = W.Label(v, 11, W.MUTED)
  Tab.error:SetPoint("TOPLEFT", 0, -88)
  Tab.error:SetWidth(650)

  local mine = CreateFrame("Frame", nil, v)
  mine:SetPoint("TOPLEFT", 0, -106)
  mine:SetPoint("RIGHT", v, "RIGHT")
  mine:SetHeight(168)
  Tab.games = W.PagedList(mine, {
    rows = 5, emptyY = -56,
    columns = { { "Your games", 8, 150 }, { "Against", 166, 170 }, { "Where it's got to", 344, 306 } },
    onClick = function(s) Tab:Open(s.id) end,
    onScroll = function() Tab:RefreshLobby() end,
  })

  local boardHead = W.Label(v, 13, W.TECH)
  boardHead:SetPoint("TOPLEFT", 0, -292)
  boardHead:SetText("Leaderboard")
  local values, labels = { "all" }, { all = "All games" }
  for _, g in ipairs(R.GAMES) do values[#values + 1] = g; labels[g] = R.LABEL[g] end
  Tab.filter = W.Dropdown(v, values, labels, 190, nil, function() Tab.board.offset = 0 Tab:RefreshLobby() end)
  Tab.filter:SetPoint("TOPRIGHT", 0, -286)
  local lb = CreateFrame("Frame", nil, v)
  lb:SetPoint("TOPLEFT", 0, -316)
  lb:SetPoint("BOTTOMRIGHT")
  Tab.board = W.PagedList(lb, {
    rows = 5, emptyY = -56,
    columns = { { "", 8, 24, true }, { "Name", 36, 230 }, { "Wins", 280, 80 }, { "Losses", 370, 80 },
      { "Draws", 460, 80 }, { "Played", 550, 100, true } },
    onScroll = function() Tab:RefreshLobby() end,
  })
end

function Tab:RefreshCandidates()
  local values, labels = self.whoValues, self.whoLabels
  for i = #values, 1, -1 do values[i] = nil end
  local had = self.who.value
  for _, m in ipairs(GM.Candidates()) do
    values[#values + 1] = m.name
    labels[m.name] = m.name .. (m.level and m.level > 0 and ("  (" .. m.level .. ")") or "")
  end
  local any = #values > 0
  if not any then values[1] = NOBODY end
  local keep = false
  for _, v in ipairs(values) do if v == had then keep = true end end
  self.who:SetValue(keep and had or values[1])
  self.challenge:SetEnabled(any)
end

function Tab:RefreshLobby()
  self:RefreshCandidates()
  local list = GM.List()
  self.games:SetItems(list, function(c, s)
    c[1]:SetText(R.LABEL[s.game])
    c[2]:SetText(s.oppName)
    local status = GM.Status(s)
    c[3]:SetText(GM.NeedsMe(s) and (TLN.TECH .. status .. "|r") or status)
  end)
  self.games.empty:SetText("No games yet. Pick someone above and challenge them.")
  local waiting = GM.BadgeCount()
  self.games.footer:SetText((waiting > 0 and (waiting .. " waiting for you") or "") .. self.games:PageText())

  local filter = self.filter.value ~= "all" and self.filter.value or nil
  local rows = GM.Leaderboard(filter)
  local me = TLN.MyKey()
  self.board:SetItems(rows, function(c, r)
    local place
    for i, x in ipairs(rows) do if x == r then place = i break end end
    c[1]:SetText(place)
    c[2]:SetText(r.key == me and (TLN.TECH .. r.name .. " (you)|r") or r.name)
    c[3]:SetText(r.wins)
    c[4]:SetText(r.losses)
    c[5]:SetText(r.draws)
    c[6]:SetText(r.played)
  end)
  self.board.empty:SetText("No results yet. Win a game to get on the board.")
  self.board.footer:SetText("Results from the last year" .. self.board:PageText())
end

---------------------------------------------------------------------------
-- A game: one view, with a board for each kind of game
---------------------------------------------------------------------------

local function BuildTTT(parent)
  local box = CreateFrame("Frame", nil, parent)
  box:SetPoint("TOPLEFT", 0, 0)
  box:SetSize(280, 280)
  box.cells = {}
  for i = 1, 9 do
    local b = Square(box, 88, function() GM.Move(Tab.current, i) end)
    b:SetPoint("TOPLEFT", ((i - 1) % 3) * 96, -math.floor((i - 1) / 3) * 96)
    b.text = W.Label(b, 46, W.WHITE, "CENTER")
    b.text:SetPoint("CENTER", 0, 1)
    box.cells[i] = b
  end
  return box
end

local function BuildC4(parent)
  local box = CreateFrame("Frame", nil, parent)
  box:SetPoint("TOPLEFT", 0, 0)
  box:SetSize(7 * 44 + 8, 6 * 44 + 8)
  W.Paint(box, W.TECH, 0.22)
  box.cells = {}
  local function Column(col, on)
    for row = 1, 6 do box.cells[col][row].glow:SetShown(on) end
  end
  for col = 1, 7 do
    box.cells[col] = {}
    for row = 1, 6 do
      local b = Square(box, 40, function() GM.Move(Tab.current, col) end)
      b:SetPoint("BOTTOMLEFT", 6 + (col - 1) * 44, 6 + (row - 1) * 44)
      W.Paint(b, W.DARK, 0) -- just the hole
      b.disc = b:CreateTexture(nil, "ARTWORK")
      b.disc:SetPoint("TOPLEFT", 3, -3)
      b.disc:SetPoint("BOTTOMRIGHT", -3, 3)
      if b.CreateMaskTexture then
        local mask = b:CreateMaskTexture()
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(b.disc)
        b.disc:AddMaskTexture(mask)
      end
      b.glow:SetColorTexture(W.TECH[1], W.TECH[2], W.TECH[3], 0.18)
      b:SetScript("OnEnter", function() if GM.MyTurn(GM.Get(Tab.current)) then Column(col, true) end end)
      b:SetScript("OnLeave", function() Column(col, false) end)
      box.cells[col][row] = b
    end
  end
  return box
end

local function BuildGrid(parent, x, heading, onClick)
  local g = CreateFrame("Frame", nil, parent)
  g:SetPoint("TOPLEFT", x, 0)
  g:SetSize(228, 248)
  g.head = W.Label(g, 12, W.TECH)
  g.head:SetPoint("TOPLEFT", 0, 0)
  g.head:SetText(heading)
  g.cells = {}
  for i = 1, 100 do
    local b = Square(g, 21, onClick and function() onClick(i) end or nil)
    b:SetPoint("TOPLEFT", ((i - 1) % 10) * 23, -20 - math.floor((i - 1) / 10) * 23)
    if not onClick then b:EnableMouse(false) end
    g.cells[i] = b
  end
  return g
end

local function BuildBS(parent)
  local box = CreateFrame("Frame", nil, parent)
  box:SetPoint("TOPLEFT", 0, 0)
  box:SetSize(560, 290)
  box.mine = BuildGrid(box, 0, "Your fleet")
  box.theirs = BuildGrid(box, 290, "Their waters: click to fire", function(i) GM.Move(Tab.current, i) end)
  box.key = W.Label(box, 11, W.MUTED)
  box.key:SetPoint("TOPLEFT", 0, -262)
  box.key:SetWidth(560)
  box.key:SetText("Grey: ships.  Small square: a miss.  " .. Hex(HIT) .. "Red|r: a hit.  "
    .. Hex(SUNK) .. "Dark red|r: the shot that sank a ship.")
  return box
end

local function BuildGame(v)
  local g = {}
  Tab.g = g
  g.title = W.Label(v, 18)
  g.title:SetPoint("TOPLEFT", 0, -2)
  g.who = W.Label(v, 12, W.MUTED)
  g.who:SetPoint("TOPLEFT", 0, -28)
  g.status = W.Label(v, 14)
  g.status:SetPoint("TOPLEFT", 0, -50)
  g.status:SetWidth(650)

  local area = CreateFrame("Frame", nil, v)
  area:SetPoint("TOPLEFT", 0, -80)
  area:SetSize(658, 300)
  g.boards = { ttt = BuildTTT(area), c4 = BuildC4(area), bs = BuildBS(area) }

  local back = W.Button(v, "Back", 70, function() Tab:Show("lobby") end)
  back:SetPoint("BOTTOMLEFT", 0, 0)
  g.accept = W.Button(v, "Accept", 90, function() GM.Accept(Tab.current) end, true)
  g.accept:SetPoint("LEFT", back, "RIGHT", 16, 0)
  g.decline = W.Button(v, "Decline", 90, function()
    GM.Decline(Tab.current)
    Tab:Show("lobby")
  end)
  g.decline:SetPoint("LEFT", g.accept, "RIGHT", 8, 0)
  g.cancel = W.Button(v, "Take back challenge", 150, function()
    GM.Decline(Tab.current)
    Tab:Show("lobby")
  end)
  g.cancel:SetPoint("LEFT", back, "RIGHT", 16, 0)
  g.shuffle = W.Button(v, "Shuffle ships", 110, function() GM.Shuffle(Tab.current) end)
  g.shuffle:SetPoint("LEFT", back, "RIGHT", 16, 0)
  g.ready = W.Button(v, "Ready", 80, function() GM.Ready(Tab.current) end, true)
  g.ready:SetPoint("LEFT", g.shuffle, "RIGHT", 8, 0)
  g.resign = W.Button(v, "Resign", 80, function()
    local s = GM.Get(Tab.current)
    if not s then return end
    W.Confirm("Resign your game of " .. R.LABEL[s.game] .. " with " .. s.oppName .. "? It counts as a loss.", function()
      GM.Resign(s.id)
    end)
  end)
  g.resign:SetPoint("BOTTOMRIGHT", 0, 0)
  g.close = W.Button(v, "Close game", 100, function()
    GM.Close(Tab.current)
    Tab:Show("lobby")
  end)
  g.close:SetPoint("BOTTOMRIGHT", 0, 0)
end

local function DrawTTT(box, s)
  local board = R.ttt.Board(s.moves) or {}
  local winner, line = R.ttt.Result(s.moves)
  local inLine = {}
  for _, i in ipairs(type(line) == "table" and line or {}) do inLine[i] = true end
  for i, b in ipairs(box.cells) do
    local p = board[i]
    b.text:SetText(p == 1 and "X" or p == 2 and "O" or "")
    local c = PlayerColour(p)
    b.text:SetTextColor(c[1], c[2], c[3])
    b.glow:SetShown(inLine[i] == true)
  end
end

local function DrawC4(box, s)
  local board = R.c4.Board(s.moves) or {}
  local _, four = R.c4.Result(s.moves)
  local win = {}
  for _, cr in ipairs(type(four) == "table" and four or {}) do win[cr[1] * 10 + cr[2]] = true end
  for col = 1, 7 do
    for row = 1, 6 do
      local b = box.cells[col][row]
      local p = board[col] and board[col][row]
      local c = p and PlayerColour(p) or W.DARK
      b.disc:SetColorTexture(c[1], c[2], c[3], p and 1 or 0.9)
      b.glow:SetShown(win[col * 10 + row] == true)
    end
  end
end

local function DrawBS(box, s)
  local board = s.board or string.rep(".", 100)
  local theirShots, myShots = {}, {}
  for n, cell in ipairs(s.moves) do
    if (n % 2 == 1 and 1 or 2) == s.p then myShots[cell] = s.answers[n] or "?" else theirShots[cell] = s.answers[n] or "?" end
  end
  local function Draw(b, ship, shot)
    if shot == "h" then b:Mark(HIT, 2)
    elseif shot and shot:sub(1, 1) == "s" then b:Mark(SUNK, 1)
    elseif shot == "m" or shot == "?" then b:Mark(W.MUTED, 8, shot == "?" and 0.4 or 0.9)
    elseif ship then b:Mark(W.MUTED, 3, 0.45)
    else b:Mark(nil) end
  end
  for i = 1, 100 do
    Draw(box.mine.cells[i], board:sub(i, i) ~= ".", theirShots[i])
    Draw(box.theirs.cells[i], s.theirBoard and s.theirBoard:sub(i, i) ~= ".", myShots[i])
  end
  box.theirs.head:SetText(GM.MyTurn(s) and "Their waters: click to fire" or "Their waters")
end

function Tab:Open(id)
  local s = id and GM.Get(id)
  if not s then self:Show("lobby") return end
  if self.current ~= id then GM.Ping(id) end -- catch up on anything missed
  self.current = id
  self:Show("game")
end

function Tab:DrawGame()
  local s = self.current and GM.Get(self.current)
  if not s then self:Show("lobby") return end
  local g = self.g
  g.title:SetText(R.LABEL[s.game] .. " with " .. s.oppName)
  local mine, theirs = PlayerColour(s.p), PlayerColour(3 - s.p)
  local marks = s.game == "ttt" and { "X", "O" } or nil
  if s.game == "bs" then
    g.who:SetText(s.p == 1 and "You fire first." or s.oppName .. " fires first.")
  else
    local me = marks and marks[s.p] or ColourName(s.p)
    local them = marks and marks[3 - s.p] or ColourName(3 - s.p)
    g.who:SetText("You're " .. Hex(mine) .. me .. "|r, " .. s.oppName .. " is " .. Hex(theirs) .. them .. "|r. "
      .. (s.p == 1 and "You go first." or "They go first."))
  end
  local status = GM.Status(s)
  g.status:SetText(GM.NeedsMe(s) and (TLN.TECH .. status .. "|r") or status)
  for key, box in pairs(g.boards) do box:SetShown(key == s.game) end
  if s.game == "ttt" then DrawTTT(g.boards.ttt, s)
  elseif s.game == "c4" then DrawC4(g.boards.c4, s)
  else DrawBS(g.boards.bs, s) end

  local live = GM.IsLive(s)
  g.accept:SetShown(s.state == "asked")
  g.decline:SetShown(s.state == "asked")
  g.cancel:SetShown(s.state == "invite")
  g.shuffle:SetShown(s.state == "setup" and not s.ready)
  g.ready:SetShown(s.state == "setup" and not s.ready)
  g.close:SetShown(not live or GM.Abandoned(s))
  g.resign:SetShown(live and not GM.Abandoned(s) and (s.state == "play" or s.state == "setup"))
end

---------------------------------------------------------------------------

function Tab:Show(view)
  self.view = view
  W.ShowOnly(self.views, view)
  if view == "lobby" then self:RefreshLobby() else self:DrawGame() end
end

function Tab:OnShow(id)
  if id and GM.Get(id) then self:Open(id)
  else self:Show(self.view or "lobby") end
end

function Tab:Refresh()
  if self.view == "game" then self:DrawGame() else self:RefreshLobby() end
end

UI.RegisterTab("games", {
  label = "Games", order = 900, bottom = 60,
  badge = function() return TLN.Games.BadgeCount() end,
  build = function(frame)
    GM, R = TLN.Games, TLN.GameRules
    Tab.current = nil
    Tab.views = { lobby = W.View(frame), game = W.View(frame) }
    BuildLobby(Tab.views.lobby)
    BuildGame(Tab.views.game)
    Tab:Show("lobby")
    return Tab
  end,
})
