-- A small fake of the WoW API, enough to run the add-on outside the game.
-- It is the edge of the test. A test sets what the game would report (the unit
-- below the cursor, the wand, Shift, combat) and presses the right mouse
-- button. The fake then does what the game does: it evaluates the state
-- driver, runs the secure snippet, finds the binding, and runs the macro. It
-- records what a player would see: the target, the unit the wand fires at,
-- the camera, the clicks the game kept, and the chat lines.
--
-- Strict globals are on while the add-on runs: a read or a write of a global
-- that the fake does not define is an error. A frame method, a macro command,
-- or a macro condition that the fake does not know is an error too. This
-- catches a leaked local and a wrong API name on each path the tests run.

local Fake = {}
Fake.realPrint = print

-- Macro conditions ------------------------------------------------------

--- The unit with a unit name. During a camera turn the cursor is hidden, and
--- the game has no unit below it.
local function Unit(name)
  if name == "mouseover" and Fake.mouselook then return nil end
  return Fake.units[name]
end

local function Check(cond, unit)
  local u = Unit(unit)
  if cond == "nomod" then return not Fake.shift end
  if cond == "mod:shift" then return Fake.shift end
  if cond == "harm" then return u ~= nil and u.harm end
  if cond == "noharm" then return not (u ~= nil and u.harm) end
  if cond == "dead" then return u ~= nil and u.dead end
  if cond == "nodead" then return not (u ~= nil and u.dead) end
  if cond == "worn:" .. Fake.wands then return Fake.wand end
  if cond == "nochanneling:" .. Fake.shoot then
    return not (Fake.wandIsChannel and Fake.shooting ~= nil)
  end
  error("unknown macro condition: " .. cond)
end

