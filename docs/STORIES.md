# Stories

Checks: `[unit]` unit test, `[snap]` screenshot, `[self]` scripted run of the app,
`[pilot]` the debug build with `--pilot <folder>`,
`[manual]` a person must try it. Status: `todo`, `doing`, `done`, `dropped`.

## M1 Core loop: foundation, shell, files

### S-001 See the deck's state while it is closed
As the user, I glance at the notch and see what is going on without reading.
Depends: none
- [snap] Nothing live: only the black notch shows.
- [snap] Live info sits left and right of the notch and never under it.
- [unit] When several cards have live info, the most urgent one wins.
UX:
- Flow: none, it is read only. Click or hover opens the deck
- Surface: the notch itself (information that needs no action goes inline)
- States: nothing live; live; long title truncates
- Access: VoiceOver reads "NotchDeck, <card>, <live info>" once, not on every tick
Status: done

### S-002 Open and close the deck
As the user, I hover, click or press Control-Option-D to open the deck.
- [self] The front app keeps focus when the deck opens by hover or drag.
- [self] Escape, a click elsewhere, or moving away closes it.
- [snap] Reduce Motion fades instead of dropping down.
UX:
- Flow: hover 0.15 s, click, shortcut, file drag -> deck drops -> Escape, click away, leave -> closed
- Surface: panel (a tool used beside other work)
- Access: the shortcut gives the deck the keyboard; closing gives it back
Status: done

### S-003 Move between pages
As the user, I swipe, press an arrow key, press Command-1 to Command-9, or use the page pill.
- [unit] Order wraps, skips cards that are off, and ignores numbers with no page.
- [self] One swipe moves one page, however long it is.
- [snap] The page pill marks the current page and shows how many files are kept.
- [snap] Home shows the widgets of the cards picked for it, side by side.
UX:
- Flow: swipe, arrow, Command-number, page pill -> page slides in -> same ways back
- Surface: inline in the deck
- States: one card on: no Home, no page pill, no swipe
- Words: tooltip "Show Clipboard (⌘2)"
- Access: page pill buttons say which page is current; Left and Right work when no text field is being edited
Status: done

### S-004 Use the deck on any display
As the user, I get the deck on displays with and without a notch.
- [unit] Notch size comes from NSScreen; without a notch a small one is drawn.
- [unit] Settings can leave external displays out. With the lid closed the main display keeps its deck.
- [manual] Plugging in, unplugging, full screen and wake all leave one deck per display, or only the
  built-in one with the switch off.
UX:
- Flow: same as S-002
- Surface: a drawn notch at the top edge when there is none
- States: notch, drawn notch, full screen without a notch (the drawn one hides)
Status: done

### S-005 Drop files on the notch
As the user, I drag files to the notch and choose Keep, AirDrop or Zip.
- [snap] The deck becomes three drop zones; the one under the pointer lights up.
- [unit] Keep stores references. The files on disk are byte for byte unchanged.
- [unit] Zip writes a new file with a free name next to nothing it could replace.
- [manual] AirDrop opens the system share sheet with the files.
UX:
- Flow: drag to the notch -> zones -> drop -> result shows in Files -> Remove or Escape
- Surface: inline, the deck itself
- States: over none, over one zone, working (Zip), failed with reason
- Words: "Keep", "AirDrop", "Zip"; "Hold them here for later", "Send nearby", "New archive"
- Access: the same three actions are buttons on the Files card
Status: done

### S-006 Take kept files out again
As the user, I drag a kept file into another app or folder.
- [self] The drag offers copy only, so Finder never moves the original.
- [unit] Remove drops the reference; the file still exists afterwards.
- [snap] A file that has gone missing says so and offers Remove.
UX:
- Flow: drag a tile out, Space for Quick Look, context menu -> done -> Undo for Remove
- Surface: inline tiles; Quick Look is the system panel
- States: empty "Drop files on the notch"; missing file; many files scroll vertically, because sideways always changes the card
- Words: "Quick Look", "Show in Finder", "Remove", "Undo Remove"
- Access: tiles are focusable, Space previews, Delete removes
Status: done

### S-007 Choose which cards are in the deck
As the user, I turn cards on or off and reorder them in Settings.
- [unit] A card that is off is stopped and has no timers or observers left.
- [unit] Order and on/off survive a restart and an old settings version migrates.
- [unit] A card that throws while starting shows its error; the others still run.
UX:
- Flow: menu bar item > Settings, or gear on the deck -> toggle or drag -> applies at once
- Surface: Settings window
- States: card off, needs permission, failed with Try Again
- Access: Move Up and Move Down in the context menu as well as dragging
Status: done

### S-008 Add a card without touching the shell
As the developer, I add Hello with only its own target, its tests and one line in App.
- [unit] Hello starts, stops and renders through NotchCard alone.
- [self] The commit that adds it changes no file in Shell or in another card.
- [self] The Release build does not contain it.
Status: done

