import AppKit
import NotchCore
import NotchDesign
import RealityKit
import SwiftUI

/// What the stage tells the view.
final class PetState {
    var pose: PetPose?
    var motion = PetMotion()
    var moves = true
    /// From the top of the window to the lower edge of the notch.
    var notchHeight: CGFloat = 32
    /// Where the pointer is, seen from the pet: -1 to 1, right and down.
    var pointer: () -> CGPoint = { .zero }
}

/// The pet in 3D. One unit is a hundred points, and the camera shows the plane it hangs in at exactly that size.
struct PetView: View {
    let state: PetState
    let size: CGSize

    var body: some View {
        RealityView { content in
            let pet = PetFigure()
            content.add(pet.root)
            let camera = PerspectiveCamera()
            camera.camera.fieldOfViewInDegrees = 24
            camera.camera.fieldOfViewOrientation = .vertical
            camera.position.z = Float(size.height / 200) / tan(12 * .pi / 180)
            content.add(camera)
            content.camera = .virtual
            pet.update(state, height: size.height)
            _ = content.subscribe(to: SceneEvents.Update.self) { event in
                guard state.moves else { return pet.update(state, height: size.height) }
                state.motion.step(event.deltaTime, pose: state.pose, pointer: state.pointer())
                pet.update(state, height: size.height)
            }
        }
        .frame(width: size.width, height: size.height)
        .accessibilityHidden(true)
    }
}

/// A drop of ink with two eyes.
private final class PetFigure {
    let root = Entity()
    private let drop = Entity()
    private let face = Entity()
    private var eyes: [(side: Float, eye: Entity, pupil: Entity, smile: Entity)] = []

    init() {
        root.addChild(drop)
        var ink = PhysicallyBasedMaterial()
        ink.baseColor = .init(tint: NSColor(Swatch(0x08080A).color))
        ink.roughness = 0.22
        ink.metallic = 0.0
        ink.clearcoat = 1.0
        ink.clearcoatRoughness = 0.08
        if let mesh = try? InkShape.mesh() { drop.addChild(ModelEntity(mesh: mesh, materials: [ink])) }
        drop.addChild(face)

        // Without tone mapping, which would turn the eyes gray.
        func plain(_ color: Swatch) -> UnlitMaterial {
            var material = UnlitMaterial(applyPostProcessToneMap: false)
            material.color = .init(tint: NSColor(color.color))
            return material
        }
        let ball = MeshResource.generateSphere(radius: 1)
        for side: Float in [-1, 1] {
            let eye = ModelEntity(mesh: ball, materials: [plain(Palette.ink)])
            let pupil = ModelEntity(mesh: ball, materials: [plain(Palette.inkOnAccent)])
            let spark = ModelEntity(mesh: ball, materials: [plain(Swatch(0xFFFFFF))])
            spark.scale = [0.32, 0.26, 0.3]
            spark.position = [0.32, 0.42, 0.85]
            pupil.addChild(spark)
            eye.addChild(pupil)
            face.addChild(eye)
            // An eye that smiles is an arch. Balls close together make a round stroke.
            let smile = Entity()
            for step in -12...12 {
                let bead = ModelEntity(mesh: ball, materials: [plain(Palette.ink)]), t = Float(step) / 12
                bead.scale = SIMD3(repeating: 0.0125)
                bead.position = [0.05 * t, 0.028 - 0.05 * t * t, 0]
                smile.addChild(bead)
            }
            face.addChild(smile)
            eyes.append((side, eye, pupil, smile))
        }

        // One soft light in front, and two behind that draw its edge on a dark window.
        light(from: [-0.6, 0.9, 1.6], Palette.ink, 2600)
        light(from: [0.95, 0.1, -0.7], Accent.blue, 9000)
        light(from: [-0.95, -0.2, -0.7], Accent.lilac, 9000)
    }

    private func light(from place: SIMD3<Float>, _ color: Swatch, _ strength: Float) {
        let light = DirectionalLight()
        light.light.color = NSColor(color.color)
        light.light.intensity = strength
        light.look(at: .zero, from: place, relativeTo: nil)
        root.addChild(light)
    }