--- Evaluates macro options: `[a,b][c] value; [d] value; value`. Returns the
--- value and the unit of the first clause that passes, or nil.
local function Evaluate(text)
  for clause in (text .. ";"):gmatch("%s*(.-)%s*;") do
    local groups, value = {}, clause
    while true do
      local group, rest = value:match("^%[(.-)%]%s*(.*)$")
      if not group then break end
      groups[#groups + 1], value = group, rest
    end
    if #groups == 0 then return value, "target" end
    for _, group in ipairs(groups) do
      local unit = group:match("@(%a+)") or "target"
      local pass = true
      for cond in group:gmatch("[^,]+") do
        if cond:sub(1, 1) ~= "@" and not Check(cond, unit) then pass = false end
      end
      if pass then return value, unit end
    end
  end
  return nil
end

local function Cast(name)
  local sticky = name:sub(1, 1) == "!"
  if sticky then name = name:sub(2) end
  if name ~= Fake.shoot then error("cast of an unknown spell: " .. name) end
  local target = Fake.units.target
  if not (Fake.wand and target and target.harm and not target.dead) then
    Fake.castErrors = Fake.castErrors + 1
  elseif Fake.shooting == target and not sticky then
    Fake.shooting = nil -- a second cast of an auto-repeat spell stops it
  else
    Fake.shooting = target
  end
end

local function RunMacro(text)
  for line in text:gmatch("[^\n]+") do
    local command, rest = line:match("^/(%a+)%s*(.*)$")
    local value, unit = Evaluate(rest)
    if command == "stopmacro" then
      if value then return end
    elseif command == "target" then
      if value then Fake.units.target = Unit(unit) end
    elseif command == "cast" then
      if value then Cast(value) end
    else
      error("unknown macro line: " .. line)
    end
  end
end

-- Frames ----------------------------------------------------------------

local methods = {}
function methods:SetScript(what, fn) self.scripts[what] = fn end
function methods:GetScript(what) return self.scripts[what] end
function methods:RegisterEvent(event) self.events[event] = true end
function methods:UnregisterEvent(event) self.events[event] = nil end
function methods:IsEventRegistered(event) return self.events[event] == true end
function methods:RegisterForClicks(...) self.clicks = { ... } end
function methods:GetAttribute(key) return self.attributes[key] end
function methods:SetAttribute(key, value)
  if self.protected and Fake.combat then error("SetAttribute on a protected frame in combat", 2) end
  self.attributes[key] = value
end
-- The methods of `self` in a secure snippet.
function methods:ClearBindings()
  assert(Fake.secure, "ClearBindings outside a secure snippet")
  Fake.bindings = {}
end
function methods:SetBindingClick(_, key, buttonName, mouseButton)
  assert(Fake.secure, "SetBindingClick outside a secure snippet")
  Fake.bindings[key] = { button = buttonName, mouseButton = mouseButton }
end

local function NewFrame(kind, name, template)
  local frame = { kind = kind, protected = template ~= nil, scripts = {}, events = {}, attributes = {}, clicks = {} }
  if name then Fake.named[name] = frame end
  Fake.frames[#Fake.frames + 1] = frame
  return setmetatable(frame, { __index = function(_, key)
    return methods[key] or error("unknown frame method: " .. tostring(key), 2)
  end })
end

--- Evaluates each state driver, as the game does each 0.2 seconds and on
--- some events. A changed state runs the `_onstate` snippet of the frame.
local function Tick()
  for _, driver in ipairs(Fake.drivers) do
    local value = Evaluate(driver.options)
    local key = "state-" .. driver.state
    if value ~= driver.frame.attributes[key] then
      driver.frame.attributes[key] = value
      local body = driver.frame.attributes["_onstate-" .. driver.state]
      Fake.secure = true
      assert(loadstring("local self, stateid, newstate = ...\n" .. body))(driver.frame, driver.state, value)
      Fake.secure = false
    end
  end
end

-- Install ---------------------------------------------------------------

--- Installs the fake API as globals. Options: `wand` (false for no wand),
--- `saved` (the saved variable), `shoot` and `wands` (localized names),
--- `noNames` (the client gives no names), `wandIsChannel` (the client counts
--- a firing wand as a channel of Shoot).
function Fake.Install(options)
  Fake.frames, Fake.named, Fake.drivers, Fake.bindings, Fake.chat = {}, {}, {}, {}, {}
  Fake.units = {}             -- mouseover and target: { harm, dead } or nil
  Fake.shoot = options.shoot or "Shoot"
  Fake.wands = options.wands or "Wands"
  Fake.wand = options.wand ~= false
  Fake.wandIsChannel = options.wandIsChannel or false
  Fake.shift, Fake.combat, Fake.secure = false, false, false
  Fake.rightDown, Fake.held = false, nil
  Fake.cursorX, Fake.cursorY = 500, 300 -- the cursor, in screen pixels
  Fake.shooting = nil         -- the unit the wand fires at
  Fake.mouselook = false      -- the camera turns with the mouse
  Fake.defaultClicks = 0      -- right-clicks that the game handled itself
  Fake.castErrors = 0         -- casts that the game refused

  local manager = NewFrame("Frame", "SecureStateDriverManager")
  local globals = {
    UIParent = NewFrame("Frame", "UIParent"),
    SecureStateDriverManager = manager,
    CreateFrame = NewFrame,
    RegisterStateDriver = function(frame, state, options_)
      if Fake.combat then error("RegisterStateDriver in combat", 2) end
      for i, driver in ipairs(Fake.drivers) do
        if driver.frame == frame and driver.state == state then table.remove(Fake.drivers, i) end
      end
      Fake.drivers[#Fake.drivers + 1] = { frame = frame, state = state, options = options_ }
      Tick()
    end,
    InCombatLockdown = function() return Fake.combat end,
    IsEquippedItemType = function(name) return name == Fake.wands and Fake.wand end,
    IsMouseButtonDown = function(name)
      assert(name == "RightButton")
      return Fake.rightDown
    end,
    GetCursorPosition = function() return Fake.cursorX, Fake.cursorY end,
    MouselookStart = function() Fake.mouselook = true end,
    MouselookStop = function() Fake.mouselook = false end,
    C_Spell = { GetSpellName = function(id)
      assert(id == 5019, "not the spell ID of Shoot")
      return not options.noNames and Fake.shoot or nil
    end },
    C_Item = { GetItemSubClassInfo = function(class, subclass)
      assert(class == 2 and subclass == 19, "not the item type of a wand")
      return not options.noNames and Fake.wands or nil
    end },
    SlashCmdList = {},
    print = function(text) Fake.chat[#Fake.chat + 1] = text end,
    PewDB = options.saved,
  }
  for key, value in pairs(globals) do
    rawset(_G, key, value)
  end

  -- Globals the add-on can read as nil, and globals it can create.
  local optional = { PewDB = true }
  local writable = { PewDB = true, SLASH_PEW1 = true }
  setmetatable(_G, {
    __index = function(_, key)
      if optional[key] then return nil end
      error("read of an undefined global: " .. tostring(key), 2)
    end,
    __newindex = function(t, key, value)
      if not writable[key] then
        error("write of an unexpected global: " .. tostring(key), 2)
      end
      rawset(t, key, value)
    end,
  })
end

--- Removes the strict mode and the add-on globals, for the next test.
function Fake.Uninstall()
  setmetatable(_G, nil)
  for _, key in ipairs({ "PewDB", "SLASH_PEW1" }) do
    rawset(_G, key, nil)
  end
  print = Fake.realPrint
end

-- What the player and the game do -----------------------------------------

--- Sends a game event to each frame that registered it.
function Fake.Event(event)
  for _, frame in ipairs(Fake.frames) do
    if frame.events[event] and frame.scripts.OnEvent then frame.scripts.OnEvent(frame, event) end
  end
end

--- Runs one frame: each OnUpdate script. Returns how many scripts ran.
function Fake.Frame()
  local count = 0
  for _, frame in ipairs(Fake.frames) do
    if frame.scripts.OnUpdate then
      count = count + 1
      frame.scripts.OnUpdate(frame, 0.016)
    end
  end
  return count
end

--- Moves the cursor onto a unit, or off all units with nil. The game sends
--- UPDATE_MOUSEOVER_UNIT only for a unit. The drivers see a cursor that left
--- a unit only after `Fake.Wait`.
function Fake.Hover(unit)
  Fake.units.mouseover = unit
  if unit and Fake.named.SecureStateDriverManager.events.UPDATE_MOUSEOVER_UNIT then Tick() end
end

--- Lets 0.2 seconds pass: the game evaluates each state driver.
Fake.Wait = Tick

--- Presses or releases Shift. The game evaluates the drivers at once.
function Fake.Shift(down)
  Fake.shift = down
  Tick()
end

--- Starts or ends combat.
function Fake.Combat(inCombat)
  Fake.combat = inCombat
  Fake.Event(inCombat and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
end

local function Registered(button, click)
  for _, name in ipairs(button.clicks) do
    if name == click then return true end
  end
  return false
end

local function Click(button, mouseButton, down)
  if not Registered(button, down and "AnyDown" or "AnyUp") then return end
  -- With no value, a game setting decides if the press or the release acts.
  local onPress = button.attributes.useOnKeyDown
  assert(onPress ~= nil, "useOnKeyDown is not set")
  if button.attributes.type == "macro" and down == onPress then
    RunMacro(button.attributes.macrotext)
  end
  if button.scripts.PostClick then button.scripts.PostClick(button, mouseButton, down) end
end

--- Presses the right mouse button. A binding gets the click. With no binding
--- the game does its own right-click (camera, loot, NPC, melee).
function Fake.RightDown()
  Fake.rightDown = true
  local binding = Fake.shift and Fake.bindings["SHIFT-BUTTON2"] or Fake.bindings.BUTTON2
  Fake.held = binding
  if binding then
    Click(Fake.named[binding.button], binding.mouseButton, true)
  else
    Fake.defaultClicks = Fake.defaultClicks + 1
  end
end

--- Releases the right mouse button. With `lost`, the game does not send the
--- release to the binding that got the press.
function Fake.RightUp(lost)
  Fake.rightDown = false
  local binding = Fake.held
  Fake.held = nil
  if binding and not lost then Click(Fake.named[binding.button], binding.mouseButton, false) end
end

--- Moves the mouse by (dx, dy) pixels, then runs one frame. During a camera
--- turn the camera turns and the cursor stays in its place.
function Fake.Move(dx, dy)
  if not Fake.mouselook then
    Fake.cursorX, Fake.cursorY = Fake.cursorX + dx, Fake.cursorY + dy
  end
  Fake.Frame()
end

--- Types a slash command, such as "/pew off".
function Fake.Slash(line)
  local command, text = line:match("^(/%a+)%s*(.*)$")
  assert(command == SLASH_PEW1, "unknown slash command: " .. line)
  SlashCmdList.PEW(text)
end

return Fake
