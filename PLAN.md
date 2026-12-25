# Plan

One feature at a time: build, test, run, screenshot, fix, update docs, commit.
Status: `todo`, `doing`, `done`. Stories are in [docs/STORIES.md](docs/STORIES.md).

## Version 1

| # | Milestone | Finished when | Status |
| --- | --- | --- | --- |
| 0 | Look prototype | Clickable, fake data. **Owner approves the look.** | done |
| 1 | Foundation | Packages build. Registry, storage and permissions tested. Hello card registered. | done |
| 2 | Notch shell | Opens by hover, click, drag and shortcut. Prototype deleted. Multiple displays, full screen, wake. | done |
| 3 | Files | Drop zones, drop, drag out, Quick Look, AirDrop, zip. Originals proven untouched. | done |
| 4 | Clipboard | Four kinds, search, pin, clear, shortcut, exclusions, 200 limit. | done |
| 5 | Media | Music controlled for real. Spotify as far as possible without it installed. | done, real player to be tried |
| 6 | Levels | Live info and sliders. Reason for keeping the system display recorded. | done |
| 7 | Calendar | Events, countdown, Join links. | done, real calendars to be tried |
| 8 | Release | In /Applications, 30-minute soak, extensibility test, docs. | done |

The owner approved the look on 2026-12-21.
After each milestone: `improve-architecture`, then `improve-loop`, then the next one.
Each feature: build, test, run, screenshot, fix, docs, one commit.

## Not tested

Checked with simulated input or made-up data only. Each needs a person, a device or an app that
was not available.

- Real hover, trackpad swipes, and drags from and to Finder.
- The bouncier motion of DECISIONS 78 under a real pointer: how buttons and drop zones give, and real clicks
  beside the deck. The film covers opening, pages and closing on the built-in display only.
- The deck in its own space (DECISIONS 83) with a real file drag, on a second display, and on macOS 26. Mission
  Control, Show Desktop, a full-screen app, hovering and the keyboard were tried on macOS 27, built-in display.
- The gear in the page pill and Command-Comma under a real pointer and keyboard.
- Permission prompts for Clipboard, Automation and Calendars, and what the cards do with the
  real thing behind them: Music, your calendars, your clipboard.
- Spotify, which is not installed here.
- The AirDrop window with a nearby device.
- A second display, a display without a notch, full-screen apps, sleep and wake.
- Hearing the app with VoiceOver. Labels and actions are set, but nobody listened to them.
- Open at login.
- Agents in a real terminal window, and showing the exact tab in iTerm2, Terminal, WezTerm, kitty and Ghostty 1.3.
- Cursor, which is not installed here. VS Code, which it is made from, was tried.
- What is left of a Codex subscription. The session files here have no numbers in them.

What was tried, and how: [docs/VALIDATION.md](docs/VALIDATION.md).

## Going public

This app replaces the first NotchDeck, which only handled coding agents. No code is shared.

| # | Milestone | Finished when | Status |
| --- | --- | --- | --- |
| 9 | Agents | Sessions, questions and plans of Claude Code and Codex. Hook changes shown before they are made. | done, real terminals to be tried |
| 10 | One product | Same name, bundle id and download as the first NotchDeck, so its users can move over. Updates. | done |
| 11 | Repository | Pull request that replaces the old code in the public repository | open |
| 12 | Website | New site from scratch, no tracking | done, not live yet |
| 13 | Release | Owner merges and publishes | todo |

## Later

| Card | Note |
| --- | --- |
| Pomodoro | |
| Battery and Bluetooth | Bluetooth permission on first use |
| Image tools | Always writes a new copy |

## Risks

| Risk | Answer |
| --- | --- |
| Now Playing is locked down | Talk to Music and Spotify directly, behind a protocol |
| Brightness needs a private API | Behind a protocol. If missing, the slider is hidden |
| macOS may alert on clipboard reads | Check access first, start turned off |
| Only one display here | Test geometry in units. Real multi-display stays on the untested list |
| Agents change their hook formats | Everything unknown is ignored, and the agent asks in its own window as always |
| Spotify is not installed | Unit test against a fake. Real control stays on the untested list |
