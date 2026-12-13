-- The Lord Nelson – guild addon
-- Game rules: noughts and crosses, Connect four and Battleships. Pure functions with no messages,
-- saving or UI, so Games.lua and the tests can share them. Player 1 is the challenger, who moves
-- first; player 2 is the one challenged. Moves alternate, so odd moves are player 1's.

local ADDON, ns = ...
local TLN = ns.TLN

local R = {}
TLN.GameRules = R

R.GAMES = { "ttt", "c4", "bs" }
R.LABEL = { ttt = "Noughts and crosses", c4 = "Connect four", bs = "Battleships" }

---------------------------------------------------------------------------
-- Noughts and crosses: cells 1-9, left to right, top to bottom. Board: { [cell] = 1 or 2 }.
---------------------------------------------------------------------------

local TTT = {}
R.ttt = TTT

local LINES = { { 1, 2, 3 }, { 4, 5, 6 }, { 7, 8, 9 }, { 1, 4, 7 }, { 2, 5, 8 }, { 3, 6, 9 }, { 1, 5, 9 }, { 3, 5, 7 } }

-- Replays a list of moves. Returns the board, or nil and the bad move's number.
function TTT.Board(moves)
  local b = {}
  for n, cell in ipairs(moves) do
    if type(cell) ~= "number" or cell < 1 or cell > 9 or cell % 1 ~= 0 or b[cell] then return nil, n end
    b[cell] = (n % 2 == 1) and 1 or 2
  end
  return b
end

function TTT.Legal(moves, cell)
  local b = TTT.Board(moves)
  return b ~= nil and not TTT.Result(moves) and type(cell) == "number" and cell >= 1 and cell <= 9 and cell % 1 == 0 and not b[cell]
end

-- 1 or 2 for a win, 0 for a draw, nil while the game's still going. Also the winning line.
function TTT.Result(moves)
  local b = TTT.Board(moves)
  if not b then return nil end
  for _, l in ipairs(LINES) do
    local p = b[l[1]]
    if p and b[l[2]] == p and b[l[3]] == p then return p, l end
  end
  if #moves >= 9 then return 0 end
  return nil
end

---------------------------------------------------------------------------
-- Connect four: 7 columns of 6. A move is a column, 1-7; the counter drops to the lowest free
-- row. Board: b[col][row] = 1 or 2, row 1 at the bottom.
---------------------------------------------------------------------------

local C4 = { COLS = 7, ROWS = 6 }
R.c4 = C4

