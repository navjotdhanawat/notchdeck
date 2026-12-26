# Validation before 1.0.0

Every part of the way from the source to a running, updated app is tried once for real. The release
goes out only when every line in A to F is `pass`. Lines in G need a person or a device.
Result: `todo`, `pass`, `fail`, with what was seen.

Rules for every test: made-up data and temporary folders, no change to the real settings of Claude
Code or Codex, nothing published, no key other than a throwaway one.

| # | Check | Passes when | Result |
| --- | --- | --- | --- |
| **A** | **Source** | | |
| A1 | Unit tests on this Mac (Xcode 27) | All pass | pass, 132 tests |
| A2 | Unit tests and public build on GitHub (Xcode 26) | The check is green | pass, after a fix: Xcode 26 needs main-actor isolation written out |
| A3 | Self-test of the signed release build | No FAIL, exit 0 | pass, 88 checks |
| A4 | Extensibility | A new card works without touching the shell | pass |
| **B** | **Long use** | | |
| B1 | 30 minutes of constant use | No crash, lowest memory grows by less than 5 MB in the second half | not finished for 1.0.0: released after 28 of 30 minutes without a crash, at 161.9 MB. An earlier build passed: 657 rounds, 174.5 to 178.0 MB in the second half, the app’s own data 24.2 to 24.8 MB. A little of it does grow: SwiftUI keeps small observers for every page shown, about 20 kB per opening |
| B2 | Idle for a minute, installed app | Under 1% CPU | pass, 0.16% and 24 MB |
| **C** | **Installed app** | | |
| C1 | Starts from Applications with saved data | Runs, clips and settings are still there | pass |
| C2 | A second copy | Quits by itself | pass |
| **D** | **Agents, against the installed app** | | |
| D1 | Claude Code: session, permission, end | The real app receives every event and an answer reaches Claude Code | pass with `--agents`: the release build in a test folder, a real Claude Code, and a simulated click on Allow. The command ran |
| D2 | Claude Code with the app closed | Works as if NotchDeck were not there | pass, also for Codex |
| D3 | Codex | Hooks are accepted, events arrive | pass, after a fix: Codex 0.147 skips async hooks, so only the end of a session arrived. Tried with the real Codex in its terminal interface and a stand-in model: all events arrive, a permission is answered by a click on Allow in the deck. Without the app Codex asks by itself |
| D4 | Connect and disconnect on copies of real settings | Other hooks stay byte for byte, old NotchDeck hooks go | pass, on copies of real files |
| D5 | Claude Code with a background task | Not called done until the task has ended | pass with a real Claude Code: working, still running, working, done |
| D6 | A message arrives while the app is busy | It is not lost | pass: 40 of 40, where 0 and 1 of 40 arrived before the fix |
| **E** | **Getting it** | | |
| E1 | `release.sh` with a throwaway key | DMG, feed and cask agree in version, size, checksum | pass, in a copy |
| E2 | `install.sh` from a local server | Installs over an older copy, app is valid | pass: replaced 0.3.1, quit the running copy, and stopped on a pretended macOS 15.6 |
| E3 | Update of the published 0.3.1 through Sparkle | 0.3.1 becomes 1.0.0 and runs | pass, a copy of 0.3.1 with the throwaway key in place of the real one became 1.0.0 and passes the self-test |
| E4 | A changed download | Sparkle refuses it | pass, “improperly signed” |
| E5 | The feed on macOS 14 and 15 | Offers 0.3.1, not 1.0.0 | pass, tried with a feed that needs a newer macOS than this one |
| **F** | **Website** | | |
| F1 | Phone, tablet, desktop | Nothing cut off, no sideways scrolling | pass, 320 to 1440 points wide |
| F2 | Keyboard, contrast, Reduce Motion | All links reachable, text at least 4.5:1, no movement | pass, lowest contrast 4.99:1; Reduce Motion read in the code, not switched on |
| F3 | Links, redirects and headers | Each leads where it says, the page works under its own security policy | pass, on a local server with the headers and redirects of vercel.json |
| F4 | Claims | Each sentence is true for the app | pass |

## 1.1

| Check | Result |
| --- | --- |
| Unit tests | pass, 146 tests |
| Self-test of the release build | pass, 92 checks, on an idle Mac. Two runs while somebody used the Mac failed on 2 and 3 other checks, one because another app took the keyboard. Leave the Mac alone while it runs |
| Limits from a real Claude Code | pass: both windows arrive, and nothing else from the status line's input |
| A typed answer to a real Claude Code | pass: Claude repeated it word for word |
| Jump in Ghostty 1.4.0 | pass: five terminals in two windows, with tabs and a split, all in one folder. The device decides |
| Jump in tmux 3.8a, shown in Ghostty | pass: each pane of two sessions, with one and two clients. Says so when nobody shows the session |
| Jump in VS Code 1.151.1 | pass, after a fix: two folders and a workspace, 12 of 12. Before it, a project opened through a link was not found |
| Jumps in Cursor, WezTerm, kitty, and Ghostty 1.3 | todo, not installed here |
| Limits from Codex with a subscription | todo |
| Update from 1.0.0 to 1.1.0 | pass with a renamed copy and the real feed. On the owner's Mac the offer went unseen, see DECISIONS 72 |
| The offer of the daily check over another app's window | fail in 1.1.0, one run: behind it. pass with the fix, one run. Over a full screen both were visible |

