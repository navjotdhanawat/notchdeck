import AppKit
import NotchCore
import NotchDesign
import SwiftUI

/// The pet's window, between the light and the deck. The deck hides whatever has not come out yet.
/// Nothing of it exists while the pet is away.
final class PetStage {
    private(set) var window: NSPanel?
    private let space: any WindowSpace
    private let state = PetState()
    private var leaving: Task<Void, Never>?

    init(space: any WindowSpace) { self.space = space }

    static let size = CGSize(width: 220, height: 96)

    func show(_ pose: PetPose?, on deck: DeckController?, moves: Bool) {
        guard let pose, let deck else { return leave() }
        leaving?.cancel()
        leaving = nil
        let notch = deck.model.size(of: deck.model.look).height
        let size = CGSize(width: Self.size.width, height: notch + Self.size.height)
        let frame = NSRect(x: (deck.screenFrame.midX - size.width / 2).rounded(), y: deck.screenFrame.maxY - size.height,
                           width: size.width, height: size.height)
        state.pose = pose
        state.moves = moves
        if !moves { state.motion = .still(pose) }
        state.notchHeight = notch
        state.pointer = {
            let pointer = NSEvent.mouseLocation, away = CGPoint(x: pointer.x - frame.midX, y: frame.minY + 60 - pointer.y)
            return CGPoint(x: min(max(away.x / 420, -1), 1), y: min(max(away.y / 320, -1), 1))
        }
        let isNew = window == nil
        if isNew {
            if moves { state.motion = PetMotion() }
            window = UnderlayPanel()
        }
        guard let window else { return }
        window.level = NSWindow.Level(rawValue: deck.panel.level.rawValue - 1)
        if window.frame != frame || isNew {
            window.setFrame(frame, display: true)
            window.contentView = NSHostingView(rootView: PetView(state: state, size: size))
        }
        window.orderFrontRegardless()
        space.hold(window)
    }

    /// Slips back in, then everything is taken down.
    private func leave() {
        guard window != nil, leaving == nil else { return }
        state.pose = nil
        leaving = Task { [weak self] in
            for _ in 0..<60 {
                guard let self, state.moves, !state.motion.isHidden else { break }
                try? await Task.sleep(for: .milliseconds(20))
                if Task.isCancelled { return }
            }
            self?.remove()
        }
    }

    func remove() {
        leaving?.cancel()
        leaving = nil
        window?.orderOut(nil)
        window?.contentView = nil
        window = nil
    }
}
