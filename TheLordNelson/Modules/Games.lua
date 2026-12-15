-- The Lord Nelson – guild addon
-- Games: two guildies play noughts and crosses, Connect four or Battleships. The game itself is
-- whispered between the two players (message kind "G"); each result goes on a leaderboard the
-- whole guild syncs (collection "gameresults").
--
-- A "G" message is <sub><gameId>[:fields]:
--   i:<game>      invite (game is ttt, c4 or bs)     a  accept      d  decline, cancel or end
--   m:<n>:<move>  move number n                       q  resign
--   y             Battleships: my ships are placed
--   r:<n>:<ans>   Battleships: the answer to shot n (h hit, m miss, s<len> sunk)
--   v:<board>     Battleships: my board, shown when the game ends so answers can be checked
--   p:<m>:<a>     "I have m moves, and my first unanswered shot is a": resend what I'm missing
-- Every message can be sent again safely, so a lost whisper or a /reload recovers with "p".

local ADDON, ns = ...
local TLN = ns.TLN
local Store = ns.Store
local Rules = TLN.GameRules
local BS = Rules.bs

local GM = TLN.RegisterModule("Games", {})
local COL = "gameresults"

GM.MIN_VERSION = "2.16.0"   -- the first version with games; older copies ignore "G"
local INVITE_MINUTES = 10   -- an unanswered challenge lapses
local IDLE_MINUTES = 30     -- after this long without a move, either player may close the game
local KEEP_HOURS = 24       -- finished games stay in the list this long
local INVITE_GAP = 30       -- seconds between challenges from (or to) the same player
local MAX_LIVE = 6          -- games open at once
local KEEP_DAYS = 365       -- leaderboard results

GM.IDLE_MINUTES = IDLE_MINUTES

