import NotchCore
import NotchDesign
import NotchServices
import SwiftUI
import UniformTypeIdentifiers

struct ClipboardPage: View {
    let card: ClipboardCard

    var body: some View {
        if card.history.clips.isEmpty {
            CardStateView(CardMessage(icon: "doc.on.clipboard", title: "Nothing copied yet",
                                      detail: "Text, links, images and files you copy show up here."), accent: card.accent)
        } else if card.results.isEmpty {
            Text(card.query.isEmpty ? "No clips of this kind" : "No clips match “\(card.query)”")
                .font(.deckBody)
                .foregroundStyle(Palette.inkSoft.color)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.md), count: 4), spacing: Space.md) {
                    ForEach(card.results) { clip in ClipTile(card: card, clip: clip) }
                }
            }
            .scrollIndicators(.never)
        }
    }
}

private struct ClipTile: View {
    let card: ClipboardCard
    let clip: Clip
    @State private var hovering = false

    var body: some View {
        let copied = card.copied == clip.id
        Button { card.copy(clip) } label: {
            VStack(spacing: 0) {
                preview.frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
                HStack(spacing: Space.xs) {
                    Image(systemName: copied ? "checkmark" : clip.kind.icon).foregroundStyle(card.accent)
                    Text(copied ? "Copied" : clip.kind.title).fontWeight(.medium).foregroundStyle(Palette.ink.color)
                    if !copied { Text(Age.text(since: clip.date)).foregroundStyle(Palette.inkSoft.color) }
                }
                .font(.deckCaption)
                .lineLimit(1)
                .frame(height: 28)
            }
            .frame(height: 152)
            .well(strong: hovering)
            .clipShape(.rect(cornerRadius: Radius.tile, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(PressButtonStyle(scale: 0.95))
        .overlay(alignment: .topTrailing) {
            if clip.isPinned || hovering {
                RoundButton(clip.isPinned ? "Unpin this clip" : "Pin this clip", icon: "pin.fill", on: clip.isPinned) { card.togglePin(clip) }
                    .padding(6)
            }
        }
        .onHover { hovering = $0 }
        .animation(Motion(reduced: false).hover, value: hovering)
        .contextMenu {
            Button("Copy") { card.copy(clip) }
            Button(clip.isPinned ? "Unpin" : "Pin") { card.togglePin(clip) }
            if clip.kind == .link, let url = URL(string: clip.text) { Button("Open Link") { NSWorkspace.shared.open(url) } }
            Divider()
            Button("Remove from History") { card.remove(clip) }
        }
        .help(clip.app.map { "Copy again. From \($0.name)" } ?? "Copy again")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(clip.kind.title), \(spoken), \(Age.text(since: clip.date))\(clip.isPinned ? ", pinned" : "")")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { card.copy(clip) }
        .accessibilityAction(named: clip.isPinned ? "Unpin" : "Pin") { card.togglePin(clip) }
        .accessibilityAction(named: "Remove from History") { card.remove(clip) }
    }

    private var spoken: String {
        switch clip.kind {
        case .image: clip.app.map { "from \($0.name)" } ?? "no description"
        case .files: clip.files.map(\.lastPathComponent).joined(separator: ", ")
        case .text, .link: String(clip.text.prefix(200))
        }
    }

    @ViewBuilder private var preview: some View {
        switch clip.kind {
        case .image:
            Group {
                if let image = card.thumbnails[clip.id] {
                    Image(decorative: image, scale: 2).resizable().aspectRatio(contentMode: .fill).frame(minWidth: 0, minHeight: 0)
                } else {
                    Image(systemName: "photo").font(.system(size: 24)).foregroundStyle(Palette.inkSoft.color)
                }
            }
            .task(id: clip.id) { await card.loadThumbnail(clip) }
        case .files:
            VStack(spacing: Space.xs) {
                Image(systemName: clip.files.count > 1 ? "doc.on.doc.fill" : "doc.fill").font(.system(size: 32)).foregroundStyle(Palette.inkSoft.color)
                Text(clip.files.count == 1 ? clip.files[0].lastPathComponent : "\(clip.files.count) files")
                    .font(.deckCaptionStrong).foregroundStyle(Palette.ink.color).lineLimit(2).truncationMode(.middle).multilineTextAlignment(.center)
            }
            .padding(.horizontal, Space.sm)
        case .link:
            VStack(spacing: Space.md) {
                Image(systemName: "safari.fill").font(.system(size: 28)).foregroundStyle(Accent.blue.color)
                Text(clip.text.replacing(/^https?:\/\/(www\.)?/, with: ""))
                    .font(.deckCaption).foregroundStyle(Palette.ink.color).lineLimit(3).multilineTextAlignment(.center)
            }
            .padding(.horizontal, Space.sm)
        case .text:
            Text(clip.text.prefix(400).trimmingCharacters(in: .whitespacesAndNewlines))
                .font(.deckBody)
                .foregroundStyle(Palette.ink.color)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(Space.md)
                .padding(.trailing, clip.isPinned ? Space.lg : 0)
        }
    }
}

nonisolated enum Age {
    /// "now", "3 min", "2 h", "5 d".
    static func text(since date: Date, now: Date = .now) -> String {
        let seconds = max(0, now.timeIntervalSince(date))
        return switch seconds {
        case ..<60: "now"
        case ..<3600: "\(Int(seconds / 60)) min"
        case ..<86_400: "\(Int(seconds / 3600)) h"
        default: "\(Int(seconds / 86_400)) d"
        }
    }
}

struct ClipboardStrip: View {
    @Bindable var card: ClipboardCard
    let side: StripSide
    @FocusState private var searching: Bool
    @Environment(\.closeDeck) private var closeDeck

    var body: some View {
        if side == .leading {
            if !card.history.clips.isEmpty {
                RoundButton("Show every clip", icon: "square.stack.fill", on: card.kind == nil) { card.kind = nil }
                ForEach(ClipKind.allCases, id: \.self) { kind in
                    RoundButton("Show \(kind.title.lowercased()) clips", icon: kind.icon, on: card.kind == kind) { card.kind = kind }
                }
            }
        } else {
            if let problem = card.problem {
                Image(systemName: "exclamationmark.triangle").foregroundStyle(Palette.highlight.color)
                    .font(.deckCaption).help(problem).accessibilityLabel(problem)
            }
            if card.beforeRemoval != nil {
                Button("Undo") { card.undo() }.buttonStyle(PillButtonStyle(prominent: false)).help("Bring the clips back")
            }
            if !card.history.clips.isEmpty {
                HStack(spacing: Space.xs) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Palette.inkSoft.color).accessibilityHidden(true)
                    TextField("Search clips", text: $card.query, prompt: Text("Search").foregroundStyle(Palette.inkSoft.color))
                        .textFieldStyle(.plain)
                        .foregroundStyle(Palette.ink.color)
                        .focused($searching)
                        // Return copies the first match and hands the keyboard back, ready to paste.
                        .onSubmit { if let first = card.results.first { card.copy(first); closeDeck() } }
                }
                .font(.deckCaption)
                .padding(.horizontal, Space.sm)
                .frame(width: card.beforeRemoval == nil ? 136 : 96, height: 24)
                .background(Palette.well, in: Capsule())
                .onChange(of: card.wantsSearch, initial: true) { if card.wantsSearch { searching = true; card.wantsSearch = false } }
                RoundButton("Clear history, keep pinned", icon: "trash.fill") { card.clear() }
            }
        }
    }
}

struct ClipboardSettings: View {
    let card: ClipboardCard
    @State private var choosing = false
    @State private var removed: (app: SourceApp, index: Int)?

