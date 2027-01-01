-- The Lord Nelson – guild addon
-- Sync: shares records between guild members using hidden addon messages.
--
-- Messages (prefix TLN):
--   V<version>                 "this is the version I'm running" (GUILD, at login)
--   H<version>                 "I'm running it too", whispered back to whoever said V
--   Q<code>:<time>,…           ask for anything newer than these times (GUILD scope)
--   U<code>:<time>,…           the same for guild collections added after Q_CODES was frozen (GUILD,
--                              sent straight after Q)
--   R<code>:<time>,…           the same for officer-only collections (OFFICER channel)
--   S<key> / T<key>            "I'm answering <key>" so others stand down (GUILD / OFFICER)
--   D<id>:<i>:<n>:<chunk>      one chunk of a record
--   J<role>                    "please invite me to the group you posted" (WHISPER, group finder)
--   Modules can add other one-letter kinds with Sync.Handle.
--
-- Live changes go to GUILD (or OFFICER). Sync replies are whispered. Records arriving on
-- GUILD/OFFICER must come from the person who made the change; whispered sync replies are
-- relays, so the receiver checks the claimed author against its own guild roster instead.
-- Whispered records are only taken from a catch-up peer: whoever answered our request, or
-- whoever we're answering, for a few minutes.

local ADDON, ns = ...
local TLN = ns.TLN
local Store = ns.Store
local Codec = ns.Codec

local Sync = {}
ns.Sync = Sync
TLN.Sync = Sync

local PREFIX = "TLN"
local CHUNK = 220
local MAX_CHUNKS = 60
local MAX_QUEUE = 4000
local MARGIN = 86400 -- resend a day's overlap to cover clock skew and missed messages

---------------------------------------------------------------------------
-- Sending (two queues: live changes first, bulk sync after; paced and throttle-aware)
---------------------------------------------------------------------------

local high, low, pumping = {}, {}, false

-- Whispering someone who's offline makes the game print "No player named 'X' is currently playing."
-- once per message, and a catch-up reply is hundreds of messages. So whispers to anyone who's gone
-- are dropped before they're sent, and the game's line is hidden when our own whisper caused it.
local GONE_SECONDS = 300  -- after the game says someone isn't playing, don't whisper them for this long
local HEARD_SECONDS = 60  -- someone we heard from this recently is online, whatever the roster says
local whispered = {}      -- [key] = GetTime() of our last whisper to them
local gone = {}           -- [key] = GetTime() the game told us they weren't playing
local heard = {}          -- [key] = GetTime() of their last message to us

-- True if a whisper to target would fail. The guild roster can lag a few seconds behind someone
-- logging in, so it only counts when we haven't heard from them lately.
function Sync.Offline(target)
  local key = TLN.Key(target)
  if not key then return false end
  local now = GetTime()
  if gone[key] and now - gone[key] < GONE_SECONDS then return true end
  if heard[key] and now - heard[key] < HEARD_SECONDS then return false end
  local e = TLN.RosterEntry(target)
  return e ~= nil and not e.online
end

-- Drops every queued whisper to this person.
local function DropWhispers(key)
  for _, q in ipairs({ high, low }) do
    for i = #q, 1, -1 do
      if q[i].channel == "WHISPER" and TLN.Key(q[i].target) == key then table.remove(q, i) end
    end
  end
end

local notFound
-- The name in the game's "No player named 'X' is currently playing." line, or nil for any other line.
local function NotFoundName(text)
  if type(text) ~= "string" or TLN.IsSecret(text) then return nil end
  if not notFound then
    local fmt = ERR_CHAT_PLAYER_NOT_FOUND_S or "No player named '%s' is currently playing."
    notFound = "^" .. fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)") .. "$"
  end
  return text:match(notFound)
end

-- The game says someone isn't playing. If we whispered them lately, it was us: stop whispering them.
-- Returns true when the line was caused by our whispers, so it can be hidden.
function Sync.OnNotFound(text)
  local key = TLN.Key(NotFoundName(text))
  if not key or not whispered[key] or GetTime() - whispered[key] > 30 then return false end
  gone[key] = GetTime()
  DropWhispers(key)
  return true
