import NotchCore
import Testing
@testable import NotchShell

struct HomeLayoutTests {
    @Test func threeWidgetsKeepTheirSize() {
        #expect(HomeLayout.widths([.flexible, .fixed(208), .fixed(52)], in: 608) == [nil, 208, 52])
    }

    @Test func aFourthOneTakesFromTheWideOnesOnly() {
        #expect(HomeLayout.widths([.fixed(208), .flexible, .fixed(208), .fixed(52)], in: 608) == [148, nil, 148, 52])
    }
}
