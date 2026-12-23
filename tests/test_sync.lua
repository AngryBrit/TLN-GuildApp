-- Sync hardening: who may answer, who may relay, times from the future, chunks, ties, retries.

local ns = LoadAddon()
Boot({})
RunTimers()
local TLN, Store, Sync = ns.TLN, ns.Store, ns.Sync
local AN = TLN.Announcements
local T0 = NOW

local function officerRecord()
  Store.All("recruits")["newbie fairweather"] = { id = "newbie fairweather", name = "Newbie Fairweather", status = "applied",
    updated = NOW - 10, updatedBy = "Officerguy Steele" }
end

local function whisperedTo(name)
  local n = 0
  for _, r in ipairs(SentRecords(ns)) do
    if r.channel == "WHISPER" and TLN.Key(r.target) == TLN.Key(name) then n = n + 1 end
  end
  return n
end

-- "I'm answering you" on the officer channel only counts from an officer, on that channel -----------
officerRecord()
RunTimers()
ClearSent()
Sync.Request(false)
RunTimers()
ClearSent()
Sync.OnAddonMessage("TLN", "Tofficerguy steele", "WHISPER", "Memberlass Hart-")
Sync.OnAddonMessage("TLN", "Tofficerguy steele", "OFFICER", "Memberlass Hart-")
RunTimers()
check(whisperedTo("Memberlass Hart") == 0, "a member saying they're answering our officer request gets nothing")
Sync.OnAddonMessage("TLN", "Sofficerguy steele", "WHISPER", "Memberlass Hart-")
RunTimers()
check(whisperedTo("Memberlass Hart") == 0, "an answer that isn't on the guild channel is ignored")
Sync.OnAddonMessage("TLN", "Tofficerguy steele", "OFFICER", "Otherofficer Quayle-")
RunTimers()
local codes = {}
for _, r in ipairs(SentRecords(ns)) do codes[r.code] = true end
check(codes.rr and whisperedTo("Otherofficer Quayle") > 0, "an officer answering on the officer channel gets our officer changes")

-- Whispered records only from catch-up peers ------------------------------------------------------
SetNow(T0 + 1000) -- every peer from above has lapsed
local forged = { title = "Forged", body = "", posted = NOW, author = "Otherofficer Quayle", updated = NOW, updatedBy = "Otherofficer Quayle" }
DeliverRaw(ns, "announcements", "forged1", forged, "WHISPER", "Memberlass Hart-")
check(AN.Get("forged1") == nil, "a whispered record from someone we're not catching up with is dropped")
Sync.Request(false)
Sync.OnAddonMessage("TLN", "Smemberlass hart", "GUILD", "Otherofficer Quayle-") -- someone else's answer
DeliverRaw(ns, "announcements", "forged1", forged, "WHISPER", "Memberlass Hart-")
check(AN.Get("forged1") == nil, "answering someone else doesn't make them our peer")
Sync.OnAddonMessage("TLN", "Sofficerguy steele", "GUILD", "Memberlass Hart-")
DeliverRaw(ns, "announcements", "relay1", forged, "WHISPER", "Memberlass Hart-")
check(AN.Get("relay1") ~= nil, "once they answer our request, their relays are taken")
SetNow(NOW + 400)
DeliverRaw(ns, "announcements", "relay2", forged, "WHISPER", "Memberlass Hart-")
check(AN.Get("relay2") == nil, "but not for ever")
RunTimers()
ClearSent()
-- an answer long after our request doesn't count
SetNow(NOW + 1000)
Sync.OnAddonMessage("TLN", "Sofficerguy steele", "GUILD", "Memberlass Hart-")
DeliverRaw(ns, "announcements", "relay3", forged, "WHISPER", "Memberlass Hart-")
check(AN.Get("relay3") == nil, "an answer to a request we made long ago isn't trusted")
-- we answer them: their push-back is taken
Sync.OnAddonMessage("TLN", "Qan:0", "GUILD", "Altylass Hart-")
RunTimers()
DeliverRaw(ns, "announcements", "push1", forged, "WHISPER", "Altylass Hart-")
check(AN.Get("push1") ~= nil, "whoever we've just answered can send their changes back")
RunTimers()
ClearSent()

