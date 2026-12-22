# Validation before 1.0.0

Every part of the way from the source to a running, updated app is tried once for real. The release
goes out only when every line in A to F is `pass`. Lines in G need a person or a device.
Result: `todo`, `pass`, `fail`, with what was seen.

Rules for every test: made-up data and temporary folders, no change to the real settings of Claude
Code or Codex, nothing published, no key other than a throwaway one.

| # | Check | Passes when | Result |
| --- | --- | --- | --- |
| **A** | **Source** | | |
| A1 | Unit tests on this Mac (Xcode 27) | All pass | todo |
| A2 | Unit tests and public build on GitHub (Xcode 26) | The check is green | todo |
| A3 | Self-test of the signed release build | No FAIL, exit 0 | todo |
| A4 | Extensibility | A new card works without touching the shell | todo |
| **B** | **Long use** | | |
| B1 | 30 minutes of constant use | No crash, lowest memory grows by less than 5 MB in the second half | todo |
| B2 | Idle for a minute, installed app | Under 1% CPU | todo |
| **C** | **Installed app** | | |
| C1 | Starts from Applications with saved data | Runs, clips and settings are still there | todo |
| C2 | A second copy | Quits by itself | todo |
| **D** | **Agents, against the installed app** | | |
| D1 | Claude Code: session, permission, end | The real app receives every event and an answer reaches Claude Code | todo |
| D2 | Claude Code with the app closed | Works as if NotchDeck were not there | todo |
| D3 | Codex | Hooks are accepted, events arrive | todo |
| D4 | Connect and disconnect on copies of real settings | Other hooks stay byte for byte, old NotchDeck hooks go | todo |
| **E** | **Getting it** | | |
| E1 | `release.sh` with a throwaway key | DMG, feed and cask agree in version, size, checksum | todo |
| E2 | `install.sh` from a local server | Installs over an older copy, app is valid | todo |
| E3 | Update of the published 0.3.1 through Sparkle | 0.3.1 becomes 1.0.0 and runs | todo |
| E4 | A changed download | Sparkle refuses it | todo |
| E5 | The feed on macOS 14 and 15 | Offers 0.3.1, not 1.0.0 | todo |
| **F** | **Website** | | |
| F1 | Phone, tablet, desktop | Nothing cut off, no sideways scrolling | todo |
| F2 | Keyboard, contrast, Reduce Motion | All links reachable, text at least 4.5:1, no movement | todo |
| F3 | Links, redirects and headers | Each leads where it says, the page works under its own security policy | todo |
| F4 | Claims | Each sentence is true for the app | todo |

## G. Needs a person or a device

Real hover, swipes and Finder drags. Permission prompts with real Music, calendars and clipboard.
Agents in a real terminal window. Spotify. AirDrop. A second display, a Mac without a notch, full
screen, sleep. VoiceOver by ear. Open at login.
