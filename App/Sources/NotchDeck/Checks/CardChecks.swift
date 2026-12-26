import AppKit
import FilesCard
import NotchCore
import NotchServices
import NotchShell

/// The real cards in a real deck, with made-up data.
struct CardChecks {
    let report: Report
    let shots: URL?

    func run() async {
        let demo = Demo()
        defer { demo.cleanUp() }
        let registry = CardRegistry(cards: CardCatalog.cards(storage: demo.storage, services: demo.services), storedIn: demo.storage)
        registry.startCards()
        let shell = DeckShell(registry: registry, followsPointer: false)
        shell.start()
        defer { registry.stopCards(); shell.stop() }
        guard let deck = shell.decks.first(where: { $0.model.geometry.hasNotch }) ?? shell.decks.first else { return }
        report.context = { "\(deck.model.phase), last closed by: \(deck.closeReason), page \(deck.model.page), phases \(registry.cards.map { "\($0.id.rawValue): \(registry.phase(of: $0.id))" })" }
        report.check("cards without permissions start by themselves", await until { registry.phase(of: "files") == .running })
        await files(deck, demo: demo)
        await clipboard(deck, demo: demo)
        await media(deck, demo: demo)
        await levels(deck, demo: demo)
        await calendar(deck, demo: demo)
        await agents(deck, demo: demo)
        await settings(registry)
        await oneCard(shell, deck)
    }

    /// With one card on there are no pages to choose, so the page pill holds the gear alone.
    private func oneCard(_ shell: DeckShell, _ deck: DeckController) async {
        let registry = deck.model.registry
        for card in registry.cards where card.id != "files" { registry.turnOff(card.id) }
        var opened: [CardID?] = []
        shell.openSettings = { opened.append($0) }
        deck.open()
        await pause(700)
        await shoot(deck, "one-card", over: true)
        let height = deck.model.pageCard?.pageSize.height ?? 0
        DeckInput(deck: deck).click(at: 320, fromTop: height + 24)
        report.check("with one card the gear is still there", await until { opened == ["files"] } && deck.model.pages.count == 1)
    }