-- Times from the future -----------------------------------------------------------------------------
local wmBefore = Store.Watermark("announcements")
Receive(ns, "announcements", "future1", { title = "Future", posted = NOW, author = "Otherofficer Quayle",
  updated = NOW + 86400, updatedBy = "Otherofficer Quayle" }, "GUILD", "Otherofficer Quayle-")
check(AN.Get("future1") == nil and Store.Watermark("announcements") == wmBefore, "a record stamped well in the future is refused")
Receive(ns, "announcements", "soon1", { title = "Soon", posted = NOW, author = "Otherofficer Quayle",
  updated = NOW + 60, updatedBy = "Otherofficer Quayle" }, "GUILD", "Otherofficer Quayle-")
check(AN.Get("soon1") ~= nil, "a minute ahead is fine: clocks differ a little")
-- NaN fails every comparison, so it would slip past this check and the write rules' time limits.
check(not Store.Apply("announcements", "nan1", { title = "NaN", posted = NOW, author = "Otherofficer Quayle",
  updated = 0 / 0, updatedBy = "Otherofficer Quayle" }) and AN.Get("nan1") == nil, "a record whose time isn't a number is refused")
check(not Store.Apply("announcements", "inf1", { title = "Inf", posted = NOW, author = "Otherofficer Quayle",
  updated = -math.huge, updatedBy = "Otherofficer Quayle" }) and AN.Get("inf1") == nil, "a record with an endless time is refused")
check(not Store.Apply("announcements", "old1", { title = "Old", posted = NOW, author = "Otherofficer Quayle",
  updated = -1e20, updatedBy = "Otherofficer Quayle" }) and AN.Get("old1") == nil, "a record with a time date() can't show is refused")

-- Numbers and times inside records: the game reads "nan" and "inf" as numbers, so sanitizers use
-- TLN.Num and TLN.Time, never tonumber alone.
local TLN = ns.TLN
check(TLN.Num(0 / 0) == nil and TLN.Num(math.huge) == nil and TLN.Num(-math.huge) == nil and TLN.Num("x") == nil,
  "TLN.Num refuses NaN, infinities and text")
check(TLN.Num("12") == 12 and TLN.Num(-3.5) == -3.5, "TLN.Num keeps real numbers")
check(TLN.Time(NOW) == NOW and TLN.Time(tostring(NOW)) == NOW, "TLN.Time keeps real times")
check(TLN.Time(-1) == nil and TLN.Time(-1e20) == nil and TLN.Time(1e20) == nil and TLN.Time(0 / 0) == nil,
  "TLN.Time refuses times date() can't show")
local function Finite(v) return type(v) == "number" and v == v and v >= 0 and v <= TLN.MAX_TIME end
local bad = { 0 / 0, math.huge, -math.huge, -1e20, 1e20 }
for _, v in ipairs(bad) do
  local loot = Store.Def("loot").sanitize({ id = "l1", player = "Bob Tanner", item = "Sword", at = v, updated = NOW })
  check(loot and Finite(loot.at), "a loot time of " .. tostring(v) .. " is made safe")
  local vote = Store.Def("pollvotes").sanitize({ id = "p1:bob tanner", owner = "Bob Tanner", poll = "p1", choice = 1, closes = v, updated = NOW })
  check(vote and Finite(vote.closes), "a vote's closing time of " .. tostring(v) .. " is made safe")
  local post = Store.Def("groups").sanitize({ id = "bob tanner", owner = "Bob Tanner", activity = "Dungeon", expires = v, updated = NOW })
  check(post and Finite(post.expires), "a group's end of " .. tostring(v) .. " is made safe")
  local claim = Store.Def("bounties").sanitize({ id = "c1", kind = "claim", hunter = "Bob Tanner", bounty = "b1", status = "pending", at = v, updated = NOW })
  check(claim and Finite(claim.at), "a bounty claim's time of " .. tostring(v) .. " is made safe")
