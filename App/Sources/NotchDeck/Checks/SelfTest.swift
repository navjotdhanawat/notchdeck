import AppKit
import NotchCore
import NotchDesign
import NotchShell

/// Drives a real deck with made-up events and checks what happened. It does not move the
/// pointer, so real hovering, swiping and dragging stay a manual check.
struct SelfTest {
    let shots: URL?
    private let report = Report()

    func run() async -> Bool {
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
        await shell(front: front)
        await CardChecks(report: report, shots: shots).run()
        return report.passed
    }

    private func shell(front: pid_t?) async {
        let one = StubCard("alpha"), two = StubCard("beta")
        let registry = CardRegistry(cards: [one, two])
        registry.startCards()
        _ = await until { registry.runningCards.count == 2 }
        let shell = DeckShell(registry: registry, followsPointer: false)
        shell.start()
        defer { shell.stop() }
        let check = report.check
        guard let deck = shell.decks.first(where: { $0.model.geometry.hasNotch }) ?? shell.decks.first else {
            return check("there is a deck", false)
        }
        let input = DeckInput(deck: deck)
        let model = deck.model
        report.context = { "phase \(model.phase), page \(model.page), last closed by: \(deck.closeReason)" }

        check("one deck per display", shell.decks.count == NSScreen.screens.count)
        check("closed window sits at the top center", abs(deck.panel.frame.midX - input.screenFrame.midX) <= 1
              && deck.panel.frame.maxY == input.screenFrame.maxY && deck.panel.frame.height < 40)

        input.pointer(inside: true)
        await pause(80)
        check("a brief pass does not open it", model.phase == .closed)
        check("hovering opens it", await until { model.phase == .open })
        await pause(400)
        check("opening by hover does not take the keyboard", !deck.panel.isKeyWindow)
        if let shots { await Capture.glass(deck.panel, to: shots.appending(path: "shell-home.png")) }

        input.swipe(-260); check("one long swipe moves one page", model.page == .card("alpha"))
        input.swipe(60); check("swiping back returns", model.page == .home)
        input.press(.right); check("Right goes to the next page", model.page == .card("alpha"))
        input.press(.left); input.press(.left); check("Left wraps around", model.page == .card("beta"))
        input.press(.digit(1), .command); check("Command-1 shows Home", model.page == .home)
        // The menu's icon can be behind the notch, so Settings has to have the command too.
        check("Settings can check for updates", await updatesFromSettings(registry, shot: shots?.appending(path: "shell-settings.png")))
        input.press(.digit(7), .command); check("Command-7 has no page and does nothing", model.page == .home)
        input.press(.digit(2), .command); check("a card hears that its page appeared", one.appearances.last == false)

        var opened: [CardID?] = []
        shell.openSettings = { opened.append($0) }
        await pause(400)
        // From the right end of the page pill inward. The first thing that answers must be the gear.
        for x in stride(from: 460.0, to: 320, by: -6) where opened.isEmpty { input.click(at: x, fromTop: 240); await pause(20) }
        check("the gear opens Settings at the card in front", await until { opened == ["alpha"] })
        check("and the deck makes room for it", model.phase == .closed)
        _ = await until { deck.panel.frame == deck.closedFrame }
        deck.open(.home, byShortcut: true)
        input.press(.letter(","), .command); check("Command-comma on Home opens Settings at the top", opened.count == 2 && opened[1] == nil)
        _ = await until { deck.panel.frame == deck.closedFrame }
        deck.open(.card("alpha"))
        await pause(400)

        input.pointer(x: 0, fromTop: 240)
        input.pointer(x: 0, fromTop: 280)
        let reachesFurther = deck.panel.frame.height > 280
        check("moving below the page pill closes it, though the window reaches further", await until { model.phase == .closed } && reachesFurther)
        input.pointer(x: 0, fromTop: 270)
        await pause(300)
        check("a pointer resting there does not open it again", model.phase == .closed)
        _ = await until { deck.panel.frame == deck.closedFrame }
        input.pointer(x: 0, fromTop: 0)
        check("the very top edge opens it", await until { model.phase == .open })
        input.pointer(x: 0, fromTop: 100)
        await pause(300)

        deck.panel.makeKey()
        await pause(100)
        check("a click can give the deck the keyboard", deck.panel.isKeyWindow)
        check("the front app never changed", NSWorkspace.shared.frontmostApplication?.processIdentifier == front)
        input.press(.escape)
        check("Escape closes it", model.phase == .closed)
        check("closing gives the keyboard back", !deck.panel.isKeyWindow)
        check("the window shrinks to the notch again", await until { deck.panel.frame == deck.closedFrame })

        deck.open(.card("beta"), byShortcut: true)
        check("a card's shortcut opens its page with the keyboard", model.page == .card("beta")
              && deck.panel.isKeyWindow && two.appearances.last == true)
        await pause(300)
        input.focusFirstField()
        input.press(.right)
        check("arrow keys stay in a text field", model.page == .card("beta"))
        input.pointer(inside: true); input.pointer(inside: false)
        await pause(600)
        check("leaving does not interrupt typing", model.phase == .open)
        input.press(.escape)
        check("Escape closes it from a text field", model.phase == .closed)
        await pause(500)

        check("a file drag shows the zones", input.drag(to: 150) && model.phase == .dropping)
        check("left is the main zone", input.hoveredZone == "one")
        _ = input.drag(to: 400); check("center is the second", input.hoveredZone == "two")
        _ = input.drag(to: 540); check("right is the third", input.hoveredZone == "three")
        check("a drop reaches the card and shows it", input.drop([URL(filePath: "/nonexistent/dummy.txt")], at: 400)
              && one.dropped.count == 1 && one.dropped[0].zone == "two" && model.page == .card("alpha"))
        input.pointer(inside: false)
        check("leaving closes it", await until { model.phase == .closed })

        registry.turnOff("alpha"); registry.turnOff("beta")
        check("without a card for files, a drag is refused", !input.drag(to: 150) && model.phase == .closed)
        registry.turnOn("alpha"); registry.turnOn("beta")
        _ = await until { registry.runningCards.count == 2 }
        await pause(400)

        input.swipeDown()
        check("swiping down on the notch opens it", model.phase == .open)
        deck.close("test")
        _ = await until { deck.panel.frame == deck.closedFrame }

        let idle = deck.panel.frame
        one.live = LiveInfo(urgency: 1, label: "Playing")
        check("live info widens the closed notch", await until { deck.panel.frame.width == idle.width + (model.geometry.hasNotch ? 72 : 0) })
        two.live = LiveInfo(style: .below, urgency: 9, label: "Volume 40 percent")
        check("a more urgent change drops below it", await until { model.look == .below && deck.panel.frame.height > idle.height })
        check("without taking the keyboard", !deck.panel.isKeyWindow)
        input.pointer(inside: true)
        await pause(300)
        check("and without opening under the pointer", model.phase == .closed)
        input.pointer(inside: false)
        two.live = nil; one.live = nil
        check("and leaves again", await until { deck.panel.frame == idle })

        await light(shell, deck, one, input)

        // Reduce Motion takes a different path through the view, so run the cycle on it too.
        model.forceReduceMotion = true
        deck.open()
        input.press(.right)
        await pause(300)
        check("Reduce Motion: opens and changes page", model.phase == .open && model.page == .card("beta"))
        deck.close("test")
        check("Reduce Motion: closes to the notch", await until { deck.panel.frame == deck.closedFrame })

        // With one display this only shows that its deck survives the switch.
        shell.showsOnExternalDisplays = false
        let builtIn = NSScreen.screens.filter { CGDisplayIsBuiltin($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID ?? 0) != 0 }
        check("without external displays only the built-in one keeps its deck", shell.decks.count == max(1, builtIn.count) && shell.decks.contains { $0 === deck })
        shell.showsOnExternalDisplays = true
        check("and back on, every display has one", shell.decks.count == NSScreen.screens.count && shell.decks.contains { $0 === deck })
    }

