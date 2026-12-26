import NotchCore
import NotchDesign
import SwiftUI

/// Stands in for a real card, so the shell is checked without any feature.
@Observable
final class StubCard: FileDropReceiving {
    let id: CardID
    let title: String
    let summary = "Only used by the self-test."
    let icon = "circle.fill"
    let accent = Accent.stone.color
    var live: LiveInfo?
    var light: NotchLight?
    var pet: PetPose?
    var dropped: [(zone: String, count: Int)] = []
    var appearances: [Bool] = []
    var text = ""

    init(_ id: CardID) { self.id = id; title = id.rawValue.capitalized }

    let dropZones = [
        DropZone(id: "one", title: "One", detail: "First", icon: "1.circle", isMain: true),
        DropZone(id: "two", title: "Two", detail: "Second", icon: "2.circle"),
        DropZone(id: "three", title: "Three", detail: "Third", icon: "3.circle"),
    ]
    func drop(_ files: [URL], on zone: DropZone.ID) { dropped.append((zone, files.count)) }
    func start() async throws {}
    func stop() {}
    func pageAppeared(byShortcut: Bool) { appearances.append(byShortcut) }
    func expanded(_ placement: CardPlacement) -> some View { StubPage(card: self) }
    func compact(_ slot: CompactSlot) -> some View { Circle().fill(accent).frame(width: 12, height: 12) }
}

private struct StubPage: View {
    @Bindable var card: StubCard
    var body: some View { TextField("Type", text: $card.text).textFieldStyle(.plain) }
}
