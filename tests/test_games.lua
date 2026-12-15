-- Games: the rules, a game played over whispers, checks on every move, resigning, resuming,
-- Battleships answers checked against the board, and the leaderboard.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, GM, R = ns.TLN, ns.TLN.Games, ns.TLN.GameRules
local TTT, C4, BS = R.ttt, R.c4, R.bs
local T0 = NOW
local OPP = "Memberlass Hart" -- online in the stub roster

-- A message from another player, and the game messages we've sent since last asked.
local function From(who, body) ns.Sync.OnAddonMessage("TLN", "G" .. body, "WHISPER", who) end
local function Sent()
  RunTimers()
  local out = {}
  for _, s in ipairs(SENT) do
    if s.msg:sub(1, 1) == "G" then out[#out + 1] = s.msg:sub(2) end
  end
  ClearSent()
  return out
end
local function Has(list, msg)
  for _, m in ipairs(list) do if m == msg then return true end end
  return false
end
local function Results()
  local out = {}
  for _, r in ipairs(SentRecords(ns)) do if r.code == "gm" then out[#out + 1] = r end end
  return out
end

---------------------------------------------------------------------------
-- Rules
---------------------------------------------------------------------------

check(TTT.Result({ 1, 4, 2, 5, 3 }) == 1, "noughts and crosses: three across wins")
check(TTT.Result({ 1, 2, 5, 3, 7, 4, 6, 8 }) == nil, "noughts and crosses: no line yet")
check(TTT.Result({ 4, 1, 5, 2, 9, 3 }) == 2, "noughts and crosses: the second player can win")
check(TTT.Result({ 1, 2, 3, 5, 4, 6, 8, 7, 9 }) == 0, "noughts and crosses: a full board with no line is a draw")
check(TTT.Legal({ 1 }, 2) and not TTT.Legal({ 1 }, 1) and not TTT.Legal({ 1 }, 10) and not TTT.Legal({ 1, 4, 2, 5, 3 }, 9),
  "noughts and crosses: only empty cells, and nothing once it's won")

check(C4.Result({ 1, 2, 1, 2, 1, 2, 1 }) == 1, "Connect four: four up wins")
check(C4.Result({ 1, 1, 2, 2, 3, 3, 4 }) == 1, "Connect four: four across wins")
check(C4.Result({ 1, 2, 2, 3, 3, 4, 3, 4, 4, 7, 4 }) == 1, "Connect four: four on the diagonal wins")
check(C4.Result({ 7, 6, 6, 5, 5, 4, 5, 4, 4, 1, 4 }) == 1, "Connect four: four on the other diagonal wins")
check(C4.Result({ 1, 2, 2, 3, 3, 4, 3, 4, 4, 7 }) == nil, "Connect four: three isn't enough")
check(not C4.Legal({ 1, 1, 1, 1, 1, 1 }, 1) and C4.Legal({ 1, 1, 1, 1, 1, 1 }, 2), "Connect four: a full column takes no more")

local FB = "11111......2222.......333.......444.......55" .. string.rep(".", 56)
local SHIPS = { 1, 2, 3, 4, 5, 12, 13, 14, 15, 23, 24, 25, 33, 34, 35, 43, 44 }
check(BS.Valid(FB), "Battleships: a proper fleet is valid")
local valid = true
for i = 1, 50 do
  math.randomseed(i)
  if not BS.Valid(BS.RandomBoard()) then valid = false end
end
check(valid, "Battleships: random fleets are always valid")
check(not BS.Valid(string.rep(".", 100)) and not BS.Valid(FB:sub(1, 99)) and not BS.Valid("1111..1" .. FB:sub(8)),
  "Battleships: missing, short or broken fleets aren't valid")
check(not BS.Valid("1111.1" .. FB:sub(7)), "Battleships: a ship must be in one piece")
check(not BS.Valid(".........1" .. "1111" .. FB:sub(15)), "Battleships: a ship can't wrap round the edge")
check(BS.Answer(FB, {}, 6) == "m" and BS.Answer(FB, {}, 43) == "h" and BS.Answer(FB, { [43] = true }, 44) == "s2",
  "Battleships: miss, hit and sunk")
check(BS.Honest(FB, { { cell = 43, answer = "h" }, { cell = 44, answer = "s2" }, { cell = 6, answer = "m" } }),
  "Battleships: true answers pass the check")
check(not BS.Honest(FB, { { cell = 43, answer = "m" } }), "Battleships: a hit called a miss fails the check")

---------------------------------------------------------------------------
-- Leaderboard records: only the loser (or for a draw, the first by name) writes one
---------------------------------------------------------------------------

local function result(fields)
  local r = { game = "ttt", winner = "Officerguy Steele", loser = OPP, at = T0, owner = "memberlass hart", updatedBy = OPP, updated = T0 }
  for k, v in pairs(fields) do r[k] = v end
  return r
end
Receive(ns, "gameresults", "aa01", result({}), "GUILD", OPP)
check(ns.Store.Get("gameresults", "aa01") ~= nil, "a loser's own record is accepted")
Receive(ns, "gameresults", "aa02", result({ winner = OPP, loser = "Altylass Hart" }), "GUILD", OPP)
check(ns.Store.Get("gameresults", "aa02") == nil, "nobody can record a win for themselves")
Receive(ns, "gameresults", "aa03", result({ draw = true, winner = OPP, loser = "Altylass Hart" }), "GUILD", OPP)
check(ns.Store.Get("gameresults", "aa03") == nil, "a draw is written by the player whose name sorts first")
Receive(ns, "gameresults", "aa04", result({ draw = true, winner = "Altylass Hart", loser = OPP, owner = "altylass hart",
  updatedBy = "Altylass Hart" }), "GUILD", "Altylass Hart")
check(ns.Store.Get("gameresults", "aa04") ~= nil, "the right player can record a draw")
Receive(ns, "gameresults", "aa05", result({ game = "chess" }), "GUILD", OPP)
Receive(ns, "gameresults", "aa06", result({ loser = "Officerguy Steele" }), "GUILD", OPP)
check(ns.Store.Get("gameresults", "aa05") == nil and ns.Store.Get("gameresults", "aa06") == nil,
  "unknown games and someone playing themselves are refused")

---------------------------------------------------------------------------
-- Challenging
---------------------------------------------------------------------------

Sent()
local s, err = GM.Challenge(OPP, "ttt")
check(not s and err:find("needs version"), "can't challenge someone without a version that has games")
ns.Sync.OnAddonMessage("TLN", "H" .. GM.MIN_VERSION, "WHISPER", OPP)
check(#GM.Candidates() == 1 and GM.Candidates()[1].name == OPP, "online guildies with games can be challenged")
check(not GM.Challenge("Otherofficer Quayle", "ttt"), "can't challenge someone offline")
check(not GM.Challenge("Officerguy Steele", "ttt"), "can't challenge yourself")
check(not GM.Challenge(OPP, "chess"), "only the three games")

s = GM.Challenge(OPP, "ttt")
local id = s and s.id
local sent = Sent()
check(s and s.state == "invite" and Has(sent, "i" .. id .. ":ttt"), "a challenge is whispered")
check(SENT and TLN_DB.games["officerguy steele"][id] == s, "the game is saved for this character")
check(not GM.Move(id, 1), "no moves before they accept")
check(not GM.Challenge(OPP, "c4"), "can't challenge the same player again straight away")

From(OPP, "a" .. id)
check(s.state == "play" and GM.MyTurn(s) and GM.Status(s) == "Your move", "they accept; the challenger goes first")
check(GM.BadgeCount() == 1, "the tab counts games waiting for me")
check(GM.Move(id, 1) and Has(Sent(), "m" .. id .. ":1:1"), "my move is whispered")
check(not GM.Move(id, 2), "can't move twice in a row")
check(GM.Status(s) == "Waiting for " .. OPP, "then it's their move")

From("Altylass Hart", "m" .. id .. ":2:5")
check(#s.moves == 1, "someone else can't move in my game")
From(OPP, "m" .. id .. ":2:1")
check(#s.moves == 1, "an illegal move is ignored")
From(OPP, "m" .. id .. ":4:5")
check(#s.moves == 1 and Has(Sent(), "p" .. id .. ":1:2"), "a move from the future asks them to resend")
From(OPP, "m" .. id .. ":1:9")
check(#s.moves == 1, "they can't make my move")
From(OPP, "m" .. id .. ":2:4")
check(#s.moves == 2 and s.moves[2] == 4, "their move arrives")
From(OPP, "m" .. id .. ":2:4")
check(#s.moves == 2, "a repeated move is ignored")

GM.Move(id, 2)
From(OPP, "m" .. id .. ":4:5")
ClearPrints()
check(GM.Move(id, 3) and s.state == "over" and s.result == "win", "three in a row wins")
check(Printed("You beat Memberlass Hart at Noughts and crosses"), "the winner is told")
RunTimers()
check(#Results() == 0, "the winner writes nothing")
check(not GM.Move(id, 9), "no moves once it's over")
-- The loser's record arrives
Receive(ns, "gameresults", id, result({ at = NOW }), "GUILD", OPP)

---------------------------------------------------------------------------
-- Being challenged, and losing
---------------------------------------------------------------------------

local asked, accept
ns.W = { Confirm = function(q, yes) asked, accept = q, yes end }
for i = #PLAYED, 1, -1 do PLAYED[i] = nil end
ClearPrints()
From(OPP, "ib0001:c4")
local g = GM.Get("b0001")
check(g == nil, "a second challenge from the same player straight away is ignored")
SetNow(NOW + 31)
From(OPP, "ib0001:c4")
g = GM.Get("b0001")
check(g and g.state == "asked" and g.p == 2, "a challenge arrives")
check(Printed("Memberlass Hart|r challenges you to Connect four") and PLAYED[1] == SOUNDKIT.IG_PLAYER_INVITE,
  "with a message and its own sound")
check(asked and asked:find("Play%?") and GM.BadgeCount() == 1, "and a popup, and it counts on the tab")
Sent()
accept()
check(g.state == "play" and Has(Sent(), "ab0001"), "accepting from the popup tells them")
check(not GM.MyTurn(g), "the challenger moves first")
for _, mv in ipairs({ { 1, 1 }, { 2, 2 }, { 3, 1 }, { 4, 2 }, { 5, 1 }, { 6, 2 }, { 7, 1 } }) do
  if mv[1] % 2 == 1 then From(OPP, "mb0001:" .. mv[1] .. ":" .. mv[2]) else GM.Move("b0001", mv[2]) end
end
check(g.state == "over" and g.result == "loss", "four up for them: I lose")
RunTimers()
local rs = Results()
check(#rs == 1 and rs[1].id == "b0001" and rs[1].rec.winner == OPP and rs[1].rec.loser == "Officerguy Steele"
  and rs[1].rec.owner == "officerguy steele" and rs[1].rec.game == "c4", "the loser writes the result")
ClearSent()

---------------------------------------------------------------------------
-- Declining, resigning, closing, resuming
---------------------------------------------------------------------------

SetNow(NOW + 31)
From(OPP, "ic0001:ttt")
check(GM.Decline("c0001") and GM.Get("c0001") == nil and Has(Sent(), "dc0001"), "declining tells them and drops it")

SetNow(NOW + 31)
s = GM.Challenge(OPP, "ttt")
Sent()
From(OPP, "d" .. s.id)
check(GM.Get(s.id) == nil, "a declined challenge goes away")

SetNow(NOW + 31)
s = GM.Challenge(OPP, "ttt")
id = s.id
From(OPP, "m" .. id .. ":2:5")
check(s.state == "invite" and #s.moves == 0, "they can't move first")
GM.Move(id, 1) -- not accepted yet: refused
check(#s.moves == 0, "nor can I before they accept")
From(OPP, "p" .. id .. ":0:1")
check(s.state == "play", "a resend request means they've accepted, even if the accept went missing")
GM.Move(id, 1)
Sent()
From(OPP, "p" .. id .. ":0:1")
check(Has(Sent(), "m" .. id .. ":1:1"), "a resend request gets my moves again")
From(OPP, "pffff99:0:1")
check(Has(Sent(), "dffff99"), "a resend request for a game I don't have says so")

check(not GM.Close(id), "a game in play can't be closed straight away")
SetNow(NOW + 31 * 60)
check(GM.Abandoned(s) and GM.Status(s):find("close this game"), "after 30 minutes quiet it can be closed")
check(GM.Close(id) and GM.Get(id) == nil and Has(Sent(), "d" .. id), "closing a quiet game tells them")

SetNow(NOW + 31)
s = GM.Challenge(OPP, "c4")
id = s.id
From(OPP, "a" .. id)
ClearSent()
check(GM.Resign(id) and s.result == "loss", "I resign")
RunTimers()
rs = Results()
check(Has(Sent(), "q" .. id) and #rs == 1, "resigning tells them, and I write the loss")
RunTimers()
check(#ns.Store.List("gameresults", function(r) return r.id == id and r.loser == "Officerguy Steele" end) == 1,
  "resigning counts as a loss")

SetNow(NOW + 31)
From(OPP, "ic0002:ttt")
GM.Accept("c0002")
From(OPP, "mc0002:1:5")
From(OPP, "qc0002")
check(GM.Get("c0002").result == "win", "they resign: I win")

---------------------------------------------------------------------------
-- Battleships
---------------------------------------------------------------------------

-- Plays a Battleships game where I'm the challenger and sink their fleet (laid out as FB).
-- lie: the cell where they call a hit a miss.
SetNow(NOW + 31)
s = GM.Challenge(OPP, "bs")
id = s.id
From(OPP, "a" .. id)
check(s.state == "setup" and BS.Valid(s.board) and GM.NeedsMe(s), "Battleships starts with ships to place")
check(GM.Shuffle(id) and BS.Valid(s.board), "shuffling gives a new fleet")
s.board = FB
check(GM.Ready(id) and Has(Sent(), "y" .. id) and s.state == "setup", "ready, waiting for them")
check(not GM.Shuffle(id), "no shuffling once ready")
From(OPP, "y" .. id)
check(s.state == "play" and GM.MyTurn(s), "both ready: the challenger fires first")
local shotAt = {}
for i, cell in ipairs(SHIPS) do
  local n = 2 * i - 1
  GM.Move(id, cell)
  From(OPP, "r" .. id .. ":" .. n .. ":" .. BS.Answer(FB, shotAt, cell))
  shotAt[cell] = true
  if i < #SHIPS then
    From(OPP, "m" .. id .. ":" .. (n + 1) .. ":" .. (101 - i))
  end
end
check(s.answers[2] == "m", "I answer their shots")
check(s.state == "over" and s.result == "win", "sinking every ship wins")
check(Has(Sent(), "v" .. id .. ":" .. FB), "the end shows my board")
From(OPP, "v" .. id .. ":" .. FB)
check(s.result == "win" and not s.cheated, "their answers match their board")

-- I'm challenged, they lie about my first shot, and sink me.
SetNow(NOW + 31)
From(OPP, "id0001:bs")
GM.Accept("d0001")
g = GM.Get("d0001")
g.board = FB
GM.Ready("d0001")
From(OPP, "yd0001")
shotAt = {}
for i, cell in ipairs(SHIPS) do
  local n = 2 * i - 1
  From(OPP, "md0001:" .. n .. ":" .. cell) -- they shoot my ships
  if i < #SHIPS then
    GM.Move("d0001", i == 1 and 1 or (100 - i)) -- my first shot hits their ship at 1
    From(OPP, "rd0001:" .. (n + 1) .. ":m")     -- and they call it a miss
  end
end
check(g.state == "over" and g.result == "loss", "my fleet sunk: I lose")
RunTimers()
check(#Results() == 0, "the loser waits for their board before writing")
ClearPrints()
From(OPP, "vd0001:" .. FB)
check(g.result == "void" and Printed("answers didn't match their board"), "a false answer means no result")
RunTimers()
check(#Results() == 0, "so nothing is recorded")
ClearSent()

---------------------------------------------------------------------------
-- Leaderboard and tidying
---------------------------------------------------------------------------

local board = GM.Leaderboard()
local function Row(name) for _, r in ipairs(board) do if r.name == name then return r end end end
local me, them = Row("Officerguy Steele"), Row(OPP)
check(me and me.wins == 2 and me.losses == 2, "my wins and losses count")
check(them and them.wins == 2 and them.losses == 2 and them.draws == 1, "theirs too, with draws")
check(board[1].wins >= board[#board].wins, "most wins first")
local ttt = GM.Leaderboard("ttt")
check(#ttt >= 1 and ttt[1].name == "Officerguy Steele", "filtered by game")

SetNow(NOW + 25 * 3600)
GM.Tidy()
local left = 0
for _ in pairs(TLN_DB.games["officerguy steele"]) do left = left + 1 end
check(left == 0, "finished games are cleared after a day")

SetNow(NOW + 31)
From(OPP, "ie0001:ttt")
SetNow(NOW + 11 * 60)
GM.Tidy()
check(GM.Get("e0001") == nil, "an unanswered challenge lapses")

-- Commands
ClearPrints()
SlashCmdList.THELORDNELSON("challenge Memberlass Hart chess")
check(Printed("Usage: /tln challenge"), "/tln challenge explains itself")
SlashCmdList.THELORDNELSON("challenge Memberlass Hart c4")
check(Printed("Challenged Memberlass Hart to Connect four"), "/tln challenge starts a game")

---------------------------------------------------------------------------
-- Sounds
---------------------------------------------------------------------------

-- The game sounds played since last asked, in order.
local function Heard()
  RunTimers()
  local out = table.concat(PLAYED_FILES, " ")
  PLAYED_FILES = {}
  ClearSent()
  return out
end
local function Tick() SetNow(NOW + 1) end -- past the repeat guard
wipe(TLN_DB.games["officerguy steele"]) -- room for new games
Heard()

-- They challenge me to noughts and crosses; I win.
SetNow(NOW + 60)
From(OPP, "ifa001:ttt")
GM.Accept("fa001")
Heard()
From(OPP, "mfa001:1:1")
local h1 = Heard()
check(h1 == "turn", "sounds: their move means it's my turn")
Tick() GM.Move("fa001", 4)
check(Heard() == "move", "sounds: my move clicks")
Tick() From(OPP, "mfa001:3:2")
Tick() GM.Move("fa001", 5)
Tick() From(OPP, "mfa001:5:9")
Heard()
Tick() GM.Move("fa001", 6)
check(Heard() == "move win", "sounds: a fanfare when I win")

-- And lose the next one.
SetNow(NOW + 60)
From(OPP, "ifa002:ttt")
GM.Accept("fa002")
From(OPP, "mfa002:1:1") Tick() GM.Move("fa002", 4)
Tick() From(OPP, "mfa002:3:2") Tick() GM.Move("fa002", 5)
Heard()
Tick() From(OPP, "mfa002:5:3")
check(Heard() == "lose", "sounds: losing plays its own sound, and no 'your move'")

-- My challenges answered.
SetNow(NOW + 60)
local c = GM.Challenge(OPP, "c4")
Heard()
From(OPP, "a" .. c.id)
check(Heard() == "accepted", "sounds: my challenge accepted")
SetNow(NOW + 60)
c = GM.Challenge(OPP, "ttt")
From(OPP, "d" .. c.id)
check(Heard() == "declined", "sounds: my challenge turned down")

-- Battleships: a miss, hits, and the last ship sunk, then the win.
SetNow(NOW + 60)
local b = GM.Challenge(OPP, "bs")
From(OPP, "a" .. b.id)
b.board = FB
GM.Ready(b.id)
Heard()
From(OPP, "y" .. b.id)
check(Heard() == "turn", "sounds: both ready and I fire first")
Tick() GM.Move(b.id, 100)
Tick() From(OPP, "r" .. b.id .. ":1:m")
check(Heard() == "move miss", "sounds: a miss splashes")
Tick() From(OPP, "m" .. b.id .. ":2:60") Heard()
local shots, heard = {}, {}
for i, cell in ipairs(SHIPS) do
  local n = 2 * i + 1
  Tick() GM.Move(b.id, cell)
  Tick() From(OPP, "r" .. b.id .. ":" .. n .. ":" .. BS.Answer(FB, shots, cell))
  shots[cell] = true
  heard[i] = Heard()
  if i < #SHIPS then Tick() From(OPP, "m" .. b.id .. ":" .. (n + 1) .. ":" .. (100 - i)) Heard() end
end
check(heard[1] == "move hit", "sounds: a hit")
check(heard[5] == "move sunk", "sounds: a ship sunk")
check(heard[#SHIPS] == "move sunk win" and b.result == "win", "sounds: the last ship sunk, then the win")

-- Settings and quiet hours
local set = TLN_DB.settings
Tick()
set.gameSounds = false
check(not TLN.PlayGameSound("move") and Heard() == "", "sounds: off when game sounds are unticked")
set.gameSounds, set.sound = true, false
check(not TLN.PlayGameSound("move") and Heard() == "", "sounds: off when all sounds are off")
set.sound, set.quietCombat, IN_COMBAT = true, true, true
check(not TLN.PlayGameSound("move"), "sounds: quiet in combat when that's ticked")
ns.UI = { frame = { IsShown = function() return true end }, current = "games" }
check(TLN.PlayGameSound("move") and Heard() == "move", "sounds: but not while I'm looking at the Games tab")
ns.UI, set.quietCombat, IN_COMBAT = nil, false, false
Tick()
check(TLN.PlayGameSound("turn") and not TLN.PlayGameSound("turn") and Heard() == "turn", "sounds: the same sound won't play twice at once")
check(not TLN.PlayGameSound("nonsense"), "sounds: only the games' own")
