import SwiftUI

struct StatusMessageView: View {
    enum Tone {
        case warning
        case error

        var color: Color {
            switch self {
            case .warning: DesignTokens.warningColor
            case .error: DesignTokens.errorColor
            }
        }

        var accessibilityLabel: String {
            switch self {
            case .warning: "Warning"
            case .error: "Error"
            }
        }
    }

    let message: String
    let tone: Tone

    var body: some View {
        Text(message)
            .font(DesignTokens.captionFont)
            .foregroundStyle(tone.color)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .stroke(tone.color.opacity(0.65), lineWidth: 1)
            }
            .accessibilityLabel("\(tone.accessibilityLabel): \(message)")
    }
}


