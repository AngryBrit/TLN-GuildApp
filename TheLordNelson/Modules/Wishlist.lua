-- The Lord Nelson – guild addon
-- Loot wishlist: each character lists the raid items they want. When one drops, officers see who
-- wanted it, with their attendance and recent loot. An item comes off your list when you get it.

local ADDON, ns = ...
local TLN = ns.TLN
local Store = ns.Store

local WL = TLN.RegisterModule("Wishlist", {})
local COL = "wishlist"

local DAY = 86400
local KEEP_DAYS = 180
WL.MAX = 40
WL.RECENT_DAYS = 30

-- How much you want an item: an optional p on each. Without one it's an upgrade. Older versions drop p
-- when they read a list, which only loses the priority.
WL.PRIORITIES = { "b", "u", "o" }
WL.PRIORITY_LABEL = { b = "Best in slot", u = "Upgrade", o = "Off-spec" }
WL.PRIORITY_RANK = { b = 1, u = 2, o = 3 }

---------------------------------------------------------------------------
-- Collection: one record per character, id = their name key
---------------------------------------------------------------------------

-- { { i = itemId, n = name, l = link, p = priority or nil }, … }, without repeats, at most WL.MAX.
local function Items(list)
  local out, seen = {}, {}
  if type(list) ~= "table" then return out end
  for _, it in ipairs(list) do
    if #out >= WL.MAX then break end
    if type(it) == "table" then
      local link, itemId, name = TLN.Loot.ParseLink(it.l)
      local id = math.floor(tonumber(it.i) or 0)
      if link and itemId ~= id then link = nil end -- a link for some other item isn't kept
      if id > 0 and id < 100000000 and not seen[id] then
        seen[id] = true
        local n = name or TLN.Clean(it.n, 60)
        out[#out + 1] = { i = id, n = n ~= "" and n or ("Item " .. id), l = link or "",
          p = WL.PRIORITY_LABEL[it.p] and it.p or nil }
      end
    end
  end
  return out
end

local function Sanitize(r)
  local owner = TLN.Key(r.owner)
  if not owner or r.id ~= owner then return nil end
  return {
    id = r.id, owner = owner, name = TLN.Pretty(TLN.Clean(r.name, 48)), items = Items(r.items),
    updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy, deleted = r.deleted,
  }
end

Store.Register(COL, { code = "wl", write = "owner", sanitize = Sanitize,
  expired = function(r, now) return (r.updated or 0) < now - KEEP_DAYS * DAY end })

---------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------

function WL.Get(name) return Store.Get(COL, TLN.Key(name) or "") end
function WL.Mine() return WL.Get(TLN.Me()) end

function WL.MyItems()
  local r = WL.Mine()
  return r and r.items or {}
end

function WL.Wants(name, itemId)
  local r = WL.Get(name)
  for _, it in ipairs(r and r.items or {}) do
    if it.i == itemId then return true end
  end
  return false
end

-- What to show for a wishlist item: its link, or its name in brackets.
function WL.ItemText(it) return it.l ~= "" and it.l or ("[" .. it.n .. "]") end

function WL.Priority(it) return it and WL.PRIORITY_LABEL[it.p] and it.p or "u" end

-- The keys of everyone in my group or raid, me included, or nil if I'm not in one. Also nil if the
-- game hides some of their names (in an instance they can be secret): better to show everyone than
-- to leave out people who are there.
function WL.GroupKeys()
  if not IsInGroup() then return nil end
  local keys, n = {}, 0
  for _, name in ipairs(TLN.Events.GroupMembers()) do
    local k = TLN.Key(name)
    if k and not keys[k] then keys[k], n = true, n + 1 end
  end
  local size = IsInRaid() and GetNumGroupMembers() or (GetNumSubgroupMembers() + 1)
  if n < size then return nil end
  return keys
end

