-- The Lord Nelson – guild addon
-- Sync: shares records between guild members using hidden addon messages.
--
-- Messages (prefix TLN):
--   V<version>                 "this is the version I'm running" (GUILD, at login)
--   H<version>                 "I'm running it too", whispered back to whoever said V
--   Q<code>:<time>,…           ask for anything newer than these times (GUILD scope)
--   R<code>:<time>,…           the same for officer-only collections (OFFICER channel)
--   S<key> / T<key>            "I'm answering <key>" so others stand down (GUILD / OFFICER)
--   D<id>:<i>:<n>:<chunk>      one chunk of a record
--   J<role>                    "please invite me to the group you posted" (WHISPER, group finder)
--   Modules can add other one-letter kinds with Sync.Handle.
--
-- Live changes go to GUILD (or OFFICER). Sync replies are whispered. Records arriving on
-- GUILD/OFFICER must come from the person who made the change; whispered sync replies are
-- relays, so the receiver checks the claimed author against its own guild roster instead.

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
  end
  return "fail"
end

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
  if (item.channel == "GUILD" or item.channel == "OFFICER") and not IsInGuild() then
    -- Briefly out of the guild (a loading screen) or leaving it: there's nobody to send it to.
    table.remove(q, 1)
    C_Timer.After(0.2, Pump)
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

local function SendRecord(def, id, rec, channel, target, bulk)
  for _, msg in ipairs(Sync.Chunks(Sync.Encode(def, id, rec))) do
    Enqueue(msg, channel, target, bulk)
  end
end

local function IsOfficerScope(def) return def.channel == "OFFICER" end

-- Sends every record in scope changed after the given times.
local function SendSince(marks, officerScope, channel, target)
  local now = GetServerTime()
  for name, def in pairs(Store.defs) do
    if IsOfficerScope(def) == officerScope then
      local since = (marks[def.code] or 0) - MARGIN
      for id, r in pairs(Store.All(name)) do
        if (r.updated or 0) > since and not (def.expired and def.expired(r, now)) then
          SendRecord(def, id, r, channel, target, true)
        end
      end
    end
  end
end

local function Marks(officerScope)
  local parts = {}
  for name, def in pairs(Store.defs) do
    if IsOfficerScope(def) == officerScope then
      parts[#parts + 1] = def.code .. ":" .. Store.Watermark(name)
    end
  end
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
local reportUntil = 0 -- after a sync someone asked for, say how many updates came in until then
local REPORT_WINDOW = 120

function Sync.Request(manual)
  if not TLN.Active() then
    if manual then TLN.Print(TLN.InactiveMessage()) end
    return
  end
  awaiting.Q = true
  Enqueue("Q" .. Marks(false), "GUILD")
  if TLN.IAmOfficer() then
    awaiting.R = true
    Enqueue("R" .. Marks(true), "OFFICER")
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
local warnedVersion = false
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

local function VersionNumber(v)
  local a, b, c = tostring(v):match("^(%d+)%.?(%d*)%.?(%d*)")
  return (tonumber(a) or 0) * 10000 + (tonumber(b) or 0) * 100 + (tonumber(c) or 0)
end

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
  end
end)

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
  if Store.Apply(def.name, msg.i, msg.r) and channel == "WHISPER" then NoteReceived() end
end

function Sync.OnAddonMessage(prefix, msg, channel, sender)
  if prefix ~= PREFIX or not TLN_DB or not TLN.Active() then return end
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
    CleanBuffers()
    local bk = sk .. ":" .. id
    local b = buffers[bk]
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

  elseif kind == "Q" or kind == "R" then
    -- Someone wants updates. Wait a random moment; the first to answer tells the rest to stand down.
    local officerScope = kind == "R"
    if officerScope and (channel ~= "OFFICER" or not TLN.IAmOfficer() or not TLN.IsOfficer(sender)) then return end
    if not officerScope and channel ~= "GUILD" then return end
    local pk = kind .. sk
    if pending[pk] then return end
    local marks = ParseMarks(msg:sub(2))
    local token = {}
    pending[pk] = token
    C_Timer.After(1 + math.random() * 6, function()
      if pending[pk] ~= token then return end
      pending[pk] = nil
      Enqueue((officerScope and "T" or "S") .. sk, officerScope and "OFFICER" or "GUILD")
      SendSince(marks, officerScope, "WHISPER", sender)
    end)

  elseif kind == "S" or kind == "T" then
    local target = msg:sub(2)
    local scope = kind == "S" and "Q" or "R"
    if target == me then
      -- Someone is answering us: send back anything we've changed since our last sync.
      if awaiting[scope] then
        awaiting[scope] = nil
        local last = TLN_DB.sync[scope] or 0
        local marks = {}
        for _, def in pairs(Store.defs) do marks[def.code] = last end
        SendSince(marks, scope == "R", "WHISPER", sender)
        TLN_DB.sync[scope] = GetServerTime()
      end
    else
      pending[scope .. target] = nil
    end

  elseif kind == "H" then
    -- "I'm running it too": only to us, and it never sets off the update notice.
    if channel == "WHISPER" then NoteUser(sk, msg:sub(2)) end

  elseif kind == "V" then
    if channel ~= "GUILD" then return end
    NoteUser(sk, msg:sub(2))
    Hello(sk, sender)
    local theirs, mine = VersionNumber(msg:sub(2)), VersionNumber(TLN.VERSION)
    if theirs >= mine then versionReply = nil end -- someone's already told the guild about this version or newer
    if theirs > mine then
      TLN.newerVersion = TLN.Clean(msg:sub(2), 12)
      if not warnedVersion then
        warnedVersion = true
        TLN.Print("Version " .. TLN.newerVersion .. " is out (you have " .. TLN.VERSION .. "). Update it in the CurseForge app, or get it from "
          .. TLN.TECH .. TLN.DOWNLOAD .. "|r, then restart the game.")
        TLN.Changed()
      end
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
