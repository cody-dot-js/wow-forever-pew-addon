-- Pew: the edges. Core.lua holds the logic.
--
-- The game does all the work in combat. A state driver binds the right mouse
-- button to a secure button only while the cursor is on a living enemy and a
-- wand is equipped. The button runs one macro on the release: target, then
-- Shoot. This file runs Lua only at login, on a slash command, and while that
-- button is held.

local _, ns = ...
local Core = ns.Core

-- Set at login: the client's name of the wand item type, and the macro text.
local wands, macro

local button = CreateFrame("Button", "PewButton", UIParent, "SecureActionButtonTemplate")
button:RegisterForClicks("AnyDown", "AnyUp")
-- Fire on the release. Only then is it known if the press was a click or the
-- start of a camera turn. False, not nil: nil lets a game setting decide.
button:SetAttribute("useOnKeyDown", false)
button:SetAttribute("type", "macro")

local controller = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
controller:SetAttribute("_onstate-pew", [[
  self:ClearBindings()
  if newstate ~= "off" then
    self:SetBindingClick(true, newstate, "PewButton", "RightButton")
  end
]])

local watch = CreateFrame("Frame")

-- The binding takes the right-click from the game, so the camera turn of a
-- held right button is done here. It starts when the cursor moves away from
-- the place of the press. During a camera turn the game has no unit below the
-- cursor, so the macro on the release does nothing: a camera turn that starts
-- on an enemy does not fire the wand. A press with no move is a click.
--
-- The OnUpdate script exists only while the button is held. It also stops the
-- camera turn if the game does not send the release, which can occur when the
-- binding goes away during the hold.
local pressX, pressY -- the cursor at the press, or nil after the camera turn started

local function StopLook()
  watch:SetScript("OnUpdate", nil)
  MouselookStop()
end

local function WatchHold()
  if not IsMouseButtonDown("RightButton") then
    StopLook()
  elseif pressX and Core.Dragged(pressX, pressY, GetCursorPosition()) then
    pressX = nil
    MouselookStart()
  end
end

button:SetScript("PostClick", function(_, _, down)
  if down then
    pressX, pressY = GetCursorPosition()
    watch:SetScript("OnUpdate", WatchHold)
  else
    StopLook()
  end
end)

--- Gives the macro and the saved mode to the game. The game blocks this in
--- combat, so it then waits for the end of combat. While it waits, the event is
--- registered: that is the record of a queued change.
local function Apply()
  if InCombatLockdown() then
    watch:RegisterEvent("PLAYER_REGEN_ENABLED")
    return
  end
  watch:UnregisterEvent("PLAYER_REGEN_ENABLED")
  button:SetAttribute("macrotext", macro)
  RegisterStateDriver(controller, "pew", Core.Driver(PewDB.mode, wands))
end

local function Say(text)
  print("|cff66ccffPew|r: " .. text)
end

watch:RegisterEvent("PLAYER_LOGIN")
watch:SetScript("OnEvent", function(self, event)
  if event == "PLAYER_LOGIN" then
    self:UnregisterEvent(event)
    PewDB = type(PewDB) == "table" and PewDB or {}
    PewDB.mode = Core.Mode(PewDB.mode)
    wands = C_Item.GetItemSubClassInfo(Core.WEAPON, Core.WAND) or "Wands"
    macro = Core.Macro(C_Spell.GetSpellName(Core.SHOOT) or "Shoot")
    -- The game checks state drivers each 0.2 seconds. This makes it check as
    -- soon as the cursor moves onto a unit, so a fast click does not miss.
    SecureStateDriverManager:RegisterEvent("UPDATE_MOUSEOVER_UNIT")
  end
  Apply()
end)

SLASH_PEW1 = "/pew"
SlashCmdList.PEW = function(text)
  local mode = Core.Command(text)
  if mode then
    PewDB.mode = mode
    Apply()
  end
  Say(Core.Status(PewDB.mode, watch:IsEventRegistered("PLAYER_REGEN_ENABLED"), IsEquippedItemType(wands)))
  if not mode then Say(Core.HELP) end
end
