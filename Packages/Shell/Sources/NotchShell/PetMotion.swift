import CoreGraphics
import NotchCore
import NotchDesign
import SwiftUI

/// How the pet moves, without drawing anything. One step per frame.
nonisolated struct PetMotion {
    /// How much of it hangs below the notch, in points.
    static func reach(_ pose: PetPose?) -> Double {
        switch pose { case nil: -12; case .peek: 27; case .think: 42; case .nod: 50; case .cheer: 52; case .listen: 58 }
    }
    /// It looks around the corner before it comes all the way out.
    static let peekFirst = 0.65

    private(set) var reach = PetMotion.reach(nil)
    private(set) var look = CGPoint.zero
    private(set) var tilt = 0.0
    /// 0 is open, 1 is closed.
    private(set) var blink = 0.0
    /// Taller than it is wide while it falls, and flatter when it lands.
    private(set) var stretch = 1.0
    /// 0 is an ordinary look, 1 is a smile with the eyes.
    private(set) var joy = 0.0

    private var speed = 0.0
    private var lookSpeed = CGPoint.zero
    private var tiltSpeed = 0.0
    private var time = 0.0
    private var joySpeed = 0.0
    private var pose: PetPose?
    /// Since the pose changed.
    private var held = 0.0
    private var nextBlink = 1.4
    private var blinks = 0

    /// - Parameter pointer: where it should look, -1 to 1, right and down.
    mutating func step(_ seconds: Double, pose: PetPose?, pointer: CGPoint) {
        // After a pause the first frame would be a leap.
        let delta = min(seconds, 1.0 / 20)
        time += delta
        held = pose == self.pose ? held + delta : 0
        self.pose = pose
        let wanted = pose == .listen && time < Self.peekFirst ? .peek : pose
        let spring = pose == nil ? Motion.petLeaving : Motion.petMoving
        spring.update(value: &reach, velocity: &speed, target: Self.reach(wanted) + bob(wanted), deltaTime: delta)
        stretch = min(max(1 + speed / 1100, 0.86), 1.2) + 0.012 * sin(time * 2.6)
        let lean = switch wanted {
        case .listen: 0.13 + 0.05 * sin(time * 1.7)
        case .think: 0.11 * sin(time * 1.5)
        case .cheer: 0.16 * sin(held * 9) * fading
        case nil, .peek, .nod: 0.0
        }
        let place = gaze(wanted, pointer)
        Motion.petLooking.update(value: &tilt, velocity: &tiltSpeed, target: lean, deltaTime: delta)
        Motion.petLooking.update(value: &look.x, velocity: &lookSpeed.x, target: place.x, deltaTime: delta)
        Motion.petLooking.update(value: &look.y, velocity: &lookSpeed.y, target: place.y, deltaTime: delta)
        Motion.petLooking.update(value: &joy, velocity: &joySpeed, target: wanted == .cheer ? 1 : 0, deltaTime: delta)

        let since = time - nextBlink, length = 0.17
        blink = since > 0 ? sin(.pi * min(since / length, 1)) : 0
        if since > length {
            blinks += 1
            // Uneven, with a double one now and then.
            nextBlink = time + (blinks % 4 == 0 ? 0.12 : 2.2 + 1.7 * abs(sin(Double(blinks) * 2.4)))
        }
    }

    /// Hops and nods get smaller and end, so they do not become a loop.
    private var fading: Double { max(1 - held / 1.6, 0) }

    private func bob(_ pose: PetPose?) -> Double {
        switch pose {
        case .cheer: -20 * abs(sin(held * 7.5)) * fading
        case .nod: 9 * sin(held * 10) * fading
        case nil, .peek, .listen, .think: 0
        }
    }

    private func gaze(_ pose: PetPose?, _ pointer: CGPoint) -> CGPoint {
        switch pose {
        case .think: CGPoint(x: 0.55 * sin(time * 0.9), y: -1)
        case .nod: CGPoint(x: 0, y: 0.9 * sin(held * 10) * fading)
        case .cheer: .zero
        case nil, .peek, .listen: pointer
        }
    }

    /// For Reduce Motion: there at once, looking straight ahead.
    static func still(_ pose: PetPose) -> PetMotion {
        var motion = PetMotion()
        motion.reach = reach(pose)
        if pose == .think { motion.look.y = -1 }
        if pose == .cheer { motion.joy = 1 }
        return motion
    }

    var isHidden: Bool { reach < -4 }
}