end
Store.All("announcements").far = { id = "far", title = "Far", posted = NOW, updated = 4000000000, updatedBy = "Otherofficer Quayle" }
check(Store.Watermark("announcements") <= NOW + Store.FUTURE_SLACK, "the catch-up time is never later than now")
Store.Init()
check(Store.All("announcements").far.updated == NOW, "a stored far-future time is brought back to now at start-up")
Store.All("announcements").far = nil

-- Chunks --------------------------------------------------------------------------------------------
local ok = pcall(function()
  Sync.OnAddonMessage("TLN", "Dabcde:1:3:aaaa", "GUILD", "Otherofficer Quayle-")
  Sync.OnAddonMessage("TLN", "Dabcde:2:2:bbbb", "GUILD", "Otherofficer Quayle-")
  Sync.OnAddonMessage("TLN", "Dabcde:3:3:cccc", "GUILD", "Otherofficer Quayle-")
  Sync.OnAddonMessage("TLN", "Dabcde:2:3:dddd", "GUILD", "Otherofficer Quayle-")
end)
check(ok, "chunks that disagree on how many there are don't cause an error")
Sync.AddPeer("Otherofficer Quayle")
local def = Store.Def("announcements")
local parts = Sync.Chunks(Sync.Encode(def, "split1", { title = "Split", posted = NOW, author = "Otherofficer Quayle",
  updated = NOW, updatedBy = "Otherofficer Quayle" }))
local id = parts[1]:match("^D(%x+):")
Sync.OnAddonMessage("TLN", "D" .. id .. ":1:2:junk", "WHISPER", "Otherofficer Quayle-") -- same id, whispered
for _, m in ipairs(parts) do Sync.OnAddonMessage("TLN", m, "GUILD", "Otherofficer Quayle-") end
check(AN.Get("split1") ~= nil, "a whispered chunk doesn't mix with a guild record that shares its id")

-- Two changes in the same second end up the same everywhere ------------------------------------------
local a = { updated = NOW, updatedBy = "Otherofficer Quayle", title = "A" }
local b = { updated = NOW, updatedBy = "Officerguy Steele", title = "B" }
check(Store.Wins(b, a) ~= Store.Wins(a, b), "exactly one of two same-second changes wins")
check(Store.Wins(b, a), "the author whose name sorts first")
local c = { updated = NOW, updatedBy = "Officerguy Steele", title = "C" }
check(Store.Wins(b, c) ~= Store.Wins(c, b), "and with the same author, the same one on both sides")
check(not Store.Wins(b, { updated = NOW, updatedBy = "Officerguy Steele", title = "B" }), "the same record again isn't a change")

-- Catch-up sends oldest first ---------------------------------------------------------------------
RunTimers()
ClearSent()
for i = 1, 3 do
  Store.All("announcements")["order" .. i] = { id = "order" .. i, title = "Order " .. i, posted = NOW, author = "Officerguy Steele",
    updated = NOW - i * 100, updatedBy = "Officerguy Steele" }
