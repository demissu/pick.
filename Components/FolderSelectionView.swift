import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct FolderSelectionView: View {
    let title: String
    let prompt: String
    let selection: FolderSelection?
    let buttonTitle: String
    @Binding var isImporterPresented: Bool
    let onSelect: (URL) -> Void

    @State private var isDropTargeted = false

    var body: some View {
        SectionCard(title: title) {
            VStack(alignment: .leading, spacing: 8) {
                if let selection {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(selection.name)
                            .font(DesignTokens.bodyFont.weight(.semibold))
                            .lineLimit(1)

                        Text(selection.path)
                            .font(DesignTokens.captionFont)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                    }
                } else {
                    Text(prompt)
                        .font(DesignTokens.bodyFont)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 10) {
                    Button(buttonTitle) {
                        chooseFolder()
                    }

                    Text("or drop a folder here")
                        .font(DesignTokens.captionFont)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: DesignTokens.cardRadius)
                    .strokeBorder(Color.primary, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .padding(2)
                    .allowsHitTesting(false)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first else { return false }
            onSelect(url)
            return true
        } isTargeted: { isTargeted in
            isDropTargeted = isTargeted
        }
        .fileImporter(
            isPresented: $isImporterPresented,
            allowedContentTypes: [.directory]
        ) { result in
            if case let .success(url) = result {
                onSelect(url)
            }
        }
    }

    @MainActor
    private func chooseFolder() {
        let panel = NSOpenPanel()

        panel.title = buttonTitle
        panel.prompt = "Choose"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.resolvesAliases = true

        if panel.runModal() == .OK,
           let url = panel.url {
            onSelect(url)
        }
    }

}