    func update(_ state: PetState, height: CGFloat) {
        let motion = state.motion
        // Hung from the lower edge of the notch, so stretching never opens a gap there.
        let edge = Float(height / 2 - state.notchHeight) / 100
        let tall = Float(motion.stretch), wide = 1 / tall.squareRoot()
        drop.position = [0, edge - Float(motion.reach) / 100, 0]
        drop.scale = [wide, tall, wide]
        drop.orientation = simd_quatf(angle: Float(motion.tilt), axis: [0, 0, 1])

        let out = Float(min(max((motion.reach - 27) / 31, 0), 1))
        let x = Float(motion.look.x), y = Float(motion.look.y)
        for (side, eye, pupil, smile) in eyes {
            let height = 0.155 + 0.115 * out - 0.022 * y
            let across = side * 0.092 + 0.035 * x
            let place = InkShape.surface(across: across, at: height)
            // Flat on the surface, or the curve of the body cuts into it and it looks angry.
            eye.position = place.point + place.normal * 0.004
            eye.orientation = simd_quatf(from: [0, 0, 1], to: place.normal)
            let joy = Float(motion.joy)
            // The eye closes, then the arch opens where it was.
            eye.isEnabled = joy < 0.5
            smile.isEnabled = !eye.isEnabled
            eye.scale = [0.06, 0.078 * max(min(1 - Float(motion.blink), 1 - 2 * joy), 0.06), 0.03]
            smile.position = eye.position
            smile.orientation = eye.orientation
            smile.scale = [1, min(max(2 * joy - 1, 0.1), 1.1), 1]
            pupil.position = [0.24 * x, -0.22 * y, 0.62]
            pupil.scale = [0.56, 0.6, 0.5]
        }
    }
}

/// A round drop with a neck, turned around its middle. From its lowest point up, in units of a hundred points.
nonisolated enum InkShape {
    private static let round: Float = 0.25, shoulder: Float = 0.36, neck: Float = 0.62, top: Float = 1.05

    static func radius(at y: Float) -> Float {
        if y <= 0 { return 0 }
        if y <= shoulder { return max(round * round - (y - round) * (y - round), 0).squareRoot() }
        let start = (round * round - (shoulder - round) * (shoulder - round)).squareRoot()
        let slope = -(shoulder - round) / start
        if y <= neck { return curve((y - shoulder) / (neck - shoulder), start, slope * (neck - shoulder), 0.125, 0) }
        return curve(min((y - neck) / (top - neck), 1), 0.125, 0, 0.26, 0.1)
    }

    /// The front of the drop, and which way it faces there.
    static func surface(across x: Float, at y: Float) -> (point: SIMD3<Float>, normal: SIMD3<Float>) {
        let radius = radius(at: y), z = max(radius * radius - x * x, 0).squareRoot(), step: Float = 0.002
        let slope = (self.radius(at: y + step) - self.radius(at: y - step)) / (2 * step)
        return ([x, y, z], normalize([x / radius, -slope, z / radius]))
    }

    /// From `a` to `b`, leaving and arriving with the given slopes.
    private static func curve(_ t: Float, _ a: Float, _ slopeA: Float, _ b: Float, _ slopeB: Float) -> Float {
        let t2 = t * t, t3 = t2 * t
        return (2 * t3 - 3 * t2 + 1) * a + (t3 - 2 * t2 + t) * slopeA + (3 * t2 - 2 * t3) * b + (t3 - t2) * slopeB
    }

    @MainActor static func mesh() throws -> MeshResource {
        let rings = 72, sides = 64
        var places: [SIMD3<Float>] = [], normals: [SIMD3<Float>] = [], corners: [UInt32] = []
        for ring in 0...rings {
            // Closer together at the round end.
            let share = Float(ring) / Float(rings), y = top * share * share
            let radius = radius(at: y), step: Float = 0.002
            let slope = (self.radius(at: y + step) - self.radius(at: max(y - step, 0))) / (y + step - max(y - step, 0))
            for side in 0...sides {
                let angle = 2 * Float.pi * Float(side) / Float(sides)
                places.append([radius * cos(angle), y, radius * sin(angle)])
                normals.append(ring == 0 ? [0, -1, 0] : normalize([cos(angle), -slope, sin(angle)]))
            }
        }
        let row = UInt32(sides + 1)
        for ring in 0..<UInt32(rings) {
            for side in 0..<UInt32(sides) {
                let a = ring * row + side, b = a + row
                corners += [a, b, a + 1, a + 1, b, b + 1]
            }
        }
        var shape = MeshDescriptor(name: "ink")
        shape.positions = MeshBuffer(places)
        shape.normals = MeshBuffer(normals)
        shape.primitives = .triangles(corners)
        return try MeshResource.generate(from: [shape])
    }
}
