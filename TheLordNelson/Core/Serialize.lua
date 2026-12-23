-- The Lord Nelson – guild addon
-- Serialize: turns Lua tables into text that's safe to send in addon messages, and back.
--
-- Tokens are separated by "~":
--   s<text>  string (escaped)    n<num>  number    t / f  boolean
--   {  …key value pairs…  }     table
-- Pipes, "~", "%", control characters and all non-ASCII bytes are %XX-escaped, so
-- messages never contain chat escape codes and chunks can be split anywhere.

local ADDON, ns = ...

local Codec = {}
ns.Codec = Codec

local MAX_DEPTH = 6
local MAX_TOKENS = 4000

function Codec.Escape(v)
  return (tostring(v == nil and "" or v):gsub("[\1-\31%%~|\128-\255]", function(c)
    return string.format("%%%02X", c:byte())
  end))
end

function Codec.Unescape(s)
  return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

local function Valid(v)
  local t = type(v)
  return t == "string" or t == "number" or t == "boolean" or t == "table"
end

local function Encode(v, out, depth)
  local t = type(v)
  if t == "string" then
    out[#out + 1] = "s" .. Codec.Escape(v)
  elseif t == "number" then
    out[#out + 1] = "n" .. string.format("%.14g", v)
  elseif t == "boolean" then
    out[#out + 1] = v and "t" or "f"
  elseif t == "table" then
    if depth >= MAX_DEPTH then error("table nested too deeply") end
    out[#out + 1] = "{"
    for k, val in pairs(v) do
      local kt = type(k)
      if (kt == "string" or kt == "number") and Valid(val) then
        Encode(k, out, depth + 1)
        Encode(val, out, depth + 1)
      end
    end
    out[#out + 1] = "}"
  end
end

function Codec.Serialize(v)
  local out = {}
  Encode(v, out, 0)
  return table.concat(out, "~")
end

local function Split(s)
  local t, start = {}, 1
  while true do
    local i = s:find("~", start, true)
    if not i then t[#t + 1] = s:sub(start) break end
    t[#t + 1] = s:sub(start, i - 1)
    start = i + 1
    if #t > MAX_TOKENS then return nil end
  end
  return t
end

-- Returns the value, or nil if the text is malformed.
function Codec.Deserialize(s)
  if type(s) ~= "string" or s == "" then return nil end
  local tokens = Split(s)
  if not tokens then return nil end
  local pos = 1

  local Decode
  function Decode(depth)
    local tok = tokens[pos]
    if tok == nil then error("unexpected end") end
    pos = pos + 1
    local kind = tok:sub(1, 1)
    if kind == "s" then
      return Codec.Unescape(tok:sub(2))
    elseif kind == "n" then
      local n = tonumber(tok:sub(2))
      -- Refuse NaN and infinities (as TLN.Num does): NaN fails every comparison, so it would slip
      -- past the time checks in the store and the write rules.
      if not n or n ~= n or n == math.huge or n == -math.huge then error("bad number") end
      return n
    elseif tok == "t" then
      return true
    elseif tok == "f" then
      return false
    elseif tok == "{" then
      if depth >= MAX_DEPTH then error("too deep") end
      local t = {}
      while tokens[pos] ~= "}" do
        if tokens[pos] == nil then error("unterminated table") end
        local k = Decode(depth + 1)
        if type(k) ~= "string" and type(k) ~= "number" then error("bad key") end
        t[k] = Decode(depth + 1)
      end
      pos = pos + 1
      return t
    end
    error("bad token")
  end

  local ok, v = pcall(Decode, 0)
  if not ok or pos <= #tokens then return nil end
  return v
end
