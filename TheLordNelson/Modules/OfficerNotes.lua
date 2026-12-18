-- The Lord Nelson – guild addon
-- Officer notes: officers' private notes on a member, shown on the member's roster page.
--
-- One record per member (id = their name key), on the OFFICER channel: only sent to and accepted from
-- officers, and a client that isn't an officer neither keeps nor asks for them.

local ADDON, ns = ...
local TLN = ns.TLN
local Store = ns.Store

local ON = TLN.RegisterModule("OfficerNotes", {})
local COL = "onotes"

ON.MAX = 1000

local function Sanitize(r)
  local k = TLN.Key(r.member)
  if not k or k ~= r.id then return nil end
  return {
    -- A cleared note keeps no text, so what was cleared isn't kept or sent on.
    id = r.id, member = TLN.Pretty(TLN.Clean(r.member, 48)), text = r.deleted and "" or TLN.CleanBlock(r.text, ON.MAX),
    updated = r.updated, updatedBy = r.updatedBy, createdBy = r.createdBy, deleted = r.deleted,
  }
end

Store.Register(COL, { code = "on", channel = "OFFICER", write = "officer", sanitize = Sanitize })

-- The note on a member, or nil. Only officers have any.
function ON.Get(name)
  if not TLN.IAmOfficer() then return nil end
  local r = Store.Get(COL, TLN.Key(name) or "")
  if r and r.text ~= "" then return r end
end

-- Officers: sets the note on a member. Empty text clears it. Returns the record, or nil and a message.
function ON.Set(name, text)
  if not TLN.IAmOfficer() then return nil, "Only officers can write officer notes." end
  local k = TLN.Key(name)
  if not k then return nil, "Pick a member first." end
  text = TLN.CleanBlock(text, ON.MAX)
  local existing = Store.Get(COL, k)
  if text == "" then
    if not existing or existing.deleted then return nil end
    -- Removed, with the text left out, so what it said isn't kept or sent on.
    return Store.Put(COL, k, { member = existing.member, text = "", deleted = true })
  end
  if existing and existing.text == text then return existing end
  return Store.Put(COL, k, { member = TLN.Pretty(name), text = text })
end
