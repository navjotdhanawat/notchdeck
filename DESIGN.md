# Design

**Feeling:** part of the Mac. Quick, dark, quiet.
Structure and flow follow what people know from other notch apps, at the owner's request. The
name, icon, colors, wording and code are our own. Then Apple's guidelines and BAMA `mac-design`.

## Idea

The notch opens into one dark deck. It is solid black at the camera and turns to glass at its
lower edge, so it seems to grow out of the hardware. A small glass pill under it moves between
pages: Home first, then one page per card. Home shows several cards at once as widgets.

## Color

| Token | Value | Use |
| --- | --- | --- |
| deck | #000000 | The notch and the top of the deck |
| ink | #F5F0E6 | Main text and controls, warm off-white |
| inkSoft | #ABA499 | Secondary text |
| well | ink at 10% | Rows, tiles, round buttons |
| wellStrong | ink at 18% | Hover, the current page |
| highlight | #F6B23C amber | Selection, the drop zone under the pointer, the main button |
| inkOnAccent | #17161A | Text and icons on the highlight |

- Most of the deck is black, white and gray. Color comes from content: artwork, thumbnails and
  calendar colors.
- Each card keeps its accent for small marks: Files amber, Clipboard teal, Media coral,
  Calendar blue, Levels lilac, Agents green, Pilot rose, Hello stone.
- Glass is never lighter than 92% black where text can sit, 72% at the very edge, and it blurs. A white
  web page behind the deck must not be readable through it.
  A unit test checks 4.5:1 with a white wallpaper behind it.
- Reduce Transparency makes the deck solid black.
- Status always has an icon or a word as well as a color.

## Icon

A hand of three cards on near-black: teal, coral, and a warm white one in front with the notch
cut out of its top edge. Source: `Icon/AppIcon.icon`. Every look: `design/app-icon.png`.

## Type and spacing

SF Pro. Titles 15 semibold, body 13, secondary 11, never under 10. SF Mono for times and counts.
Everything sits on a 4 pt grid: 4, 8, 12, 16, 20, 24.
Radii: deck 32, tile 14, row 8. Buttons and pills are fully round.

## Layout

- Closed: the notch. Live info adds a 36 pt wing on each side: a small picture left, a waveform
  or a short time right. Never a sentence.
- Open: 640 pt wide, 420 for Media. Every page is 216 pt high, so the page pill stays under the pointer.
  Only something that needs an answer is higher, up to 280 pt.
- An agent whose turn is over while something it started still runs shows a green hourglass, never a checkmark.
- One or two agents get tall tiles with more of the task. From three on they are low rows.
- Home widgets without content share one layout, so icons, titles and buttons line up.
- The strip beside the notch holds the page's round buttons, left and right. The camera area
  stays empty.
- The page pill floats 8 pt below the deck. The Files icon shows its count. After a thin line comes the gear
  for Settings. With one card on, the gear is alone.
- Content scrolls vertically only. Sideways always changes the page.
- Levels: the closed notch grows down by 44 pt to show an icon and a segmented bar.
- Agents: the same row says who asks and what for. After 5 seconds it shrinks to an amber hand
  beside the notch, which stays until the question is answered.
- With four widgets on Home the wide ones shrink equally, so the flexible one keeps 160 pt.
- No notch: the same, from a small notch drawn at the top edge. It touches the edge, with no gap.

| Page | Holds |
| --- | --- |
| Home | Widgets side by side with thin dividers. Media and Calendar by default |
| Files | Five columns of thumbnails with name and size |
| Clipboard | Filter chips, search, preview cards with kind and age |
| Media | Artwork, title, artist, progress, five controls |
| Calendar | Next event with countdown and Join, today's list, the month |

## Motion

| Token | Use | Time | Reduce Motion |
| --- | --- | --- | --- |
| open | The deck grows from the notch, goes 12% past its size and swings back | 175 ms there, 700 ms to rest | Fade |
| close | Returns, 6% past | 145 ms there, 520 ms to rest | Fade |
| live | The closed notch makes room for live info, 16% past | 130 ms there, 520 ms to rest | Fade |
| page | Pages slide sideways, the deck resizes, the mark in the page pill slides along. 15% past | 150 ms there, 560 ms to rest | Cross-fade |
| swap | What a card replaces while its page changes height | 200 ms | Same |
| pill | The page pill drops out of the deck while the deck springs back | 105 ms, 300 ms later | Fade |
| press | Buttons give when pressed and spring back. The drop zone under the pointer grows 6%. 23% past | 105 ms there | Buttons only dim, zones only fill |
| hover | Fills | 120 ms | Same |

