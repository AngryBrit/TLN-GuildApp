-- The Lord Nelson – guild addon
-- Professions: who can craft what, and crafting requests.
--
-- When a member opens one of their own profession windows, the addon notes which recipes they know
-- and shares the list (only when it changes). Recipe names are looked up on each player's own client.
-- Members post crafting requests; a crafter can claim one and mark it done.

local ADDON, ns = ...
local TLN = ns.TLN
local Store = ns.Store

local PROF = TLN.RegisterModule("Professions", {})
local RECIPES, REQUESTS = "recipes", "requests"

local DAY = 86400
local MAX_RECIPES = 1200
PROF.STATUSES = { "open", "claimed", "done" }
PROF.STATUS_LABEL = { open = "Open", claimed = "Being made", done = "Done" }

---------------------------------------------------------------------------
-- Recipe lists (one record per character and profession; id = "owner:profession")
---------------------------------------------------------------------------

local function ProfKey(name) return (strlower(TLN.Clean(name, 40)):gsub("[^%w]", "")) end

local function CleanIds(s)
  s = tostring(s or ""):gsub("[^%d,]", ""):gsub(",,+", ","):gsub("^,", ""):gsub(",$", "")
  return s:sub(1, MAX_RECIPES * 8)
end

-- A category name, safe to put in the cats string.
local function CatName(s) return (TLN.Clean(s, 40):gsub("[=;]", " ")) end

-- The recipes' categories, as in the game's profession window: "Name=count;Name=count", in the order
-- the game shows them. The ids are stored in the same order, so the first `count` ids are the first
-- category's, and so on. Optional: lists without it show as one group.
local function CleanCats(s)
  local out = {}
  for name, n in tostring(s or ""):gmatch("([^=;]+)=(%d+)") do
    name = CatName(name)
    if name ~= "" and #out < 100 then out[#out + 1] = name .. "=" .. math.min(tonumber(n), MAX_RECIPES) end
  end
  return table.concat(out, ";")
end

local function SanitizeRecipes(r)
  local owner, prof = TLN.Key(r.owner), TLN.Clean(r.prof, 40)
  if not owner or prof == "" or r.id ~= owner .. ":" .. ProfKey(prof) then return nil end
  return {
    id = r.id, owner = owner, name = TLN.Pretty(TLN.Clean(r.name, 48)), prof = prof,
    skill = math.max(0, math.floor(tonumber(r.skill) or 0)), max = math.max(0, math.floor(tonumber(r.max) or 0)),
    ids = CleanIds(r.ids), cats = CleanCats(r.cats),
    updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy, deleted = r.deleted,
  }
end

Store.Register(RECIPES, { code = "rc", write = "owner", sanitize = SanitizeRecipes })

