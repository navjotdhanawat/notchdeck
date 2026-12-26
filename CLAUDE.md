# NotchDeck

A native macOS 26+ menu bar app that turns the notch into a deck of cards. Swift 6, SwiftUI
and AppKit, Swift packages, no Xcode project. Sparkle, for updates, is the only dependency.

Read first: SPEC.md, ARCHITECTURE.md, DESIGN.md, PLAN.md. Words come from docs/GLOSSARY.md.
Log choices in DECISIONS.md.

**Status: see PLAN.md. The owner approved the look on 2026-12-21.**

## Architecture rules

- Every feature is a card: one target in `Packages/Features`, conforming to `NotchCard`.
- Cards import Core, DesignSystem and Services. Never another card, never the shell.
- The shell never names a card. If a new card needs a shell change, fix the architecture.
- `App/` wires things together and holds no logic.
- Dependencies go through initializers. No singletons of our own.
- System APIs sit behind protocols in Services, with a fake for tests.
- No business logic in views.
- A card that is off runs no timers, observers or tasks.
- Saved data goes through the versioned store, with a migration for every change.
- Private APIs: behind a protocol, with a fallback, listed in README.
- No abstraction without a real use.

## Safety rules

- Never delete, move or overwrite the owner's files. Test with dummy files in a temp folder.
- Ask for a macOS permission only when its card is first turned on.
- Show Claude Code hook changes to the owner before applying them.

## Design rules

- Colors, spacing, radii, type and motion come from DesignSystem tokens. Never raw values.
- Every card has empty, loading, error and permission-denied states.
- Every animation goes through `Motion`, so Reduce Motion works everywhere.
- Icon-only buttons need a label and a tooltip.

## Commands

```bash
scripts/check.sh            # unit tests of every package, then the self-test of a release build
scripts/check.sh --unit     # unit tests only
scripts/build.sh --open     # release build in build/, started
scripts/build.sh --debug    # debug build in build/debug/, with the Hello card and the Pilot mock
scripts/release.sh 1.2.0     # prepares a release, publishes nothing
tools/make_icon.sh && tools/icon_review.sh   # compile the icon, render every look
```

The self-test simulates input. It cannot check real hovering, swiping or dragging.
`docs/screens/` holds real captures of every card.

## Working

- One feature at a time: build, test, run, screenshot, fix, docs, one commit.
- Never say something works unless you ran it. List what could not be tested.
- Work in a git worktree.

## Website

`web/` is a static page. Look at it with `python3 -m http.server 4179 --directory web`. The redirects and
headers in `web/vercel.json` only work on Vercel. New pictures of the deck: run the self-test with
`CLEAR_SHOTS=1`, cut out the deck and save it as WebP with its size in points in `index.html`.
