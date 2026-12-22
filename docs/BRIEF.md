# NotchDeck

A menu bar app that turns the MacBook notch into a deck of cards: files,
clipboard, coding agents, media, levels and calendar, one swipe apart. First
built for one person, now for everyone: it replaces the first NotchDeck.

Bundle id `com.navjotdhanawat.NotchDeck`. Answers come from the owner's build
prompt. Lines marked (agent) were decided by the agent.

## Replaces
Parking files on the desktop, re-copying things, and switching apps to see
what is playing or when the next meeting starts.

## Main jobs
1. Drop files at the notch, then drag them out somewhere else.
2. Find something copied earlier and copy it again.
3. Glance at media, levels and the next event, and act on them.
4. See what coding agents do and answer them without looking for their window.

## Data
- Kept file: bookmark, name, date added. A reference, never a copy.
- Clip: kind, content, source app, date, pinned.
- Deck settings: card order, on/off, shell behavior. Each card owns its own settings.

## Shape
Non-activating panel at the notch, a menu bar item, a Settings window.
macOS 26 or later, Apple silicon. Local data. Works offline. No accounts.

## System hooks
Global shortcuts, agent hooks, updates with Sparkle, menu bar item, file drag and drop, Quick Look, AirDrop,
EventKit, Apple Events to Music and Spotify, launch at login (agent).

## Reference
Structure and flow follow what people know from other notch apps, at the owner's request.
Own name, icon, colors, wording and code.

## Look
A dark deck that grows out of the notch, black at the camera and glass at the
bottom, with a page pill under it. Warm off-white text, amber highlight. See DESIGN.md.

## Not in version one
- Pasting straight into other apps (needs Accessibility). (agent)
- Now Playing for every app (needs a private-API workaround). (agent)
- Pomodoro, battery and Bluetooth, image tools.
