# Decisions

Newest last. Evidence is in [docs/research/platform.md](docs/research/platform.md).

1. **SwiftPM and a build script, no Xcode project.** Every file stays readable and the app
   needs no extension targets. `scripts/build.sh` makes and signs the bundle.
2. **A sixth package, Shell.** App should only wire things up, and a separate package stops
   the shell from importing a card.
3. **Cards that need a permission start off.** Turning one on is the moment macOS asks.
4. **Media uses Music and Spotify directly.** System-wide Now Playing has needed an Apple
   entitlement since macOS 15.4. The workaround loads code into the system's Perl, which is
   private and fragile. It is reported to work on macOS 26,
   with one second-hand report for macOS 27. It could be added later behind the same protocol.
5. **The system volume and brightness display stays.** Hiding it means intercepting the media
   keys with Accessibility access. A bug there would break the volume keys.
6. **The Files card's drag source offers copy only.** Otherwise Finder would move files dragged
   within a volume, which breaks the "never move my files" rule.
7. **Choosing a clip copies it, and does not paste.** Pasting for you needs Accessibility.
8. **App's own colors, not the system accent.** The owner's prompt overrides the BAMA skill.
9. **No third-party dependencies.**
10. **Tools.** The `swiftui-pro` skill is not installed. XcodeBuildMCP offers only simulator
    workflows here, so builds use `swift build` and `swift test`.
11. **The drafted ivory paper look was dropped.** An earlier session drafted paper cards with
    five muted suits. The owner's direction is near-black with amber, teal, coral and blue.
12. **The fan opens to both sides.** The brief asks for edges "behind, like a fanned deck".
    Edges on both sides show which way a swipe goes, and leave the height for content.
13. **Levels is lilac, Hello is stone.** The brief names four accents; these two are mine.
14. **Arrow keys and Command-numbers work only while the deck has the keyboard.** Catching
    Command-1 all the time would take it away from the browser in front.
15. **Cards provide their drop zones.** Keep, AirDrop and Zip belong to the Files card, so the
    shell stays free of any card's logic.
16. **The prototype was a separate package**, and is deleted. Only DesignSystem was kept.
17. **DESIGN.md is the design system page** the BAMA skill calls `design/DESIGN-SYSTEM.md`.
    One file, so the two cannot drift apart.
18. **The public repository is the home of this project** since the first NotchDeck was replaced.
19. **The icon's helper scripts in `tools/` come from the BAMA template.** They only call Apple's
    `actool` and `ictool`. The icon art is original.
20. **Structure and flow follow an existing notch app the owner likes**, instead of the fanned deck
    of the first prototype. That replaces decisions 12 and 13. It was studied from its public site
    only; name, icon, brand color, wording and code are our own.
21. **The highlight is amber**, a color of our own.
22. **Home is built into the shell** and shows cards' widgets. The shell still names no card.
23. **The system volume display stays** (decision 5). Ours appears
    as well, until there is a safe way to hide the system one.
24. **The self-test ships in the app behind `--selftest`.** It checks the same signed Release build
    that gets installed. It uses stand-in cards and a temporary folder.
25. **Typing keeps the deck open** when the pointer leaves. Escape or a click elsewhere closes it.
26. **A volume change under the pointer does not open the deck.** Only hovering the notch does.
27. **New zips go to the app's own `Archives` folder** and into Files. Writing beside the originals
    or to Downloads would raise a macOS folder prompt. Settings opens the folder. The app never
    cleans it.
28. **A click selects one file, Command-click adds.** The prototype toggled on every click, which
    is not how a Mac works.
29. **Clipboard needs macOS's "Allow", not "Ask".** Ask would show an alert on every copy. The card
    explains where to change it. Clipboard starts off, so nothing is read before Turn On.
30. **Clips are plain.** Formatting of copied text is not kept. Images over 50 MB and text over 5 MB
    are skipped.
31. **An excluded app counts for a moment after it leaves the front**, because the change is noticed
    up to half a second late.
32. **Media talks to Music and Spotify with Apple events, and only when they are open.** It never
    starts a player by itself, and only a click may raise the macOS prompt. Changes arrive as
    notifications both apps already send, so nothing polls.
33. **Spotify artwork is the app's one download.** Spotify gives a web address, not the picture. It is
    fetched from Spotify's own servers only, with no cookies. Music's artwork stays on the Mac.
34. **The play position is worked out, not asked for.** Dragging it inside the player shows after the
    page is opened again.
35. **The macOS volume display stays.** Hiding it means catching the volume keys with an event tap
    (needs Accessibility) and doing their job, or stopping a system process. If the app hung, the
    keys would do nothing. The two displays do not overlap.
