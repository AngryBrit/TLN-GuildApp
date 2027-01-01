-- The Lord Nelson – guild addon
-- Summary: what's waiting for you (for the minimap button's tooltip), and what's new since you were
-- last on (for Home). Built from the same counts as the tabs' badges.

local ADDON, ns = ...
local TLN = ns.TLN
local Store = ns.Store

local SM = TLN.RegisterModule("Summary", {})

local function Add(out, n, one, many, tab)
  if n and n > 0 then out[#out + 1] = { n = n, text = n .. " " .. (n == 1 and one or many), tab = tab } end
end

-- Things waiting for me: { { n, text = "2 events to reply to", tab = "events" }, ... }, most pressing first.
function TLN.Waiting()
  local out = {}
  if not TLN_DB or not TLN.Active() then return out end
  Add(out, TLN.Games.BadgeCount(), "game waiting for you", "games waiting for you", "games")
  Add(out, TLN.Events.UnansweredCount(), "event this week to reply to", "events this week to reply to", "events")
  Add(out, TLN.Polls.UnvotedCount(), "poll to vote in", "polls to vote in", "polls")
  Add(out, TLN.Announcements.UnreadCount(), "unread announcement", "unread announcements", "home")
  Add(out, TLN.Professions.ForMeCount(), "craft request you can make", "craft requests you can make", "professions")
  if TLN.IAmOfficer() then
    local applied = 0
    for _, r in ipairs(TLN.Recruitment.List("active")) do if r.status == "applied" then applied = applied + 1 end end
    Add(out, applied, "applicant to look at", "applicants to look at", "recruitment")
    local _, reviewing = TLN.Blacklist.Counts()
    Add(out, reviewing, "blacklist report to review", "blacklist reports to review", "blacklist")
    Add(out, TLN.Bounties.Waiting(), "bounty claim to check", "bounty claims to check", "blacklist")
    Add(out, TLN.Loot.PendingCount(), "drop waiting to be recorded", "drops waiting to be recorded", "loot")
  end
  return out
end

-- Adds the waiting list to a tooltip, or a line saying there's nothing, and whether there's an update.
function TLN.AddWaitingLines(tip)
  local list = TLN.Waiting()
  if #list == 0 then tip:AddLine("Nothing waiting for you.", 0.7, 0.7, 0.7) end
  for _, w in ipairs(list) do tip:AddLine(w.text, 1, 1, 1) end
  local update = TLN.Updates.Short()
  if update then tip:AddLine(TLN.TECH .. update .. ". Open the window to see how to get it.|r") end
end

-- What others have added or changed since I was last on: { { n, text }, ... }. Records I changed myself
-- don't count.
function TLN.SinceLastOn()
  local out = {}
  if not TLN_DB or not TLN.since then return out end
  local since, me, now = TLN.since, TLN.MyKey(), GetServerTime()
  local function Count(col, test)
    local n = 0
    for _, r in ipairs(Store.List(col)) do
      if (r.updated or 0) > since and TLN.Key(r.updatedBy) ~= me and (not test or test(r)) then n = n + 1 end
    end
    return n
  end
  Add(out, Count("events", function(e) return (e.start or 0) > now end), "event added or changed", "events added or changed", "events")
  Add(out, Count("loot"), "item of loot", "items of loot", "loot")
  Add(out, Count("polls", TLN.Polls.IsOpen), "new poll", "new polls", "polls")
  Add(out, Count("requests", function(r) return r.status == "open" end), "craft request", "craft requests", "professions")
  Add(out, Count("bounties", function(r) return r.kind == "bounty" and r.status == "open" end), "new bounty", "new bounties", "blacklist")
  return out
end

-- "2 events added or changed, 5 items of loot", or "" when there's nothing.
function TLN.SinceLastOnText()
  local parts = {}
  for _, s in ipairs(TLN.SinceLastOn()) do parts[#parts + 1] = s.text end
  return table.concat(parts, ", ")
end
