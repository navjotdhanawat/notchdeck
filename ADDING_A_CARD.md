# Adding a card

A card is one folder. You add its name in three lists and change nothing else: not the shell,
not the registry, not another card. `scripts/check_extensibility.sh` builds the example below
in a temporary copy to prove that this page is true.

## 1. Write the card

`Packages/Features/Sources/WaterCard/WaterCard.swift`:

```swift
import NotchCore
import NotchDesign
import SwiftUI

@Observable
public final class WaterCard: NotchCard {
    public let id: CardID = "water"
    public let title = "Water"
    public let summary = "Counts glasses of water."
    public let icon = "drop.fill"
    public let accent = Accent.blue.color
    public var badge: Int { glasses }

    private var glasses = 0

    public init() {}
    public func start() async throws {}
    public func stop() {}

    public func expanded(_ placement: CardPlacement) -> some View {
        CardStateView(CardMessage(icon: icon, title: "\(glasses) glasses", detail: "Since the app started.",
                                  action: "Add a Glass"), accent: accent) { self.glasses += 1 }
    }
}
```

## 2. Add it to three lists

1. `Packages/Features/Package.swift`: add `"WaterCard"` to `cards`.
2. `App/Package.swift`: add `.product(name: "WaterCard", package: "Features")`.
3. `App/Sources/NotchDeck/CardCatalog.swift`: `import WaterCard`, and add `WaterCard()` to the list.

The card now has a page, a button in the page pill, a page in Settings, a switch there and in the menu, and a
place in the saved order.

## What else a card can have

All of these have a default, so add only what you need. The full list is in
[NotchCard.swift](Packages/Core/Sources/NotchCore/NotchCard.swift).

| Member | Gives the card |
| --- | --- |
| `requiredPermissions` | Turn On first, then the macOS prompt, then a page that explains a refusal |
| `live` and `compact(_:)` | A place beside or under the closed notch |
| `widgetWidth` | A place on Home. `expanded(.widget)` draws it |
| `strip(_:)` | Buttons left and right of the notch |
| `badge` | A number in the page pill |
| `light` | A glow around the closed notch while it works on something. The card gives the mood, the owner the effect |
| `settings()` | Sections on its page in Settings, while it runs |
| `shortcut` | A shortcut that opens its page. The owner can change it |
| `shortcutDetail` | What Settings says the shortcut does |
| `shortcutPressed` | Something else for that shortcut to do, with the deck left as it is |
| `pageAppeared`, `deckClosed` | A moment to refresh or tidy up |
| `FileDropReceiving` | Drop zones when files are dragged to the notch |

## An addon

A card that needs a large download conforms to `AddonCard` and adds `downloadSize`, `isInstalled`, `install` and
`uninstall`. The same three lists, nothing else. See `PilotCard`.

- `install` downloads to a temporary name and renames it last, so half a download never counts as installed.
- It throws when it is cancelled, and leaves nothing behind.
- `uninstall` removes only what `install` made.

## Rules

- **`stop()` ends everything**: timers, observers, tasks. A card that is off must cost nothing.
- **Throw from `start()`** when it cannot run. The card shows the reason and Try Again.
- **Never ask macOS for a permission yourself in `start()`.** List it in `requiredPermissions`.
- **System calls go in NotchServices** behind a protocol, passed to the card's `init`. Tests and
  the self-test pass a made-up one. The real one is built in `CardServices` in `CardCatalog.swift`.
- **Data goes in a `VersionedStore`** with the card's name. When its shape changes, raise the
  version and add a migration.
- **Slow work leaves the main thread**: `@concurrent` functions or an actor.
- **Looks come from NotchDesign.** Show empty, loading and error states with `CardStateView`.
- Tests go in `Packages/Features/Tests/WaterCardTests/`. A check of the real page goes in
  `App/Sources/NotchDeck/Checks/CardChecks.swift`.