36. **Brightness uses the private DisplayServices calls.** macOS has no public way. They are looked up
    at run time behind `BrightnessControlling`; without them the card shows volume only. Probed on
    27.2: reading, setting and notifications work, and notifications arrive off the main thread.
37. **Only sudden brightness changes open the row** (4% within 0.3 s), or automatic brightness would
    open it all day. A quarter step with Shift-Option is too small to show.
38. **Join opens Zoom, Meet and Teams links only**, over https and on their own hosts. Links wrapped
    by Outlook or Google are unwrapped first. Anything else in an invitation is ignored.
39. **The countdown stays 5 minutes past the start**, for joining late. One timer waits for the next
    change, so nothing ticks while nothing changes.
40. **Add Event makes one-hour events in the default calendar.** It can be undone until the deck
    closes, and only events added there can ever be removed by the app.
41. **Open at login is a switch, off by default.** macOS keeps the choice.
42. **Agents came before the other later cards**, because this app replaces the first NotchDeck, whose
    one job was coding agents. Its code is not used. It served events over a network port and
    installed hooks without asking.
43. **Agents talk to a socket file, not a port.** Only this account can open it, so it needs no token
    and nothing on the network can reach it.
44. **Hooks run a tiny helper inside the app** (`Contents/Helpers/notchdeck-hook`). It never fails and
    ends at once when the app is closed. The command first checks that the helper exists, so an agent
    does not notice when the app was deleted.
45. **Nothing is written to an agent's settings before the owner saw the lines.** The change is refused
    if the file changed in the meantime, a copy is kept, and the rest of the file stays as it was,
    down to the order of the keys. Files that are not plain JSON are left alone.
46. **One hook covers permissions, questions and plans.** Claude Code asks in its window at the same
    time and takes the first answer, so the notch can never block it. Tested with 2.1.353. The hook
    does not hear about an answer given in the window, so the question goes away when its tool ran
    or the turn ended.
47. **Codex waits for its hook before it asks**, so the hook gives up after 45 seconds. Codex also wants
    new hooks trusted once with `/hooks`. The card says so.
48. **A command is shown whole, with hidden characters written out**, because this is what the owner
    agrees to. Always Allow is offered only for rules the agent itself suggests that allow something
    narrow, and says what it covers. Switching permissions off is never offered.
49. **Keys do nothing in the first 0.4 seconds of a question**, so a press meant for the one before
    cannot answer it.
50. **Not carried over from the first NotchDeck:** costs in dollars (price tables go out of date), ten
    themes, licence keys, waitlist, and opencode. opencode may return.
51. **The Agents widget is on Home only while an agent runs.** People who do not write code never see it.
52. **One name: NotchDeck.** App name, bundle id, download name, Homebrew cask and update feed are those of
    the first NotchDeck, so its users get this one as an update. Macs before macOS 26 stay on 0.3.1.
    Build numbers start at 100, above the old ones.
53. **Sparkle is the one dependency.** An app other people install needs safe updates. Writing that
    ourselves would be worse: it replaces a running app and checks a signature. The first NotchDeck
    used it with the same key. It asks once before it looks for updates by itself.
54. **Public builds are signed ad hoc**, because the development certificate carries a private name and
    a Developer ID costs money every year. So macOS warns at the first start of a downloaded copy, and
    permissions are asked for again after an update. A Developer ID would solve both.
55. **Releases are made on the owner's Mac**, not by a server: the update key stays in one keychain.
56. **The website is three hand-written files** in `web/`, without a build step, a framework, cookies or
    tracking. A page that says the app keeps things private should be easy to check. The deck on it uses
    real captures of the app (`CLEAR_SHOTS=1`), never drawings. The waitlist, licence and admin pages of
    the old site are gone, because nothing is sold.
57. **The soak compares the lowest memory values**, not single readings: one reading moves by 20 MB with
    what is being drawn at that moment. It also checks the app's own heap, which has no such noise.
58. **Codex gets ordinary hooks with a 3 second limit, not async ones.** Codex 0.147 leaves async hooks
    out. The hook only hands the event over, which takes milliseconds.
59. **Every ordinary page has one height, 216 pt.** Fitting each page to its content moved the page pill
    by up to 96 pt, away from the pointer that had just clicked it.
60. **The deck is nearly solid.** The clearer glass looked good over a wallpaper, but over a white web
    page the text behind it could be read.
