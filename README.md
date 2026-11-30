# Pew

A World of Warcraft add-on for the **WoW Forever** client. Right-click an enemy to target it and fire your wand.

## What it does

- **Right-click an enemy.** You target it and your wand starts to fire, on the release of the click. A second right-click does not stop the wand.
- **A camera turn does not fire.** Hold the right button on an enemy and move the mouse: the camera turns, your target stays, and the wand does not fire.
- **Each other right-click is the game's.** The camera turn, loot, NPCs, and corpses work as usual.
- **Only with a wand.** With no wand equipped, the add-on does nothing. Equip one and it works at once, also in combat.
- **Shift mode.** `/pew shift` moves the wand to Shift + right-click, for when a plain right-click on an enemy must do what the game does.
- **Commands.** `/pew` shows the mode. `/pew on`, `/pew shift`, and `/pew off` set it. A change in combat starts when combat ends.
- **No macro slot.** The add-on does not create, change, or delete your macros.

## Install

The add-on folder must have the name `Pew`.

### With the script (macOS, Linux)

```sh
curl -fsSL https://raw.githubusercontent.com/cody-dot-js/wow-forever-pew-addon/main/install.sh | sh
```

If the game is not in `/Applications/World of Warcraft`, clone the repository and give the path:

```sh
./install.sh "/path/to/World of Warcraft"
```

Run the script again to update.

### With git

macOS:

```sh
git clone https://github.com/cody-dot-js/wow-forever-pew-addon.git \
  "/Applications/World of Warcraft/_forever_/Interface/AddOns/Pew"
```

Windows (PowerShell):

```powershell
git clone https://github.com/cody-dot-js/wow-forever-pew-addon.git `
  "C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\Pew"
```

To update, run `git pull` in that folder.

### By hand

1. On GitHub, select **Code**, then **Download ZIP**.
2. Extract the ZIP.
3. Rename the folder from `wow-forever-pew-addon-main` to `Pew`.
4. Move it into `World of Warcraft/_forever_/Interface/AddOns/`.

### Then

1. Start the game again. A `/reload` does not find a new add-on.
2. In the add-on list, enable **Pew**.
3. Disable or remove other right-click wand add-ons, such as MeffortWand. Two add-ons cannot own the same click.

Coding agents: see [AGENTS.md](AGENTS.md).

## Limits

- **A press that moves less than 5 pixels is a click.** A camera turn that small fires the wand.
- **A fast click after the cursor leaves an enemy.** The game can take 0.2 seconds to give the click back. In that time a right-click turns the camera but does not loot or talk. It does not fire at your old target. Click again.
- **Wands only.** Bows, guns, and thrown weapons are not included.

## How it works

Add-on code cannot cast a spell or change a binding in combat. The game does both, from two things the add-on gives it one time, out of combat:

1. **A state driver.** `[nomod,@mouseover,harm,nodead,worn:Wands] BUTTON2; off`. While the cursor is on a living enemy and a wand is equipped, a secure snippet binds the right mouse button to a hidden button. In each other case it removes the binding, and the game has its right-click back.
2. **A macro on that button.** It runs on the release of the button. It targets the unit below the cursor and casts Shoot. The text is an attribute of the button, not a macro in your macro list.

The binding took the click from the game, so the add-on turns the camera itself: it starts the camera turn when the cursor moves 5 pixels from the place of the press. During a camera turn the game has no unit below the cursor, so the macro on the release does nothing. That is how a click and a camera turn get different results with no add-on code in the secure path.

| File | Purpose |
| --- | --- |
| `Pew.toc` | The add-on manifest. |
| `Core.lua` | The pure core: the driver options, the macro, the modes, the chat text. It does not touch the game API. |
| `Pew.lua` | The edges: the two secure frames, the camera, login, the slash command. |
| `tools/package.sh` | Builds and validates the release zip. |
| `tests/` | The tests. Not part of the release zip. |

The cost at run time is almost zero. The add-on registers one event at login and then none. It has no `OnUpdate` script, except while you hold the right button on an enemy. It runs no Lua in combat, so it cannot cause an "action blocked" error there.

## Validation

- **Saved variables.** A saved mode with a wrong shape is replaced with the default.
- **Client language.** The names of Shoot and of the wand item type come from the client, by ID. If the client gives no name, the English name is the fallback.
- **Combat.** The game blocks changes to secure frames in combat. A change then waits for the end of combat.

## Tests

```sh
luajit tests/run.lua
```

This needs [LuaJIT](https://luajit.org/) or Lua 5.1. There are two test files:

| File | What it proves |
| --- | --- |
| `tests/core_test.lua` | The pure functions give correct results, with edge cases. |
| `tests/addon_test.lua` | The full add-on runs on a fake game API (`tests/fake_game.lua`). It checks what a player sees: the target, the wand, the camera, the clicks the game keeps, and the chat lines. |

The fake game API evaluates the state driver, runs the secure snippet, finds the binding, and runs the macro, as the game does. It uses strict globals: a read or a write of an undefined global is an error. An unknown frame method, macro command, or macro condition is an error too.

The fake has no unit below the cursor during a camera turn, as the game has. The tests cannot prove that the real game does the same. A check in the game is still necessary after a change to the macro, the driver, or the camera.

CI runs the tests and builds the release zip for each push.

## Release

```sh
tools/package.sh
```

This writes `dist/Pew-<version>.zip` from the last commit. The zip has one folder, `Pew`, with only the files the game needs: no tests and no tools. The script fails if the zip has an unexpected file, or if a file from `Pew.toc` is missing.

To publish a release, set `## Version:` in `Pew.toc`, commit, and push a tag `v<version>`. The release workflow runs the tests, builds the zip, and attaches it to a GitHub release.

## Design rules

- **Pure core, effects at the edges.** Logic is in `Core.lua` as functions of their arguments. `Pew.lua` calls them.
- **Do less in Lua.** The game evaluates the conditions and runs the macro. The add-on gives it the text.
- **Derive, do not sync.** The add-on keeps no copy of the wand, the target, or the combat state. The game's conditions read them. A queued change is the registered event, not a flag.
- **Keep the hot path lean.** No events after login. No `OnUpdate` at rest.
- **Validate at the boundary.** Saved data and client names are checked one time, at login.
- **Write less code.** No libraries, no options panel, no macro management, one slash command.
- **Prove it works.** Tests check what a player sees, and each test can fail.

## Legal

The code has the MIT license. The idea comes from MeffortWand by Mefforts; the code is new. World of Warcraft is the property of Blizzard Entertainment. This add-on is not affiliated with Blizzard Entertainment.