## M2 Clipboard

### S-010 See and copy recent clips
- [unit] Text, links, images and files are recognized. Copying a clip moves it to the front.
Status: done
### S-011 Search clips
- [unit] Typing filters by content and app name, ignoring case and accents.
Status: done
### S-012 Pin a clip
- [unit] Pinned clips survive Clear and the 200 limit.
Status: done
### S-013 Clear history
- [unit] Clear removes unpinned clips and can be undone until the deck closes.
Status: done
### S-014 Keep secrets out
- [unit] Concealed, transient and auto-generated items, and excluded apps, are never read or stored.
Status: done
### S-015 Open Clipboard with a shortcut
- [self] Control-Option-V opens the deck on Clipboard with search focused. Return copies the first match and closes.
Status: done

## M3 Media

### S-020 See what is playing
- [unit] Title, artist, artwork and progress follow the player's state. Progress runs no timer while closed.
Status: done
### S-021 Control playback
- [manual] Play, pause, next and previous work in Music, and in Spotify when it is installed.
Status: doing (built and unit tested, needs the owner's real player)
### S-022 Turn Media on
- [self] The Automation prompt appears only after Turn On. Denied shows how to fix it.
Status: done

## M4 Levels

### S-030 See volume and brightness change
- [unit] A change shows live info for 1.5 s. The system display stays.
Status: done
### S-031 Set volume and brightness
- [self] Sliders follow and set the levels. Without the private brightness call that slider is hidden.
Status: done

## M5 Calendar

### S-040 See upcoming events
- [unit] The next events of today and tomorrow, all-day events apart, across time zones and midnight.
Status: done
### S-041 See a countdown
- [unit] Live info appears 15 minutes before an event and updates once a minute.
Status: done
### S-042 Join a call
- [unit] Zoom, Meet and Teams links are found in the URL, location and notes. Other links are not offered.
Status: done
### S-043 Turn Calendar on
- [self] The Calendars prompt appears only after Turn On. Denied links to System Settings.
Status: done

## M6 Agents

### S-050 Connect an agent
- [self] The exact lines are shown first. Nothing is written before Connect. A copy is kept.
- [unit] Disconnect brings the file back as it was. A changed, linked or broken file is handled safely.
UX: Agents page > Connect… > lines and file name > Connect, or Cancel. Surface: the page itself, because it is one short task.
Status: done
### S-051 See what agents do
- [self] A count beside the notch while they work. Rows with project, task, last step and time.
- [unit] Sessions end with their process, without polling.
Status: done
### S-052 Answer an agent
- [self] A question drops below the notch without taking the keyboard. Opening the deck goes to it.
- [self] 1 allows, 2 always allows or picks, 3 denies. A plan can go back with a comment.
- [self] An answer in own words, after the last option. Digits typed into it choose nothing.
- [self] Answered in the agent's window, it goes away here. Card off or app closed, the agent asks as always.
UX: states are one question, several ("+2 more"), from a helper, several questions in one ("1 of 3").
Status: done
### S-053 Go to an agent's window
- [unit] The exact tab in iTerm2, Terminal, Ghostty, WezTerm and kitty, the pane in tmux, the project's window in VS Code and Cursor. Other apps come forward.
- [manual] Each of those apps. Tried: Ghostty 1.4, tmux, VS Code.
Status: doing (the others need a person)
### S-054 See how much of the plan is left
- [self] A row under the sessions with what is left per window. Low ones stand out, ended ones go away.
- [unit] A status line that is there prints the same as before, with and without the app. Disconnect brings the file back.
- [manual] Numbers from Codex with a subscription.
UX: Settings > Agents > Show… or Hide…, with the change shown first. The time a window resets is in the tooltip.
Status: done
### S-055 Hear when an agent needs you
- [unit] Offered once while connecting. Nothing changes before Connect, and a choice that was made is kept.
Status: done

### S-056 Install an addon
- [unit] Not in the deck, the menu or the cards before it is installed. Launch never downloads.
- [unit] Cancel leaves nothing, a failure can be tried again, Uninstall removes only the addon's files.
- [pilot] Offer, progress and Cancel in Settings and on its page.
Status: done
### S-057 See from anywhere what Pilot is doing
- [self] Each light comes, lets clicks through, costs under 1% CPU, and goes when the deck opens or it is over.
- [pilot] It moves, and holds still with Reduce Motion.
Status: done
### S-058 Ask Pilot for something (mock)
- [unit] It asks before the cart. No ends it there. The shortcut and Turn Off stop everything.
- [pilot] The whole request, from ⌃⌥P to done.
UX: marked Demo on its page, and the result says that nothing was opened. Debug builds only.
Status: done

## Later
Pomodoro, battery and Bluetooth, image tools, opencode.

## Dropped
- Accounts, sync, analytics: local only.
- Pasting into other apps: needs Accessibility.
- Hiding the system volume display: see DECISIONS.md.