    private func light(_ shell: DeckShell, _ deck: DeckController, _ card: StubCard, _ input: DeckInput) async {
        let check = report.check, closed = deck.panel.frame
        for effect in LightEffect.allCases {
            card.light = NotchLight(effect, .working)
            check("\(effect.rawValue) lights up behind the notch", await until { shell.light?.effect == effect && shell.lightWindow != nil }
                  && shell.lightWindow!.level.rawValue < deck.panel.level.rawValue && deck.panel.frame == closed)
        }
        guard let window = shell.lightWindow else { return check("the light has a window", false) }
        // Asked of macOS, for places all over the light. Nothing is clicked.
        let frame = window.frame
        let blocked = stride(from: 0.05, through: 0.95, by: 0.1).contains { x in stride(from: 0.05, through: 0.95, by: 0.1).contains { y in
            NSWindow.windowNumber(at: NSPoint(x: frame.minX + frame.width * x, y: frame.minY + frame.height * y), belowWindowWithWindowNumber: 0) == window.windowNumber
        } }
        check("clicks go through the light", window.ignoresMouseEvents && !blocked)
        await pause(600)
        let before = cpuSeconds()
        await pause(3000)
        let load = (cpuSeconds() - before) / 3
        print("the light uses \((load * 100).formatted(.number.precision(.fractionLength(2))))% CPU")
        check("the light costs under 1% CPU", load < 0.01)
        deck.open()
        check("the open deck has no light", await until { shell.light == nil && shell.lightWindow == nil })
        deck.close("test")
        check("and it comes back", await until { shell.lightWindow != nil })
        card.light = nil
        check("without a card that wants it, it is gone", await until { shell.light == nil && shell.lightWindow == nil })
        _ = await until { deck.panel.frame == deck.closedFrame }
    }

    private func cpuSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        return Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1_000_000
    }

    private func updatesFromSettings(_ registry: CardRegistry, shot: URL?) async -> Bool {
        var asked = 0
        let window = SettingsWindow(registry: registry, switches: [
            SettingSwitch("Open at login", isOn: { false }, set: { $0 }),
            SettingSwitch("Show on external displays", isOn: { true }, set: { $0 }),
            SettingSwitch("Check for updates every day", isOn: { false }, set: { $0 }),
        ], commands: [AppCommand("Check for Updates…") { asked += 1 }]).make()
        window.orderFrontRegardless()
        await pause(400)
        if let shot { Capture.save(window, to: shot) }
        // Clicks down the left side of the first section, where only the button does something.
        for y in stride(from: 60.0, to: 220, by: 10) where asked == 0 {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let place = NSPoint(x: 80, y: window.frame.height - y)
                if let event = NSEvent.mouseEvent(with: type, location: place, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                                  windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) { window.sendEvent(event) }
            }
            await pause(20)
        }
        let answered = await until { asked == 1 }
        window.close()
        return answered
    }
}
