<h1 align="center">
  <img src="web/img/icon.png" alt="" width="96"><br>
  NotchDeck
</h1>

<p align="center"><b>Your notch, put to work.</b><br>
A free, open source notch app for macOS: a file shelf with AirDrop, clipboard history, Claude Code and Codex,<br>
music, calendar, volume and brightness, one swipe apart in your MacBook’s notch.</p>

<p align="center">
  <a href="https://github.com/navjotdhanawat/notchdeck/actions/workflows/check.yml?query=branch%3Amain"><img src="https://github.com/navjotdhanawat/notchdeck/actions/workflows/check.yml/badge.svg?branch=main" alt="Check"></a>
  <a href="https://github.com/navjotdhanawat/notchdeck/releases/latest"><img src="https://img.shields.io/github/v/release/navjotdhanawat/notchdeck?label=release&color=2E7480" alt="Latest release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/licence-GPL--3.0-2E7480" alt="Licence: GPL 3.0"></a>
  <img src="https://img.shields.io/badge/macOS-26%2B-black?logo=apple" alt="macOS 26 or later">
  <img src="https://img.shields.io/badge/Apple%20silicon-only-black" alt="Apple silicon only">
  <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white" alt="Swift 6">
</p>

<p align="center">
  <img src="docs/showcase/tour.webp" width="820" alt="NotchDeck in use. The notch opens into a deck with the song, the next meetings and kept files, moves to the clipboard, drops a question from Claude Code that is answered with a key, and takes files dragged onto it.">
</p>

<p align="center"><b>Free and open source. No account, no analytics.</b><br>
<a href="https://www.notchdeck.app">Website</a> · <a href="#install">Install</a> · <a href="#use">Use</a> · <a href="#privacy">Privacy</a> · <a href="#develop">Develop</a></p>

## Install

```bash
curl -fsSL https://notchdeck.app/install.sh | bash
```

Or with Homebrew:

```bash
brew tap navjotdhanawat/notchdeck https://github.com/navjotdhanawat/notchdeck
brew install --cask notchdeck
```

Or as a disk image:

<a href="https://github.com/navjotdhanawat/notchdeck/releases/latest/download/NotchDeck.dmg"><img src="https://img.shields.io/badge/Download-NotchDeck.dmg-black?style=for-the-badge&logo=apple" alt="Download NotchDeck.dmg"></a>

NotchDeck is not notarized by Apple, so macOS stops a copy downloaded with a browser at its first start.
Allow it in System Settings > Privacy & Security > Open Anyway. The other two ways skip this step.

It has no Dock icon. Look for it at the notch and in the menu bar.

## What it does

### Agents

<img src="docs/showcase/agents.webp" width="820" alt="A command from Claude Code in the notch, with the buttons Deny, Always Allow and Allow.">

