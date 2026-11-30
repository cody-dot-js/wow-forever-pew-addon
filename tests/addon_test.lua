-- Runs the full add-on on a fake game API and checks what a player sees:
-- the target, the wand, the camera, the game's own right-click, and chat.

local H = dofile("tests/helpers.lua")
local Fake = dofile("tests/fake_game.lua")
local eq = H.eq

local PREFIX = "|cff66ccffPew|r: "

local function Unit(harm, dead) return { harm = harm, dead = dead } end

--- Runs one case in a fresh game: installs the fake, loads the add-on, and
--- logs in. `beforeLogin` runs after the add-on files load.
local function Case(name, options, body, beforeLogin)
  Fake.Install(options)
  local ok, message = xpcall(function()
    H.Load(H.TocFiles())
    if beforeLogin then beforeLogin() end
    Fake.Event("PLAYER_LOGIN")
    body()
  end, debug.traceback)
  Fake.Uninstall()
  if not ok then error(name .. ": " .. message, 0) end
end

--- A full right-click on a unit.
local function ClickOn(unit)
  Fake.Hover(unit)
  Fake.RightDown()
  Fake.RightUp()
end

Case("a right-click on an enemy targets it and fires the wand", {}, function()
  local enemy = Unit(true, false)
  Fake.Hover(enemy) -- no wait: the click comes at once
  Fake.RightDown()
  eq(Fake.units.target, enemy, "target")
  eq(Fake.shooting, enemy, "the wand fires at")
  eq(Fake.defaultClicks, 0, "clicks the game handled")
  eq(Fake.mouselook, true, "camera turns while the button is held")
  Fake.RightUp()
  eq(Fake.mouselook, false, "camera after the release")
  eq(Fake.castErrors, 0, "refused casts")
  eq(#Fake.chat, 0, "chat lines at login")
end)

Case("a second right-click keeps the wand firing", {}, function()
  local enemy = Unit(true, false)
  ClickOn(enemy)
  ClickOn(enemy)
  eq(Fake.shooting, enemy, "the wand fires at")
end)

Case("a second right-click keeps the wand firing on a client where the wand is a channel",
  { wandIsChannel = true }, function()
  local enemy = Unit(true, false)
  ClickOn(enemy)
  ClickOn(enemy)
  eq(Fake.shooting, enemy, "the wand fires at")
end)

Case("a right-click on a second enemy moves the wand to it", {}, function()
  local first, second = Unit(true, false), Unit(true, false)
  ClickOn(first)
  ClickOn(second)
  eq(Fake.units.target, second, "target")
  eq(Fake.shooting, second, "the wand fires at")
end)

Case("each other right-click stays with the game", {}, function()
  local enemy = Unit(true, false)
  ClickOn(enemy)
  for what, unit in pairs({ corpse = Unit(true, true), friend = Unit(false, false) }) do
    ClickOn(unit)
    eq(Fake.units.target, enemy, "target after a click on a " .. what)
  end
  Fake.Hover(nil)
  Fake.Wait()
  Fake.RightDown()
  Fake.RightUp()
  eq(Fake.defaultClicks, 3, "clicks the game handled")
  eq(Fake.shooting, enemy, "the wand fires at")
end)

Case("with no wand, a right-click on an enemy stays with the game", { wand = false }, function()
  ClickOn(Unit(true, false))
  eq(Fake.defaultClicks, 1, "clicks the game handled")
  eq(Fake.units.target, nil, "target")
  -- The player equips a wand: no reload is necessary.
  Fake.wand = true
  Fake.Wait()
  local enemy = Unit(true, false)
  ClickOn(enemy)
  eq(Fake.shooting, enemy, "the wand fires at")
end)

Case("a click just after the cursor left an enemy does not fire at the old target", {}, function()
  local old = Unit(true, false)
  Fake.units.target = old
  Fake.Hover(Unit(true, false))
  Fake.Hover(nil) -- the game has not yet released the binding
  Fake.RightDown()
  eq(Fake.units.target, old, "target")
  eq(Fake.shooting, nil, "the wand fires at")
  eq(Fake.mouselook, true, "camera turns while the button is held")
  Fake.RightUp()
  eq(Fake.castErrors, 0, "refused casts")
end)

Case("the camera stops if the game does not send the release", {}, function()
  eq(Fake.Frame(), 0, "OnUpdate scripts at rest")
  Fake.Hover(Unit(true, false))
  Fake.RightDown()
  Fake.Frame()
  eq(Fake.mouselook, true, "camera while the button is held")
  Fake.RightUp(true)
  Fake.Frame()
  eq(Fake.mouselook, false, "camera after the lost release")
  eq(Fake.Frame(), 0, "OnUpdate scripts after the release")
end)

Case("a camera turn that the add-on did not start is left alone", {}, function()
  MouselookStart()
  Fake.Hover(Unit(true, false))
  Fake.Wait()
  Fake.Frame()
  eq(Fake.mouselook, true, "camera")
end)

Case("/pew shift moves the wand to Shift + right-click", {}, function()
  local enemy = Unit(true, false)
  Fake.Slash("/pew shift")
  eq(Fake.chat[1], PREFIX .. "Shift + right-click an enemy to fire your wand.", "chat")
  eq(PewDB.mode, "shift", "saved mode")
  ClickOn(enemy)
  eq(Fake.defaultClicks, 1, "plain clicks the game handled")
  eq(Fake.shooting, nil, "the wand fires at, after a plain click")
  Fake.Shift(true)
  Fake.RightDown()
  eq(Fake.shooting, enemy, "the wand fires at, after Shift + click")
  eq(Fake.mouselook, true, "camera turns while the button is held")
  Fake.RightUp()
  eq(Fake.mouselook, false, "camera after the release")
end)

Case("in the default mode, Shift + right-click stays with the game", {}, function()
  Fake.Hover(Unit(true, false))
  Fake.Shift(true)
  Fake.RightDown()
  Fake.RightUp()
  eq(Fake.defaultClicks, 1, "clicks the game handled")
end)

Case("/pew off gives the right-click back, and /pew on takes it again", {}, function()
  local enemy = Unit(true, false)
  Fake.Slash("/pew off")
  eq(Fake.chat[1], PREFIX .. "Off. Right-click does what it did before.", "chat for off")
  ClickOn(enemy)
  eq(Fake.defaultClicks, 1, "clicks the game handled")
  eq(Fake.shooting, nil, "the wand fires at")
  Fake.Slash("/pew on")
  eq(Fake.chat[2], PREFIX .. "Right-click an enemy to fire your wand.", "chat for on")
  ClickOn(enemy)
  eq(Fake.shooting, enemy, "the wand fires at, after /pew on")
end)

Case("/pew shows the mode and the commands", { wand = false }, function()
  Fake.Slash("/pew")
  eq(Fake.chat[1], PREFIX .. "Right-click an enemy to fire your wand. You have no wand equipped, so right-click is normal for now.", "status")
  eq(Fake.chat[2], PREFIX .. "Commands: /pew on, /pew shift, /pew off", "help")
  eq(PewDB.mode, "right", "saved mode")
end)

Case("a mode change in combat waits for the end of combat", {}, function()
  local enemy = Unit(true, false)
  Fake.Combat(true)
  Fake.Slash("/pew off")
  eq(Fake.chat[1], PREFIX .. "Off. Right-click does what it did before. The change starts when combat ends.", "chat in combat")
  ClickOn(enemy)
  eq(Fake.shooting, enemy, "the wand still fires in this combat")
  Fake.Slash("/pew")
  eq(Fake.chat[2], Fake.chat[1], "status while the change waits")
  Fake.Combat(false)
  ClickOn(enemy)
  eq(Fake.defaultClicks, 1, "clicks the game handled after combat")
  Fake.Slash("/pew")
  eq(Fake.chat[4], PREFIX .. "Off. Right-click does what it did before.", "status after combat")
end)

Case("a login in combat starts the add-on when combat ends", {}, function()
  local enemy = Unit(true, false)
  ClickOn(enemy)
  eq(Fake.defaultClicks, 1, "clicks the game handled in combat")
  Fake.Combat(false)
  ClickOn(enemy)
  eq(Fake.shooting, enemy, "the wand fires at")
end, function() Fake.combat = true end)

Case("the saved mode is used at login", { saved = { mode = "off" } }, function()
  ClickOn(Unit(true, false))
  eq(Fake.defaultClicks, 1, "clicks the game handled")
end)

for what, saved in pairs({ ["a wrong mode"] = { mode = "sideways" }, ["a wrong type"] = "right" }) do
  Case("a saved variable with " .. what .. " gives the default", { saved = saved }, function()
    local enemy = Unit(true, false)
    ClickOn(enemy)
    eq(Fake.shooting, enemy, "the wand fires at")
    eq(PewDB.mode, "right", "saved mode")
  end)
end

Case("a client in another language works", { shoot = "Schießen", wands = "Zauberstäbe" }, function()
  local enemy = Unit(true, false)
  ClickOn(enemy)
  eq(Fake.shooting, enemy, "the wand fires at")
end)

Case("a client that gives no names uses the English names", { noNames = true }, function()
  local enemy = Unit(true, false)
  ClickOn(enemy)
  eq(Fake.shooting, enemy, "the wand fires at")
end)
