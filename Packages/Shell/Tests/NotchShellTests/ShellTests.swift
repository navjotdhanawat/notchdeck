import NotchCore
import NotchDesign
import SwiftUI
import Testing
@testable import NotchShell

@Observable final class StubCard: NotchCard {
    let id: CardID
    let title: String
    let summary = "A stub."
    let icon = "star"
    let accent = Color.red
    var widgetWidth: WidgetWidth?
    var live: LiveInfo?
    var light: NotchLight?
    let asks: Bool
    var closes = 0
    init(_ id: CardID, widget: WidgetWidth? = nil, asks: Bool = false) {
        self.id = id; title = id.rawValue; widgetWidth = widget; self.asks = asks
    }
    var requiredPermissions: [any Permission] { asks ? [Ask()] : [] }
    func start() async throws {}
    func stop() {}
    func deckClosed() { closes += 1 }
    func expanded(_ placement: CardPlacement) -> some View { Text(title) }
    struct Ask: Permission {
        let name = "Test", reason = "Test.", settingsURL: URL? = nil
        func status() async -> PermissionStatus { .denied }
        func request() async -> PermissionStatus { .denied }
    }
}

func running(_ cards: [any NotchCard], off: [CardID] = []) async -> CardRegistry {
    let registry = CardRegistry(cards: cards)
    registry.startCards()
    for id in off { registry.turnOff(id) }
    for _ in 0..<200 where registry.cards.contains(where: { registry.phase(of: $0.id) == .starting }) {
        try? await Task.sleep(for: .milliseconds(5))
    }
    return registry
}

@Observable final class StubAddon: AddonCard {
    let id: CardID = "addon", title = "Addon", summary = "An addon.", icon = "star"
    let accent = Color.red, downloadSize: Int64 = 1
    var isInstalled = false
    let widgetWidth: WidgetWidth? = .flexible
    func install(_ report: @escaping @MainActor (InstallProgress) -> Void) async throws { isInstalled = true }
    func uninstall() throws { isInstalled = false }
    func start() async throws {}
    func stop() {}
    func expanded(_ placement: CardPlacement) -> some View { Text(title) }
}

let notch = NotchGeometry(width: 185, height: 32, hasNotch: true)

struct WindowSpaceTests {
    @Test func withoutThePrivateCallsTheDeckStaysAnOrdinaryWindow() {
        let panel = DeckPanel()
        #expect(!SystemWindowSpace(framework: "/nothing/here").hold(panel))
        #expect(panel.collectionBehavior.isSuperset(of: [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]))
    }
}

struct LightingTests {
    private struct NoSpace: WindowSpace { func hold(_ window: NSWindow) -> Bool { false } }

    @Test func restsWhileNothingChanges() async {
        let card = StubCard("a")
        let lighting = NotchLighting(registry: await running([card]), space: NoSpace()) { nil }
        lighting.start()
        defer { lighting.stop() }
        try? await Task.sleep(for: .milliseconds(50))
        #expect(lighting.updates <= 2)
        card.light = NotchLight(.aurora, .working)
        try? await Task.sleep(for: .milliseconds(50))
        card.light = nil
        try? await Task.sleep(for: .milliseconds(50))
        #expect(lighting.updates <= 8 && lighting.light == nil)
    }
}

struct GeometryTests {
    @Test func readsTheNotchFromTheScreen() {
        let left = CGRect(x: 0, y: 950, width: 663.5, height: 32), right = CGRect(x: 848.5, y: 950, width: 663.5, height: 32)
        #expect(NotchGeometry(screenWidth: 1512, left: left, right: right, topInset: 32) == notch)
    }

    @Test func usesThePillWithoutANotch() {
        #expect(NotchGeometry(screenWidth: 1920, left: nil, right: nil, topInset: 0) == .drawn)
        #expect(NotchGeometry(screenWidth: 100, left: CGRect(x: 0, y: 0, width: 60, height: 9), right: CGRect(x: 60, y: 0, width: 60, height: 9), topInset: 9) == .drawn)
    }

    @Test func externalDisplaysCanBeLeftOut() {
        func shown(_ all: [String], _ onExternal: Bool) -> [String] { DeckShell.shown(all, onExternal: onExternal) { $0 == "built-in" } }
        #expect(shown(["monitor", "built-in"], true) == ["monitor", "built-in"])
        #expect(shown(["monitor", "built-in"], false) == ["built-in"])
        #expect(shown(["main", "second"], false) == ["main"], "with the lid closed there is still one")
        #expect(shown([], false).isEmpty)
    }

    @Test func fullScreenIsAWindowOfTheDisplaysSize() {
        let display = CGRect(x: 1512, y: 0, width: 1920, height: 1080)
        #expect(FullScreen.covers(display, windows: [CGRect(x: 0, y: 0, width: 10, height: 10), display]))
        #expect(!FullScreen.covers(display, windows: [display.insetBy(dx: 0, dy: 12)]))
    }
}

struct PageTests {
    @Test func orderWrapsAndSkipsCardsThatAreOff() async {
        let registry = await running([StubCard("a"), StubCard("b"), StubCard("c")], off: ["b"])
        let model = DeckModel(registry: registry, geometry: notch)
        #expect(model.pages == [.home, .card("a"), .card("c")])
        model.step(-1)
        #expect(model.page == .card("c"))
        model.step(1)
        #expect(model.page == .home)
        model.show(number: 2)
        #expect(model.page == .card("a"))
        model.show(number: 7)
        model.show(.card("b"))
        #expect(model.page == .card("a"))
    }

