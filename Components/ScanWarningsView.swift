import SwiftUI

struct ScanWarningsView: View {
    let warnings: [ScanWarning]

    var body: some View {
        SectionCard(title: "SCAN WARNINGS") {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(warnings) { warning in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(warning.path.isEmpty ? "Source folder" : warning.path)
                            .font(DesignTokens.captionFont.weight(.semibold))
                        Text(warning.message)
                            .font(DesignTokens.captionFont)
                            .foregroundStyle(DesignTokens.warningColor)
                    }
                }
            }
        }
    }
}