-- Recipe ids in a record, as a list of numbers. Parsed once per version of the list, since the
-- directory, search and badges read every list on each redraw. Don't change the list returned.
local parsed = setmetatable({}, { __mode = "k" })
function PROF.Ids(r)
  if not r then return {} end
  local s = tostring(r.ids or "")
  local c = parsed[r]
  if c and c.s == s then return c.list end
  local out = {}
  for n in s:gmatch("%d+") do out[#out + 1] = tonumber(n) end
  parsed[r] = { s = s, list = out }
  return out
end

-- Everyone's recipe lists, leaving out anyone no longer in the guild (once the roster has loaded).
local function Lists()
  local loaded = TLN.RosterLoaded()
  return Store.List(RECIPES, function(r) return not loaded or TLN.IsGuildMember(r.owner) end)
end

-- Removes my own lists for professions I no longer have. profs is my profile's list ({ n = name }).
-- Names are compared loosely ("Alchemy" and "Classic Alchemy" match), so a list is only removed
-- when no profession I have could be it. Returns how many were removed.
function PROF.ForgetDropped(profs)
  local me = TLN.MyKey()
  if not me or type(profs) ~= "table" or #profs == 0 then return 0 end
  local have = {}
  for _, p in ipairs(profs) do
    local k = ProfKey(p.n or "")
    if k ~= "" then have[#have + 1] = k end
  end
  local removed = 0
  for _, r in ipairs(Store.List(RECIPES, function(r) return r.owner == me end)) do
    local k, kept = ProfKey(r.prof), false
    for _, h in ipairs(have) do
      if k:find(h, 1, true) or h:find(k, 1, true) then kept = true break end
    end
    if not kept and Store.Delete(RECIPES, r.id) then removed = removed + 1 end
  end
  return removed
end

local names = {}

-- A recipe's name. Recipes are spells, so every client can look them up.
function PROF.RecipeName(id)
  id = tonumber(id)
  if not id then return nil end
  if names[id] then return names[id] end
  local name
  if C_Spell and C_Spell.GetSpellName then name = TLN.Safe(C_Spell.GetSpellName, id) end
  if not name and GetSpellInfo then name = TLN.Safe(GetSpellInfo, id) end
  if type(name) == "string" and name ~= "" then
    names[id] = name
    return name
  end
end

-- A recipe's link, for tooltips and for shift-clicking into chat.
function PROF.RecipeLink(id)
  id = tonumber(id)
  if not id then return nil end
  local T = C_TradeSkillUI
  local ways = { T and T.GetRecipeLink or false, C_Spell and C_Spell.GetSpellLink or false, GetSpellLink or false }
  for i = 1, #ways do
    local link = ways[i] and TLN.Safe(ways[i], id)
    if type(link) == "string" and link:find("|H", 1, true) then return link end
  end
end

local crafted = {}

-- The item a recipe makes (an item id), or nil for recipes that don't make one, such as enchants.
function PROF.CraftedItem(id)
  id = tonumber(id)
  if not id then return nil end
  if crafted[id] == nil then
    local T = C_TradeSkillUI
    local s = T and T.GetRecipeSchematic and TLN.Safe(T.GetRecipeSchematic, id, false)
    local item = type(s) == "table" and tonumber(s.outputItemID) or nil
    crafted[id] = (item and item > 0) and item or false
  end
  return crafted[id] or nil
end

-- An item's link. nil while the game is still loading the item; GET_ITEM_INFO_RECEIVED follows.
function PROF.ItemLink(itemID)
  if not itemID then return nil end
  local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  local _, link = TLN.Safe(get, itemID)
  if type(link) == "string" then return link end
  if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, itemID) end
end

-- A recipe list split into the game's categories: { { name = "Potions", ids = { ... } }, ... }, each
-- category's recipes sorted by name. A list shared without categories is one group with no name.
function PROF.Groups(r)
  local ids, groups, at = PROF.Ids(r), {}, 1
  for name, n in tostring(r and r.cats or ""):gmatch("([^=;]+)=(%d+)") do
    local g = { name = name, ids = {} }
    for i = at, math.min(#ids, at + tonumber(n) - 1) do g.ids[#g.ids + 1] = ids[i] end
    at = at + tonumber(n)
    if #g.ids > 0 then groups[#groups + 1] = g end
  end
  if at <= #ids then
    local g = { name = #groups > 0 and "Other" or nil, ids = {} }
    for i = at, #ids do g.ids[#g.ids + 1] = ids[i] end
    groups[#groups + 1] = g
  end
  for _, g in ipairs(groups) do
    table.sort(g.ids, function(a, b)
      local na, nb = PROF.RecipeName(a), PROF.RecipeName(b)
      if na and nb and na ~= nb then return na < nb end
      if (na == nil) ~= (nb == nil) then return na ~= nil end
      return a < b
    end)
  end
  return groups
end

-- Everyone's recipe lists, grouped for the directory: { prof, name, owner, skill, max, count, updated, id }.
function PROF.Crafters()
  local list = {}
  for _, r in ipairs(Lists()) do
    list[#list + 1] = { id = r.id, prof = r.prof, name = r.name, owner = r.owner, skill = r.skill, max = r.max,
      count = #PROF.Ids(r), updated = r.updated }
  end
  table.sort(list, function(a, b)
    if a.prof ~= b.prof then return a.prof < b.prof end
    if a.skill ~= b.skill then return a.skill > b.skill end
    return a.name < b.name
  end)
  return list
end

function PROF.GetList(id) return Store.Get(RECIPES, id) end

-- Recipes whose names contain `text`: { id, name, crafters = { names } }, sorted by name.
function PROF.Search(text)
  local s = strlower(TLN.Clean(text, 40))
  if #s < 2 then return {} end
  local found = {}
  for _, r in ipairs(Lists()) do
    for _, id in ipairs(PROF.Ids(r)) do
      local name = PROF.RecipeName(id)
      if name and strlower(name):find(s, 1, true) then
        local f = found[id]
        if not f then
          f = { id = id, name = name, prof = r.prof, crafters = {} }
          found[id] = f
        end
        f.crafters[#f.crafters + 1] = r.name
      end
    end
  end
  local out = {}
  for _, f in pairs(found) do
    table.sort(f.crafters)
    out[#out + 1] = f
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

-- Names of everyone who knows a recipe (by id, or by recipe name if there's no id).
function PROF.WhoCanMake(recipeId, itemName)
  local who, seen = {}, {}
  local wanted = itemName and strlower(itemName) or nil
  for _, r in ipairs(Lists()) do
    for _, id in ipairs(PROF.Ids(r)) do
      local match = (recipeId and recipeId > 0 and id == recipeId)
        or (wanted and (not recipeId or recipeId == 0) and strlower(PROF.RecipeName(id) or "") == wanted)
      if match and not seen[r.owner] then
        seen[r.owner] = true
        who[#who + 1] = r.name
        break
      end
    end
  end
  table.sort(who)
  return who
end

function PROF.ICanMake(req)
  local me = TLN.MyKey()
  for _, n in ipairs(PROF.WhoCanMake(req.recipe, req.item)) do
    if TLN.Key(n) == me then return true end
  end
  return false
end

---------------------------------------------------------------------------
-- Scanning my own profession window
---------------------------------------------------------------------------

local function Viewing()
  local T = C_TradeSkillUI
  if not T or not T.GetAllRecipeIDs then return nil end
  -- Don't record someone else's profession (linked, guild or NPC crafting).
  for _, f in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsNPCCrafting", "IsRuneforging" }) do
    if T[f] and TLN.Safe(T[f]) then return nil end
  end
  if T.IsTradeSkillReady and not TLN.Safe(T.IsTradeSkillReady) then return nil end
  local info = T.GetBaseProfessionInfo and TLN.Safe(T.GetBaseProfessionInfo)
  if type(info) ~= "table" or type(info.professionName) ~= "string" or info.professionName == "" then return nil end
  return info
end

-- The order the profession window lists its categories in: { [categoryID] = position }.
local function CategoryOrder(T)
  local order, n = {}, 0
  local function Walk(...)
    if type((...)) == "table" then return Walk(unpack((...))) end -- some clients return a list
    for i = 1, select("#", ...) do
      local cid = select(i, ...)
      if type(cid) == "number" and not order[cid] and n < 500 then
        n = n + 1
        order[cid] = n
        if T.GetSubCategories then
          local res = { pcall(T.GetSubCategories, cid) }
          if res[1] then Walk(unpack(res, 2)) end
        end
      end
    end
  end
  if T.GetCategories then
    local res = { pcall(T.GetCategories) }
    if res[1] then Walk(unpack(res, 2)) end
  end
  return order
end

-- A category's name as the window shows it. One inside another category is "Parent: Name"; the
-- profession's own skill line (the top level, with a skill bar) isn't part of the name.
-- A category's details. Older clients fill in a table you pass rather than returning one.
local function CategoryInfo(T, cid)
  if not cid or not T.GetCategoryInfo then return nil end
  local info = TLN.Safe(T.GetCategoryInfo, cid)
  if type(info) == "table" and type(info.name) == "string" then return info end
  local filled = {}
  pcall(T.GetCategoryInfo, cid, filled)
  if type(filled.name) == "string" then return filled end
end

local function CategoryName(T, cid)
  local info = CategoryInfo(T, cid)
  if type(info) ~= "table" or type(info.name) ~= "string" or info.name == "" then return nil end
  local name = info.name
  local parent = info.parentCategoryID and info.parentCategoryID > 0 and CategoryInfo(T, info.parentCategoryID)
  if type(parent) == "table" and not parent.hasProgressBar and type(parent.name) == "string" and parent.name ~= "" then
    name = parent.name .. ": " .. name
  end
  return CatName(name)
end

-- Puts the recipes in the window's category order. Returns the ids and the cats string.
local function ByCategory(T, known, catOf)
  local order, names, groups, list = CategoryOrder(T), {}, {}, {}
  for _, id in ipairs(known) do
    local cid = catOf[id]
    if cid and names[cid] == nil then names[cid] = CategoryName(T, cid) or false end
    local name = cid and names[cid] or "Other"
    local g = groups[name]
    if not g then
      g = { name = name, rank = (name == "Other") and math.huge or (order[cid] or (10000 + #list)), ids = {} }
      groups[name] = g
      list[#list + 1] = g
    end
    g.rank = math.min(g.rank, (cid and order[cid]) or g.rank)
    g.ids[#g.ids + 1] = id
  end
  if #list == 1 and list[1].name == "Other" then
    table.sort(known)
    return table.concat(known, ","), ""
  end
  table.sort(list, function(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    return a.name < b.name
  end)
  local ids, cats = {}, {}
  for _, g in ipairs(list) do
    table.sort(g.ids)
    for _, id in ipairs(g.ids) do ids[#ids + 1] = id end
    cats[#cats + 1] = g.name .. "=" .. #g.ids
  end
  return table.concat(ids, ","), table.concat(cats, ";")
end

-- Reads the open profession window. Returns the record it shared, or nil if nothing changed.
function PROF.Scan()
  if not IsInGuild() then return nil end
  local info = Viewing()
  if not info then return nil end
  local T = C_TradeSkillUI
  local all = TLN.Safe(T.GetAllRecipeIDs)
  if type(all) ~= "table" then return nil end
  local known, catOf = {}, {}
  for _, id in ipairs(all) do
    local r = T.GetRecipeInfo and TLN.Safe(T.GetRecipeInfo, id)
    if type(r) == "table" and r.learned then
      known[#known + 1] = id
      if type(r.name) == "string" then names[id] = r.name end
      if type(r.categoryID) == "number" then catOf[id] = r.categoryID end
    end
    if #known >= MAX_RECIPES then break end
  end
  if #known == 0 then return nil end
  local ids, cats = ByCategory(T, known, catOf)
  local me = TLN.MyKey()
  local id = me .. ":" .. ProfKey(info.professionName)
  local current = Store.Get(RECIPES, id)
  local skill, max = tonumber(info.skillLevel) or 0, tonumber(info.maxSkillLevel) or 0
  if current and current.ids == ids and (current.cats or "") == cats and current.skill == skill and current.max == max then
    return nil
  end
  return Store.Put(RECIPES, id, {
    owner = me, name = TLN.Me(), prof = TLN.Clean(info.professionName, 40), skill = skill, max = max, ids = ids, cats = cats,
  })
end

local scanTimer
local function QueueScan()
  if scanTimer then scanTimer:Cancel() end
  scanTimer = C_Timer.NewTimer(2, function() scanTimer = nil PROF.Scan() end)
end

TLN.On("TRADE_SKILL_SHOW", QueueScan)
TLN.On("TRADE_SKILL_LIST_UPDATE", QueueScan)
TLN.On("TRADE_SKILL_DATA_SOURCE_CHANGED", QueueScan)
TLN.On("NEW_RECIPE_LEARNED", QueueScan)

---------------------------------------------------------------------------
-- Crafting requests
--   Anyone posts a request. The poster can edit or remove it. Another member can claim an open
--   request, give it back, or mark the one they claimed as done; that's all they can change.
---------------------------------------------------------------------------

local CONTENT = { "owner", "name", "item", "link", "recipe", "qty", "note", "mats", "created" }

local function SameContent(a, b)
  for _, k in ipairs(CONTENT) do
    if a[k] ~= b[k] then return false end
  end
  return true
end

local function CanWriteRequest(rec, author, existing)
  local a = TLN.Key(author)
  if not a then return false end
  if TLN.IsOfficer(author) then return true end
  if not existing then
    return a == rec.owner and rec.status == "open" and rec.crafter == "" and not rec.deleted
  end
  if rec.owner ~= existing.owner then return false end
  if a == existing.owner then
    -- The poster can't hand their request to a crafter; only the crafter can claim it.
    return rec.crafter == "" or rec.crafter == existing.crafter
  end
  if rec.deleted or not SameContent(rec, existing) then return false end
  if existing.status == "open" and rec.status == "claimed" and rec.crafter == a then return true end -- claim
  if existing.crafter == a and rec.status == "open" and rec.crafter == "" then return true end -- give back
  if existing.crafter == a and rec.status == "done" and rec.crafter == a then return true end -- made it
  return false
end

local function SanitizeRequest(r)
  local owner = TLN.Key(r.owner)
  local link, _, linkName = TLN.Loot and TLN.Loot.ParseLink(r.link)
  local item = linkName or TLN.Clean(r.item, 80)
  if not owner or item == "" then return nil end
  local crafter = TLN.Key(r.crafter) or ""
  local status = PROF.STATUS_LABEL[r.status] and r.status or "open"
  if status == "open" then crafter = "" end
  return {
    id = r.id, owner = owner, name = TLN.Pretty(TLN.Clean(r.name, 48)), item = item, link = link or "",
    recipe = math.floor(tonumber(r.recipe) or 0), qty = math.max(1, math.min(200, math.floor(tonumber(r.qty) or 1))),
    note = TLN.Clean(r.note, 120), mats = r.mats == true, created = tonumber(r.created) or tonumber(r.updated) or 0,
    status = status, crafter = crafter, crafterName = crafter ~= "" and TLN.Pretty(TLN.Clean(r.crafterName, 48)) or "",
    updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy, deleted = r.deleted,
  }
end

local function OnRequestChange(id, rec, isNew, previous)
  local me = TLN.MyKey()
  if rec.deleted then return end
  if rec.owner == me and previous then
    if rec.status == "claimed" and previous.status ~= "claimed" then
      TLN.Print(rec.crafterName .. " is making your " .. PROF.ItemText(rec) .. ".")
    elseif rec.status == "done" and previous.status ~= "done" and rec.crafter ~= "" then
      TLN.Notify(rec.crafterName .. " has made your " .. PROF.ItemText(rec) .. ". Check your mail or ask them to trade.",
        TLN.TECH .. rec.crafterName .. "|r has made your " .. rec.item, "reminder")
    elseif rec.status == "open" and previous.status == "claimed" then
      TLN.Print(previous.crafterName .. " can't make your " .. PROF.ItemText(rec) .. " after all. It's open again.")
    end
  elseif isNew and rec.owner ~= me and rec.status == "open" and TLN_DB.settings.craftAlerts and TLN.IsNews(rec)
    and PROF.ICanMake(rec) then
    TLN.Print(rec.name .. " is asking for " .. PROF.ItemText(rec) .. (rec.qty > 1 and (" x" .. rec.qty) or "")
      .. ". You can make it. Open " .. TLN.TECH .. "Professions|r to claim it.")
  end
end

Store.Register(REQUESTS, { code = "cr", write = CanWriteRequest, sanitize = SanitizeRequest, onChange = OnRequestChange,
  expired = function(r, now)
    local keep = (r.status == "done" or r.deleted) and 14 or 45
    return (r.updated or 0) < now - keep * DAY
  end })

function PROF.ItemText(r)
  if r.link and r.link ~= "" then return r.link end
  return "[" .. (r.item or "?") .. "]"
end

function PROF.GetRequest(id) return Store.Get(REQUESTS, id) end

local ORDER = { open = 1, claimed = 2, done = 3 }

-- show: "open" (open and being made), "mine" (asked for or making), "all"
function PROF.Requests(show)
  local me = TLN.MyKey()
  local list = Store.List(REQUESTS, function(r)
    if show == "mine" then return r.owner == me or r.crafter == me end
    if show == "open" then return r.status ~= "done" end
    return true
  end)
  table.sort(list, function(a, b)
    if ORDER[a.status] ~= ORDER[b.status] then return ORDER[a.status] < ORDER[b.status] end
    return (a.created or 0) > (b.created or 0)
  end)
  return list
end

-- Open requests from other people that I know the recipe for. Kept until the next change, since the
-- tab badge, Home and the Requests button all ask on each redraw.
local forMe = { serial = -1, n = 0 }
function PROF.ForMeCount()
  local me = TLN.MyKey()
  if forMe.serial == TLN.changeSerial and forMe.me == me then return forMe.n end
  local n = 0
  for _, r in ipairs(Store.List(REQUESTS, function(r) return r.status == "open" and r.owner ~= me end)) do
    if PROF.ICanMake(r) then n = n + 1 end
  end
  forMe.serial, forMe.me, forMe.n = TLN.changeSerial, me, n
  return n
end

-- Posts (id nil) or edits my request. fields: item (link or name), recipe, qty, note, mats.
function PROF.Request(id, fields)
  local me = TLN.MyKey()
  if not me then return nil, "Not ready yet." end
  local link, _, linkName = TLN.Loot.ParseLink(fields.item)
  local typed = type(fields.item) == "string" and (fields.item:match("%[(.-)%]") or fields.item) or ""
  local item = linkName or TLN.Clean(typed, 80)
  if item == "" then return nil, "Say what you need made." end
  local existing = id and PROF.GetRequest(id)
  if existing and existing.owner ~= me and not TLN.IAmOfficer() then return nil, "That's someone else's request." end
  local r = {}
  for k, v in pairs(existing or {}) do r[k] = v end
  r.owner = r.owner or me
  r.name = r.name or TLN.Me()
  r.item, r.link = item, link or ""
  r.recipe = math.floor(tonumber(fields.recipe) or (existing and existing.item == item and existing.recipe) or 0)
  r.qty = math.max(1, math.min(200, math.floor(tonumber(fields.qty) or 1)))
  r.note = TLN.Clean(fields.note, 120)
  r.mats = fields.mats and true or false
  r.created = r.created or GetServerTime()
  r.status = r.status or "open"
  r.crafter = r.crafter or ""
  r.crafterName = r.crafterName or ""
  return Store.Put(REQUESTS, id or Store.NewId(), r)
end

local function Copy(r)
  local c = {}
  for k, v in pairs(r) do c[k] = v end
  return c
end

function PROF.Claim(id)
  local r = PROF.GetRequest(id)
  if not r then return nil, "That request has gone." end
  if r.status ~= "open" then return nil, "Someone's already making that." end
  if r.owner == TLN.MyKey() then return nil, "That's your own request." end
  local c = Copy(r)
  c.status, c.crafter, c.crafterName = "claimed", TLN.MyKey(), TLN.Me()
  return Store.Put(REQUESTS, id, c)
end

function PROF.GiveBack(id)
  local r = PROF.GetRequest(id)
  if not r or r.status ~= "claimed" then return nil end
  local c = Copy(r)
  c.status, c.crafter, c.crafterName = "open", "", ""
  return Store.Put(REQUESTS, id, c)
end

function PROF.MarkDone(id)
  local r = PROF.GetRequest(id)
  if not r then return nil end
  local c = Copy(r)
  c.status = "done"
  return Store.Put(REQUESTS, id, c)
end

function PROF.RemoveRequest(id)
  return Store.Delete(REQUESTS, id)
end

---------------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------------

-- /tln recipecheck, with a profession window open: what the game says about its categories, for
-- working out why a list has no headings. Left out of the help.
TLN.AddCommand({ "recipecheck" }, nil, nil, function()
  local T = C_TradeSkillUI
  local info = Viewing()
  if not info then
    TLN.Print("Open one of your own profession windows first, then type this again.")
    return
  end
  local all = TLN.Safe(T.GetAllRecipeIDs) or {}
  local learned, withCat, cats = 0, 0, {}
  for _, id in ipairs(all) do
    local r = T.GetRecipeInfo and TLN.Safe(T.GetRecipeInfo, id)
    if type(r) == "table" and r.learned then
      learned = learned + 1
      if r.categoryID ~= nil then
        withCat = withCat + 1
        if not cats[r.categoryID] then cats[#cats + 1] = r.categoryID cats[r.categoryID] = true end
      end
    end
  end
  TLN.Print(info.professionName .. ": " .. #all .. " recipes, " .. learned .. " learned, " .. withCat
    .. " with a category, " .. #cats .. " different categories.")
  local res = T.GetCategories and { pcall(T.GetCategories) } or { false, "missing" }
  TLN.Print("GetCategories: " .. (res[1] and (type(res[2]) .. ", " .. (select("#", unpack(res)) - 1) .. " value(s)") or tostring(res[2])))
  for i = 1, math.min(4, #cats) do
    local cid = cats[i]
    local raw = TLN.Safe(T.GetCategoryInfo, cid)
    local got = CategoryInfo(T, cid)
    TLN.Print("  category " .. tostring(cid) .. ": returns " .. type(raw) .. ", name " .. tostring(got and got.name)
      .. ", parent " .. tostring(got and got.parentCategoryID) .. ", skill bar " .. tostring(got and got.hasProgressBar)
      .. ", shown as " .. tostring(CategoryName(T, cid)))
  end
  local mine = Store.Get(RECIPES, TLN.MyKey() .. ":" .. ProfKey(info.professionName))
  local stored = mine and mine.cats or ""
  TLN.Print("Shared list: " .. (mine and (#PROF.Ids(mine) .. " recipes, headings: " .. (stored ~= "" and stored:sub(1, 150) or "none")) or "none yet"))
  TLN.Print(PROF.Scan() and "It's changed, so it's been shared again." or "Nothing new to share.")
end)

TLN.AddCommand({ "craft", "recipe" }, "craft <recipe>", "find guildies who can make something", function(rest)
  if #rest < 2 then TLN.Print("Usage: /tln craft <part of a recipe name>") return end
  local found = PROF.Search(rest)
  if #found == 0 then
    TLN.Print("Nobody in the guild has shared a recipe matching \"" .. TLN.Clean(rest, 40) .. "\". Members share recipes by opening their profession window.")
    return
  end
  for i = 1, math.min(10, #found) do
    local f = found[i]
    TLN.Print(TLN.TECH .. f.name .. "|r (" .. f.prof .. "): " .. table.concat(f.crafters, ", "))
  end
  if #found > 10 then TLN.Print("...and " .. (#found - 10) .. " more. Search in the Professions tab to see them all.") end
end)
