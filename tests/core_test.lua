-- The pure functions of Core.lua.

local H = dofile("tests/helpers.lua")
local eq = H.eq
local Core = H.Load({ "Core.lua" }).Core

-- A saved value that is not a mode gives the default.
eq(Core.Mode("right"), "right", "saved right")
eq(Core.Mode("shift"), "shift", "saved shift")
eq(Core.Mode("off"), "off", "saved off")
eq(Core.Mode(nil), "right", "no saved mode")
eq(Core.Mode("on"), "right", "a saved word that is not a mode")
eq(Core.Mode(3), "right", "a saved number")

-- Slash command text.
eq(Core.Command("on"), "right", "/pew on")
eq(Core.Command("right"), "right", "/pew right")
eq(Core.Command("  Shift "), "shift", "spaces and capitals")
eq(Core.Command("OFF"), "off", "/pew OFF")
eq(Core.Command(""), nil, "no argument")
eq(Core.Command("status"), nil, "an unknown word")

-- The state driver: the state is the key to bind, or "off".
eq(Core.Driver("right", "Wands"), "[nomod,@mouseover,harm,nodead,worn:Wands] BUTTON2; off", "driver for right")
eq(Core.Driver("shift", "Wands"), "[mod:shift,@mouseover,harm,nodead,worn:Wands] SHIFT-BUTTON2; off", "driver for shift")
eq(Core.Driver("right", "Zauberstäbe"), "[nomod,@mouseover,harm,nodead,worn:Zauberstäbe] BUTTON2; off", "driver in German")
eq(Core.Driver("off", "Wands"), "off", "driver for off")

-- A press is a camera turn after the cursor moves 5 pixels, in any direction.
eq(Core.Dragged(100, 100, 100, 100), false, "no move")
eq(Core.Dragged(100, 100, 103, 103), false, "a move of 4.2 pixels")
eq(Core.Dragged(100, 100, 105, 100), true, "a move of 5 pixels to the right")
eq(Core.Dragged(100, 100, 100, 95), true, "a move of 5 pixels down")
eq(Core.Dragged(100, 100, 96, 97), true, "a move of 5 pixels on a diagonal")

-- The macro uses the client's spell name, and fits the 255 character limit
-- of a macro, with the longest spell name the limit allows for.
eq(Core.Macro("Shoot"),
  "/stopmacro [@mouseover,noharm][@mouseover,dead]\n/target [@mouseover]\n/cast [nochanneling:Shoot] !Shoot",
  "macro")
assert(#Core.Macro(("x"):rep(80)) <= 255, "macro length")

-- Chat lines.
eq(Core.Status("right", false, true), "Right-click an enemy to fire your wand.", "status right")
eq(Core.Status("shift", false, true), "Shift + right-click an enemy to fire your wand.", "status shift")
eq(Core.Status("off", false, false), "Off. Right-click does what it did before.", "status off, no wand")
eq(Core.Status("right", false, false),
  "Right-click an enemy to fire your wand. You have no wand equipped, so right-click is normal for now.",
  "status with no wand")
eq(Core.Status("off", true, true),
  "Off. Right-click does what it did before. The change starts when combat ends.",
  "status while a change waits for combat to end")