Whatever moves or changes size is a spring. Colors never bounce. The top edge never moves, so no spring can open
a gap there. A bounce has to fit in the window: `DeckLayout.margin` around the open deck, `DeckLayout.bounce`
around the closed notch. Unit tests check both, and that the window waits until the springs rest.

The deck is one solid black shape while it moves. Its lower edge turns to glass once it stands still.

The waveform and the light are the only things that loop while closed. Core Animation runs them outside the app.
They hold still with Reduce Motion, and the waveform when paused.

## Light

Only while Pilot has a request, and gone 4 seconds after it is done. The open deck has none.

| Effect | Looks like |
| --- | --- |
| Aurora, the default | A soft glow of two colors that breathes and drifts |
| Trace | A light that runs along the notch's edge |
| Ripple | Three rings that spread from the notch |
| Screen Edge | A glow along the edges of the display |

| Mood | Color | Also shown as |
| --- | --- | --- |
| Listening | blue | A waveform on both sides |
| Thinking | lilac | Three dots |
| Working | teal | A pointer and the number of the step |
| Needs you | amber, faster | A hand and the question under the notch |
| Done | green | A checkmark |

The owner chooses one effect for every card, on the Notch page of Settings. Choosing one shows it on the real notch. Off leaves live info alone.

## Pet, a prototype

A drop of the notch's own black, with two eyes. It is Pilot's face, and never comes out by itself.

| Pilot | The pet |
| --- | --- |
| Asleep | Away, and nothing of it runs |
| Woken, or has a question | Peeks for a moment, then hangs 58 pt out and leans in |
| Thinking | Looks up and sways, 42 pt |
| Working | Only its eyes, 27 pt |
| Done | Hops with smiling eyes, then slips back in |
| Got a no | Nods, then slips back in |

It stays out while Pilot listens. After any other change it stays 4 seconds, then rests behind the notch until the next
one. The light and the live info stay, so a question is never missed.

Its eyes follow the pointer, and it blinks. Clicks go through it. With Reduce Motion it is there at once and holds
still. It can be turned off without the light, for every addon at once.

## Input

| Action | Pointer | Keyboard |
| --- | --- | --- |
| Open deck | Hover, click, swipe down | Control-Option-D |
| Next / previous page | Two-finger swipe, page pill | Right / Left, when no text is being edited |
| Go to a page | Page pill | Command-1 to Command-9, Home is 1 |
| Open Clipboard | Page pill | Control-Option-V |
| Open Settings at the card in front | Gear in the page pill | Command-Comma |
| Close | Move away, click elsewhere | Escape |

The shortcuts with Control-Option are the ones it comes with. Each can be changed in Settings, to a key with at least
two of ⌃ ⌥ ⌘, so ordinary shortcuts of other apps cannot be taken away.

Keys reach the deck only while it has the keyboard: after a click in it, or when opened by a
shortcut. A deck opened by hover leaves the keyboard with the app you are typing in.

The pointer counts as on the deck over the deck and the page pill, not over the empty part of the window.

## Settings

An ordinary window in the system's colors, 780 by 456 pt, light or dark like the Mac. The deck's ink and black stay on
the deck. The sidebar has a tile per page: a card's accent with its icon in dark ink, gray for pages that are no card.

- A page starts with the card's tile, name, one sentence and a full-size switch. Switches in rows are small.
- Rows have a title and a line under it that says what happens. Notes that are no setting go under the section.
- A warning is an icon with words, in `Palette.caution`. On a selected row the icon is white.
- Removing something leaves Undo in its place in the list.

## Sound

An agent that needs you, or stopped with an error, plays Ping. One that finished plays Glass. Sounds are off
until changed in Settings. Nothing else makes a sound, and nothing ticks on the trackpad.

## File drag

The deck opens on three zones. Keep is the large one, AirDrop and Zip sit beside it. The zone
under the pointer fills with the highlight. A drop anywhere else does nothing.

## States

One shared view, one line of text, at most one button:

| State | Shows |
| --- | --- |
| Empty | What to do first |
| Installing | What is downloaded, how far it is, and Cancel |
| Loading | A still placeholder in the shape of the content. Only after half a second |
| Error | What happened, and Try Again |
| Permission denied | What the card needs it for, and Open System Settings |

## Accessibility

Every icon button has a label and a tooltip. Page pill buttons name their page and say which is current. Live
info is announced once, not on every tick. Increase Contrast strengthens the deck's outline.
