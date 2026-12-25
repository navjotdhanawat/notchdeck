# Architecture

Six local Swift packages. The compiler enforces the boundaries: a target can only import
what its `Package.swift` lists.

```text
App (executable, wiring only)
 ├─ Shell ───────── NotchShell      panels, geometry, open/close, deck view
 ├─ Features ────── FilesCard, ClipboardCard, MediaCard, LevelsCard, CalendarCard, HelloCard
 ├─ Services ────── NotchServices   protocols + system implementations
 ├─ DesignSystem ── NotchDesign     colors, spacing, motion, shared views
 └─ Core ────────── NotchCore       NotchCard, CardRegistry, storage, permissions, logging
```

| Target | May import |
| --- | --- |
| NotchCore | Apple frameworks |
| NotchDesign | Apple frameworks |
| NotchServices | NotchCore |
| NotchShell | NotchCore, NotchDesign |
| A card | NotchCore, NotchDesign, NotchServices. Never another card, never the shell |
| App | Everything |

The shell is its own package because App is for wiring only, and because this makes it
impossible for the shell to import a card.

Folders: `App/`, and `Packages/{Core,DesignSystem,Services,Shell,Features}`, each with its own
`Package.swift`.
The look prototype was deleted when the real shell replaced it. It is in git history.

## NotchCard

A main-actor class with: id, title, summary, icon, accent, required permissions, `start()`, `stop()`,
and compact, expanded and settings views. The compact view is asked for twice, once for the
left slot and once for the right, because the notch sits between them. The expanded view is
asked for with a size, `page` or `widget`, so Home can show several cards side by side. A card
also gives the buttons for the strip beside the notch, and may give a badge count for the page
pill. Home belongs to the shell and holds only cards' widgets. Two optional abilities:

- `liveInfo`: whether the closed notch should show the compact view, and how urgent it is.
- `FileDropReceiving`: a separate protocol for cards that accept dropped files. The card
  returns its drop zones (id, title, detail, icon) and handles a drop on one. The shell
  asks "who takes files?", draws whatever zones it gets, and never names a card.

## CardRegistry

Owns order, on/off and lifecycle. Each card has a phase:

```text
off ──turn on──▶ starting ──▶ running
                    ├──▶ needsPermission ──Try Again──▶ starting
                    └──▶ failed(message) ──Try Again──▶ starting
any phase ──turn off──▶ off   (stop() always runs)
```

- Every card starts in its own task, so a slow or failing one never holds up the rest.
- Turning a card off during start cancels it. If `start()` finishes late, the registry calls
  `stop()` again, so nothing is left running.
- A card with required permissions is off by default. Until the owner decides, the deck offers
  it with Turn On. After Turn Off it is only in Settings and the menu.
- Starts of one card never overlap. An unwanted start ends, and is stopped, before the next.
- Limit: Swift cannot contain a crash (a trap) inside one process. Isolation covers thrown
  errors, denied permissions and slow starts.

## Dependencies

`App/CardCatalog.swift` is the only file that lists cards. Services are built there and
passed through initializers. There are no singletons of our own. Every system API sits
behind a protocol in NotchServices, with a fake for tests and for demo mode. The exception is
`WindowSpace`, which holds the deck in place: it belongs to the panel, so it is in the shell.

## Storage

`VersionedStore` writes `{ "version": n, "payload": … }` as JSON, atomically, readable only
by the owner, in `~/Library/Application Support/NotchDeck/`.

- Older versions run through migrations in order.
- An unreadable file, or one from a newer version, is set aside under a new name, never
  overwritten, and the app starts with defaults.
- The deck's settings and each card's data are separate files, so one bad file costs one card.

## Concurrency

Swift 6 mode, main actor by default for UI, registry and cards. File work, image decoding
and Apple Events run off the main actor. C callbacks hop back before touching state.

## Idle cost

No timers in the shell: hover uses tracking areas. Volume, brightness, calendar and media are
event driven. The clipboard polls one integer about twice a second, only while its card is on.
