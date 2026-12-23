-- Serializer and message chunking.

local ns = LoadAddon()
local C = ns.Codec

local v = {
  a = "pipes | tildes ~ percent % newline\nend", b = 12, c = true, d = false, neg = -3.5,
  n = { 1, 2, { deep = "Éowyn" } }, [5] = "five",
}
local s = C.Serialize(v)
check(not s:find("|", 1, true), "no raw pipes on the wire")
check(not s:find("[\128-\255]"), "no raw non-ASCII bytes on the wire")
check(not s:find("\n", 1, true), "no raw newlines on the wire")

local back = C.Deserialize(s)
check(back.a == v.a, "string with special characters survives")
check(back.b == 12 and back.neg == -3.5, "numbers survive")
check(back.c == true and back.d == false, "booleans survive")
check(back.n[3].deep == "Éowyn", "nested tables and UTF-8 survive")
check(back[5] == "five", "numeric keys survive")

check(C.Deserialize(C.Serialize("")) == "", "empty string")
check(C.Deserialize("{~sa") == nil, "unterminated table is rejected")
check(C.Deserialize("x") == nil, "unknown token is rejected")
check(C.Deserialize("nabc") == nil, "bad number is rejected")
check(C.Deserialize("n1e999") == nil and C.Deserialize("n-1e999") == nil, "infinities are rejected")
check(C.Deserialize("nnan") == nil and C.Deserialize("ninf") == nil, "NaN and inf written out are rejected")
check(C.Deserialize("s1~s2") == nil, "trailing junk is rejected")
check(C.Deserialize(string.rep("{~", 20) .. string.rep("}~", 19) .. "}") == nil, "very deep nesting is rejected")
check(C.Deserialize("") == nil and C.Deserialize(nil) == nil, "empty input is rejected")

local payload = string.rep("abcdefghij", 300)
local chunks = ns.Sync.Chunks(payload)
check(#chunks == 14, "3000 bytes split into 14 chunks (" .. #chunks .. ")")
for _, m in ipairs(chunks) do check(#m <= 255, "each chunk fits an addon message (" .. #m .. ")") end
