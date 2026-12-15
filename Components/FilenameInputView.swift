import SwiftUI

struct FilenameInputView: View {
    @Binding var text: String
    let uniqueCount: Int
    let onClear: () -> Void
    let onImport: () -> Void

    var body: some View {
        SectionCard(title: "FILE SELECTION") {
            VStack(alignment: .leading, spacing: 10) {
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $text)
                        .font(DesignTokens.bodyFont)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .frame(minHeight: 64, maxHeight: .infinity)
                        .background(Color(nsColor: .textBackgroundColor))
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                        .overlay {
                            RoundedRectangle(cornerRadius: 5)
                                .stroke(Color(nsColor: .separatorColor), lineWidth: 1)
                        }
                        .accessibilityLabel("JPEG filenames")

                    if text.isEmpty {
                        Text("IMG_0001.jpg\nIMG_0002.jpg")
                            .font(DesignTokens.bodyFont)
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 13)
                            .allowsHitTesting(false)
                    }
                }

                HStack(spacing: 10) {
                    Text("\(uniqueCount) unique filename\(uniqueCount == 1 ? "" : "s")")
                        .font(DesignTokens.captionFont)
                        .foregroundStyle(.secondary)

                    Spacer()

                    Button("Clear", action: onClear)
                        .disabled(text.isEmpty)

                    Button("Import TXT/CSV", action: onImport)
                }
            }
        }
    }
}

