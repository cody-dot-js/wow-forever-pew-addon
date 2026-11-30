-- Pew: the pure core.
--
-- Each function here gives the same result for the same arguments. No function
-- reads the game API, a frame, or saved state, so tests/core_test.lua can call
-- them without the game. Pew.lua holds all effects.
--
-- A mode is "right" (right-click fires), "shift" (Shift + right-click fires),
-- or "off".

local _, ns = ...

local Core = {}
ns.Core = Core

Core.SHOOT = 5019 -- the spell ID of Shoot
Core.WEAPON, Core.WAND = 2, 19 -- the item class and subclass of a wand

Core.HELP = "Commands: /pew on, /pew shift, /pew off"

local DRAG = 5 -- a press that moves the cursor this many pixels is a camera turn, not a click

-- For each mode that fires: the modifier condition and the key to bind.
local KEYS = {
  right = { "nomod", "BUTTON2" },
  shift = { "mod:shift", "SHIFT-BUTTON2" },
}

local COMMANDS = { on = "right", right = "right", shift = "shift", off = "off" }

local STATUS = {
  right = "Right-click an enemy to fire your wand.",
  shift = "Shift + right-click an enemy to fire your wand.",
  off = "Off. Right-click does what it did before.",
}

--- The mode for a saved value. A value that is not a mode gives "right".
function Core.Mode(saved)
  return STATUS[saved] and saved or "right"
end

--- The mode that a slash command asks for, or nil if the text names none.
function Core.Command(text)
  return COMMANDS[text:match("^%s*(.-)%s*$"):lower()]
end

--- The state driver options for a mode. The state is the key to bind to the
--- shoot button, or "off". The key is bound only while the cursor is on a
--- living enemy and a wand is equipped, so each other right-click stays with
--- the game. `wands` is the client's name of the wand item type.
function Core.Driver(mode, wands)
  local key = KEYS[mode]
  if not key then return "off" end
  return ("[%s,@mouseover,harm,nodead,worn:%s] %s; off"):format(key[1], wands, key[2])
end

--- True if the cursor moved far enough from the place of the press, (x0, y0),
--- for the press to be a camera turn.
function Core.Dragged(x0, y0, x, y)
  local dx, dy = x - x0, y - y0
  return dx * dx + dy * dy >= DRAG * DRAG
end

--- The macro of the shoot button. `shoot` is the client's name of Shoot.
--- Line 1 stops a click with no living enemy below the cursor, so it cannot
--- fire at the old target. That is the case after the cursor left the enemy,
--- and during a camera turn, when the game has no unit below the cursor. `!` and `nochanneling` each keep a second
--- click from stopping the wand: the client decides which one applies.
function Core.Macro(shoot)
  return "/stopmacro [@mouseover,noharm][@mouseover,dead]\n"
    .. "/target [@mouseover]\n"
    .. "/cast [nochanneling:" .. shoot .. "] !" .. shoot
end

--- The chat line that describes a mode. `queued` is true while a change
--- waits for the end of combat.
function Core.Status(mode, queued, hasWand)
  local text = STATUS[mode]
  if queued then
    return text .. " The change starts when combat ends."
  elseif mode ~= "off" and not hasWand then
    return text .. " You have no wand equipped, so right-click is normal for now."
  end
  return text
end
