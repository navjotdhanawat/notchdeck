import AppKit
import QuickLookThumbnailing
import QuickLookUI

@MainActor public protocol FileSharing {
    /// Opens the system's AirDrop window. False when AirDrop cannot take these files.
    func airDrop(_ files: [URL]) -> Bool
}

public final class SystemFileSharing: FileSharing {
    public init() {}
    public func airDrop(_ files: [URL]) -> Bool {
        guard let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: files) else { return false }
        service.perform(withItems: files)
        return true
    }
}

@MainActor public protocol FilePreviewing {
    func preview(_ files: [URL])
    func reveal(_ files: [URL])
    func open(_ files: [URL])
}

public final class SystemFilePreview: NSObject, FilePreviewing, QLPreviewPanelDataSource {
    private var files: [URL] = []

    public override init() { super.init() }

    /// The system's Quick Look window. Asking for the same files again closes it.
    public func preview(_ files: [URL]) {
        guard let panel = QLPreviewPanel.shared(), !files.isEmpty else { return }
        if panel.isVisible, files == self.files { return panel.orderOut(nil) }
        self.files = files
        panel.dataSource = self
        panel.reloadData()
        panel.makeKeyAndOrderFront(nil)
    }

    /// For the self-test.
    public var isPreviewing: Bool { QLPreviewPanel.sharedPreviewPanelExists() && QLPreviewPanel.shared().isVisible }
    public func closePreview() { if isPreviewing { QLPreviewPanel.shared().orderOut(nil) } }

    public func reveal(_ files: [URL]) { NSWorkspace.shared.activateFileViewerSelecting(files) }
    public func open(_ files: [URL]) { for file in files { NSWorkspace.shared.open(file) } }

    public func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { files.count }
    public func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        files.indices.contains(index) ? files[index] as NSURL : nil
    }
}

public nonisolated protocol ThumbnailProviding: Sendable {
    /// The file's preview, or its icon. `nil` when macOS has neither.
    func thumbnail(of file: URL, size: CGSize, scale: CGFloat) async -> CGImage?
}

public nonisolated struct SystemThumbnails: ThumbnailProviding {
    public init() {}
    @concurrent public func thumbnail(of file: URL, size: CGSize, scale: CGFloat) async -> CGImage? {
        let request = QLThumbnailGenerator.Request(fileAt: file, size: size, scale: scale, representationTypes: .all)
        return try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).cgImage
    }
}
