# Platform research

Research for NotchDeck. Done 2026-12-21 on macOS 27.2.1, Xcode 27.3, M4 Pro.
[V] verified in a source, [P] probed on this Mac, [K] from knowledge, [U] unverified.

## Findings

**Notch**
- `NSScreen.safeAreaInsets.top` is 32 and `auxiliaryTopLeftArea`/`auxiliaryTopRightArea`
  leave a 185 pt gap on the built-in display. [P]

**Now Playing**
- Since macOS 15.4 `mediaremoted` checks an entitlement, so third-party apps get no
  now-playing data. [V](https://github.com/ungive/mediaremote-adapter)
- `MRMediaRemoteGetNowPlayingInfo` still resolves, but returned nil here. No player was
  running at the time, so this agrees with the restriction without proving it. [P]
- The common workaround runs `/usr/bin/perl`, which holds the entitlement, and loads a
  helper framework into it. [V](https://github.com/ungive/mediaremote-adapter)
  Several projects report it working on macOS 26.
  [V](https://github.com/manaflow-ai/cmux/pull/21695) [V](https://github.com/andresousadotpt/talkr/issues/20)
  macOS 27 has one second-hand report. [V](https://github.com/jonocodes/deckd/issues/56) Not tested here. [U]
- One project found the helper needs a real code signature: ad hoc loads but returns nothing.
  [V](https://github.com/jonocodes/deckd/issues/56)
- Music posts `com.apple.Music.playerInfo` and Spotify posts
  `com.spotify.client.PlaybackStateChanged` as distributed notifications. Neither is
  documented by Apple. [K] Test Music before relying on it.
- Both apps are scriptable: state, position, artwork, play/pause, next, previous. Music's
  dictionary was read on this Mac. [P] Needs the Automation permission per player.

**Volume and brightness overlay**
- On macOS 26 the overlay is no longer drawn by a separate `OSDUIHelper` process that
  could be paused. [V](https://developer.apple.com/forums/thread/804054) Here ControlCenter
  is running and OSDUIHelper is not. [P]
- Apps that hide it intercept the media keys with an event tap and set the level
  themselves. [V](https://sourceforge.net/projects/volumehud.mirror/) That needs
  Accessibility, and one such app had to add a check for swallowed key presses.
  [V](https://mac.softpedia.com/progChangelog/volumeHUD-Changelog-143603.html)
- CoreAudio reports volume changes through public listeners. [K]
- `DisplayServices` (private) resolves and reads brightness. [P]

**Clipboard**
- There is no change notification. Apps poll `changeCount`, which does not read content. [K]
- macOS 15.4 added `NSPasteboard.accessBehavior`. The person can set it per app in System
  Settings. [P] (AppKit header) Reports disagree on whether macOS 26 alerts by default.
  [V](https://mjtsai.com/blog/2025/05/12/pasteboard-privacy-preview-in-macos-15-4) Later reports say the alert is
  announced but still opt-in on macOS 26. [V](https://developer.apple.com/forums/thread/794560)
  Nothing found for macOS 27. Check in the signed app. [U]
- macOS 27's header: `.default` means macOS asks at the first read, after which the app is on `.ask`,
  which asks every time. Only `.alwaysAllow` suits a history. [P]
- The `detect` methods report which types are present without reading them or alerting.
  [V](https://mjtsai.com/blog/2025/05/12/pasteboard-privacy-preview-in-macos-15-4)
- Password managers mark items `org.nspasteboard.ConcealedType` or `TransientType`. [K]

**Files**
- Finder moves a file dragged within one volume unless the source only offers copy. [K]

## Likes and dislikes in the category
Public evidence is thin, with few written reviews.

| App | People like | People dislike | Source |
| --- | --- | --- | --- |
| NotchNook | Animation, file shelf | Resource use, bugs | [Product Hunt](https://www.producthunt.com/products/notchnook/reviews) |
| Alcove | Polish | No file shelf | [MacUpdate](https://www.macupdate.com/comparisons/notchnook-vs-alcove-whats-the-best-macbook-notch-app-in-2026) |
| Boring Notch | Free, shelf, calendar | Less polished | [Product Hunt](https://www.producthunt.com/products/theboringnotch) |

Pattern: the shelf is what people miss when it is gone, and idle resource use is the
main complaint. Both match the owner's requirements.

## Decisions
1. Media reads Music and Spotify through notifications plus Apple Events. Test: play a track.
   The Perl route stays a possible later provider behind the same protocol, not version one.
2. Keep the system overlay. Show our own small display beside it.
3. Read `accessBehavior` before turning clipboard history on.
4. The shelf's drag source offers copy only. Test: drag a dummy file within one volume.

## Open questions
- Does the signed app trigger a pasteboard alert on macOS 27? Seen when the owner turns Clipboard on.
- Do Music's distributed notifications still arrive on macOS 27? Test in the Media milestone.
- Spotify is tested only if it is installed.

The owner fixed the feature list, so the skill's Market and Features tracks were cut short.