See what Claude Code and Codex are doing. Answer their questions, approve their plans and commands, jump to
their window, and see how much of your plan is left. [How it works](#agents-in-detail)

### Files

<img src="docs/showcase/files.webp" width="820" alt="Files dragged to the notch, which shows the zones Keep, AirDrop and Zip.">

Drop them on the notch and drag them out later. NotchDeck only remembers where a file is, so removing one never
touches the file itself.

### Clipboard

<img src="docs/showcase/clipboard.webp" width="820" alt="The clipboard card with a text, a note, a picture and a link.">

The last 200 things you copied: text, pictures, links and files. ⌃⌥V, type a word, Return.

### Calendar, Media, Volume & Brightness

<img src="docs/showcase/calendar.webp" width="820" alt="The calendar card with a meeting in 12 minutes, its Join button, the next events and the month.">

The next meeting counts down beside the notch. Music and Spotify are there with artwork and controls, and volume
and brightness show in a short row when they change.

**Every card can be turned off**, and then it does nothing at all.

## Use

| Do | To |
| --- | --- |
| Hover, click, or swipe down on the notch | Open the deck |
| Swipe sideways with two fingers, ← → | Change page |
| ⌘1 to ⌘9 | Go to a page |
| Drag files to the notch | Keep, AirDrop or Zip them |
| Click the gear, or ⌘, once the deck has the keyboard | Open Settings at the card in front |
| Esc, or click elsewhere | Close |
| ⌃⌥D | Open or close the deck from any app |
| ⌃⌥V | Open Clipboard with search ready. Return copies the first match |
| ⌃⌥A | Open Agents. The numbers answer the question on the page, the last one in your own words |
| Settings > a card > Change | Use other keys for its shortcut. ⌃⌥D is under Notch |
| Space, Delete, ⌘A, ⌘Z in Files | Preview, remove, select all, undo remove |

**No notch?** On a display without one, NotchDeck draws a small notch at the top edge. Settings can leave it out on
external displays, and turn cards on, off and around.

## Privacy

- Nothing you put in it leaves your Mac. There is no account and no analytics.
- It uses the network for two things: Spotify artwork, from Spotify's servers, and updates, from this repository.
  It asks before it looks for updates by itself.
- Data is in `~/Library/Application Support/NotchDeck/`, readable only by your account. Clipboard history is stored
  there unencrypted. Turn the card off or press Clear to stop or empty it.
- Copies that a password manager marks as secret are skipped, and you can leave out whole apps.

### Permissions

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

## Agents in detail

**Connecting** adds hooks to `~/.claude/settings.json` or `~/.codex/hooks.json`. You see every line
first, and a copy of the file is kept in the app's folder. Settings > Agents takes them out again. In
Codex, open `/hooks` once afterwards and trust them.

**Answering.** Claude Code asks in its own window at the same time, and the first answer counts. Codex
waits up to 45 seconds for the notch, then asks in its window. If NotchDeck is closed, agents work as
if it were not there.

**How much is left.** Claude Code tells only its status line how much of a Pro or Max plan is used, so
connecting takes that place if it is free, and shows nothing there. If you have a status line, it stays
as it is. Settings > Agents can add this to it, and yours keeps working. Codex writes the numbers into its
session file, which is read when a turn starts or ends. With an API key there is nothing to show.

**What is sent where.** The hooks hand each event to the app over a socket file only your account can
open. It is kept in memory and gone when the session ends. The app never reads your login and asks no
server.

**Jumping to the window**

| Where the agent runs | What comes forward |
| --- | --- |
| iTerm2, Terminal, WezTerm, kitty with remote control on | The exact tab |
| Ghostty 1.4 | The exact tab. In 1.3, only if no other terminal is in the same folder |
| tmux | The exact pane, in the terminal that shows the session now |
| VS Code, Cursor | The window with the project |
| Any other app | The app |

## Known limits

- **The macOS volume display still appears.** Hiding it safely is not possible: see
  [DECISIONS](DECISIONS.md), number 35.
- Media shows Music and Spotify only. macOS keeps other players' Now Playing to itself.
- Small brightness steps (⇧⌥) and slow automatic changes do not open the row.
- A password copied from an app that does not mark it, and that is not excluded, is recorded.
- Permissions are asked for again after an update, because the app has no paid Apple certificate.
- Only the built-in display's brightness can be changed.

<details>
<summary><b>Private APIs</b></summary>

| API | For | Without it |
| --- | --- | --- |
| DisplayServices (`Get`, `Set`, `CanChangeBrightness`, change notifications) | Brightness. macOS has no public way | The card shows volume only |
| SkyLight (`SLSSpaceCreate` and five more for spaces) | The deck stays in place in Mission Control and between spaces | It shows twice in Mission Control and slides with the space |

Two things are public calls with undocumented content: the notifications Music and Spotify send
when a song changes, and the marks password managers put on copied secrets.

</details>

<details>
<summary><b>Coming from NotchDeck 0.3 or earlier</b></summary>

This is a new app under the same name. Open Agents and press
Connect: the hooks of the old version are replaced, and you see the change first. Not carried over:
opencode, costs in dollars, and themes. On macOS 14 and 15 you stay on
[0.3.1](https://github.com/navjotdhanawat/notchdeck/releases/tag/v0.3.1).

</details>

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

Want to help? See [CONTRIBUTING](CONTRIBUTING.md). Bugs and ideas go to [Issues](https://github.com/navjotdhanawat/notchdeck/issues).

## Licence

Copyright (C) 2026 Navjot Dhanawat. NotchDeck is free software under the
[GNU General Public License, version 3](LICENSE), without any warranty. You may use, change and
share it. If you share a changed version, share its source under the same licence.

Version 1.0.0 and earlier were released under the MIT licence and stay under it.

The licence gives no right to the NotchDeck name or icon as a brand. Give a changed version that you
share its own name and icon.
