# NotchDeck

Your notch, put to work. Files, clipboard, coding agents, music, meetings, volume and brightness,
one swipe apart. Free and open source, for macOS 26 or later on Apple silicon.

![Home](docs/screens/home-full.png)

- **Files.** Drop them on the notch, drag them out later. AirDrop or zip them on the way.
- **Clipboard.** The last 200 things you copied, searchable. Passwords are skipped.
- **Agents.** See what Claude Code and Codex are doing. Answer their questions, approve their plans
  and commands, and jump to their window.
- **Media, Calendar, Levels.** The song, the next meeting with its Join button, volume and brightness.

No account, no analytics. Nothing you put in it leaves your Mac.

## Install

```bash
curl -fsSL https://notchdeck.app/install.sh | bash
```

Or with Homebrew:

```bash
brew tap navjotdhanawat/notchdeck https://github.com/navjotdhanawat/notchdeck
brew install --cask notchdeck
```

Or download `NotchDeck.dmg` from [Releases](https://github.com/navjotdhanawat/notchdeck/releases/latest).
NotchDeck is not notarized by Apple, so macOS stops a copy downloaded with a browser at its first
start. Allow it in System Settings > Privacy & Security > Open Anyway.

It has no Dock icon. Look for it at the notch and in the menu bar. On a display without a notch it is
a small floating pill. Turn cards on, off and around in Settings.

**Coming from NotchDeck 0.3 or earlier?** This is a new app under the same name. Open Agents and press
Connect: the hooks of the old version are replaced, and you see the change first. Not carried over:
opencode, costs in dollars, and themes. On macOS 14 and 15 you stay on
[0.3.1](https://github.com/navjotdhanawat/notchdeck/releases/tag/v0.3.1).

## Use

| Do | To |
| --- | --- |
| Hover, click, or swipe down on the notch | Open the deck |
| Swipe sideways with two fingers, ← → | Change page |
| ⌘1 to ⌘9 | Go to a page |
| Drag files to the notch | Keep, AirDrop or Zip them |
| Esc, or click elsewhere | Close |
| ⌃⌥D | Open or close the deck from any app |
| ⌃⌥V | Open Clipboard with search ready. Return copies the first match |
| ⌃⌥A | Open Agents. 1, 2 and 3 answer the question on the page |
| Space, Delete, ⌘A, ⌘Z in Files | Preview, remove, select all, undo remove |

## Cards and permissions

A card that needs a permission starts off and asks only when you turn it on. If you refuse, that
card explains how to change it and the rest keeps working.

| Card | Permission | Notes |
| --- | --- | --- |
| Files | None | Holds references. Removing one never touches the file. New zips go to the app's own folder |
| Clipboard | Paste from Other Apps, set to Allow | Last 200 clips. Skips passwords marked as such, and apps you exclude |
| Agents | None. Automation for the terminal, the first time you jump to its tab | Claude Code and Codex, after you connect them |
| Media | Automation, once per player | Music and Spotify, only while they are open |
| Calendar | Calendars, full access | Next events, countdown, Join for Zoom, Meet and Teams, Add Event |
| Volume & Brightness | None | A short row under the notch after a change, and sliders |

Change them later in System Settings > Privacy & Security.

Data is in `~/Library/Application Support/NotchDeck/`, readable only by your account. Clipboard
history is stored there unencrypted. Turn the card off or press Clear to stop or empty it.

## Agents

![A question from an agent](docs/screens/agents-command.png)

**Connecting** adds hooks to `~/.claude/settings.json` or `~/.codex/hooks.json`. You see every line
first, and a copy of the file is kept in the app's folder. Settings > Agents takes them out again. In
Codex, open `/hooks` once afterwards and trust them.

**Answering.** Claude Code asks in its own window at the same time, and the first answer counts. Codex
waits up to 45 seconds for the notch, then asks in its window. If NotchDeck is closed, agents work as
if it were not there.

**What is sent where.** The hooks hand each event to the app over a socket file only your account can
open. It is kept in memory and gone when the session ends.

**Jumping to the window** finds the exact tab in iTerm2, Terminal, WezTerm, and kitty with remote
control on. Other apps come to the front.

## Private APIs

| API | For | Without it |
| --- | --- | --- |
| DisplayServices (`Get`, `Set`, `CanChangeBrightness`, change notifications) | Brightness. macOS has no public way | The card shows volume only |

Two things are public calls with undocumented content: the notifications Music and Spotify send
when a song changes, and the marks password managers put on copied secrets.

## Known limits

- **The macOS volume display still appears.** Hiding it safely is not possible: see
  [DECISIONS](DECISIONS.md), number 35.
- Media shows Music and Spotify only. macOS keeps other players' Now Playing to itself.
- Small brightness steps (⇧⌥) and slow automatic changes do not open the row.
- A password copied from an app that does not mark it, and that is not excluded, is recorded.
- It uses the network for two things: Spotify artwork, from Spotify's servers, and updates, from this
  repository. It asks before it looks for updates by itself.
- Permissions are asked for again after an update, because the app has no paid Apple certificate.
- Only the built-in display's brightness can be changed.

**Not tested yet:** see the list in [PLAN](PLAN.md#not-tested).

## Develop

```bash
scripts/build.sh --install --open # build it yourself, with Xcode 26 or later
scripts/check.sh                  # unit tests, boundaries, self-test of a Release build
scripts/check_extensibility.sh    # builds the example card of ADDING_A_CARD.md in a copy
"build/NotchDeck.app/Contents/MacOS/NotchDeck" --soak 30    # 30 minutes of use, watching memory
```

[ADDING_A_CARD](ADDING_A_CARD.md), [SPEC](SPEC.md), [ARCHITECTURE](ARCHITECTURE.md),
[DESIGN](DESIGN.md), [PLAN](PLAN.md), [DECISIONS](DECISIONS.md), [stories](docs/STORIES.md)

The build signs with your "Apple Development" certificate if there is one, so macOS remembers
permissions between builds.

## Licence

Copyright (C) 2026 Navjot Dhanawat. NotchDeck is free software under the
[GNU General Public License, version 3](LICENSE), without any warranty. You may use, change and
share it. If you share a changed version, share its source under the same licence.

Version 1.0.0 and earlier were released under the MIT licence and stay under it.

The licence gives no right to the NotchDeck name or icon as a brand. Give a changed version that you
share its own name and icon.

Want to help? See [CONTRIBUTING](CONTRIBUTING.md).
