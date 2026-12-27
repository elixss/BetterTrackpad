# Changelog

`scripts/release.sh` publishes the section of a version as its release notes.

## 1.3.0

### New

- **Press to slide:** Volume, brightness, media and the timer can now start with a click. Press the field, ease off and keep sliding. It ends when you lift your finger.
- **One delay for everything:** Choose how long you hold a click stage before it counts, or turn the delay off. It works the same everywhere on the trackpad and also applies when you change stages.
- **Run instantly:** Fields can run the moment you touch or press them, like a key.
- **Turn off click stages:** Don't need resting, the first or the second click? Switch them off in Settings.
- **Defaults for new fields:** Choose the click stage, timing and pressure that new fields start with. They now start with the first click.
- **The permission is optional:** Volume, brightness, media, the timer, apps, Siri Shortcuts and Quick Note work without it. The app marks actions that need it and shows what it does with the permission and what it never does. All data stays on your Mac.

### Improved

- **Hold Key** only reads the trackpad while you hold the key, during a gesture, or while one of the app's windows shows your fingers.
- **Quick Note** always opens a new note instead of the last one.
- **Hold to Start** can be much shorter, down to none. New installations use 0.5 instead of 2 seconds.
- **Agents (alpha)** can set the new delay, click stages and field defaults, and see which actions need the permission.

### Fixed

- **Allow…** did nothing in macOS 27.3, because macOS no longer asks by itself. The button now opens the right page in System Settings.
- Pressing straight through to the second click was sometimes missed.
- With the key held, the click that starts a gesture no longer reaches the app below.

## 1.2.1

### Fixed

- On macOS 26, dragging a slider in Settings no longer moves the whole window. You can still move windows by their background.

## 1.2.0

**Better Trackpad turns your trackpad into a hub for shortcuts and actions.** Divide it into fields, and each one does what you want: slide along the edge to change the volume, rest a finger in a corner to take a screenshot, press harder to run a second action. Everything between the fields stays a normal trackpad.

![The editor: a trackpad divided into fields, with presets next to it](https://raw.githubusercontent.com/elixss/BetterTrackpad/main/docs/editor.png)

- **Make it yours:** Start with one of twelve presets or build your own by dragging fields across a grid.
- **Do anything:** Volume, brightness, media, timers, apps, windows, screenshots, keyboard shortcuts and Siri Shortcuts.
- **Up to three actions on one field:** One for resting your finger, one for the first and one for the second click.
- **Private and free:** No account, no tracking, and the source code is open.

This is the first public release and still a beta. Something not working? [Open an issue](https://github.com/elixss/BetterTrackpad/issues).

### Install

You need a Mac with Apple silicon and macOS 14 or later.

1. Download **BetterTrackpad.dmg** below and open it.
2. Drag Better Trackpad to Applications and open it there.
3. Follow the short introduction. It asks for Accessibility access, the only permission the app needs.

From then on, the app tells you about new versions and installs them for you. The ZIP contains the same app without the installer window, and `appcast.xml` is only for the updater.

### Features

- **A grid instead of fixed edges:** Place fields anywhere on the trackpad. Each one runs an action or controls volume, brightness, media or the timer. While you choose an action, the popup shows where your finger is.
- Choose from twelve **presets** or save your own. Meetings, Focus Time, Research, Screenshots, Quick Access and Action Bar join Edges, Corners, Media, Windows, Browser and Writing. Your settings from earlier versions are kept as a preset.
- The **Built-In** tab groups presets by grid size. Editing one creates a copy in **My Presets**. Existing edits to built-in presets move there automatically.
- **Switch Preset:** A new action shows all presets. Slide to one and lift, or just tap and pick it with the mouse. It can also go straight to the next or a specific preset, and each preset can have its own keyboard shortcut.
- **Separate Settings window:** The main window is now all about your fields and presets.
- **Duplicate:** Copy a field with all its actions (⌘D) or a whole preset.
- **Swap by dragging:** Drag an action to another click stage, below the grid or, after holding it, right inside a field. Hold a field over another one to swap the two.
- **Share presets:** Export a preset as a file and import presets from others. The app asks first if one contains terminal commands.
- **Agents (alpha):** Let Claude Code, Codex and other agents personalize the app through MCP, or by editing your preset files. MCP is off by default, and you can undo what an agent changed.
- **Spotlight sections:** Open Spotlight right at apps, files, actions or the clipboard. Needs macOS 26.
- **Siri Shortcuts:** Pick them from a list.
- **Introduction and tutorial:** The first launch walks you through permission, launch at login, presets and the two modes, then shows every gesture. Watching is enough, and you can skip it.
- **Interactive editor tutorial:** Build a practice preset step by step, right in the main window. The mouse movement is shown right in the grid, **Do It for Me** does a step for you, and your own presets stay untouched.
- **Apps without gestures:** Choose apps where nothing happens while they are in front, such as games.
- **Updates:** The app looks for a new version once a day and installs it with a click, or on its own if you prefer. Turn it off in Settings.
- **Six languages:** English, German, French, Spanish, Italian and Simplified Chinese.
- **Liquid Glass:** A new look on macOS 26 and later, with adjustable transparency and a new app icon.
- **Rest duration:** Choose how long a finger has to rest before a gesture starts.
- **Several actions on one field:** One for resting your finger, one for the first click and one for the second, firmer click. Leave out any of them, for example to react only to the second click. The field shows all of them, and the popup follows as you press harder. Needs a Force Touch trackpad.
- **No more accidental gestures:** Choose whether resting a finger starts gestures, only does so with enough weight, or does nothing until the first click.
- **Experimental:** Measure pressure in grams, with your own thresholds for each field. Use at your own risk.
- **Hold to run:** Keep holding a field and its action runs without lifting, after 3 seconds or as long as you choose for that field.
- **Reach everything from the popup:** Slide to volume, brightness, media, the timer or a field without an action for the current press and hold there to start it, after 2 seconds or as long as you choose in Settings.
- **All actions at a glance:** Press and hold an empty spot to see the actions of the current preset, then slide to one and lift.
- **Dock icon:** The app now appears in the Dock. You can turn that off in Settings.

### Fixed

- Popups and finger positions now run at up to 120 Hz on ProMotion displays.
- Holding the mouse button in the editor no longer opens the popup with all actions.
- Clicks during a gesture no longer reach the app below, even without Accessibility access.
- Allowing Accessibility access no longer gets stuck on an outdated entry after an update.
- A palm resting on the trackpad while you type is no longer mistaken for a new finger again and again.
- Clicks, scrolling and pointer movement are now ignored until the chosen action has started, not just until you lift your finger.
- Pressing a field hard right away now runs the action for the second click, not the one for the first.
- The open Settings window used a lot of energy while a finger was on the trackpad.