## 1.2

| Check | Result |
| --- | --- |
| Unit tests | pass, 147 tests |
| Self-test of the release build | pass, 93 checks. Other runs failed on 1 or 2 keyboard steps when another app came forward. Once that was Godot, started every few seconds by something else, with nobody at the Mac |
| The deck on a real external display, 1920 by 1080 | pass: drawn at the top edge, filmed opening, changing its page and closing |
| Smoothness, filmed on both displays | pass: frames at most 33 ms apart on the built-in and 27 ms on the external display. Before, up to 53 ms on the external one |
| The switch for external displays, on a real one | pass, tried by the owner on 2026-12-23 |
| With the switch off: unplugging, the lid closed, a restart | handed to the owner with the switch, not confirmed one by one |

The owner's installed 1.1.0 became 1.2.0 through its own updater on 2026-12-24: identical to the release,
running, settings unchanged. From 1.1.1 it has not been tried.

## 1.3

| Check | Result |
| --- | --- |
| Unit tests | pass, 153 tests |
| Self-test of the release build | pass, every check, on the first run |
| The bounce, filmed on the built-in display | pass: 11% past on opening, 14% on pages, 5 to 6% on closing. Nothing cut off, no gap at the top, frames at most 33 ms apart |
| Reduce Motion, filmed | pass, only fades |
| Clicks beside the open deck | pass: macOS names the window below from 11 pt beside it. Not clicked by a person |
| How it feels | approved by the owner on 2026-12-24 |
| The bounce on an external display | todo, none was connected |
| Settings can check for updates | pass in the self-test, which clicks the button. The button with the real updater behind it: todo |

## 1.4

| Check | Result |
| --- | --- |
| Unit tests | pass, 153 tests |
| Self-test of the release build | pass, every check, on the first run |
| The gear opens Settings at the card in front, also with one card on | pass in the self-test, which clicks it. Pictures of every page looked at |
| Command-Comma, and Settings back at the top from Home | pass in the self-test |
| The update from 1.2.0 to 1.3.0 through the app's own updater | pass on the owner's Mac on 2026-12-24 |
| The update from 1.3.0 to 1.4.0 | todo, after publishing |
| The gear with a real pointer, on an external display, with VoiceOver | todo |

## 1.4.1

| Check | Result |
| --- | --- |
| Unit tests | pass, 156 tests |
| Self-test of the release build | pass, 102 checks. The first run failed on one keyboard step, around when somebody last used the Mac. The four after it passed |
| The deck shows once in Mission Control, and stays in place with Show Desktop and on the way to a full-screen app | pass on macOS 27, built-in display, in screen recordings |
| A window in a space of its own gets hovering and the keyboard | pass, with a test window |
| Hooks of an app that was moved are found, and Reconnect is offered | pass in the unit tests and the self-test |
| The update from 1.4.0 to 1.4.1 | todo, after publishing |
| A real file drag, a second display, macOS 26 | todo |

## Addons, the light and the Pilot mock

| Check | Result |
| --- | --- |
| Unit tests | pass, 172 tests |
| Self-test of the release build | pass, 111 checks. The light used 0.07% CPU |
| `--pilot`: install, cancel, install again, every light, one request, uninstall | pass, 22 checks, with pictures |
| `scripts/check_extensibility.sh` | pass |
| ⌃⌥P on a real keyboard, the light on a second display, over a full-screen app and in Mission Control | todo |

## The pet, a prototype

| Check | Result |
| --- | --- |
| `--pet` on the release build: out and back over a dark and a light backdrop, woken again on its way in | pass, 9 checks, with pictures |
| CPU while it is out | 7 to 10%, so it rests 4 seconds after each change. Asleep 0.02% |
| Memory while it is out | about 195 MB, 82 to 89 MB asleep |
| Whether the movement feels right | pass, the owner on 2026-12-26 |
| Battery and GPU use, a second display | todo |

## Settings with a sidebar

| Check | Result |
| --- | --- |
| Unit tests | pass, 196 tests |
| Self-test of the release build | 117 of 122 checks pass, with the screen locked. The other 5 need the keyboard or a real click. The version before fails the same 5 when locked. todo: again with the screen unlocked |
| `--settings`: every page and state in light and dark | pass, 4 checks, with pictures that were looked at next to the mockups |
| A shortcut that macOS uses, or an app that asked for it alone, is found | pass in a unit test and between two programs. An app that asked the usual way cannot be found |
| `--pilot` and `--pet` | todo with the screen unlocked: the checks that compare pictures of the screen cannot run when it is locked. The rest pass |
| New pictures of Pilot in the deck, its icon changed | todo |
| A shortcut with a real keyboard, dragging in All Cards, VoiceOver, keyboard only, Increase Contrast | todo |

## G. Needs a person or a device

Real hover, swipes and Finder drags. Permission prompts with real Music, calendars and clipboard.
Agents in a real terminal window. Spotify. AirDrop. A second display, a Mac without a notch, full
screen, sleep. VoiceOver by ear. Open at login.