function C4.Board(moves)
  local b = {}
  for c = 1, C4.COLS do b[c] = {} end
  for n, col in ipairs(moves) do
    if type(col) ~= "number" or col < 1 or col > C4.COLS or col % 1 ~= 0 or #b[col] >= C4.ROWS then return nil, n end
    b[col][#b[col] + 1] = (n % 2 == 1) and 1 or 2
  end
  return b
end

local DIRS = { { 1, 0 }, { 0, 1 }, { 1, 1 }, { 1, -1 } }

-- 1 or 2 for a win, 0 for a draw, nil while it's still going. Also the four winning cells as { col, row }.
function C4.Result(moves)
  local b = C4.Board(moves)
  if not b then return nil end
  for c = 1, C4.COLS do
    for r = 1, C4.ROWS do
      local p = b[c][r]
      if p then
        for _, d in ipairs(DIRS) do
          local cells = { { c, r } }
          for k = 1, 3 do
            local cc, rr = c + d[1] * k, r + d[2] * k
            if cc < 1 or cc > C4.COLS or rr < 1 or b[cc][rr] ~= p then break end
            cells[#cells + 1] = { cc, rr }
          end
          if #cells == 4 then return p, cells end
        end
      end
    end
  end
  if #moves >= C4.COLS * C4.ROWS then return 0 end
  return nil
end

function C4.Legal(moves, col)
  local b = C4.Board(moves)
  return b ~= nil and not C4.Result(moves) and type(col) == "number" and col >= 1 and col <= C4.COLS and col % 1 == 0
    and #b[col] < C4.ROWS
end

---------------------------------------------------------------------------
-- Battleships: a 10 by 10 sea, cells 1-100 left to right, top to bottom. A board is a string
-- of 100 characters: "." for open sea, or the ship's number in FLEET ("1"-"5").
---------------------------------------------------------------------------

local BS = { SIZE = 10, FLEET = { 5, 4, 3, 3, 2 } }
R.bs = BS
BS.CELLS = 0
for _, len in ipairs(BS.FLEET) do BS.CELLS = BS.CELLS + len end -- 17 cells to sink
BS.NAMES = { [5] = "carrier", [4] = "battleship", [3] = "cruiser", [2] = "destroyer" }

local function Cell(x, y) return (y - 1) * BS.SIZE + x end

-- A random fleet. rand(n) returns 1..n (math.random by default).
function BS.RandomBoard(rand)
  rand = rand or math.random
  for _ = 1, 100 do
    local sea, ok = {}, true
    for i = 1, 100 do sea[i] = "." end
    for ship, len in ipairs(BS.FLEET) do
      local placed = false
      for _ = 1, 200 do
        local across = rand(2) == 1
        local x = rand(across and (BS.SIZE - len + 1) or BS.SIZE)
        local y = rand(across and BS.SIZE or (BS.SIZE - len + 1))
        local free = true
        for k = 0, len - 1 do
          local c = across and Cell(x + k, y) or Cell(x, y + k)
          if sea[c] ~= "." then free = false break end
        end
        if free then
          for k = 0, len - 1 do sea[across and Cell(x + k, y) or Cell(x, y + k)] = tostring(ship) end
          placed = true
          break
        end
      end
      if not placed then ok = false break end
    end
    if ok then return table.concat(sea) end
  end
  return "11111......2222.......333.......444.......55" .. string.rep(".", 56) -- can't really happen
end

-- True if a board string holds exactly the fleet, each ship in one straight unbroken line.
function BS.Valid(board)
  if type(board) ~= "string" or #board ~= 100 or board:find("[^%.1-5]") then return false end
  for ship, len in ipairs(BS.FLEET) do
    local ch, cells = tostring(ship), {}
    for i = 1, 100 do
      if board:sub(i, i) == ch then cells[#cells + 1] = i end
    end
    if #cells ~= len then return false end
    local first, last = cells[1], cells[#cells]
    local across = (last - first == len - 1) and math.floor((first - 1) / BS.SIZE) == math.floor((last - 1) / BS.SIZE)
    local down = (last - first == (len - 1) * BS.SIZE)
    if not across and not down then return false end
    local step = across and 1 or BS.SIZE
    for k = 1, len do
      if cells[k] ~= first + (k - 1) * step then return false end
    end
  end
  return true
end

-- The answer to a shot at `cell`, given the cells already shot ({ [cell] = true }): "m" for a miss,
-- "h" for a hit, or "s" .. length when it sinks the ship.
function BS.Answer(board, shotAt, cell)
  local ch = board:sub(cell, cell)
  if ch == "." or ch == "" then return "m" end
  local ship = tonumber(ch)
  for i = 1, 100 do
    if i ~= cell and board:sub(i, i) == ch and not shotAt[i] then return "h" end
  end
  return "s" .. BS.FLEET[ship]
end

-- How many ship cells a list of answers has hit, counting sinks.
function BS.Hits(answers)
  local n = 0
  for _, a in pairs(answers) do
    if a == "h" or (type(a) == "string" and a:sub(1, 1) == "s") then n = n + 1 end
  end
  return n
end

-- Checks every answer given ({ { cell = c, answer = a }, ... } in order) against the board
-- they were given for. True if they all match.
function BS.Honest(board, answers)
  if not BS.Valid(board) then return false end
  local shotAt = {}
  for _, s in ipairs(answers) do
    if s.answer ~= nil and BS.Answer(board, shotAt, s.cell) ~= s.answer then return false end
    shotAt[s.cell] = true
  end
  return true
end

return R