61. **Ticks for movement, sounds only for agents.** The ticks are gone since 1.2, see 76. A sound for opening or swiping would play hundreds of
    times a day. Agents finish while you look elsewhere, so there a sound has a use, with a different one
    for needing you. Haptics go through a closure from the app, so the shell stays free of system calls.
62. **Agent activity uses the agent's own description of a command**, but a permission question always
    names the exact command. A description could be wrong, and that is what gets approved.
63. **An agent is done only when nothing of it runs any more.** Claude Code lists background tasks and
    planned wake-ups when a turn ends. While there are any, the agent shows an hourglass and what still
    runs. It tells you when a turn you asked for ends, and when everything has, but not in between.
    A server left running keeps the hourglass, which is true. Codex reports no background work.
64. **A hook leaves only after the app has read its message.** A hook that ended right after sending
    could lose its message when the app was busy: macOS reported the connection as gone before its
    content, and the agent's status stayed wrong. It now waits until the app hangs up. That takes about
    6 ms per event, and never more than 2 seconds if the app hangs.
65. **GPL-3.0 instead of MIT, from the version after 1.0.0.** The app approves commands, so its code stays
    open to read. Under the GPL a changed version that is shared has to be open as well. What was released
    under MIT stays under it. Contributors also allow other licences, so the choice can be made again.
66. **What is left of a plan comes from the agents, not from a server.** Asking Anthropic or OpenAI would
    mean reading the owner's login. Claude Code tells its status line, and Codex writes it into the session
    file its hooks name. The cost: numbers appear only after an agent's first answer.
67. **A status line that is there is never touched unasked.** Connecting uses the place only when it is
    free. Adding to one that exists is a separate button, shows the change first, and passes its input on
    unchanged, also after the app was deleted. Copies connected before this keep working and are not
    called outdated.
68. **tmux is asked who shows the pane now.** The environment in a pane names the terminal tmux was
    started in, which may be closed. If nobody shows the session, the app says so instead of bringing a
    wrong window forward.
69. **Ghostty by terminal device, VS Code and Cursor by project.** Ghostty has the device since 1.4. In 1.3
    the folder decides, only when one terminal is in it. The editors have no way to name a terminal from
    outside, so their list of open windows is read, and the project around the session is opened again.
70. **Sounds are offered once, while connecting.** The switch is on but counts only with Connect. They
    were off and hidden in Settings, so nobody would have found them.
71. **"Something else" is always the last choice.** Claude Code leaves it out of the options it sends and
    expects the asker to add it. The text goes back as the answer itself.
72. **An offered update goes on top of other windows.** Sparkle opens it behind the app in front when the
    app has no Dock icon, and the update from 1.0.0 went unseen that way. It takes the keyboard only when
    the owner asked for the check. `--update quietly` tests it against the real feed, on a visible screen.
73. **External displays can be left without a deck, all or none.** The switch is on, so nothing changes for
    anyone who has the app. With the lid closed the deck stays on the main display, or it could not be
    reached. A choice per display would need a list of displays that come and go, and nobody asked for one.
74. **Displays without a notch get one drawn at the edge**, at the owner's request after seeing the floating
    pill on a real display. One outline for every display also removed the pill's own shape and its gap.
75. **The deck is solid black while it moves and turns to glass afterwards.** Its surface used to change from
    a black shape to glass while opening, so instead of growing it faded in at full size, and the closed
    notch slid aside as the window grew. Frames were up to 53 ms apart on a real external display. `--motion`
    films it on every display; look at that after any change to opening, pages or closing.
76. **No haptic feedback.** The owner tried it and did not like it. The switch in Settings is gone too.
77. **Check for Updates is in Settings too.** On a full menu bar the notch hides the app's icon, and its menu
    was the only place with the command. The deck itself always leads to Settings.
78. **What moves bounces, and clearly.** The owner asked for smoother motion with a bounce, saw a preview that went
    5% past, and asked for more. Opening now goes 12% past, pages 15%, live info 16%, buttons 23%. The deck still
    reaches its size as fast as before. Closing goes 6% past, because the window lies over the menu bar until it is
    done: that wait went from 320 to 520 ms. The window got 32 pt more room on each side, all of it clear. Colors
    keep a plain ease, and Reduce Motion keeps its fades.
    Filmed on the built-in display: 11% past on opening, 14% on pages, 5 to 6% on closing.
    What a card swaps while its page resizes fades in 200 ms instead: springs rest late, and until then the old
    text field took the next key press. The self-test caught it.
79. **The panel never sets `ignoresMouseEvents` to false.** Setting it at all, even to false, makes macOS give the
    window every click in its clear part too, so the room around the deck blocked the apps under it. Left alone,
    clicks reach them from about 10 pt beside the deck, where its shadow has faded. `--motion` checks it.