end

local function SendResult(ok, r)
  if not ok then return "fail" end
  if r == nil or r == true then return "ok" end
  if r == false then return "fail" end
  local E = Enum and Enum.SendAddonMessageResult
  if E then
    if r == E.Success then return "ok" end
    if r == E.AddonMessageThrottle or r == E.ChannelThrottle then return "throttle" end
    -- The game holds addon messages back during boss fights, and the guild isn't there during a
    -- loading screen. Both pass, so wait rather than lose the message.
    if (E.AddOnMessageLockdown and r == E.AddOnMessageLockdown) or (E.NotInGuild and r == E.NotInGuild) then
      return "wait"
    end
  end
  return "fail"
end

local WAIT_SECONDS = 900 -- how long a message held back by the game is kept trying (a long boss fight)
Sync.WAIT_SECONDS = WAIT_SECONDS
local LOADING_SECONDS = 60 -- how long a guild message waits for the guild to come back after a loading screen

local function Pump()
  if not TLN.Active() then
    -- Left the guild with messages still waiting: they're for the old guild, so drop them.
    wipe(high)
    wipe(low)
    pumping = false
    return
  end
  local q = (#high > 0) and high or low
  local item = q[1]
  if not item then pumping = false return end
  item.first = item.first or GetTime()
  if (item.channel == "GUILD" or item.channel == "OFFICER") and not IsInGuild() then
    -- Briefly out of the guild (a loading screen): wait for it. Leaving the guild for good makes
    -- the addon dormant, which empties the queue above.
    if GetTime() - item.first > LOADING_SECONDS then table.remove(q, 1) end
    C_Timer.After(1, Pump)
    return
  end
  if item.channel == "WHISPER" and Sync.Offline(item.target) then
    DropWhispers(TLN.Key(item.target)) -- gone: this and everything else waiting for them
    C_Timer.After(0.2, Pump)
    return
  end
  local res = SendResult(pcall(C_ChatInfo.SendAddonMessage, PREFIX, item.msg, item.channel, item.target))
  if res == "throttle" then
    C_Timer.After(1.5, Pump)
    return
  end
  if res == "wait" and GetTime() - item.first < WAIT_SECONDS then
    C_Timer.After(2, Pump)
    return
  end
  if item.channel == "WHISPER" then
    local key = TLN.Key(item.target)
    if key then whispered[key] = GetTime() end
  end
  table.remove(q, 1)
  C_Timer.After(0.2, Pump)
end

local function Enqueue(msg, channel, target, bulk)
  if not TLN.Active() then return end -- only members of the guild send anything
  local q = bulk and low or high
  if #high + #low >= MAX_QUEUE then return end
  q[#q + 1] = { msg = msg, channel = channel, target = target }
  if not pumping then
    pumping = true
    C_Timer.After(0, Pump)
  end
end

-- Room left in the send queues, in messages.
local function Room() return MAX_QUEUE - #high - #low end

-- Splits a payload into "D" messages.
function Sync.Chunks(payload)
  local id = string.format("%x", math.random(0x10000, 0xFFFFF))
  local n = math.max(1, math.ceil(#payload / CHUNK))
  local out = {}
  for i = 1, n do
    out[i] = string.format("D%s:%d:%d:%s", id, i, n, payload:sub((i - 1) * CHUNK + 1, i * CHUNK))
  end
  return out
end

function Sync.Encode(def, id, rec)
  return Codec.Serialize({ c = def.code, i = id, r = def.wire and def.wire(rec) or rec })
end

-- True if a record is too big to send: receivers drop anything over MAX_CHUNKS.
function Sync.TooBig(def, id, rec)
  local ok, payload = pcall(Sync.Encode, def, id, rec)
  return not ok or math.ceil(#payload / CHUNK) > MAX_CHUNKS
end

-- Queues a record's chunks, all or none: half a record is no use to anyone. Returns false if
-- there wasn't room.
local function SendRecord(def, id, rec, channel, target, bulk)
  local chunks = Sync.Chunks(Sync.Encode(def, id, rec))
  if #chunks > Room() then return false end
  for _, msg in ipairs(chunks) do
    Enqueue(msg, channel, target, bulk)
  end
  return true
end

local function IsOfficerScope(def) return def.channel == "OFFICER" end

-- Catch-up peers: whispered records are only taken from someone we're swapping updates with.
-- [key] = GetTime() until which they count.
local PEER_SECONDS = 300
local PEER_RENEW = 120
local peers = {}

local function AddPeer(key)
  if key then peers[key] = math.max(peers[key] or 0, GetTime() + PEER_SECONDS) end
end

-- Counts someone as a catch-up peer for a few minutes (the tests use it to deliver whispered records).
function Sync.AddPeer(name) AddPeer(TLN.Key(name)) end

function Sync.IsPeer(name)
  local key = TLN.Key(name)
  return key ~= nil and (peers[key] or 0) >= GetTime()
end

-- The collections in the order a catch-up sends them: those that other collections' write rules depend
-- on (def.first, such as raid leaders) before the rest, so the records they let in aren't refused for
-- arriving too soon. The rest by name, so every copy sends in the same order.
local function SendOrder()
  local list = {}
  for name, def in pairs(Store.defs) do list[#list + 1] = { name = name, def = def } end
  table.sort(list, function(a, b)
    if (a.def.first and true or false) ~= (b.def.first and true or false) then return a.def.first and true or false end
    return a.name < b.name
  end)
  return list
end

-- Sends every record in scope changed after the given times. Each collection goes oldest first,
-- so if the transfer's cut short (a /reload, or someone logging off), what arrived is everything
-- up to some time, and the next catch-up carries on from there. onlyListed: only the collections
-- that have a time in marks (others count as never seen).
local function SendSince(marks, officerScope, channel, target, onlyListed)
  local now = GetServerTime()
  if channel == "WHISPER" then AddPeer(TLN.Key(target)) end
  for _, c in ipairs(SendOrder()) do
    local name, def = c.name, c.def
    if IsOfficerScope(def) == officerScope and (not onlyListed or marks[def.code]) then
      local since = (marks[def.code] or 0) - MARGIN
      local list = {}
      for id, r in pairs(Store.All(name)) do
        if (r.updated or 0) > since and not (def.expired and def.expired(r, now)) then
          list[#list + 1] = { id = id, r = r }
        end
      end
      table.sort(list, function(a, b)
        if (a.r.updated or 0) ~= (b.r.updated or 0) then return (a.r.updated or 0) < (b.r.updated or 0) end
        return a.id < b.id
      end)
      for _, e in ipairs(list) do
        if not SendRecord(def, e.id, e.r, channel, target, true) then break end
      end
    end
  end
end

-- The guild collections the Q request lists. Frozen: Q has to fit in one 255-byte message, and these
-- 17 take about 238 bytes. Guild collections added since go in U, sent straight after Q, which older
-- versions ignore (they don't know those collections anyway). Never add to this list.
Sync.Q_CODES = { bl = true, an = true, pr = true, ev = true, es = true, su = true, po = true, pv = true, lo = true,
  wl = true, gf = true, at = true, gb = true, rc = true, cr = true, gm = true, bt = true }

-- Which request lists a collection: "Q", "U" (guild) or "R" (officer).
function Sync.RequestKind(def)
  if IsOfficerScope(def) then return "R" end
  return Sync.Q_CODES[def.code] and "Q" or "U"
end

-- Asking for collections again from an earlier time: records this copy refused, and so never kept,
-- because an older version didn't know who could write them (see Modules/RaidLeaders.lua). Catch-up
-- otherwise only goes back a day before the newest record held. TLN_DB.rewind = { marks = { [code] =
-- time }, version }: kept, and asked for at every catch-up, until someone running at least that
-- version answers, as only they have the records. Not before REWIND_HOLD has passed, though: everyone
-- updates around the same time, and an answerer on the new version may still be asking again itself.
-- By then most copies have caught up from the authors and the players who were online.
Sync.REWIND_HOLD = 3 * 86400

function Sync.Rewind(codes, since, version)
  local r = TLN_DB.rewind or { marks = {} }
  for _, code in ipairs(codes) do r.marks[code] = math.min(r.marks[code] or since, since) end
  r.version = version
  r.set = GetServerTime()
  TLN_DB.rewind = r
end

-- How far each collection has really been caught up: TLN_DB.caught = { [code] = time }. The newest record
-- held isn't enough: one saved here or received live moves that on to today, past whatever was changed
-- while we were away. Only records from someone answering our catch-up move this on (see OnRecord), as
-- they come oldest first, so having one means having what came before it.
local function Caught()
  TLN_DB.caught = type(TLN_DB.caught) == "table" and TLN_DB.caught or {}
  return TLN_DB.caught
end

-- Before anything's written this session. A collection with no time yet (the first run since these were
-- kept) starts from the newest record held, as before.
function Sync.OnLoad()
  local caught = Caught()
  for name, def in pairs(Store.defs) do
    if type(caught[def.code]) ~= "number" then caught[def.code] = math.floor(Store.Watermark(name)) end
  end
end

-- A collection's records were wiped: ask for all of it next time.
function Sync.ForgetCaught(def) Caught()[def.code] = 0 end

-- The time to ask for a collection from: how far it's been caught up, or the newest record held if that's
-- older (records expire), or earlier still if it's being asked again. Whole seconds, as Q has little room.
local function Mark(name, def)
  local w = Store.Watermark(name)
  w = math.min(w, Caught()[def.code] or w)
  local r = TLN_DB.rewind and TLN_DB.rewind.marks[def.code]
  return math.floor(r and math.min(w, r) or w)
end

local function Marks(kind)
  local parts = {}
  for name, def in pairs(Store.defs) do
    if Sync.RequestKind(def) == kind then
      parts[#parts + 1] = def.code .. ":" .. Mark(name, def)
    end
  end
  table.sort(parts)
  return table.concat(parts, ",")
end

local function ParseMarks(s)
  local marks = {}
  for code, t in s:gmatch("(%w+):(%d+)") do marks[code] = tonumber(t) end
  return marks
end

---------------------------------------------------------------------------
-- Public
---------------------------------------------------------------------------

TLN.On("CHAT_MSG_SYSTEM", function(text) Sync.OnNotFound(text) end)

-- Hides the game's "isn't playing" line when our whispers caused it. Chat frames may see the line
-- before the event above does, so the filter checks for itself (running it twice is harmless). The
-- line still shows for anyone we haven't whispered in the last 30 seconds.
local function NotFoundFilter(_, _, text)
  if not TLN.Active() then return false end
  return Sync.OnNotFound(text)
end

function Sync.Init()
  C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
  local addFilter = ChatFrame_AddMessageEventFilter or (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter)
  if addFilter and not Sync.filtered then
    Sync.filtered = true
    pcall(addFilter, "CHAT_MSG_SYSTEM", NotFoundFilter)
  end
  if IsInGuild() then
    C_Timer.After(5, function() Enqueue("V" .. TLN.VERSION, "GUILD") end)
    C_Timer.After(15, function() Sync.Request(false) end)
  end
end

-- Shares a local change with everyone online.
function Sync.Broadcast(def, id, rec)
  if not IsInGuild() then return end
  SendRecord(def, id, rec, def.channel, nil, false)
end

-- Sends a short message of a module's own kind (see Sync.Handle) to one guild member.
function Sync.Whisper(msg, target)
  if type(msg) ~= "string" or #msg > 250 or not target then return end
  Enqueue(msg, "WHISPER", target)
end

local extra = {}
-- Registers a handler for messages starting with `kind`. fn(body, channel, sender).
-- Only messages from guild members reach it.
function Sync.Handle(kind, fn)
  extra[kind] = fn
end

local awaiting = {}
local asked = {}      -- [scope] = GetTime() of our last request, so answers to it are recognised
local ANSWER_SECONDS = 300 -- how long after asking an answer still counts
local REASK_SECONDS = 30   -- unanswered this long, ask again when someone with the addon turns up
-- Someone who's asked for updates and not had them yet may be missing plenty, so their copy isn't
-- a good one to catch up from. asking["Q"/"R" .. key] = GetTime() they first asked, until we see someone
-- who's caught up themselves answer them. source[same] = true for whoever's answering us and isn't asking.
local asking, source = {}, {}
local ASKING_SECONDS = 60  -- asking for longer than this: nobody better is on, so their answer will do
local QUIET_SECONDS = 20   -- an answer's finished once nothing's come from it for this long
local lastAnswer = -math.huge -- GetTime() we last heard from someone answering us

-- True once our request in this scope has been answered and everything's arrived.
local function CaughtUp(scope)
  return asked[scope] ~= nil and not awaiting[scope] and GetTime() - lastAnswer >= QUIET_SECONDS
end
function Sync.CaughtUp() return CaughtUp("Q") end

-- fn runs each time the guild's updates have finished coming in.
local caughtUpFns, caughtUpCheck = {}, false
function Sync.OnCaughtUp(fn) caughtUpFns[#caughtUpFns + 1] = fn end

local function WhenCaughtUp()
  if caughtUpCheck then return end
  caughtUpCheck = true
  C_Timer.After(QUIET_SECONDS + 1, function()
    caughtUpCheck = false
    if not TLN.Active() or awaiting.Q then return end -- asked again since: that answer sets this off
    if not CaughtUp("Q") then WhenCaughtUp() return end
    for _, fn in ipairs(caughtUpFns) do fn() end
  end)
end

local reportUntil = 0 -- after a sync someone asked for, say how many updates came in until then
local REPORT_WINDOW = 120

function Sync.Request(manual)
  if not TLN.Active() then
    if manual then TLN.Print(TLN.InactiveMessage()) end
    return
  end
  awaiting.Q, asked.Q = true, GetTime()
  Enqueue("Q" .. Marks("Q"), "GUILD")
  local more = Marks("U")
  if more ~= "" then Enqueue("U" .. more, "GUILD") end
  if TLN.IAmOfficer() then
    awaiting.R, asked.R = true, GetTime()
    Enqueue("R" .. Marks("R"), "OFFICER")
  end
  if manual then
    reportUntil = GetTime() + REPORT_WINDOW
    TLN.Print("Asking online guild members for the latest updates...")
  end
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------

local pending = {}   -- scope..requester -> token while we wait to answer
local buffers = {}   -- sender:id -> partial message
local received, reportTimer = 0, nil
local versionReply, lastVersionReply = nil, 0 -- token while waiting to tell someone older; when we last did
local VERSION_REPLY_GAP = 60

local function NoteReceived()
  received = received + 1
  if reportTimer then reportTimer:Cancel() end
  reportTimer = C_Timer.NewTimer(5, function()
    -- Quiet unless asked: login catch-up and live changes would otherwise fill the chat.
    if GetTime() < reportUntil then
      TLN.Print("Synced " .. received .. " update(s) from the guild.")
    end
    received, reportTimer = 0, nil
  end)
end

local function CleanBuffers()
  local now = GetTime()
  for k, b in pairs(buffers) do
    if now - b.t > 180 then buffers[k] = nil end
  end
end

-- A version as a number that can be compared: "2.26.1" is 22601.
local function VersionNumber(v)
  local a, b, c = tostring(v or ""):match("^(%d+)%.?(%d*)%.?(%d*)")
  return (tonumber(a) or 0) * 10000 + (tonumber(b) or 0) * 100 + (tonumber(c) or 0)
end
Sync.VersionNumber = VersionNumber

---------------------------------------------------------------------------
-- Who's running the addon right now, for the roster. Everyone says V to the guild at login, and
-- whoever's already online whispers H back, so both sides know. Kept for this session only, and
-- forgotten when they go offline.
---------------------------------------------------------------------------

local users = {}   -- [key] = { v = version, t = GetTime() }
local helloed = {} -- [key] = GetTime() of our last H to them
local HELLO_GAP = 300

local function NoteUser(key, version)
  version = TLN.Clean(version, 12)
  if not version:match("^%d+%.%d+") then return end
  local had = users[key]
  users[key] = { v = version, t = GetTime() }
  if not had or had.v ~= version then TLN.Changed() end
  if VersionNumber(version) > VersionNumber(TLN.VERSION) then TLN.Updates.Heard() end
end

-- The newest version that an officer, or at least two members, are running (that version or newer), or nil.
-- One member on their own isn't enough: anyone can edit their copy to say it's version 99.
function Sync.ConfirmedVersion()
  local best, first, second
  local function Higher(a, b) return not b or VersionNumber(a) > VersionNumber(b) end
  for key, u in pairs(users) do
    if TLN.IsOfficer(key) and Higher(u.v, best) then best = u.v end
    if Higher(u.v, first) then first, second = u.v, first
    elseif Higher(u.v, second) then second = u.v end
  end
  if second and Higher(second, best) then best = second end
  return best
end

-- Whispers our version back to someone who's just said theirs, once in a while, after a random moment.
local function Hello(key, sender)
  if helloed[key] and GetTime() - helloed[key] < HELLO_GAP then return end
  helloed[key] = GetTime()
  C_Timer.After(2 + math.random() * 10, function() Enqueue("H" .. TLN.VERSION, "WHISPER", sender) end)
end

-- The version someone's running, if they're online with the addon, and whether it's older than ours.
function Sync.UserVersion(name)
  local key = TLN.Key(name)
  if not key then return nil end
  if key == TLN.MyKey() then return TLN.VERSION, false end
  local u = users[key]
  if not u then return nil end
  return u.v, VersionNumber(u.v) < VersionNumber(TLN.VERSION)
end

TLN.On("GUILD_ROSTER_UPDATE", function()
  for _, m in ipairs(TLN.rosterList or {}) do
    -- A minute's grace: the roster can be a little behind someone who's just logged in.
    if not m.online and users[m.key] and GetTime() - users[m.key].t > 60 then
      users[m.key], helloed[m.key] = nil, nil
    end
    if not m.online and not (heard[m.key] and GetTime() - heard[m.key] < HEARD_SECONDS) then
      for _, scope in ipairs({ "Q", "R" }) do asking[scope .. m.key], source[scope .. m.key] = nil, nil end
    end
  end
end)

local lastRelay = 0 -- GetTime() of the last whispered (catch-up) record

-- True while a catch-up is still arriving, or might yet: until a short while after the last
-- whispered record, and while we're waiting for an answer to our request.
function Sync.CatchingUp()
  if GetTime() - lastRelay < 20 then return true end
  return awaiting.Q == true and GetTime() - (asked.Q or 0) < 60
end

local function OnRecord(payload, channel, sender)
  local msg = Codec.Deserialize(payload)
  if type(msg) ~= "table" or type(msg.c) ~= "string" or type(msg.r) ~= "table" then return end
  local def = Store.DefByCode(msg.c)
  if not def then return end
  if channel ~= "WHISPER" then
    -- Live change: must come from its author, on the collection's own channel.
    if channel ~= def.channel then return end
    if TLN.Key(sender) ~= TLN.Key(msg.r.updatedBy) then return end
  elseif IsOfficerScope(def) and not TLN.IsOfficer(sender) then
    return
  end
  if channel == "WHISPER" then lastRelay = GetTime() end
  if Store.Apply(def.name, msg.i, msg.r, channel == "WHISPER") and channel == "WHISPER" then NoteReceived() end
  if channel == "WHISPER" and source[(IsOfficerScope(def) and "R" or "Q") .. TLN.Key(sender)] then
    -- Part of an answer to our catch-up. A record we refused doesn't count, so it's asked for again.
    local at = TLN.Time(msg.r.updated)
    local kept = Store.All(def.name)[msg.i]
    if at and kept and (kept.updated or 0) >= at then
      local caught = Caught()
      caught[def.code] = math.max(caught[def.code] or 0, math.floor(math.min(at, GetServerTime())))
    end
  end
end

-- Nobody answered our last request (no one else with the addon was online): someone who's just
-- turned up can, so ask again, after a moment to let their own login settle.
local reasking = false
local function ReaskIfUnanswered()
  if reasking or not awaiting.Q or GetTime() - (asked.Q or 0) < REASK_SECONDS then return end
  reasking = true
  C_Timer.After(3 + math.random() * 4, function()
    reasking = false
    if awaiting.Q and GetTime() - (asked.Q or 0) >= REASK_SECONDS then Sync.Request(false) end
  end)
end

function Sync.OnAddonMessage(prefix, msg, channel, sender)
  if TLN.IsSecret(prefix) or prefix ~= PREFIX or not TLN_DB or not TLN.Active() then return end
  if TLN.IsSecret(msg) or TLN.IsSecret(sender) or type(msg) ~= "string" then return end
  local sk, me = TLN.Key(sender), TLN.MyKey()
  if not sk or sk == me then return end
  local fromGuild = channel == "GUILD" or channel == "OFFICER"
  if not fromGuild and not (channel == "WHISPER" and TLN.IsGuildMember(sender)) then return end
  heard[sk], gone[sk] = GetTime(), nil -- they're online

  local kind = msg:sub(1, 1)

  if kind == "D" then
    local id, i, n, chunk = msg:match("^D(%x+):(%d+):(%d+):(.*)$")
    i, n = tonumber(i), tonumber(n)
    if not id or not i or not n or n > MAX_CHUNKS or i < 1 or i > n then return end
    if channel == "WHISPER" then
      -- Whispered records are relays, so only from someone we're catching up with.
      if not Sync.IsPeer(sk) then return end
      peers[sk] = math.max(peers[sk], GetTime() + PEER_RENEW)
      if source["Q" .. sk] ~= nil or source["R" .. sk] ~= nil then lastAnswer = GetTime() end
    end
    CleanBuffers()
    local bk = sk .. ":" .. channel .. ":" .. id
    local b = buffers[bk]
    if b and b.n ~= n then b = nil end -- a different record that happens to share the id
    if not b then
      b = { n = n, parts = {}, got = 0, t = GetTime() }
      buffers[bk] = b
    end
    if not b.parts[i] then
      b.parts[i] = chunk
      b.got = b.got + 1
    end
    if b.got >= b.n then
      buffers[bk] = nil
      OnRecord(table.concat(b.parts, "", 1, b.n), channel, sender)
    end

  elseif kind == "Q" or kind == "R" or kind == "U" then
    -- Someone wants updates. Wait a random moment; the first to answer tells the rest to stand down.
    -- Q and U from the same person are one request (U lists the newer guild collections), so they
    -- share an answer, whichever arrives first. If we're still waiting for our own updates, or they're
    -- still coming in, we hang back longer, and answer only if nobody better has by then (two people
    -- logging in together may have only each other).
    local officerScope = kind == "R"
    if officerScope and (channel ~= "OFFICER" or not TLN.IAmOfficer() or not TLN.IsOfficer(sender)) then return end
    if not officerScope and channel ~= "GUILD" then return end
    local scope = officerScope and "R" or "Q"
    local pk = scope .. sk
    asking[pk], source[pk] = asking[pk] or GetTime(), nil
    local marks = ParseMarks(msg:sub(2))
    local entry = pending[pk]
    if entry then
      if kind == "Q" and entry.gotQ then return end -- asked again before we'd answered
      for code, t in pairs(marks) do entry.marks[code] = t end
      entry.gotQ = entry.gotQ or kind ~= "U"
      return
    end
    entry = { marks = marks, gotQ = kind ~= "U" }
    pending[pk] = entry
    local function Answer(last)
      if pending[pk] ~= entry then return end
      local ready = CaughtUp(scope)
      if not ready and not last then
        C_Timer.After(10 + math.random() * 6, function() Answer(true) end)
        return
      end
      pending[pk] = nil
      if ready then asking[pk] = nil end
      Enqueue((officerScope and "T" or "S") .. sk, officerScope and "OFFICER" or "GUILD")
      -- A U on its own (its Q went missing) only covers the collections it lists.
      SendSince(entry.marks, officerScope, "WHISPER", sender, not entry.gotQ)
    end
    C_Timer.After(1 + math.random() * 6, function() Answer(false) end)

  elseif kind == "S" or kind == "T" then
    -- "I'm answering": S on the guild channel, T on the officer channel from an officer only.
    if kind == "S" and channel ~= "GUILD" then return end
    if kind == "T" and (channel ~= "OFFICER" or not TLN.IsOfficer(sender)) then return end
    local target = msg:sub(2)
    local scope = kind == "S" and "Q" or "R"
    if target == me then
      -- Someone is answering us: take their records, and send back anything we've changed since
      -- our last sync.
      if not asked[scope] or GetTime() - asked[scope] > ANSWER_SECONDS then return end
      AddPeer(sk)
      -- If they've only just asked for updates themselves, take what they have but keep asking.
      local since = asking[scope .. sk]
      local settled = not since or GetTime() - since >= ASKING_SECONDS
      source[scope .. sk], lastAnswer = not since, GetTime()
      if awaiting[scope] then
        -- Asked again for collections an older version refused (Sync.Rewind): done, if they have them.
        local rw = TLN_DB.rewind
        if settled and scope == "Q" and rw and users[sk] and VersionNumber(users[sk].v) >= VersionNumber(rw.version)
          and GetServerTime() >= (tonumber(rw.set) or 0) + Sync.REWIND_HOLD then
          TLN_DB.rewind = nil
        end
        local last = TLN_DB.sync[scope] or 0
        local marks = {}
        for _, def in pairs(Store.defs) do marks[def.code] = last end
        SendSince(marks, scope == "R", "WHISPER", sender)
        if settled then
          awaiting[scope] = nil
          TLN_DB.sync[scope] = GetServerTime()
          if scope == "Q" then WhenCaughtUp() end
        else
          C_Timer.After(ASKING_SECONDS + math.random() * 5, function()
            if awaiting[scope] and GetTime() - asked[scope] >= REASK_SECONDS then Sync.Request(false) end
          end)
        end
      end
    else
      pending[scope .. target] = nil
      if not asking[scope .. sk] then asking[scope .. target] = nil end
    end

  elseif kind == "H" then
    -- "I'm running it too": only to us. It counts towards the update notice (NoteUser), but the chat line
    -- waits for a V, or for an officer or two members on the newer version.
    if channel == "WHISPER" then
      NoteUser(sk, msg:sub(2))
      ReaskIfUnanswered()
    end

  elseif kind == "V" then
    if channel ~= "GUILD" then return end
    NoteUser(sk, msg:sub(2))
    Hello(sk, sender)
    ReaskIfUnanswered()
    local theirs, mine = VersionNumber(msg:sub(2)), VersionNumber(TLN.VERSION)
    if theirs >= mine then versionReply = nil end -- someone's already told the guild about this version or newer
    if theirs > mine then
      TLN.Updates.Tell(TLN.Clean(msg:sub(2), 12))
    elseif theirs < mine and GetTime() - lastVersionReply > VERSION_REPLY_GAP then
      -- They're behind. Tell the guild our version after a random moment, unless someone newer gets there first.
      local token = {}
      versionReply = token
      C_Timer.After(1 + math.random() * 6, function()
        if versionReply ~= token then return end
        versionReply, lastVersionReply = nil, GetTime()
        Enqueue("V" .. TLN.VERSION, "GUILD")
      end)
    end

  elseif extra[kind] then
    extra[kind](msg:sub(2), channel, sender)
  end
end

TLN.On("CHAT_MSG_ADDON", function(prefix, msg, channel, sender)
  Sync.OnAddonMessage(prefix, msg, channel, sender)
end)