    @Test func aCardTurnedOffLeavesItsPage() async {
        let registry = await running([StubCard("a"), StubCard("b")])
        let model = DeckModel(registry: registry, geometry: notch)
        model.show(.card("b"))
        registry.turnOff("b")
        #expect(model.pages == [.card("a")])
        #expect(model.page == .card("a"))
        model.step(1)
        #expect(model.page == .card("a"))
    }

    @Test func aCardThatNeedsPermissionIsOfferedUntilDecided() async {
        let registry = await running([StubCard("a"), StubCard("b", widget: .flexible, asks: true)])
        let model = DeckModel(registry: registry, geometry: notch)
        #expect(model.pages.contains(.card("b")))
        #expect(model.widgetCards.map(\.id) == ["b"])
        registry.turnOff("b")
        #expect(!model.pages.contains(.card("b")))
        #expect(model.widgetCards.isEmpty)
    }

    @Test func anAddonHasNoPageUntilItIsInstalled() async {
        let registry = await running([StubCard("a"), StubCard("b"), StubAddon()])
        let model = DeckModel(registry: registry, geometry: notch)
        #expect(model.pages == [.home, .card("a"), .card("b")] && model.widgetCards.isEmpty)
        registry.turnOn("addon")
        #expect(model.pages.contains(.card("addon")), "its page shows how far the download is")
        for _ in 0..<200 where registry.phase(of: "addon") != .running { try? await Task.sleep(for: .milliseconds(5)) }
        registry.uninstall("addon")
        #expect(!model.pages.contains(.card("addon")))
    }

    @Test func homePutsStretchingWidgetsFirst() async {
        let registry = await running([StubCard("files", widget: .fixed(52)), StubCard("none"),
                                      StubCard("media", widget: .flexible), StubCard("calendar", widget: .fixed(208))])
        #expect(DeckModel(registry: registry, geometry: notch).widgetCards.map(\.id) == ["media", "calendar", "files"])
    }

    @Test func everyOrdinaryPageHasOneHeight() async {
        let model = DeckModel(registry: await running([StubCard("a", widget: .flexible), StubCard("b")]), geometry: notch)
        var heights: Set<CGFloat> = [model.pageSize.height]
        for page in model.pages { model.show(page); heights.insert(model.pageSize.height) }
        #expect(heights == [216], "or the page pill moves away from the pointer")
    }

    @Test func liveInfoShapesTheClosedNotch() async {
        let card = StubCard("a")
        let model = DeckModel(registry: await running([card]), geometry: notch)
        #expect(model.look == .idle)
        card.live = LiveInfo(urgency: 1, label: "x")
        #expect(model.look == .beside)
        #expect(model.size(of: .beside).width == 257)
        card.live = LiveInfo(style: .below, urgency: 1, label: "x")
        #expect(model.look == .below)
        #expect(model.size(of: .below).height == 76)
        model.geometry = .drawn
        #expect(model.size(of: .beside).width == NotchGeometry.drawn.width)
    }
}

/// A spring goes past its size for a moment. What the window has no room for would be cut off.
struct BounceTests {
    private func past(_ spring: Spring) -> CGFloat {
        CGFloat(stride(from: 0, through: 1, by: 0.001).map { spring.value(target: 1.0, time: $0) }.max() ?? 0) - 1
    }

    @Test func theOpenWindowHasRoomForIt() {
        let flares = 2 * DeckOutline.flare(look: .dropping)
        let wider = (DeckLayout.width + flares) * past(Motion.opening)
        #expect((flares + wider) / 2 <= DeckLayout.margin)
        let taller = DeckLayout.maxHeight * max(past(Motion.opening), past(Motion.paging))
        #expect(taller <= DeckLayout.margin, "the page pill moves along with the deck")
    }

    @Test func theClosedWindowHasRoomForLiveInfo() async {
        let registry = await running([StubCard("a")]), bounce = past(Motion.widening)
        for geometry in [NotchGeometry.drawn, notch] {
            let model = DeckModel(registry: registry, geometry: geometry)
            let idle = model.size(of: .idle)
            for look in [DeckModel.Look.beside, .below] {
                let size = model.size(of: look)
                let flares = DeckOutline.flare(look: look) - DeckOutline.flare(look: .idle)
                #expect(((size.width - idle.width) / 2 + flares) * bounce <= DeckLayout.bounce)
                #expect((size.height - idle.height) * bounce <= DeckLayout.bounce)
            }
        }
    }
}

struct DropZoneTests {
    let zones = [DropZone(id: "keep", title: "", detail: "", icon: "", isMain: true),
                 DropZone(id: "airdrop", title: "", detail: "", icon: ""), DropZone(id: "zip", title: "", detail: "", icon: "")]

    @Test func zonesFillTheDeck() {
        let widths = DropZoneLayout.widths(zones)
        #expect(widths == [304, 140, 140])
        #expect(DropZoneLayout.widths(Array(zones.dropFirst())) == [298, 298])
    }

    @Test(arguments: [(0.0, "keep"), (300, "keep"), (400, "airdrop"), (540, "zip"), (640, "zip")])
    func everyPointHasOneZone(x: Double, id: String) { #expect(DropZoneLayout.zone(at: x, in: zones) == id) }

    @Test func outsideHasNone() {
        #expect(DropZoneLayout.zone(at: -1, in: zones) == nil)
        #expect(DropZoneLayout.zone(at: 641, in: zones) == nil)
        #expect(DropZoneLayout.zone(at: 100, in: []) == nil)
    }
}
