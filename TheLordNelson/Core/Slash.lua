-- The Lord Nelson – guild addon
-- Slash: /tln router. Modules add their own sub-commands with TLN.AddCommand.

local ADDON, ns = ...
local TLN = ns.TLN

local commands, order = {}, {}

-- usage: shown in /tln help, e.g. "add [name]"; text: what it does
function TLN.AddCommand(names, usage, text, fn)
  for _, n in ipairs(names) do commands[n] = fn end
  if usage then order[#order + 1] = { usage = usage, text = text } end -- no usage: left out of the help
end

local function Help()
  TLN.Print("commands")
  print("  " .. TLN.TECH .. "/tln|r - open or close the guild window")
  for _, c in ipairs(order) do
    print("  " .. TLN.TECH .. "/tln " .. c.usage .. "|r - " .. c.text)
  end
end

TLN.AddCommand({ "sync" }, "sync", "fetch the latest updates from online guild members", function()
  ns.Sync.Request(true)
end)

TLN.AddCommand({ "officerrank" }, "officerrank <n>", "highest rank number that counts as officer (0 = Guild Master)", function(rest)
  local n = tonumber(rest)
  if n and n >= 0 and n <= 9 then
    TLN_DB.settings.officerRank = math.floor(n)
    TLN.Print("Guild ranks 0 to " .. TLN_DB.settings.officerRank .. " now count as officers.")
    TLN.Changed()
  else
    TLN.Print("Officer rank is " .. TLN_DB.settings.officerRank .. ". Usage: /tln officerrank <0-9>")
  end
end)

SLASH_THELORDNELSON1 = "/tln"
SlashCmdList.THELORDNELSON = function(input)
  if not TLN.Active() then TLN.Print(TLN.InactiveMessage()) return end
  local cmd, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
  cmd = strlower(cmd or "")
  if cmd == "" then
    ns.UI.Toggle()
  elseif commands[cmd] then
    commands[cmd](rest or "")
  else
    Help()
  end
end

-- Addon compartment (the addons button by the minimap)
function TheLordNelson_OnCompartmentClick()
  if not TLN.Active() then TLN.Print(TLN.InactiveMessage()) return end
  ns.UI.Toggle()
end

function TheLordNelson_OnCompartmentEnter(_, button)
  GameTooltip:SetOwner(button or UIParent, "ANCHOR_LEFT")
  GameTooltip:AddLine("The Lord Nelson", 50/255, 160/255, 177/255)
  if TLN.Active() then
    TLN.AddWaitingLines(GameTooltip)
    GameTooltip:AddLine("Click to open the guild window.", 0.7, 0.7, 0.7)
  else
    GameTooltip:AddLine("Only for members of " .. TLN.GUILD .. ".", 1, 1, 1)
  end
  GameTooltip:Show()
end

function TheLordNelson_OnCompartmentLeave()
  GameTooltip:Hide()
end
