import Testing
@testable import NotchDesign

struct PaletteTests {
    @Test func knownContrastValues() {
        #expect(abs(Swatch(0xFFFFFF).contrast(with: Swatch(0x000000)) - 21) < 0.01)
        #expect(abs(Swatch(0x777777).contrast(with: Swatch(0x777777)) - 1) < 0.01)
    }

    /// A sign needs 3:1. The sidebar is gray, the pages are nearly white or nearly black.
    @Test func aWarningIsSeenInSettings() {
        for base in [Swatch(0xFFFFFF), Swatch(0xE6E6E6)] { #expect(Palette.cautionOnLight.contrast(with: base) >= 3) }
        for base in [Swatch(0x1E1E1E), Swatch(0x3A3A3A)] { #expect(Palette.cautionOnDark.contrast(with: base) >= 3) }
    }

    /// The worst case: pure white wallpaper behind the glass, then a well on top of it.
    @Test func textIsReadableOnAnyWallpaper() {
        let glass = Swatch(0xFFFFFF).mixed(with: Palette.deck, amount: Palette.glassFloor)
        for base in [Palette.deck, glass] {
            #expect(Palette.ink.contrast(with: base) >= 4.5)
            #expect(Palette.inkSoft.contrast(with: base) >= 4.5)
            #expect(Palette.ink.contrast(with: base.mixed(with: Palette.ink, amount: Palette.wellStrongOpacity)) >= 4.5)
        }
        let row = Palette.deck.mixed(with: Palette.ink, amount: Palette.wellOpacity)
        #expect(Palette.inkSoft.contrast(with: row) >= 4.5)
    }

    @Test(arguments: Accent.all)
    func accentsAreReadable(accent: Swatch) {
        #expect(accent.contrast(with: Palette.deck) >= 4.5)
        #expect(Palette.inkOnAccent.contrast(with: accent) >= 4.5)
    }

    @Test func mixingReachesBothEnds() {
        #expect(Accent.amber.mixed(with: Palette.ink, amount: 0) == Accent.amber)
        #expect(Palette.deck.mixed(with: Accent.teal, amount: 1).contrast(with: Accent.teal) < 1.001)
    }
}