---------------------------------------------------------------------------
-- Leaderboard: one record per finished game, written by the loser (for a draw, by whichever
-- player's key sorts first), so nobody can give themselves a win.
---------------------------------------------------------------------------

local function Writer(winnerKey, loserKey, draw)
  if draw then return winnerKey < loserKey and winnerKey or loserKey end
  return loserKey
end

local function Sanitize(r)
  local game = Rules.LABEL[r.game] and r.game
  local winner, loser = TLN.Pretty(TLN.Clean(r.winner, 48)), TLN.Pretty(TLN.Clean(r.loser, 48))
  local wk, lk, owner = TLN.Key(winner), TLN.Key(loser), TLN.Key(r.owner)
  local at = tonumber(r.at)
  if not game or not wk or not lk or wk == "" or lk == "" or wk == lk or not at or not owner then return nil end
  local draw = r.draw == true
  if owner ~= Writer(wk, lk, draw) then return nil end
  return {
    id = r.id, game = game, winner = winner, loser = loser, draw = draw, at = math.floor(at), owner = owner,
    updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy, deleted = r.deleted,
  }
end

Store.Register(COL, { code = "gm", write = "owner", sanitize = Sanitize,
  expired = function(r, now) return (r.at or 0) < now - KEEP_DAYS * 86400 end })

-- Wins, losses and draws per player, for one game or (nil) all of them. Most wins first, then the
-- best win rate.
function GM.Leaderboard(game)
  local rows, list = {}, {}
  local function Row(name)
    local k = TLN.Key(name)
    if not rows[k] then
      rows[k] = { key = k, name = name, wins = 0, losses = 0, draws = 0 }
      list[#list + 1] = rows[k]
    end
    return rows[k]
  end
  for _, r in ipairs(Store.List(COL, function(r) return not game or r.game == game end)) do
    local w, l = Row(r.winner), Row(r.loser)
    if r.draw then
      w.draws, l.draws = w.draws + 1, l.draws + 1
    else
      w.wins, l.losses = w.wins + 1, l.losses + 1
    end
  end
  for _, row in ipairs(list) do
    row.played = row.wins + row.losses + row.draws
    row.rate = row.played > 0 and row.wins / row.played or 0
  end
  table.sort(list, function(a, b)
    if a.wins ~= b.wins then return a.wins > b.wins end
    if a.rate ~= b.rate then return a.rate > b.rate end
    return a.key < b.key
  end)
  return list
end

---------------------------------------------------------------------------
-- My games, saved per character so they carry on after a /reload
---------------------------------------------------------------------------

local function Mine()
  local me = TLN.MyKey()
  if not me or not TLN_DB then return {} end
  TLN_DB.games = TLN_DB.games or {}
  TLN_DB.games[me] = TLN_DB.games[me] or {}
  return TLN_DB.games[me]
end

function GM.Get(id) return Mine()[id] end

local function Live(s) return s.state ~= "over" end
GM.IsLive = Live

local function Now() return GetServerTime() end

local function Send(s, msg) ns.Sync.Whisper("G" .. msg, s.to) end

-- The player who makes move n: 1 for odd moves, 2 for even.
local function Mover(n) return (n % 2 == 1) and 1 or 2 end

local function MyMove(s, n) return Mover(n) == s.p end

-- Shots one player has made, as { [cell] = n }, from the move list.
local function Shots(s, player)
  local out = {}
  for n, cell in ipairs(s.moves) do
    if Mover(n) == player then out[cell] = n end
  end
  return out
end

-- The answers to one player's shots, in order: { { n, cell, answer } }.
local function Answers(s, player)
  local out = {}
  for n, cell in ipairs(s.moves) do
    if Mover(n) == player then out[#out + 1] = { n = n, cell = cell, answer = s.answers[n] } end
  end
  return out
end

local function HitsOn(s, player) -- ship cells hit by player's shots
  local list = {}
  for _, a in ipairs(Answers(s, player)) do list[#list + 1] = a.answer end
  return BS.Hits(list)
end

function GM.MyTurn(s)
  if not s or s.state ~= "play" then return false end
  if s.game == "bs" and not (s.ready and s.oppReady) then return false end
  return MyMove(s, #s.moves + 1)
end

-- Needs me: a challenge to answer, my move, or ships to place.
function GM.NeedsMe(s)
  return s.state == "asked" or GM.MyTurn(s) or (s.state == "setup" and not s.ready)
end

function GM.BadgeCount()
  local n = 0
  for _, s in pairs(Mine()) do
    if GM.NeedsMe(s) then n = n + 1 end
  end
  return n
end

-- My games: those needing me first, then live ones, then finished; newest first within each.
function GM.List()
  local list = {}
  for _, s in pairs(Mine()) do list[#list + 1] = s end
  local function Rank(s) return GM.NeedsMe(s) and 1 or (Live(s) and 2 or 3) end
  table.sort(list, function(a, b)
    if Rank(a) ~= Rank(b) then return Rank(a) < Rank(b) end
    return (a.t or 0) > (b.t or 0)
  end)
  return list
end

function GM.Abandoned(s)
  return s and Live(s) and (s.state == "play" or s.state == "setup") and Now() - (s.t or 0) >= IDLE_MINUTES * 60
end

-- One line on where a game's got to.
function GM.Status(s)
  local them = s.oppName
  if s.state == "invite" then return "Waiting for " .. them .. " to accept" end
  if s.state == "asked" then return them .. " has challenged you" end
  if s.state == "setup" then
    if not s.ready then return "Place your ships, then press Ready" end
    return "Waiting for " .. them .. " to place their ships"
  end
  if s.state == "play" then
    if GM.Abandoned(s) then return "No move for " .. IDLE_MINUTES .. " minutes. You can close this game" end
    if GM.MyTurn(s) then return "Your move" end
    return "Waiting for " .. them
  end
  if s.result == "win" then return "You won" .. (s.why and (". " .. s.why) or "") end
  if s.result == "loss" then return "You lost" .. (s.why and (". " .. s.why) or "") end
  if s.result == "draw" then return "A draw" end
  return "No result" .. (s.why and (". " .. s.why) or "")
end

---------------------------------------------------------------------------
-- Finishing a game
---------------------------------------------------------------------------

local function Record(s)
  if s.recorded or s.game == nil then return true end
  local me, them = TLN.Me(), s.oppName
  local rec
  if s.result == "loss" then
    rec = { winner = them, loser = me, draw = false }
  elseif s.result == "draw" and TLN.MyKey() == Writer(TLN.MyKey(), s.opp, true) then
    rec = { winner = them, loser = me, draw = true }
  else
    s.recorded = true -- nothing for me to write
    return true
  end
  rec.game, rec.at, rec.owner = s.game, s.ended or Now(), TLN.MyKey()
  if Store.Put(COL, s.id, rec) then s.recorded = true end
  return s.recorded
end

-- Battleships: check the answers I got against the board they showed. Returns true if they match.
local function CheckReveal(s)
  if not s.theirBoard then return nil end
  local ok = BS.Honest(s.theirBoard, Answers(s, s.p))
  if not ok then
    s.cheated = true
    s.result, s.why = "void", s.oppName .. "'s answers didn't match their board"
  end
  return ok
end

-- The result's sound. Straight after a shot's sound (sinking the last ship) it waits a moment.
local shotSoundAt
local function ResultSound(result)
  local name = result == "win" and "win" or result == "loss" and "lose" or result == "draw" and "draw"
  if not name then return end
  if shotSoundAt and GetTime() - shotSoundAt < 0.5 then
    C_Timer.After(0.8, function() if TLN.Active() then TLN.PlayGameSound(name) end end)
  else
    TLN.PlayGameSound(name)
  end
end

local function Finish(s, result, why)
  if not Live(s) then return end
  s.state, s.result, s.why, s.ended, s.t = "over", result, why, Now(), Now()
  if s.game == "bs" and result ~= "void" then
    if not s.sentReveal then Send(s, "v" .. s.id .. ":" .. s.board) s.sentReveal = true end
    -- A loss by sinking waits for their board; a resignation needs no check.
    if result == "loss" and not s.resigned then
      if CheckReveal(s) ~= nil then Record(s) end
    else
      CheckReveal(s)
      Record(s)
    end
  else
    Record(s)
  end
  local label = Rules.LABEL[s.game]
  local text = s.result == "win" and ("You beat " .. s.oppName .. " at " .. label .. ".")
    or s.result == "loss" and (s.oppName .. " beat you at " .. label .. ".")
    or s.result == "draw" and ("Your game of " .. label .. " with " .. s.oppName .. " is a draw.")
    or ("Your game of " .. label .. " with " .. s.oppName .. " ended with no result.")
  TLN.Print(text .. (s.why and (" " .. s.why .. ".") or ""))
  ResultSound(s.result)
  TLN.Changed()
end

-- After a move or answer: has the game ended?
local function CheckEnd(s)
  if s.game == "bs" then
    if HitsOn(s, 3 - s.p) >= BS.CELLS then Finish(s, "loss") return end
    if HitsOn(s, s.p) >= BS.CELLS then Finish(s, "win") end
    return
  end
  local winner = Rules[s.game].Result(s.moves)
  if winner == 0 then Finish(s, "draw")
  elseif winner then Finish(s, winner == s.p and "win" or "loss") end
end

---------------------------------------------------------------------------
-- My actions
---------------------------------------------------------------------------

local lastInvite = {} -- [key] = time of the last challenge to or from them

local function VersionNumber(v)
  local a, b, c = tostring(v or ""):match("^(%d+)%.?(%d*)%.?(%d*)")
  return (tonumber(a) or 0) * 10000 + (tonumber(b) or 0) * 100 + (tonumber(c) or 0)
end

-- True if someone's online with a copy that has games.
function GM.CanPlay(name)
  local v = ns.Sync.UserVersion(name)
  return v ~= nil and VersionNumber(v) >= VersionNumber(GM.MIN_VERSION)
end

-- Guildies I could challenge right now: online, running games, not me. Sorted by name.
function GM.Candidates()
  local out, me = {}, TLN.MyKey()
  for _, m in ipairs(TLN.rosterList or {}) do
    if m.online and m.key ~= me and GM.CanPlay(m.name) then out[#out + 1] = m end
  end
  table.sort(out, function(a, b) return a.key < b.key end)
  return out
end

local function LiveCount()
  local n = 0
  for _, s in pairs(Mine()) do
    if Live(s) then n = n + 1 end
  end
  return n
end

local function NewId()
  return string.format("%x%04x", Now(), math.random(0, 65535))
end

-- Challenges a guildie. Returns the game, or nil and why not.
function GM.Challenge(name, game)
  if not TLN.Active() then return nil, TLN.InactiveMessage() end
  local me = TLN.MyKey()
  if not me or not TLN.RosterLoaded() then return nil, "Still loading the guild roster. Try again in a moment." end
  if not Rules.LABEL[game] then return nil, "Pick a game: ttt (noughts and crosses), c4 (Connect four) or bs (Battleships)." end
  local m = TLN.RosterEntry(name)
  if not m then return nil, "There's nobody called " .. TLN.Pretty(name) .. " in the guild." end
  if m.key == me then return nil, "You can't challenge yourself." end
  if not m.online then return nil, m.name .. " isn't online." end
  if not GM.CanPlay(m.name) then return nil, m.name .. " needs version " .. GM.MIN_VERSION .. " or later of the addon to play." end
  if LiveCount() >= MAX_LIVE then return nil, "You've got " .. MAX_LIVE .. " games going. Finish one first." end
  if lastInvite[m.key] and Now() - lastInvite[m.key] < INVITE_GAP then return nil, "You've just challenged " .. m.name .. ". Give them a moment." end
  lastInvite[m.key] = Now()
  local s = { id = NewId(), game = game, opp = m.key, oppName = m.name, to = m.name, p = 1, state = "invite",
    moves = {}, answers = {}, created = Now(), t = Now() }
  Mine()[s.id] = s
  Send(s, "i" .. s.id .. ":" .. game)
  TLN.Print("Challenged " .. m.name .. " to " .. Rules.LABEL[game] .. ". Waiting for them to accept.")
  TLN.Changed()
  return s
end

local function Begin(s)
  if s.game == "bs" then
    s.state = "setup"
    s.board = s.board or BS.RandomBoard()
  else
    s.state = "play"
  end
  s.t = Now()
end

function GM.Accept(id)
  local s = GM.Get(id)
  if not s or s.state ~= "asked" then return false end
  Begin(s)
  Send(s, "a" .. s.id)
  TLN.Changed()
  return true
end

-- Declines a challenge, or takes back one I sent.
function GM.Decline(id)
  local s = GM.Get(id)
  if not s or (s.state ~= "asked" and s.state ~= "invite") then return false end
  Send(s, "d" .. s.id)
  Mine()[id] = nil
  TLN.Changed()
  return true
end

-- Makes my move: a cell (noughts and crosses, Battleships) or a column (Connect four).
function GM.Move(id, move)
  local s = GM.Get(id)
  if not GM.MyTurn(s) then return false end
  if s.game == "bs" then
    if type(move) ~= "number" or move < 1 or move > 100 or move % 1 ~= 0 or Shots(s, s.p)[move] then return false end
  elseif not Rules[s.game].Legal(s.moves, move) then
    return false
  end
  s.moves[#s.moves + 1] = move
  s.t = Now()
  Send(s, "m" .. s.id .. ":" .. #s.moves .. ":" .. move)
  TLN.PlayGameSound("move")
  if s.game ~= "bs" then CheckEnd(s) end
  TLN.Changed()
  return true
end

function GM.Shuffle(id)
  local s = GM.Get(id)
  if not s or s.state ~= "setup" or s.ready then return false end
  s.board = BS.RandomBoard()
  TLN.Changed()
  return true
end

function GM.Ready(id)
  local s = GM.Get(id)
  if not s or s.state ~= "setup" or s.ready then return false end
  s.ready, s.t = true, Now()
  Send(s, "y" .. s.id)
  if s.oppReady then s.state = "play" end
  TLN.Changed()
  return true
end

function GM.Resign(id)
  local s = GM.Get(id)
  if not s or (s.state ~= "play" and s.state ~= "setup") then return false end
  Send(s, "q" .. s.id)
  s.resigned = "me"
  Finish(s, "loss", "You resigned")
  return true
end

-- Closes a finished game, or one that's gone quiet (with no result).
function GM.Close(id)
  local s = GM.Get(id)
  if not s then return false end
  if Live(s) then
    if not GM.Abandoned(s) then return false end
    Send(s, "d" .. s.id)
  end
  Mine()[id] = nil
  TLN.Changed()
  return true
end

-- Asks the other player to resend anything I've missed. Throttled.
function GM.Ping(id, force)
  local s = GM.Get(id)
  if not s or not Live(s) or s.state == "asked" then return false end
  if not force and s.pinged and Now() - s.pinged < 15 then return false end
  s.pinged = Now()
  local firstGap = #s.moves + 1
  if s.game == "bs" then
    for n = 1, #s.moves do
      if MyMove(s, n) and not s.answers[n] then firstGap = n break end
    end
  end
  Send(s, "p" .. s.id .. ":" .. #s.moves .. ":" .. firstGap)
  return true
end

---------------------------------------------------------------------------
-- Their messages
---------------------------------------------------------------------------

local function Accepted(s) -- their move or ready means they accepted, even if I missed the "a"
  if s.state == "invite" then Begin(s) end
end

local H = {}

function H.i(s, id, rest, sender, key)
  if s then return end
  local game = rest:match("^(%a+%d?)$")
  if not Rules.LABEL[game] then return end
  if lastInvite[key] and Now() - lastInvite[key] < INVITE_GAP then return end
  lastInvite[key] = Now()
  if LiveCount() >= MAX_LIVE then ns.Sync.Whisper("Gd" .. id, sender) return end
  local m = TLN.RosterEntry(sender)
  local name = m and m.name or TLN.Pretty(sender)
  s = { id = id, game = game, opp = key, oppName = name, to = sender, p = 2, state = "asked",
    moves = {}, answers = {}, created = Now(), t = Now() }
  Mine()[id] = s
  local label = Rules.LABEL[game]
  TLN.Print(TLN.TECH .. name .. "|r challenges you to " .. label .. ". Type " .. TLN.TECH .. "/tln games|r to play.")
  TLN.PlayAlertSound("game")
  local inCombat = InCombatLockdown and InCombatLockdown()
  if not inCombat and ns.W and ns.W.Confirm then
    ns.W.Confirm(name .. " challenges you to " .. label .. ". Play?", function()
      if GM.Accept(id) and ns.UI and ns.UI.Show then ns.UI.Show("games", id) end
    end)
  end
  TLN.Changed()
end

function H.a(s)
  if not s or s.state ~= "invite" then return end
  Begin(s)
  TLN.Print(s.oppName .. " accepted your challenge to " .. Rules.LABEL[s.game] .. ".")
  TLN.PlayGameSound("accepted")
  TLN.Changed()
end

function H.d(s)
  if not s then return end
  if s.state == "invite" then
    TLN.Print(s.oppName .. " turned down your challenge to " .. Rules.LABEL[s.game] .. ".")
    TLN.PlayGameSound("declined")
    Mine()[s.id] = nil
  elseif s.state == "asked" then
    Mine()[s.id] = nil
  elseif Live(s) then
    Finish(s, "void", s.oppName .. " closed the game")
  end
  TLN.Changed()
end

function H.y(s)
  if not s or s.game ~= "bs" or not Live(s) then return end
  Accepted(s)
  s.oppReady, s.t = true, Now()
  if s.ready and s.state == "setup" then
    s.state = "play"
    if GM.MyTurn(s) then TLN.PlayGameSound("turn") end
  end
  TLN.Changed()
end

function H.m(s, id, rest)
  if not s or not Live(s) or s.state == "asked" then return end
  local n, move = rest:match("^(%d+):(%d+)$")
  n, move = tonumber(n), tonumber(move)
  if not n or MyMove(s, n) then return end
  if n <= #s.moves then return end -- already have it
  if n > #s.moves + 1 then GM.Ping(s.id) return end
  Accepted(s)
  if s.game == "bs" then
    if not s.ready or move < 1 or move > 100 or Shots(s, 3 - s.p)[move] then return end
    s.oppReady = true
    if s.state == "setup" then s.state = "play" end
    local shotAt = {}
    for cell in pairs(Shots(s, 3 - s.p)) do shotAt[cell] = true end
    s.moves[n] = move
    s.answers[n] = BS.Answer(s.board, shotAt, move)
    Send(s, "r" .. s.id .. ":" .. n .. ":" .. s.answers[n])
    if n > 1 and not s.answers[n - 1] then GM.Ping(s.id) end -- my last shot's answer is missing
  else
    if s.state ~= "play" or not Rules[s.game].Legal(s.moves, move) then return end
    s.moves[n] = move
  end
  s.t = Now()
  CheckEnd(s)
  if Live(s) and GM.MyTurn(s) then TLN.PlayGameSound("turn") end
  TLN.Changed()
end

function H.r(s, id, rest)
  if not s or s.game ~= "bs" then return end
  local n, ans = rest:match("^(%d+):(%w+)$")
  n = tonumber(n)
  if not n or not s.moves[n] or not MyMove(s, n) or s.answers[n] then return end
  if not (ans == "h" or ans == "m" or ans:match("^s[2-5]$")) then return end
  s.answers[n], s.t = ans, Now()
  shotSoundAt = TLN.PlayGameSound(ans == "h" and "hit" or ans == "m" and "miss" or "sunk") and GetTime() or shotSoundAt
  if ans:sub(1, 1) == "s" then
    TLN.Print("You sank " .. s.oppName .. "'s " .. BS.NAMES[tonumber(ans:sub(2))] .. ".")
  end
  if Live(s) then CheckEnd(s) end
  TLN.Changed()
end

function H.v(s, id, rest)
  if not s or s.game ~= "bs" or s.theirBoard or not BS.Valid(rest) then return end
  s.theirBoard = rest
  if Live(s) then return end -- checked when the game ends
  if s.result == "loss" and not s.resigned and not s.recorded then
    if CheckReveal(s) then Record(s) else TLN.Print(s.why .. ", so the game isn't counted.") end
  elseif s.result == "win" and not s.resigned then
    if not CheckReveal(s) then TLN.Print(s.why .. ", so the game isn't counted.") end
  end
  TLN.Changed()
end

function H.q(s)
  if not s or not Live(s) or s.state == "asked" or s.state == "invite" then return end
  s.resigned = "them"
  Finish(s, "win", s.oppName .. " resigned")
end

function H.p(s, id, rest, sender)
  if not s then ns.Sync.Whisper("Gd" .. id, sender) return end
  local m, a = rest:match("^(%d+):(%d+)$")
  m, a = tonumber(m) or 0, tonumber(a) or 1
  if s.state == "invite" then Begin(s) end -- they're playing, so they accepted
  if s.p == 2 and s.state ~= "asked" then Send(s, "a" .. s.id) end
  if s.game == "bs" and s.ready then Send(s, "y" .. s.id) end
  for n = m + 1, #s.moves do
    if MyMove(s, n) then Send(s, "m" .. s.id .. ":" .. n .. ":" .. s.moves[n]) end
  end
  if s.game == "bs" then
    for n = a, #s.moves do
      if not MyMove(s, n) and s.answers[n] then Send(s, "r" .. s.id .. ":" .. n .. ":" .. s.answers[n]) end
    end
    if s.sentReveal then Send(s, "v" .. s.id .. ":" .. s.board) end
  end
  if s.resigned == "me" then Send(s, "q" .. s.id) end
end

function GM.OnMessage(body, channel, sender)
  if channel ~= "WHISPER" or not TLN.Active() or not TLN.MyKey() then return end
  local sub, id, rest = body:match("^(%a)(%x+):?(.*)$")
  if not sub or not H[sub] or #id > 16 then return end
  local key = TLN.Key(sender)
  if not key or key == TLN.MyKey() then return end
  local s = GM.Get(id)
  if s and s.opp ~= key then return end -- only my opponent can play their side
  H[sub](s, id, rest, sender, key)
end

ns.Sync.Handle("G", GM.OnMessage)

---------------------------------------------------------------------------
-- Housekeeping: lapsed challenges, old finished games, results that couldn't be saved yet
---------------------------------------------------------------------------

function GM.Tidy()
  if not TLN.Active() or not TLN.MyKey() then return end
  local now, changed = Now(), false
  for id, s in pairs(Mine()) do
    if (s.state == "invite" or s.state == "asked") and now - (s.created or 0) > INVITE_MINUTES * 60 then
      if s.state == "invite" then
        TLN.Print(s.oppName .. " didn't answer your challenge to " .. Rules.LABEL[s.game] .. ".")
        TLN.PlayGameSound("declined")
      end
      Mine()[id], changed = nil, true
    elseif s.state == "over" then
      if not s.recorded and s.result ~= "void" and not (s.game == "bs" and s.result == "loss" and not s.resigned and not s.theirBoard) then
        Record(s)
      end
      if now - (s.ended or 0) > KEEP_HOURS * 3600 then Mine()[id], changed = nil, true end
    end
  end
  if changed then TLN.Changed() end
end

function GM.OnLogin()
  C_Timer.After(10, function()
    if not TLN.Active() then return end
    GM.Tidy()
    for id, s in pairs(Mine()) do
      if Live(s) then GM.Ping(id, true) end
    end
  end)
  if C_Timer.NewTicker then C_Timer.NewTicker(60, GM.Tidy) end
end

---------------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------------

local ALIASES = {
  ttt = "ttt", noughts = "ttt", xo = "ttt", tictactoe = "ttt",
  c4 = "c4", connect = "c4", connect4 = "c4", connectfour = "c4",
  bs = "bs", battleships = "bs", battleship = "bs", ships = "bs",
}
GM.ALIASES = ALIASES

TLN.AddCommand({ "games", "game" }, "games", "play noughts and crosses, Connect four or Battleships with a guildie", function()
  if ns.UI and ns.UI.Show then ns.UI.Show("games") return end
  local list = GM.List()
  if #list == 0 then TLN.Print("You've no games going. Challenge someone with /tln challenge <name> <ttt|c4|bs>.") return end
  for _, s in ipairs(list) do
    TLN.Print(Rules.LABEL[s.game] .. " with " .. s.oppName .. ": " .. GM.Status(s))
  end
end)

TLN.AddCommand({ "challenge" }, "challenge <name> <ttt|c4|bs>", "challenge a guildie to a game", function(rest)
  local name, which = rest:match("^(.-)%s+(%S+)$")
  local game = which and ALIASES[strlower(which)]
  if not name or name == "" or not game then
    TLN.Print("Usage: /tln challenge <name> <ttt|c4|bs>, for example /tln challenge Collingwud Ashford c4")
    return
  end
  local s, err = GM.Challenge(name, game)
  if not s then TLN.Print(err) end
end)
