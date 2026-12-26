import CoreGraphics
import NotchCore
import Testing
@testable import NotchShell

struct PetTests {
    private func run(_ motion: inout PetMotion, _ pose: PetPose?, seconds: Double, pointer: CGPoint = .zero) -> [Double] {
        (0..<Int(seconds * 120)).map { _ in motion.step(1.0 / 120, pose: pose, pointer: pointer); return motion.reach }
    }

    @Test func peeksBeforeItComesOut() {
        var motion = PetMotion()
        let first = run(&motion, .listen, seconds: 0.6).last ?? 0
        #expect(abs(first - PetMotion.reach(.peek)) < 8)
        _ = run(&motion, .listen, seconds: 2)
        #expect(abs(motion.reach - PetMotion.reach(.listen)) < 1)
    }

    @Test func neverLeavesItsWindowAndHidesQuickly() {
        var motion = PetMotion()
        for pose in PetPose.allCases {
            let furthest = run(&motion, pose, seconds: 3).max() ?? 0
            #expect(furthest * 1.2 < PetStage.size.height, "\(pose)")
        }
        _ = run(&motion, nil, seconds: 0.8)
        #expect(motion.isHidden)
    }

    @Test func aLongPauseIsNoLeap() {
        var motion = PetMotion()
        motion.step(30, pose: .peek, pointer: .zero)
        #expect(motion.reach < PetMotion.reach(.peek))
    }

    @Test func looksAtThePointerAndBlinks() {
        var motion = PetMotion(), closed = 0.0
        for _ in 0..<(120 * 4) {
            motion.step(1.0 / 120, pose: .peek, pointer: CGPoint(x: -1, y: 1))
            closed = max(closed, motion.blink)
        }
        #expect(motion.look.x < -0.95 && motion.look.y > 0.95 && closed > 0.9)
    }

    @Test func theDropIsOneSmoothShape() {
        let radii = stride(from: Float(0.01), through: 1.05, by: 0.01).map(InkShape.radius)
        #expect(radii.allSatisfy { $0 > 0 && $0 < 0.3 })
        // Past the round end no step is a jump.
        #expect(zip(radii.dropFirst(8), radii.dropFirst(9)).allSatisfy { abs($0 - $1) < 0.012 })
    }

    @Test func hopsEndByThemselves() {
        var motion = PetMotion()
        let hops = run(&motion, .cheer, seconds: 1.6)
        #expect((hops.suffix(130).max() ?? 0) - (hops.suffix(130).min() ?? 0) > 6)
        _ = run(&motion, .cheer, seconds: 1)
        let rest = run(&motion, .cheer, seconds: 1)
        #expect((rest.max() ?? 0) - (rest.min() ?? 0) < 1 && motion.joy > 0.9)
    }

    @Test func looksUpToThinkWhereverThePointerIs() {
        var motion = PetMotion()
        _ = run(&motion, .think, seconds: 2, pointer: CGPoint(x: 1, y: 1))
        #expect(motion.look.y < -0.9)
    }
}
