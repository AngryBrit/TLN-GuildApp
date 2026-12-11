-- The Lord Nelson – guild addon
-- Profiles: each member's main/alt link, role, spec, availability, professions.
-- Members edit their own; officers can tidy up anyone's.

local ADDON, ns = ...
local TLN = ns.TLN
local Store = ns.Store

local PR = TLN.RegisterModule("Profiles", {})
local COL = "profiles"

PR.ROLES = { "", "tank", "healer", "dps" }
PR.ROLE_LABEL = { [""] = "Not set", tank = "Tank", healer = "Healer", dps = "DPS" }

-- Attunements a character has, as a sorted comma list of attunement ids. nil means not checked yet.
function PR.CleanAtt(v)
  if type(v) ~= "string" then return nil end
  local ids, seen = {}, {}
  for id in v:gmatch("[^,]+") do
    id = TLN.Clean(id, 48)
    if id:match("^[%w%-_:]+$") and not seen[id] and #ids < 30 then
      seen[id] = true
      ids[#ids + 1] = id
    end
  end
  table.sort(ids)
  return table.concat(ids, ",")
end

local function Sanitize(r)
  local owner = TLN.Key(r.owner)
  if not owner or owner ~= r.id then return nil end
  local profs = {}
  if type(r.profs) == "table" then
    for _, p in ipairs(r.profs) do
      if type(p) == "table" and #profs < 6 then
        local n = TLN.Clean(p.n, 40)
        if n ~= "" then profs[#profs + 1] = { n = n, s = tonumber(p.s) or 0, m = tonumber(p.m) or 0 } end
      end
    end
  end
  return {
    id = r.id, owner = owner, name = TLN.Pretty(TLN.Clean(r.name, 48)),
    main = TLN.Pretty(TLN.Clean(r.main, 48)), role = PR.ROLE_LABEL[r.role] and r.role or "",
    spec = TLN.Clean(r.spec, 40), availability = TLN.Clean(r.availability, 80), about = TLN.Clean(r.about, 200),
    class = TLN.Clean(r.class, 30), level = tonumber(r.level) or 0, profs = profs, att = PR.CleanAtt(r.att),
    updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy, deleted = r.deleted,
  }
end

Store.Register(COL, { code = "pr", write = "owner", sanitize = Sanitize })

function PR.Get(name)
  local k = TLN.Key(name)
  return k and Store.Get(COL, k)
end

function PR.Mine()
  return PR.Get(TLN.Me())
end

-- Key of the character's main (itself if it's a main or has no profile).
function PR.MainKey(name)
  local p = PR.Get(name)
  local mk = p and p.main ~= "" and TLN.Key(p.main)
  return mk or TLN.Key(name)
end

function PR.AltsOf(name)
  local k = TLN.Key(name)
  local out = {}
  for _, p in ipairs(Store.List(COL)) do
    if p.main ~= "" and TLN.Key(p.main) == k and p.id ~= k then out[#out + 1] = p.name end
  end
  table.sort(out)
  return out
end

-- Character keys that belong to the same person: their main plus every alt with a profile.
function PR.PersonKeys(name)
  local mainKey = PR.MainKey(name)
  local keys = {}
  if not mainKey then return keys end
  keys[mainKey] = true
  keys[TLN.Key(name)] = true
  for _, alt in ipairs(PR.AltsOf(mainKey)) do keys[TLN.Key(alt)] = true end
  return keys
end

function PR.ProfsText(p)
  if not p or not p.profs or #p.profs == 0 then return "" end
  local t = {}
  for _, x in ipairs(p.profs) do
    t[#t + 1] = (x.s and x.s > 0) and (x.n .. " " .. x.s) or x.n
  end
  return table.concat(t, ", ")
end

---------------------------------------------------------------------------
-- My profile
---------------------------------------------------------------------------

local function ReadProfessions()
  local out = {}
  if not GetProfessions or not GetProfessionInfo then return out end
  local ok, p1, p2, p3, p4, p5 = pcall(GetProfessions)
  if not ok then return out end
  local list = { p1, p2, p3, p4, p5 } -- primary, primary, archaeology, fishing, cooking (any may be nil)
  for i = 1, 5 do
    local idx = list[i]
    if idx then
      local name, _, skill, max = TLN.Safe(GetProfessionInfo, idx)
      if name then out[#out + 1] = { n = name, s = skill or 0, m = max or 0 } end
    end
  end
  return out
end

local function Same(a, b)
  return ns.Codec.Serialize(a) == ns.Codec.Serialize(b)
end

local function CopyOf(p)
  local c = {}
  for k, v in pairs(p or {}) do c[k] = v end
  return c
end

-- Saves my profile with the given fields changed. Returns record or nil, error.
function PR.SaveMine(fields)
  local me = TLN.MyKey()
  if not me then return nil, "Not ready yet." end
  local p = CopyOf(PR.Mine())
  p.owner, p.name = me, TLN.Me()
  for k, v in pairs(fields or {}) do p[k] = v end
  p.main = TLN.Pretty(TLN.Clean(p.main, 48))
  if TLN.Key(p.main) == me then p.main = "" end
  p.role = PR.ROLE_LABEL[p.role] and p.role or ""
  p.spec = TLN.Clean(p.spec, 40)
  p.availability = TLN.Clean(p.availability, 80)
  p.about = TLN.Clean(p.about, 200)
  p.class = p.class or ""
  p.level = p.level or 0
  p.profs = p.profs or {}
  return Store.Put(COL, me, p)
end

-- Records an earlier build filed under my first name alone, before it knew my surname: removes them,
-- so the directory and roster don't show me twice. Only for characters with a surname.
function PR.TidyFirstName()
  local me, short = TLN.MyKey(), TLN.Lower((UnitName("player") or ""):match("^(%S+)") or "")
  if not me or short == "" or short == me or not me:find(" ", 1, true) then return end
  -- Only if the first name can only mean me: not if someone else is called just that, or shares it.
  if TLN.Key(short) ~= me then return end
  for _, col in ipairs({ COL, "recipes" }) do
    for _, r in ipairs(Store.List(col, function(r) return r.owner == short end)) do Store.Delete(col, r.id) end
  end
end

-- Refreshes class, level, professions and attunements from the game; only shares it if something changed.
function PR.RefreshFromGame()
  if not IsInGuild() then return end
  if not TLN.RosterLoaded() then C_Timer.After(10, PR.RefreshFromGame) return end
  PR.TidyFirstName()
  local current = PR.Mine()
  local class = TLN.Safe(UnitClass, "player") or ""
  local level = TLN.Safe(UnitLevel, "player") or 0
  local profs = ReadProfessions()
  local att = TLN.Attunements and TLN.Attunements.MineText() or (current and current.att)
  if current and current.class == class and current.level == level and Same(current.profs or {}, profs)
    and current.att == att then return end
  PR.SaveMine({ class = class, level = level, profs = profs, att = att })
end

local refreshTimer
local function QueueRefresh()
  if refreshTimer then refreshTimer:Cancel() end
  -- Skill-ups fire this a lot while crafting, so wait for things to settle before sharing.
  refreshTimer = C_Timer.NewTimer(60, PR.RefreshFromGame)
end

function PR.OnLogin()
  C_Timer.After(10, PR.RefreshFromGame)
end

TLN.On("SKILL_LINES_CHANGED", QueueRefresh)
TLN.On("PLAYER_LEVEL_UP", QueueRefresh)
