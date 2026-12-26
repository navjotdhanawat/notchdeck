import NotchCore
import NotchDesign
import SwiftUI

struct FilesPage: View {
    let card: FilesCard
    @FocusState private var focused: Bool

    var body: some View {
        if card.files.isEmpty {
            CardStateView(CardMessage(icon: "tray.and.arrow.down", title: "No files yet",
                                      detail: "Drag files to the notch to keep them within reach."), accent: card.accent)
        } else {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.sm), count: 5), spacing: Space.sm) {
                    ForEach(card.files) { file in FileTile(card: card, file: file) { focused = true } }
                }
            }
            .scrollIndicators(.never)
            .focusable()
            .focusEffectDisabled()
            .focused($focused)
            .onKeyPress(.space) { card.previewer.preview(card.targetURLs); return .handled }
            .onKeyPress(.return) { card.previewer.open(card.selection.isEmpty ? [] : card.targetURLs); return .handled }
            .onDeleteCommand { card.remove(card.selection) }
            .onKeyPress(keys: ["a", "z"]) { press in
                guard press.modifiers == .command else { return .ignored }
                if press.key == "a" { card.toggleSelectAll() } else { card.undoRemove() }
                return .handled
            }
        }
    }
}

private struct FileTile: View {
    let card: FilesCard
    let file: KeptFile
    let focus: () -> Void
    @State private var hovering = false

    var body: some View {
        let facts = card.facts[file.id]
        let selected = card.selection.contains(file.id)
        let missing = facts?.isMissing == true
        VStack(spacing: 2) {
            FileThumbnail(image: card.thumbnails[file.id])
                .frame(height: 76)
                .opacity(missing ? 0.4 : 1)
                .padding(.bottom, Space.xs)
            Text(file.name)
                .font(.deckCaptionStrong)
                .foregroundStyle((selected ? Palette.inkOnAccent : Palette.ink).color)
                .lineLimit(1)
                .truncationMode(.middle)
            HStack(spacing: 2) {
                if missing { Image(systemName: "questionmark.circle") }
                Text(facts?.detail ?? " ")
            }
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle((selected ? Palette.inkOnAccent : Palette.inkSoft).color)
        }
        .padding(Space.sm)
        .frame(maxWidth: .infinity)
        .frame(height: 136)
        .background(selected ? Palette.highlight.color : (hovering ? Palette.well : .clear),
                    in: RoundedRectangle(cornerRadius: Radius.tile, style: .continuous))
        .overlay { FileHandle(card: card, file: file, focus: focus) }
        .onHover { hovering = $0 }
        .animation(Motion(reduced: false).hover, value: hovering)
        .help(file.name)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(file.name), \(facts?.detail ?? "")")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { card.select(file.id, adding: true) }
        .accessibilityAction(named: "Quick Look") { card.previewer.preview(card.dragged(from: file.id)) }
        .accessibilityAction(named: "Show in Finder") { card.previewer.reveal(card.dragged(from: file.id)) }
        .accessibilityAction(named: "Remove") { card.remove([file.id]) }
    }
}

struct FileThumbnail: View {
    let image: CGImage?
    var body: some View {
        if let image {
            Image(decorative: image, scale: 2)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .clipShape(.rect(cornerRadius: 4, style: .continuous))
                .padding(4)
        } else {
            Image(systemName: "doc").font(.system(size: 28)).foregroundStyle(Palette.inkSoft.color)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// The two newest files, ready to drag out from Home.
struct FilesWidget: View {
    let card: FilesCard
    var body: some View {
        VStack(spacing: Space.sm) {
            ForEach(card.files.prefix(2)) { file in
                FileThumbnail(image: card.thumbnails[file.id])
                    .frame(width: 52, height: 52)
                    .well(radius: 12)
                    .overlay { FileHandle(card: card, file: file) {} }
                    .help(file.name)
                    .accessibilityLabel(file.name)
            }
            if card.files.count < 2 {
                Image(systemName: "tray.and.arrow.down")
                    .font(.system(size: 18))
                    .foregroundStyle(Palette.inkSoft.color)
                    .frame(width: 52, height: 52)
                    .overlay {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Palette.wellStrong, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    }
                    .help("Drag files to the notch to keep them")
                    .accessibilityLabel("Room for files")
            }
        }
    }
}

struct FilesStrip: View {
    let card: FilesCard
    let side: StripSide

    var body: some View {
        if side == .leading {
            if !card.files.isEmpty {
                let which = card.selection.isEmpty ? "all files" : "the selected files"
                RoundButton("AirDrop \(which)", icon: "dot.radiowaves.left.and.right") { card.airDrop(card.targetURLs) }
                RoundButton("Zip \(which)", icon: "archivebox.fill") { card.zip(card.targetURLs) }
                    .disabled(card.isZipping)
                RoundButton("Select all files (⌘A)", icon: "checkmark.circle.fill",
                            on: card.selection.count == card.files.count) { card.toggleSelectAll() }
            }
        } else {
            if card.isZipping { ProgressView().controlSize(.mini) }
            if let note = card.note {
                HStack(spacing: Space.xs) {
                    if note.isProblem { Image(systemName: "exclamationmark.triangle") }
                    Text(note.text).lineLimit(1).truncationMode(.middle)
                }
                .font(.deckCaption)
                .foregroundStyle((note.isProblem ? Palette.highlight : Palette.inkSoft).color)
                .help(note.text)
                .accessibilityElement(children: .combine)
            }
            if card.removed != nil {
                Button("Undo Remove") { card.undoRemove() }.buttonStyle(PillButtonStyle(prominent: false)).help("Bring them back (⌘Z)")
            }
            if !card.files.isEmpty {
                RoundButton(card.selection.isEmpty ? "Remove all from the deck. Files stay on disk" : "Remove from the deck. Files stay on disk",
                            icon: "minus.circle.fill") { card.removeTargets() }
            }
        }
    }
}

struct FilesSettings: View {
    let card: FilesCard
    var body: some View {
        Section {
            LabeledContent {
                Button("Show in Finder") {
                    try? FileManager.default.createDirectory(at: card.archives, withIntermediateDirectories: true)
                    card.previewer.open([card.archives])
                }
            } label: {
                Text("Zip archives")
                Text("New archives are kept in the app’s own folder until you move or delete them.")
            }
        }
    }
}