    var body: some View {
        Section {
            ForEach(Array(card.excluded.enumerated()), id: \.element.bundleID) { index, app in
                // Where the app was, so it is seen in a long list.
                if removed?.index == index { undo }
                HStack(spacing: Space.sm) {
                    Image(nsImage: Self.icon(app)).resizable().frame(width: 20, height: 20).accessibilityHidden(true)
                    Text(app.name)
                    Spacer()
                    Button("Remove") {
                        removed = (app, index)
                        card.include(app)
                    }
                    .accessibilityLabel("Remove \(app.name)")
                    .help("Record copies from \(app.name) again")
                }
            }
            if let removed, removed.index >= card.excluded.count { undo }
            Button("Add App…") { choosing = true }
        } header: { Text("Never record") } footer: {
            Text("Copies made while these apps are in front are not read. Anything marked as a password is skipped too.")
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.application]) { result in
            guard let url = try? result.get(), let bundle = Bundle(url: url), let id = bundle.bundleIdentifier else { return }
            card.exclude(SourceApp(bundleID: id, name: url.deletingPathExtension().lastPathComponent))
            removed = nil
        }
        .fileDialogDefaultDirectory(URL(filePath: "/Applications"))
    }

    @ViewBuilder private var undo: some View {
        if let removed {
            HStack {
                Text("Copies from \(removed.app.name) are recorded again.").foregroundStyle(.secondary)
                Spacer()
                Button("Undo") {
                    card.exclude(removed.app, at: removed.index)
                    self.removed = nil
                }
            }
        }
    }

    /// An app on the list may not be on this Mac.
    private static func icon(_ app: SourceApp) -> NSImage {
        let workspace = NSWorkspace.shared
        return workspace.urlForApplication(withBundleIdentifier: app.bundleID).map { workspace.icon(forFile: $0.path) } ?? workspace.icon(for: .applicationBundle)
    }
}
