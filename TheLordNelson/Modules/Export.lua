-- The Lord Nelson – guild addon
-- Export: the roster, attendance, loot or an event's line-up as plain text to copy out of the game.
-- Two formats: "sheet" (tab-separated with a header row, pastes into Excel or Sheets as columns)
-- and "chat" (one plain line per row, for Discord).

local ADDON, ns = ...
local TLN = ns.TLN

local EX = TLN.RegisterModule("Export", {})

EX.FORMATS = { "sheet", "chat" }
EX.FORMAT_LABEL = { sheet = "For a spreadsheet", chat = "For Discord" }

-- A cell's text: escape codes, tabs and line breaks removed.
local function Cell(v)
  if v == nil then return "" end
  return TLN.Clean(tostring(v), 200)
end

-- Joins a header and rows ({ { cell, … }, … }) in the chosen format.
function EX.Table(fmt, header, rows)
  local lines = {}
  if fmt == "chat" then
    for _, row in ipairs(rows) do
      local parts = {}
      for _, v in ipairs(row) do
        local c = Cell(v)
        if c ~= "" then parts[#parts + 1] = c end
      end
      lines[#lines + 1] = table.concat(parts, " - ")
    end
  else
    local h = {}
    for i, v in ipairs(header) do h[i] = Cell(v) end
    lines[1] = table.concat(h, "\t")
    for _, row in ipairs(rows) do
      local cells = {}
      for i = 1, #header do cells[i] = Cell(row[i]) end
      lines[#lines + 1] = table.concat(cells, "\t")
    end
  end
  return table.concat(lines, "\n")
end

local function Percent(a, t)
  if t == 0 then return "" end
  return math.floor(a / t * 100 + 0.5) .. "%"
end

-- The whole guild roster, mains and alts alike.
function EX.Roster(fmt)
  local PR, EV = TLN.Profiles, TLN.Events
  local list = {}
  for _, m in ipairs(TLN.rosterList) do list[#list + 1] = m end
  table.sort(list, function(a, b) return a.key < b.key end)
  local rows = {}
  for _, m in ipairs(list) do
    local p = PR.Get(m.name)
    local main = p and p.main ~= "" and TLN.Pretty(p.main) or ""
    rows[#rows + 1] = {
      m.name, m.rank, m.level > 0 and m.level or "", m.class,
      p and p.role ~= "" and PR.ROLE_LABEL[p.role] or "", main,
      PR.ProfsText(p), main == "" and EV.AttendanceText(m.name) or "", TLN.Attunements.ShortText(m.name) or (fmt == "sheet" and "Unknown" or ""),
      m.seen,
    }
  end
  return EX.Table(fmt, { "Name", "Rank", "Level", "Class", "Role", "Alt of", "Professions", "Attendance", "Attuned",
    "Last seen" }, rows)
end

-- Each main's attendance over the last `days` days, alts included; best first.
function EX.Attendance(fmt, days)
  local PR, EV = TLN.Profiles, TLN.Events
  days = days or EV.ATTENDANCE_DAYS
  local people = {}
  for _, m in ipairs(TLN.rosterList) do
    if PR.MainKey(m.name) == m.key then
      local a, t = EV.AttendanceFor(m.name, days)
      people[#people + 1] = { name = m.name, a = a, t = t }
    end
  end
  table.sort(people, function(x, y)
    local px, py = x.t > 0 and x.a / x.t or -1, y.t > 0 and y.a / y.t or -1
    if px ~= py then return px > py end
    return x.name < y.name
  end)
  local rows = {}
  for _, p in ipairs(people) do rows[#rows + 1] = { p.name, p.a, p.t, Percent(p.a, p.t) } end
  return EX.Table(fmt, { "Name", "Attended", "Events (last " .. days .. " days)", "Attendance" }, rows)
end

-- Loot history, newest first; search filters it as on the Loot tab.
function EX.Loot(fmt, search)
  local Loot = TLN.Loot
  local rows = {}
  for _, r in ipairs(Loot.List(search)) do
    rows[#rows + 1] = { TLN.FormatDate(r.at), r.item, r.player, r.source, r.instance, r.note }
  end
  return EX.Table(fmt, { "Date", "Item", "Who got it", "From", "Instance", "Note" }, rows)
end

-- An event's line-up: everyone who replied, Coming first, and whether they attended.
function EX.Event(fmt, id)
  local EV = TLN.Events
  local e = EV.Get(id)
  if not e then return "" end
  local s = EV.Summary(id)
  local present = {}
  for _, n in ipairs(e.attended or {}) do present[TLN.Key(n)] = true end
  local rows = {}
  for _, status in ipairs(EV.STATUSES) do
    for _, su in ipairs(s.byStatus[status]) do
      local attended = ""
      if e.attendanceAt then attended = present[su.owner] and "Yes" or "No" end
      local extra = EV.LineUpFlags and EV.LineUpFlags(e, su) or ""
      rows[#rows + 1] = { su.name, EV.STATUS_LABEL[status], EV.ROLE_PLURAL[su.role], extra, su.note, attended }
    end
  end
  local title = e.title .. ", " .. TLN.ServerDate("%a %d %b, %H:%M", e.start) .. " server time"
  local body = EX.Table(fmt, { "Name", "Reply", "Role", "Flags", "Note", "Attended" }, rows)
  return title .. "\n" .. body
end

-- An event's raid groups: a plan from RaidPlans (the published one if it's left out), a raid at a time.
function EX.RaidGroups(fmt, id, plan)
  local EV, RP = TLN.Events, TLN.RaidPlans
  local e = EV.Get(id)
  plan = plan or RP.Published(id)
  if not e or not plan then return "" end
  local title = e.title .. ", " .. TLN.ServerDate("%a %d %b, %H:%M", e.start) .. " server time"
  local function Role(name)
    local su = RP.SignUp(id, name)
    return su and TLN.Profiles.ROLE_LABEL[su.role] or ""
  end
  if fmt == "chat" then
    -- One line a group, so a whole raid fits in a Discord message.
    local lines = { title }
    for _, r in ipairs(plan.raids) do
      lines[#lines + 1] = ""
      lines[#lines + 1] = r.name .. " (" .. RP.CountPlaced(r) .. " of " .. r.size .. ")"
      for g = 1, r.size / RP.GROUP do
        local names = {}
        for slot = (g - 1) * RP.GROUP + 1, g * RP.GROUP do
          local n = r.people[slot]
          if n then
            local role = Role(n)
            names[#names + 1] = Cell(n) .. (role ~= "" and (" (" .. role .. ")") or "")
          end
        end
        if #names > 0 then lines[#lines + 1] = "Group " .. g .. ": " .. table.concat(names, ", ") end
      end
    end
    return table.concat(lines, "\n")
  end
  local rows = {}
  for _, r in ipairs(plan.raids) do
    for slot = 1, r.size do
      local n = r.people[slot]
      if n then rows[#rows + 1] = { r.name, math.ceil(slot / RP.GROUP), n, (TLN.Specs.Class(n)), Role(n), RP.Problem(e, n) } end
    end
  end
  return title .. "\n" .. EX.Table(fmt, { "Raid", "Group", "Name", "Class", "Role", "Flags" }, rows)
end

-- The officer log, newest first; search filters it as on the Officer log tab.
function EX.Log(fmt, search)
  local AU = TLN.Audit
  local rows = {}
  if TLN.IAmOfficer() then
    for _, e in ipairs(AU.List(search)) do rows[#rows + 1] = { TLN.FormatDateTime(e.at), e.who, AU.Text(e) } end
  end
  return EX.Table(fmt, { "When", "Who", "What" }, rows)
end

-- A poll's question and results.
function EX.Poll(fmt, id)
  local PO = TLN.Polls
  local p = PO.Get(id)
  if not p then return "" end
  local r = PO.Results(id)
  local rows = {}
  for i, o in ipairs(p.options) do rows[#rows + 1] = { o, r.counts[i], Percent(r.counts[i], r.total) } end
  return p.question .. "\n" .. EX.Table(fmt, { "Answer", "Votes", "Share" }, rows)
end

-- What can be exported from the chat command, and how.
EX.KINDS = {
  roster = { title = "Roster", build = function(fmt) return EX.Roster(fmt) end },
  attendance = { title = "Attendance", build = function(fmt) return EX.Attendance(fmt) end },
  loot = { title = "Loot history", build = function(fmt) return EX.Loot(fmt) end },
}

-- Opens the copy box with an export (built again whenever the format changes).
function EX.Show(title, build)
  if ns.W and ns.W.CopyBox then
    ns.W.CopyBox(title, build)
  else
    TLN.Print("Open the guild window first.")
  end
end

TLN.AddCommand({ "export" }, "export roster|attendance|loot", "copy the roster, attendance or loot as text",
  function(rest)
    local kind = EX.KINDS[strlower(TLN.Clean(rest, 20))]
    if not kind then TLN.Print("Export what? Try " .. TLN.TECH .. "/tln export roster|r, attendance or loot.") return end
    EX.Show(kind.title, kind.build)
  end)
