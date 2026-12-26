# NotchDeck specification

A native macOS menu bar app that turns the notch into a deck of cards.
Local only, no accounts. Terms are defined in [docs/GLOSSARY.md](docs/GLOSSARY.md),
behavior is checked story by story in [docs/STORIES.md](docs/STORIES.md).

## Shell

- One panel per display. It grows out of the notch, or out of a small drawn one at
  top center on a display without one. The notch size comes from `NSScreen`.
- Closed: black, with small live info left and right when something is happening.
- Open: a Home page with widgets side by side, then one page per card. A page pill sits below, with a gear for Settings.
- Opens on hover (after a short delay), click, swipe down, file drag, or the global shortcut.
- Closes when the pointer leaves, on Escape, or on a click elsewhere.
- Never activates the app. It takes the keyboard only when you click in it or open
  it with a shortcut, and gives it back on closing.
- Pages change by two-finger swipe, arrow keys, Command-1 to Command-9, or the page pill.
- Dragging files over it shows three drop zones: Keep, AirDrop, Zip.
- Works above full-screen apps. In full screen on a display without a notch the drawn one hides.
- Rebuilds itself when displays change and after wake.
- A switch in Settings leaves external displays without a deck. It is on at first. Without a built-in
  display in use, as with the lid closed, the main display keeps its deck.

## Settings

- A window with a sidebar: General, Notch, All Cards, then a page for every card and every addon.
- All Cards turns cards on and off and changes their order. Each card's own page has its switch too.
- A card's page shows its shortcut, its options, and what it needs from macOS before you turn it on.
- The sidebar says which card is off, being installed or needs you.
- Every shortcut can be changed. Settings warns when macOS uses the same keys, or an app that
  keeps them for itself. Other apps cannot be found: macOS does not tell.
- The light and the pet are chosen once, on the Notch page, for every addon. They show there once an addon is installed.
- Agents shows the lines it changes in a sheet before it connects.

## Cards, version 1

| Card | Does | Permission |
| --- | --- | --- |
| Files | Drop in, drag out, Quick Look, AirDrop, zip. Stores references. | None |
| Clipboard | Text, links, images, files. Search, pin, clear, shortcut, excluded apps, 200 clips. | Pasteboard, if macOS asks |
| Media | Artwork, play/pause, next, previous, progress for Music and Spotify. | Automation, per player |
| Levels | Volume and brightness sliders, and live info on change. | None |
| Calendar | Next events, countdown, Join for Zoom, Meet and Teams. | Calendars |
| Hello | Sample card proving extensibility. Debug builds only. | None |
| Pilot | Addon, a mock: plays a request by voice, asks before it acts. Debug builds only. | None |

Cards that need a permission start turned off, so nothing is asked for until you turn one on.
Every card has an empty, loading, error and permission-denied state.

## Addons

- An addon is not installed by default. Until then it is only in Settings, with its download size.
- Install downloads what it needs, gets it ready and turns the card on. It can be cancelled and tried again.
- Uninstall removes only the addon's own files. Launching the app never starts a download.
- Pilot asks before it adds to a cart, sends, buys or deletes. ⌃⌥P starts listening, and stops it at any time.

## File safety

- The app never deletes, moves or overwrites a file. Remove drops the reference.
- Dragging out offers copy only, so Finder cannot move the original.
- Zip writes a new file with a free name and never replaces one.
- Tests and self-tests use dummy files in a temporary folder.

## Clipboard privacy

- Skips anything marked concealed, transient or auto-generated, and anything copied while
  an excluded app is in front.
- Stored on this Mac in files only your account can read. Not encrypted.

## Quality bar

- Under 1% CPU when idle. A card that is off runs nothing.
- VoiceOver labels on every control. Reduce Motion replaces travel with fades.
- A card that fails shows its error on its own face, with Try Again.
- 30 minutes without a crash or memory growth.

## Version 2

Pomodoro, battery and Bluetooth, image convert and compress (always a new copy), Claude
Code session status through hooks (hook changes shown before they are applied).

## Out of scope

Accounts, sync, analytics, updates over the network, pasting into other apps, hiding the
system volume display, Now Playing for arbitrary apps.
