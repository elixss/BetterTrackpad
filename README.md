<p align="center"><img src="docs/icon.png" width="128" alt=""></p>

<h1 align="center">Better Trackpad <sup>BETA</sup></h1>

<p align="center">Turn your Mac's trackpad into an advanced hub for shortcuts and actions, and customize every bit of it.</p>

<p align="center">English · <a href="README.de.md">Deutsch</a></p>

![Popups for a field, the presets, volume, skipping and the timer](docs/popups.png)

Launch apps, run shortcuts, arrange windows, control media or trigger your own commands, all with one finger. You decide what goes where: a grid of up to 80 cells, up to three actions on each field depending on how hard you press, and a preset for every task.

> [!NOTE]
> Better Trackpad is in **beta**. Expect rough edges, and please [report problems](https://github.com/elixss/BetterTrackpad/issues). The MCP interface for agents is in **alpha** and may still change a lot.

## How it works

Your trackpad gets a grid with fields. Hold <kbd>⌘</kbd> and touch a field to run an action, or slide on it to change volume or brightness or to skip through media. Empty cells stay normal trackpad.

To see everything first, press and hold an empty spot. The popup shows the actions that match how hard you press; slide to one and lift. Fields with a dashed outline, such as volume, start when you hold on them for half a second; you can change how long, down to none, or turn the popup off, in Settings.

If you'd rather not hold a key, switch to **Rest Finger**: Rest a finger on a field until it clicks, then lift or slide.

A field can have up to three actions: one for resting your finger, one for the first click and one for the second, firmer click of your trackpad. Select the field to add them. Press harder or lighter until the popup shows the one you want, then lift. This needs a Force Touch trackpad.

Volume, brightness, media and the timer have one stage each. Drag them to a click stage below the grid to start them by pressing: press, ease off and slide. They end when you lift your finger.

For actions that can't wait, turn on **Run instantly** for the field. It then runs the moment you touch or press it. **Settings → New Fields** decides how fields you add start out, and **Settings → Gestures** lets you turn off click stages you don't use.

If your hands start gestures by accident while they rest on the trackpad, open Settings and set **Resting** to **Does Nothing**. Gestures then start with the first click. You can also set how heavy a finger has to be.

In games or drawing apps you may not want any gestures. Add such apps under **Settings → App → Apps Without Gestures**, and nothing happens while they are in front.

Instead of lifting, you can keep holding: The action then runs after 3 seconds. Change the time or turn it off for each field.

![Settings with the two modes and the click stages](docs/settings.png)

**Experimental:** Settings can also measure pressure in grams, with your own thresholds for each field. This may start gestures when you don't want them to, so use it at your own risk.

### Presets

A preset decides which field is where. The **Built-In** tab groups the twelve presets by columns × rows. **Small** is 4 × 3, **Medium** is 6 × 4 and **Large** is 10 × 6. In **Other**, each preset shows its own dimensions.

Your first edit to a built-in preset creates a copy in **My Presets** and switches to it. The original stays available. Your draft survives a restart. Choose **Save** to update the copy and its file or **Revert** to return to the last saved layout.

| Preset | What it's for |
| --- | --- |
| Edges | Volume on the right, brightness on the left, media at the bottom, actions at the top and a timer in the center |
| Corners | One action in each corner |
| Media | Playback, volume and mute |
| Windows | Arrange windows and switch spaces |
| Browser | Tabs, reload and find |
| Writing | Undo, copy, paste and text formatting |
| Meetings | Microphone at the top left, speaker mute at the bottom right, volume, Quick Note, full screen and Keep Awake |
| Focus Time | Timer at the bottom left, brightness and volume on the sides, light/dark mode, Keep Awake and playback |
| Research | Tile two windows, switch tabs, find text, copy and paste plain text into a Quick Note |
| Screenshots | Save or copy a selection, capture the whole screen, open the capture tools and paste a screenshot into a note |
| Quick Access | Spotlight, Downloads, Quick Note and all four Spotlight sections on macOS 26 and later |
| Action Bar | Four fields with three actions each along the top edge, leaving 80% of the trackpad free |

The **Action Bar** groups playback, find and undo/redo, clipboard actions and screenshots from left to right. On the third field, for example, rest your finger to copy, click once to paste or press through the second click to paste plain text. With click stages off, each field runs its first action.

Switch presets in the main window, from the menu bar icon or with a gesture: Each preset has a field with the action **Switch Preset**. Touch it, slide to a preset and lift. If you lift without sliding, the list stays open and you can click one. The action can also go straight to the next preset or to a specific one.

You can also give a preset a keyboard shortcut that works in any app: Open the menu on the preset and choose **Keyboard Shortcut…**.

![The Edges preset and the list of presets](docs/editor.png)

### Make it your own

Drag across empty cells to create a field, drag a field to move it, or drag its corner to resize it. Hold it over another field to swap the two. Actions on click stages swap the same way: hold one in its field and drag it to another stage. The grid can have up to 10 × 8 cells.

There are around 60 actions to choose from, such as opening apps and websites, arranging windows, taking screenshots, controlling media and formatting text. An action can also be any keyboard shortcut, Siri Shortcut or Terminal command.

![A field with three actions, one for each click stage](docs/grid.png)

### Share presets

Open the menu on a preset and choose **Export…** to save it as a `.trackpadpreset` file. To add one, choose **Import…** or double-click the file. If a preset contains terminal commands, the app shows them and asks first.

### Let an agent set it up (alpha)

Agents such as Claude Code and Codex can personalize the app for you, for example: “Make me a preset for video editing.” There are two ways:

- **MCP:** Turn on **Settings → Agents**, copy the setup for your agent and paste it into Terminal. The agent can then read and change presets and gesture settings. This is off by default.
- **Files:** Your own presets are in `~/Library/Application Support/Better Trackpad/Presets` as JSON. Edit one, and the app applies it right away. `README.txt` in the folder explains the format, and `Errors.txt` says what's wrong if a file can't be used.

New terminal commands from an agent only take effect after you allow them, and you can undo an agent's changes in Settings.

## Install

You need a Mac with Apple silicon and macOS 14 or later. The Liquid Glass look needs macOS 26 or later.

1. Download `BetterTrackpad.dmg` from the [latest release](https://github.com/elixss/BetterTrackpad/releases/latest).
2. Open it and drag Better Trackpad to Applications.
3. Open the app. A short introduction shows you the gestures. Actions that press keys or move windows need one permission, Accessibility; everything else works without it. Since macOS 27.3 you add the app yourself: Privacy & Security → System & App Protection Override → + → Better Trackpad → Override System Protections. The tutorial is optional but recommended.

The main window also has an interactive tutorial for building presets. It uses a practice preset, so yours stay as they are. To start either one again, click **Tutorial** in the main window, or right-click the icon in the menu bar and choose **Tutorial**.

## Good to know

- **Private frameworks:** The app reads touches and sets the brightness through private Apple frameworks. A macOS update can break this, and it rules out the Mac App Store.
- **Privacy:** What you type isn't recorded. With **Hold Key**, the app reads the trackpad only while you hold the key, during a gesture, or while one of its windows shows your fingers. Finger positions are never stored, and the app sends no data about you. Once a day it asks GitHub for the latest version, which you can turn off in Settings. An agent you connect can read your presets and settings.
- **Languages:** English, German, French, Spanish, Italian and Simplified Chinese. The app follows your system unless you choose a language in Settings.

## Build it yourself

You need Xcode 27.

```sh
git clone https://github.com/elixss/BetterTrackpad.git
cd BetterTrackpad
scripts/build_app.sh
```

This creates `dist/Better Trackpad.app`. You can also open `BetterTrackpad.xcodeproj` and press ⌘R to run the app or ⌘U to run the tests.

macOS ties the Accessibility permission to the app's signature. To keep it from one build to the next, sign with your own certificate by creating `Config/Local.xcconfig`, which git ignores:

```
CODE_SIGN_STYLE = Manual
CODE_SIGN_IDENTITY = Apple Development
DEVELOPMENT_TEAM = YOUR_TEAM_ID
```

Where to find things (comments in the code are in German):

- `Sources/GestureCore` recognizes the gestures. It has no access to the system, so tests cover it.
- `Sources/BetterTrackpad` is the app. All texts are in `Localizable.xcstrings`; write new ones in English in the code, and Xcode adds them there when it builds.
- `Sources/BetterTrackpad/UI/Glass.swift` holds the glass building blocks. Glass is only for popups, cards and controls, never on top of other glass, and at most 50% transparent.
- `Support/AppIcon.icon` is the app icon. Edit it with Icon Composer.

## Publish a release

Describe the version in a `## 1.2.0` section of [CHANGELOG.md](CHANGELOG.md) and push it to `main`. Then open **Actions → Release → Run workflow** on GitHub, enter the version and choose how far to go:

- **build only** runs the tests and builds the app. It needs no certificate.
- **build and notarize** also signs the app and has Apple notarize it. You can download the result from the run.
- **publish** also tags the version and creates the release.

GitHub asks you to approve the run before it uses the certificate.

### Set up signing once

The repository has to be public, because GitHub's free plan can't put secrets behind an approval in private ones. You also need a paid Apple Developer account and the [GitHub CLI](https://cli.github.com), signed in as the owner of the repository. Then run this and follow the steps:

```sh
scripts/setup_signing.sh
```

It restricts the repository's settings, creates the key for a **Developer ID Application** certificate and stores it with an App Store Connect API key as secrets of the `release` environment. Only the signing job on `main` can read them; tests and build never see them. The certificate's key is deleted from your Mac afterwards.

### Updates

Installed copies find new versions with [Sparkle](https://sparkle-project.org). Every release carries an `appcast.xml` that describes it, and only builds from `scripts/release.sh` know where to look. Each update is signed with a second key: the public half is `SUPublicEDKey` in `Support/Info.plist`, the private half is in the login keychain (account `better-trackpad`) and in the secret `SPARKLE_PRIVATE_KEY`. Keep a backup, and never replace this key and the certificate in the same release, or installed copies will refuse the update.

### Without GitHub Actions

`scripts/release.sh 1.2.0 --dry-run` tests, builds and packages on your Mac. Without `--dry-run`, it also notarizes and publishes. That takes a **Developer ID Application** certificate in your keychain (Xcode → Settings → Accounts → Manage Certificates) and access to the notary service (`xcrun notarytool store-credentials BetterTrackpad`). The script uses `/Applications/Xcode.app`; set `DEVELOPER_DIR` to use another Xcode.

## License

Copyright © 2026 elixss, N0WH3RE

Better Trackpad is free software under the [GNU General Public License v3.0](LICENSE), without any warranty. You may use, change and share it. If you pass it on, changed or not, you have to include the source code under the same license.

It includes [Sparkle](https://sparkle-project.org) under the [MIT license](Vendor/Sparkle-LICENSE.txt) and [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) under the [BSD 3-Clause license](Vendor/mediaremote-adapter/LICENSE).