end
Sync.OnAddonMessage("TLN", "Qan:" .. (NOW - 400 + 86400), "GUILD", "Altylass Hart-") -- margin takes off a day
RunTimers()
local order = {}
for _, r in ipairs(SentRecords(ns)) do if r.id:match("^order") then order[#order + 1] = r.id end end
check(table.concat(order, ",") == "order3,order2,order1", "a collection's records go oldest first (" .. table.concat(order, ",") .. ")")

-- Too big to share ----------------------------------------------------------------------------------
ClearPrints()
check(Store.Put("announcements", "huge", { title = "Huge", body = string.rep("x~", 8000), posted = NOW }) == nil
  and Store.All("announcements").huge == nil and Printed("too much to share"), "a record too big to send isn't saved")

-- Held back by the game: tried again, not dropped ------------------------------------------------------
RunTimers()
ClearSent()
local realSend, refusals = C_ChatInfo.SendAddonMessage, 3
C_ChatInfo.SendAddonMessage = function(...)
  if refusals > 0 then refusals = refusals - 1 return 11 end -- AddOnMessageLockdown
  return realSend(...)
end
Sync.Whisper("Jtank", "Memberlass Hart")
RunTimers()
check(#SENT == 1 and SENT[1].msg == "Jtank", "a message the game holds back during a boss fight is sent afterwards")
C_ChatInfo.SendAddonMessage = realSend

-- Nobody answered: ask again when someone turns up ---------------------------------------------------
RunTimers()
ClearSent()
Sync.Request(false)
RunTimers()
ClearSent()
SetNow(NOW + 60)
Sync.OnAddonMessage("TLN", "V" .. TLN.VERSION, "GUILD", "Altylass Hart-")
RunTimers()
local asked = false
for _, m in ipairs(SENT) do if m.msg:sub(1, 1) == "Q" then asked = true end end
check(asked, "an unanswered catch-up is asked again when someone with the addon logs in")
Sync.OnAddonMessage("TLN", "Sofficerguy steele", "GUILD", "Altylass Hart-")
RunTimers()
ClearSent()
SetNow(NOW + 60)
Sync.OnAddonMessage("TLN", "V" .. TLN.VERSION, "GUILD", "Memberlass Hart-")
RunTimers()
asked = false
for _, m in ipairs(SENT) do if m.msg:sub(1, 1) == "Q" then asked = true end end
check(not asked, "but not once it's been answered")

-- Secret prefix -------------------------------------------------------------------------------------
SECRETS["TLN"] = true
check(pcall(Sync.OnAddonMessage, "TLN", "Qan:0", "GUILD", "Altylass Hart-"), "a secret prefix is skipped safely")
SECRETS["TLN"] = nil

-- Newer guild collections are asked for in U, straight after Q --------------------------------------
-- A stand-in for a guild collection added after Q was frozen.
Store.Register("extras", { code = "xx", write = "member", sanitize = function(r) return r end })
check(Sync.RequestKind(Store.Def("extras")) == "U" and Sync.RequestKind(Store.Def("announcements")) == "Q"
  and Sync.RequestKind(Store.Def("recruits")) == "R", "each collection belongs to one request")
Store.All("extras").e1 = { id = "e1", updated = NOW - 100, updatedBy = "Officerguy Steele" }
RunTimers()
ClearSent()
Sync.Request(false)
RunTimers()
check(SENT[1].msg:sub(1, 1) == "Q" and not SENT[1].msg:find("xx:", 1, true) and SENT[2].msg:sub(1, 1) == "U"
  and SENT[2].msg:find("xx:", 1, true) and SENT[2].channel == "GUILD", "Q, then U with the newer collections")
Sync.OnAddonMessage("TLN", "Sofficerguy steele", "GUILD", "Otherofficer Quayle-")
RunTimers()

local function Answer(msgs)
  RunTimers()
  ClearSent()
  for _, m in ipairs(msgs) do Sync.OnAddonMessage("TLN", m, "GUILD", "Altylass Hart-") end
  RunTimers()
  local got, answers = {}, 0
  for _, r in ipairs(SentRecords(ns)) do got[r.id] = true end
  for _, m in ipairs(SENT) do if m.msg == "Saltylass hart" then answers = answers + 1 end end
  return got, answers
end
local later = NOW + 86400 -- "I have everything up to now" (the margin takes off a day)
local got, answers = Answer({ "Qan:" .. later, "Uxx:0" })
check(got.e1 and not got.relay1 and answers == 1, "Q then U: one answer covering both")
got, answers = Answer({ "Uxx:0", "Qan:" .. later })
check(got.e1 and not got.relay1 and answers == 1, "U arriving first is merged the same way")
got = Answer({ "Qan:" .. later .. ",xx:" .. later })
check(not got.e1, "times for a newer collection are taken from wherever they come")
got = Answer({ "Qan:" .. later })
check(got.e1, "an older version's Q alone: the newer collection counts as never seen")
got = Answer({ "Uxx:0" })
check(got.e1 and not got.order1, "a U on its own only covers what it lists")
Store.defs.extras = nil
