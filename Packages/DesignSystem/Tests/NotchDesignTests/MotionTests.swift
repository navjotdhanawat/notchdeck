import SwiftUI
import Testing
@testable import NotchDesign

struct MotionTests {
    /// How far a spring is from its place, for a move of `points`, at any time from `start` on.
    private func furthest(_ spring: Spring, moving points: Double, from start: Duration) -> Double {
        stride(from: start / Duration.seconds(1), through: 2, by: 0.001)
            .map { abs(spring.value(target: points, time: $0) - points) }.max() ?? 0
    }

    @Test(arguments: [Motion.opening, Motion.closing, Motion.widening, Motion.paging, Motion.pressing])
    func everySpringGoesPastItsPlaceButNotFar(spring: Spring) {
        let peak = stride(from: 0, through: 2, by: 0.001).map { spring.value(target: 1.0, time: $0) }.max() ?? 0
        #expect(peak > 1.01 && peak < 1.25)
    }

    /// 640 pt of deck and 20 of flares, from the narrowest notch.
    @Test func theDeckRestsBeforeItTurnsToGlass() {
        #expect(furthest(Motion.opening, moving: 560, from: Motion(reduced: false).openDuration) < 1)
    }

    @Test(arguments: [(Motion.closing, 560.0), (Motion.widening, 140.0)])
    func theClosedNotchRestsBeforeItsWindowShrinks(spring: Spring, points: Double) {
        #expect(furthest(spring, moving: points, from: Motion.closeDuration) < 1)
    }

    @Test func reduceMotionHasNoSprings() {
        let motion = Motion(reduced: true), fade = Animation.easeInOut(duration: 0.2)
        #expect([motion.open, motion.close, motion.live, motion.page, motion.pill, motion.press].allSatisfy { $0 == fade })
    }
}
