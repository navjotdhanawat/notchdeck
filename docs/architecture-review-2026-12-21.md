# Architecture review

## After milestone 2
The code is fine. The largest file is `DeckController.swift` at about 330 lines, no module only
forwards calls, and every dependency has a second user in tests.

Considered, not recommended:
- Splitting swipes and keys out of `DeckController`: both need its open and close, so the split
  would add an interface and hide nothing.

## After milestones 3 to 7
The code is fine. Five cards were added without a change to the registry. The shell changed once
for a card: `closeDeck`, so a card can hand the keyboard back. It names no card and any card can
use it. The largest file is `DeckController.swift` at 284 lines. System calls sit in Services and
every protocol there has a made-up twin that tests and the self-test use.

Considered, not recommended:
- One shared base for the cards' start, stop and saving. They look alike but stop different
  things, and a base class would hide exactly the part that has to be right.
- Splitting `CardChecks.swift` per card. Worth doing when version 2 adds more cards.