    /// The gear on a page leads to that card's page in Settings.
    private func settings(_ registry: CardRegistry) async {
        let shortcuts = Shortcuts(registry: registry)
        let settings = SettingsWindow(registry: registry, shortcuts: shortcuts, general: [SettingSwitch("Open at login", isOn: { false }, set: { $0 })])
        // The first click on the gear makes the window and names the card at once.
        settings.go(to: "clipboard")
        let window = settings.make()
        window.orderFrontRegardless()
        defer { window.close() }
        report.context = { "titled \(window.title), shortcut \(shortcuts.shortcut(of: "clipboard")?.label ?? "none")" }
        report.check("a new Settings window opens at the card", await until { window.title == "Clipboard" })
        for card in registry.cards {
            settings.go(to: card.id)
            await pause(300)
            if let shots { Capture.save(window, to: shots.appending(path: "settings-\(card.id.rawValue).png")) }
            report.check("Settings has a page for \(card.title)", window.title == card.title)
        }
        settings.go(to: nil)
        report.check("and stays where it was left", window.title == registry.cards.last?.title)

        settings.goToAllCards()
        await pause(400)
        if let shots { Capture.save(window, to: shots.appending(path: "settings-cards.png")) }
        // The first row's switch.
        let first = registry.installedCards[0]
        window.click(at: 747, fromTop: 74)
        report.check("All Cards turns a card off", await until { registry.phase(of: first.id) == .off })
        window.click(at: 747, fromTop: 74)
        report.check("and on again", await until { registry.phase(of: first.id) == .running })

        settings.go(to: "clipboard")
        await pause(400)
        func record(_ code: UInt16, _ key: String, _ flags: NSEvent.ModifierFlags) async {
            for x in stride(from: 690.0, to: 740, by: 10) where !shortcuts.isRecording { window.click(at: x, fromTop: 164); await pause(60) }
            if let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                            context: nil, characters: key, charactersIgnoringModifiers: key, isARepeat: false, keyCode: code) { NSApp.postEvent(event, atStart: false) }
            await pause(200)
        }
        await record(8, "c", .command)
        report.check("Command-C is not taken from other apps", shortcuts.isRecording && !shortcuts.isChanged("clipboard"))
        await record(0, "a", [.control, .option])
        report.check("nor the shortcut of another card", shortcuts.isRecording && !shortcuts.isChanged("clipboard"))
        if let shots { Capture.save(window, to: shots.appending(path: "settings-recording.png")) }
        await record(8, "c", [.control, .command])
        report.check("new keys are kept", !shortcuts.isRecording && shortcuts.shortcut(of: "clipboard")?.label == "⌃⌘C")
        await record(53, "\u{1B}", [])
        report.check("Escape keeps what was there", !shortcuts.isRecording && shortcuts.shortcut(of: "clipboard")?.label == "⌃⌘C")
    }

    private func agents(_ deck: DeckController, demo: Demo) async {
        let registry = deck.model.registry, input = DeckInput(deck: deck)
        let before = try? Data(contentsOf: demo.agentHooks.settings)
        report.check("Agents listens without asking for anything", registry.phase(of: "agents") == .running)
        deck.open(.card("agents"))
        await pause(600)
        await shoot(deck, "agents-connect")
        input.click(at: 572, fromTop: 114)
        await pause(700)
        await shoot(deck, "agents-change")
        report.check("the change to an agent's settings is shown before it is made",
                     deck.model.pageCard?.pageSize.height == 280 && (try? Data(contentsOf: demo.agentHooks.settings)) == before)
        input.click(at: 580, fromTop: 252)
        report.check("and made after a yes", await until { (try? String(contentsOf: demo.agentHooks.settings, encoding: .utf8))?.contains("notchdeck-hook") == true })
        await pause(500)
        await shoot(deck, "agents-none")
        deck.close("test")
        // The app was moved, so the hooks start a program that is not there.
        let connected = demo.agentHooks.settings, good = try? String(contentsOf: connected, encoding: .utf8)
        try? good?.replacing("/Applications/NotchDeck.app", with: "/Applications/Gone.app").write(to: connected, atomically: true, encoding: .utf8)
        report.check("hooks of an app that was moved are found", await demo.agentHooks.connection(to: .claude) == .lost)
        deck.open(.card("agents"))
        await pause(600)
        await shoot(deck, "agents-lost")
        deck.close("test")

        let socket = demo.storage.appending(path: "agents.sock")
        let shop = DemoAgent(socket: socket), site = DemoAgent(socket: socket, session: "two", folder: "/Users/sam/Code/website")
        let mode = (try? FileManager.default.attributesOfItem(atPath: socket.path)[.posixPermissions]) as? Int
        report.check("only this account can use the socket", mode == 0o600)
        demo.calendars.clear()
        demo.player.isRunning = false
        demo.player.announce(.quit)
        // The app is too busy to look for a moment. The hook must not leave before its message was read.
        let early = shop.send("UserPromptSubmit", ["prompt": "Fix the checkout total when a coupon is used"])
        usleep(700_000)
        report.check("a hook stays until its message was read", early.isRunning)
        report.check("a working agent shows beside the notch", await until(4) { registry.liveCard?.id == "agents" && deck.model.look == .beside })
        await pause(300)
        await shoot(deck, "closed-agents")
        shop.send("UserPromptSubmit", ["prompt": "<agent-message from=\"a0d0\">\nLook at the brief\n</agent-message>"])
        await pause(300)
        shop.send("PreToolUse", ["tool_name": "Bash", "tool_input": ["command": "B=/Users/sam/Code; sed -n 28,112p $B/BRIEF.md", "description": "Read the middle of the brief"]])
        deck.open(.home)
        await pause(600)
        await shoot(deck, "home-one-agent", over: true)
        let low = deck.model.look
        deck.model.show(.card("agents"))
        await pause(500)
        await shoot(deck, "agents-one", over: true)
        // From here on the hooks are right again.
        try? good?.write(to: connected, atomically: true, encoding: .utf8)
        deck.model.show(.home)
        deck.model.show(.card("agents"))
        await pause(500)
        report.check("the page pill stays where it is", deck.model.look == low)
        site.send("UserPromptSubmit", ["prompt": "Add a pricing page"], agent: "codex")
        await pause(400)
        await shoot(deck, "agents-two")
        deck.close("test")
        site.send("PreToolUse", ["tool_name": "Bash", "tool_input": ["command": "npm run build"]], agent: "codex")
        shop.send("PreToolUse", ["tool_name": "Edit", "tool_input": ["file_path": "/Users/sam/Code/shop/src/cart.ts"]])

        let rule: [String: Any] = ["type": "addRules", "behavior": "allow", "destination": "localSettings", "rules": [["toolName": "Bash", "ruleContent": "npm test:*"]]]
        let command = shop.ask("Bash", ["command": "npm test -- --run src/cart.test.ts", "description": "Run the cart tests"], suggestions: [rule])
        report.check("a question drops below the notch without taking the keyboard", await until(4) { deck.model.look == .below } && !deck.panel.isKeyWindow)
        await pause(400)
        await shoot(deck, "agents-asks")
        deck.open()
        report.check("opening the deck then goes to the question", deck.model.page == .card("agents"))
        await pause(600)
        await shoot(deck, "agents-command")
        report.check("the hook waits", command.isRunning)
        deck.panel.makeKey()
        input.press(.digit(1))
        report.check("1 allows it and the hook prints that", await until(4) { !command.isRunning } && command.output.contains(#""behavior":"allow""#))

        let edit = shop.ask("Edit", ["file_path": "/Users/sam/Code/shop/src/cart.ts", "old_string": "const total = sum(items)\nreturn total",
                                     "new_string": "const total = sum(items) - discount(coupon)\nreturn Math.max(total, 0)"])
        report.check("the next question comes forward", await until(4) { deck.model.pageCard?.badge == 1 })
        await pause(600)
        await shoot(deck, "agents-edit")
        input.press(.digit(3))
        report.check("3 denies", await until(4) { !edit.isRunning } && edit.output.contains(#""behavior":"deny""#))

        let question = shop.ask("AskUserQuestion", ["questions": [["question": "How should a total below zero show?", "header": "Total", "multiSelect": false, "options": [
            ["label": "As zero", "description": "The customer never sees a negative price"], ["label": "As store credit", "description": "Keeps the rest for next time"],
            ["label": "Refuse the coupon", "description": "Shows why it cannot be used"]]]]])
        _ = await until(4) { deck.model.pageCard?.badge == 1 }
        await pause(600)
        await shoot(deck, "agents-question")
        input.press(.digit(2))
        report.check("a number answers a question", await until(4) { !question.isRunning } && question.output.contains("As store credit"))

        let own = shop.ask("AskUserQuestion", ["questions": [["question": "Which color should the button have?", "header": "Color", "multiSelect": false, "options": [
            ["label": "Green", "description": "Like the other buttons"], ["label": "Black", "description": "Stands out more"]]]]])
        _ = await until(4) { deck.model.pageCard?.badge == 1 }
        await pause(600)
        input.press(.digit(3))
        await pause(300)
        input.type("amber 12")
        await pause(200)
        await shoot(deck, "agents-own-answer")
        report.check("digits typed into an answer choose nothing", own.isRunning)
        input.press(.enter)
        report.check("an answer in own words goes back", await until(4) { !own.isRunning } && own.output.contains(#":"amber 12""#))

        let plan = shop.ask("ExitPlanMode", ["plan": "## Coupons\n1. Take the discount off in `cart.ts`\n2. Never go below zero\n3. Test one, two and expired coupons\n4. Show the discount as its own line"])
        _ = await until(4) { deck.model.pageCard?.badge == 1 }
        await pause(600)
        await shoot(deck, "agents-plan")
        input.press(.digit(2))
        await pause(300)
        input.type("start with a test")
        await pause(200)
        await shoot(deck, "agents-feedback")
        input.press(.enter)
        report.check("a plan goes back with what should change", await until(4) { !plan.isRunning } && plan.output.contains("start with a test"))

        let answered = shop.ask("Bash", ["command": "git push"])
        _ = await until(4) { deck.model.pageCard?.badge == 1 }
        shop.send("PostToolUse", ["tool_name": "Bash", "tool_input": ["command": "git push"]])
        report.check("a question answered in the agent's window goes away", await until(4) { deck.model.pageCard?.badge == 0 })
        answered.kill()
        let gone = shop.ask("Bash", ["command": "git pull"])
        _ = await until(4) { deck.model.pageCard?.badge == 1 }
        gone.kill()
        report.check("so does one whose hook was ended", await until(4) { deck.model.pageCard?.badge == 0 })
        site.send("Stop", ["last_assistant_message": "The pricing page is ready."], agent: "codex")
        shop.send("PreToolUse", ["tool_name": "Bash", "tool_input": ["command": "npm test"]])
        let soon = Date.now.timeIntervalSince1970 + 9000
        let used: [String: Any] = ["rate_limits": ["five_hour": ["used_percentage": 38, "resets_at": soon], "seven_day": ["used_percentage": 91.2, "resets_at": soon + 90_000]], "cwd": "/secret"]
        let line = shop.status(used, pass: true)
        report.check("a status line that was there gets its input unchanged", await until(4) { !line.isRunning } && line.output.contains("/secret"))
        let quiet = shop.status(used)
        report.check("and ours alone prints nothing", await until(4) { !quiet.isRunning } && quiet.output.isEmpty && quiet.status == 0)
        await pause(700)
        await shoot(deck, "agents")
        input.click(at: 200, fromTop: 60)
        report.check("a click on an agent shows its window", await until { demo.opener.opened.count == 1 } && demo.opener.opened[0].variables == ["TERM_PROGRAM": "Demo"])
        shop.send("Stop", ["last_assistant_message": "The tests run.", "background_tasks": [["id": "x", "type": "shell", "status": "running", "description": "Run all tests"]]])
        let isRunning = { registry.card("agents")?.live?.label.contains("Still running: Run all tests") == true }
        report.check("a turn with work in the background is not called done", await until(4, isRunning))
        deck.open(.card("agents"))
        await pause(600)
        await shoot(deck, "agents-background")
        deck.open(.home)
        deck.model.show(.home)
        await pause(600)
        await shoot(deck, "home-agents")
        let left = shop.ask("Bash", ["command": "ls"])
        _ = await until(4) { registry.card("agents")?.badge == 1 }
        registry.turnOff("agents")
        report.check("turning the card off hands the question back", await until(4) { !left.isRunning } && left.output.isEmpty && left.status == 0)
        let alone = shop.ask("Bash", ["command": "ls"])
        report.check("without the app a hook ends at once and says nothing", await until(1) { !alone.isRunning } && alone.output.isEmpty && alone.status == 0)
        deck.close("test")
    }

    private func files(_ deck: DeckController, demo: Demo) async {
        guard let urls = try? demo.makeFiles(), let card = deck.model.registry.card("files") else {
            return report.check("dummy files can be made", false)
        }
        let input = DeckInput(deck: deck)
        deck.open(.card("files"))
        await pause(400)
        await shoot(deck, "files-empty")
        _ = input.drag(to: 150)
        await pause(400)
        await shoot(deck, "files-drag")
        _ = input.drop(urls, at: 150)
        report.check("dropped files are kept", card.badge == 5)
        try? FileManager.default.removeItem(at: urls[4])
        await pause(300)
        input.press(.escape)
        deck.open(.card("files"), byShortcut: true)
        await pause(1500)
        await shoot(deck, "files")
        input.click(at: 160, fromTop: 90)
        await pause(200)
        input.press(.space)
        report.check("a click selects and Space previews that file", demo.previewer.previewed.map(\.lastPathComponent) == ["Lease 2027.pdf"])
        await shoot(deck, "files-selected")
        input.press(.delete)
        await pause(200)
        report.check("Delete removes the reference, not the file", card.badge == 4 && FileManager.default.fileExists(atPath: urls[1].path))
        input.press(.letter("z"), .command)
        await pause(200)
        report.check("Command-Z brings it back", card.badge == 5)
        _ = input.drag(to: 540)
        _ = input.drop([urls[0], urls[1]], at: 540)
        report.check("dropping on Zip makes and keeps a new archive", await until(8) { card.badge == 6 })
        await pause(600)
        await shoot(deck, "files-zipped")
        _ = input.drag(to: 400)
        _ = input.drop([urls[0]], at: 400)
        report.check("dropping on AirDrop hands over the file", demo.sharing.sent == 1)
        let quickLook = SystemFilePreview()
        quickLook.preview([urls[0]])
        report.check("Quick Look opens on a real file", await until { quickLook.isPreviewing })
        quickLook.closePreview()
        deck.open()
        deck.model.show(.home)
        await pause(500)
        await shoot(deck, "home")
        deck.close("test")
    }

    private func clipboard(_ deck: DeckController, demo: Demo) async {
        let registry = deck.model.registry, input = DeckInput(deck: deck)
        deck.open(.card("clipboard"))
        await pause(400)
        report.check("Clipboard waits to be turned on and has not asked", registry.phase(of: "clipboard") == .off && demo.permission.requests == 0)
        await shoot(deck, "clipboard-off")
        demo.permission.answer = .denied
        registry.turnOn("clipboard")
        report.check("a refused permission stays in its card", await until {
            if case .needsPermission(let need) = registry.phase(of: "clipboard") { need.isDenied } else { false }
        } && registry.phase(of: "files") == .running)
        await pause(300)
        await shoot(deck, "clipboard-denied")
        demo.permission.change(to: .granted)
        registry.recheckPermissions()
        report.check("it starts once access was given", await until { registry.phase(of: "clipboard") == .running })
        await pause(300)
        await shoot(deck, "clipboard-empty")

        let clips: [ClipContent] = [.files([URL(filePath: "/tmp/Lease 2027.pdf")]), .link(URL(string: "https://developer.apple.com/design")!),
                                    .image(Demo.picture(.png)), .text("Gate code is on the fridge. Ring twice and wait for Sam to come down."), .text("npm run build && npm test")]
        for clip in clips { demo.pasteboard.copy(clip); await pause(850) }
        demo.pasteboard.copy(.text("a secret"), marks: ["org.nspasteboard.ConcealedType"])
        await pause(850)
        await shoot(deck, "clipboard")
        deck.close("test")
        await pause(400)
        deck.open(.card("clipboard"), byShortcut: true)
        await pause(400)
        input.type("gate")
        await pause(300)
        await shoot(deck, "clipboard-search")
        input.press(.enter)
        await pause(300)
        report.check("the shortcut focuses search, and Return copies the match and closes",
                     demo.pasteboard.content == clips[3] && deck.model.phase == .closed)
        report.check("a concealed copy was not recorded", (try? String(contentsOf: demo.storage.appending(path: "clipboard.json"), encoding: .utf8))
            .map { $0.contains("Gate code") && !$0.contains("a secret") } == true)
    }

    private func media(_ deck: DeckController, demo: Demo) async {
        let registry = deck.model.registry, player = demo.player
        deck.open(.card("media"))
        await pause(400)
        report.check("Media has not asked for anything before Turn On", registry.phase(of: "media") == .off && player.asked == 0)
        player.answer = .denied
        registry.turnOn("media")
        report.check("a refused player leaves the other cards running", await until {
            if case .needsPermission(let need) = registry.phase(of: "media") { need.isDenied } else { false }
        } && registry.phase(of: "clipboard") == .running)
        await pause(300)
        await shoot(deck, "media-denied")
        player.status = .granted
        registry.recheckPermissions()
        report.check("Media starts once it was allowed", await until { registry.phase(of: "media") == .running })
        await pause(600)
        await shoot(deck, "media")
        deck.open()
        deck.model.show(.home)
        await pause(500)
        await shoot(deck, "home-media")
        deck.close("test")
        report.check("a playing song shows beside the notch", await until { deck.model.look == .beside })
        await pause(500)
        await shoot(deck, "closed-media")
        player.song?.isPlaying = false
        player.announce(.changed)
        report.check("pausing in the player clears the notch", await until { deck.model.look == .idle })
        player.isRunning = false
        player.announce(.quit)
        deck.open(.card("media"))
        await pause(500)
        await shoot(deck, "media-nothing")
        deck.close("test")
    }

    private func levels(_ deck: DeckController, demo: Demo) async {
        await pause(400)
        demo.volume.setLevel(0.6)
        report.check("a volume change shows under the notch", await until { deck.model.look == .below })
        await pause(400)
        await shoot(deck, "volume")
        report.check("and leaves again", await until(3) { deck.model.look == .idle })
        demo.brightness.setLevel(0.5)
        report.check("so does a brightness step", await until { deck.model.look == .below })
        await pause(400)
        await shoot(deck, "brightness")
        _ = await until(3) { deck.model.look == .idle }
        deck.open(.card("levels"))
        await pause(500)
        await shoot(deck, "levels")
        DeckInput(deck: deck).click(at: 320, fromTop: 108)
        report.check("clicking the slider sets the volume", await until { abs((demo.volume.volume?.level ?? 0) - 0.6) > 0.02 })
        deck.close("test")
    }

    private func calendar(_ deck: DeckController, demo: Demo) async {
        let registry = deck.model.registry, input = DeckInput(deck: deck)
        report.check("Calendar has not asked for anything before Turn On",
                     registry.phase(of: "calendar") == .off && demo.calendarPermission.requests == 0)
        demo.calendarPermission.answer = .denied
        registry.turnOn("calendar")
        report.check("refused calendars stay in their card", await until {
            if case .needsPermission(let need) = registry.phase(of: "calendar") { need.isDenied } else { false }
        } && registry.phase(of: "levels") == .running)
        demo.calendarPermission.change(to: .granted)
        registry.recheckPermissions()
        report.check("Calendar starts once it was allowed", await until { registry.phase(of: "calendar") == .running })
        report.check("an event 12 minutes away shows beside the notch", await until {
            deck.model.look == .beside && registry.liveCard?.live?.label == "Design chat in 12 minutes"
        })
        await pause(500)
        await shoot(deck, "closed-calendar")
        deck.open(.card("calendar"))
        await pause(500)
        await shoot(deck, "calendar")
        input.click(at: 320, fromTop: 188)
        await pause(300)
        input.type("tea with kim")
        await pause(200)
        await shoot(deck, "calendar-add")
        input.press(.enter)
        report.check("Add Event takes the keyboard and Return adds the event", await until { demo.calendars.all.contains { $0.title == "tea with kim" } })
        await pause(400)
        await shoot(deck, "calendar-added")
        deck.model.show(.home)
        demo.player.isRunning = true
        demo.player.song?.isPlaying = true
        demo.player.announce(.changed)
        await pause(700)
        await shoot(deck, "home-full")
        demo.calendars.clear()
        await pause(700)
        deck.model.show(.card("calendar"))
        await pause(400)
        await shoot(deck, "calendar-clear")
        deck.close("test")
    }

    private func shoot(_ deck: DeckController, _ name: String, over page: Bool = false) async {
        guard let file = shots?.appending(path: name + ".png") else { return }
        // CLEAR_SHOTS leaves out the wallpaper, for the website.
        if ProcessInfo.processInfo.environment["CLEAR_SHOTS"] == nil { await Capture.glass(deck.panel, over: page, to: file) } else { Capture.save(deck.panel, to: file) }
    }
}
