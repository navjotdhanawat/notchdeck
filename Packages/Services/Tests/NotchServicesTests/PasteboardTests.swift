import AppKit
import Testing
@testable import NotchServices

/// Uses a pasteboard of its own, so the owner's clipboard is not touched.
struct PasteboardTests {
    @Test func roundTripsEveryKind() {
        let raw = NSPasteboard.withUniqueName()
        defer { raw.releaseGlobally() }
        let board = SystemPasteboard(raw)
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A])
        for content: ClipContent in [.text("hello\nthere"), .link(URL(string: "https://example.com/a?b=1")!), .image(png), .files([URL(filePath: "/tmp/a.txt"), URL(filePath: "/tmp/b.txt")])] {
            let before = board.changeCount
            board.write(content)
            #expect(board.changeCount != before)
            #expect(board.read() == content)
        }
    }

    @Test(arguments: [("https://example.com", true), (" http://a.b/c ", true), ("example.com", false), ("see https://a.b now", false),
                      ("mailto:a@b.c", false), ("https://", false), ("file:///tmp/a", false)])
    func onlyWholeWebAddressesAreLinks(text: String, isLink: Bool) { #expect((SystemPasteboard.link(in: text) != nil) == isLink) }
}