-- Everyone who wants an item, most deserving first: best in slot before upgrades before off-spec, then
-- best attendance over 60 days, then fewest items in the last 30. Each: { name, p, attended, total,
-- recent }. With only (a set of name keys, as WL.GroupKeys gives), just those people.
function WL.WhoWants(itemId, only)
  local out = {}
  if not itemId or itemId == 0 then return out end
  local EV, Loot = TLN.Events, TLN.Loot
  for _, r in ipairs(Store.List(COL)) do
    if not only or only[r.owner] then
      for _, it in ipairs(r.items) do
        if it.i == itemId then
          local a, t = EV.AttendanceFor(r.name)
          out[#out + 1] = { name = r.name, p = WL.Priority(it), attended = a, total = t,
            recent = #Loot.ForPlayer(r.name, WL.RECENT_DAYS) }
          break
        end
      end
    end
  end
  table.sort(out, function(x, y)
    if x.p ~= y.p then return WL.PRIORITY_RANK[x.p] < WL.PRIORITY_RANK[y.p] end
    local rx, ry = x.total > 0 and x.attended / x.total or -1, y.total > 0 and y.attended / y.total or -1
    if rx ~= ry then return rx > ry end
    if x.recent ~= y.recent then return x.recent < y.recent end
    return x.name < y.name
  end)
  return out
end

-- "Pellew Thorne (best in slot, 85%, 1 item in 30 days), Berryy Cole (upgrade, 60%, none in 30 days)",
-- or "" if nobody wants it. only: as for WL.WhoWants.
function WL.WantedText(itemId, only)
  local parts = {}
  for _, w in ipairs(WL.WhoWants(itemId, only)) do
    local rate = w.total > 0 and (math.floor(w.attended / w.total * 100 + 0.5) .. "%") or "no attendance yet"
    local recent = w.recent == 0 and "none" or (w.recent == 1 and "1 item" or (w.recent .. " items"))
    parts[#parts + 1] = w.name .. " (" .. WL.PRIORITY_LABEL[w.p]:lower() .. ", " .. rate .. ", " .. recent
      .. " in " .. WL.RECENT_DAYS .. " days)"
  end
  return table.concat(parts, ", ")
end

---------------------------------------------------------------------------
-- Changes (your own list)
---------------------------------------------------------------------------

local function SaveMine(items)
  local me = TLN.MyKey()
  return Store.Put(COL, me, { owner = me, name = TLN.Me(), items = items })
end

local function CopyMine()
  local items = {}
  for _, it in ipairs(WL.MyItems()) do items[#items + 1] = { i = it.i, n = it.n, l = it.l, p = it.p } end
  return items
end

-- Adds a shift-clicked item, with how much I want it ("b", "u" or "o"; upgrade if left out). Returns the
-- record, or nil and a message.
function WL.Add(text, priority)
  local link, itemId, name = TLN.Loot.ParseLink(text)
  if not link or not itemId or itemId == 0 then return nil, "Shift-click an item into the box." end
  local items = CopyMine()
  for _, it in ipairs(items) do
    if it.i == itemId then return nil, name .. " is already on your wishlist." end
  end
  if #items >= WL.MAX then return nil, "Your wishlist is full (" .. WL.MAX .. " items). Remove something first." end
  items[#items + 1] = { i = itemId, n = name, l = link, p = WL.PRIORITY_LABEL[priority] and priority or nil }
  return SaveMine(items)
end

-- Changes how much I want an item on my list.
function WL.SetPriority(itemId, priority)
  if not WL.PRIORITY_LABEL[priority] then return nil end
  local items, found = CopyMine(), false
  for _, it in ipairs(items) do
    if it.i == itemId then
      if WL.Priority(it) == priority then return nil end
      it.p, found = priority, true
    end
  end
  if not found then return nil end
  return SaveMine(items)
end

function WL.Remove(itemId)
  local items, found = {}, false
  for _, it in ipairs(CopyMine()) do
    if it.i == itemId then found = true else items[#items + 1] = it end
  end
  if not found then return nil end
  return SaveMine(items)
end

-- Wishlists are dropped KEEP_DAYS after they last changed, so a list that's been left alone is shared
-- again, unchanged, before then. Returns the record if it was.
WL.REFRESH_DAYS = 150
function WL.KeepAlive()
  if not TLN.Active() or not TLN.RosterLoaded() then return nil end
  local r = WL.Mine()
  if not r or #r.items == 0 or (r.updated or 0) > GetServerTime() - WL.REFRESH_DAYS * DAY then return nil end
  return SaveMine(CopyMine())
end

function WL.OnLogin()
  C_Timer.After(90, WL.KeepAlive) -- after the login catch-up
end

-- Loot went to someone: if it was me and the item's on my list, take it off.
function WL.OnLoot(rec)
  if not rec or rec.deleted or not rec.itemId or rec.itemId == 0 then return end
  if TLN.Key(rec.player) ~= TLN.MyKey() or not WL.Wants(TLN.Me(), rec.itemId) then return end
  if WL.Remove(rec.itemId) then
    TLN.Print("Removed " .. (rec.link ~= "" and rec.link or rec.item) .. " from your wishlist.")
  end
end