80. **Downloads are counted by GitHub, and nothing else is.** `scripts/stats.py` shows them with the views of the
    project page. The app and the website stay without analytics, as the README promises. The numbers are kept in
    `~/Library/Application Support/NotchDeck Stats`, because GitHub forgets views after 14 days.
81. **The gear is on every page, at the end of the page pill.** It was only on Home, which is not there when a
    single card is on, so then the deck did not lead to Settings at all. In the page pill it stays in one place.
    It is a button, not a page: a thin line sets it apart, and Command-1 to 9 skip it. It opens Settings at the
    card in front, and the deck closes, or it would lie over the window.
82. **The README shows the real app on film.** At the owner's request, after the README of Freefall. `--showcase` films
    the deck with made-up data in front of scenes in the website's colors, and `tools/showcase/make.sh` makes that and
    the pictures in `docs/showcase` again after a change. It is an animated WebP of 2 MB, as a GIF has only 256 colors.
    The badges say only what is checked or fixed: the check on `main`, release, licence, macOS, chip and language.
83. **The deck sits in a space of its own**, made with private SkyLight calls. A window that joins all spaces is drawn at
    the top of Mission Control and again in the picture of each desktop, and it slides away on the way to a full-screen
    app. The public flags do not help: without `stationary` Show Desktop throws the deck off the screen, just when a file
    is to be dragged to it. The space has the level of ordinary ones, or the deck would cover its own menus. Without the
    calls the deck is the ordinary window it was. The protocol is in the shell, like the look at full-screen windows,
    because the shell may not import Services.
84. **An agent whose hooks start a program that is gone is not called connected.** Hooks hold the app's full path and say
    nothing when it is not there, so after moving the app Claude Code just never showed up, while the page said "No agents
    running". The card now says so under the notch at launch and offers Reconnect. It does not repair the file by itself:
    the owner sees every change to it first.
85. **An addon is a card with an install step, not code loaded later.** Loading code into a running app needs a stable
    interface and a signature, and public builds have none that macOS trusts. The code is small, the models are not, so
    only those are downloaded. The registry treats installing as one more phase. What is on disk decides, so the saved
    settings did not change.
86. **The light has a window of its own.** The deck's window takes clicks wherever something is drawn (79), so a glow in
    it would block the menu bar around the notch. The second window ignores the pointer. It is hidden while the deck is
    open.
87. **Pilot is a mock and stays out of release builds.** People would install an agent that does nothing. It marks itself
    as a demo, uses no microphone and no network, and asks for no permission. Its models are made-up files of a few bytes.
88. **Pilot has ⌃⌥P**, because ⌃⌥A belongs to Agents and macOS uses ⌃⌥Space to switch keyboards. The shortcut does not
    open the deck: it starts listening, and stops Pilot at any time.
89. **The pet is made in code and drawn live by RealityKit.** Its eyes follow the pointer, which a film made beforehand
    cannot do. It is one turned shape and a few balls, so there is no model file. Drawing it takes 7 to 10% CPU and over
    100 MB, so it exists only while it is out.
90. **The pet rests while nothing changes.** Four seconds after a change it goes back in, and the next change brings it
    out. Drawing fewer frames would make it stutter and still cost something. The light and live info stay, so nothing
    is missed. Only listening keeps it out, because then it is what you talk to.
91. **Settings has a sidebar with a page per card.** One long page had to be scrolled past every card to reach the last,
    and each addon would make it longer. All Cards keeps what the long page was good at: every switch in one place.
    Settings opens where it was left, as Apple advises, and from the gear at the card in front.
92. **A card says the mood, the owner chooses the light.** The effect and the pet were Pilot's own settings, so every new
    addon would have brought its own copy. What was chosen in Pilot's debug builds is not carried over: it was never
    released, and Core would have had to know Pilot's file.
93. **Settings warns about a taken shortcut only when macOS says so.** Two apps may register the same keys, and both are told
    it worked, so the old log line about it could never appear. Asking for the keys exclusively is refused only when the
    other app asked that way too, which few do. Tested between two programs. macOS does list its own shortcuts. So a
    missing warning proves nothing, and the way out is to change the shortcut.
94. **A shortcut needs two of ⌃ ⌥ ⌘.** With one, ⌘C or é would stop working in every app.
95. **A failed download starts over.** The mockup promised to go on from where it stopped. An addon leaves nothing behind
    when it fails, so Settings says that instead. Going on belongs to the real Pilot, where 4 GB matters.
