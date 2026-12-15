import SwiftUI

struct MatchingControlsView: View {
    let phase: MatchingPhase
    let canMatch: Bool
    let onMatch: () -> Void
    let onCancel: () -> Void

    var body: some View {
        if phase.isRunning {
            HStack(spacing: 12) {
                ProgressView()
                    .controlSize(.small)

                Text(phase.progressLabel ?? "Working…")
                    .font(DesignTokens.bodyFont)

                Spacer()

                Button("Cancel", role: .cancel, action: onCancel)
            }
            .padding(.horizontal, 4)
        } else {
            Button("Match Files", action: onMatch)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .frame(minWidth: 148)
                .disabled(!canMatch)
                .help(matchHelp)
        }
    }

    private var matchHelp: String {
        canMatch
            ? "Scan the source folder and match selected filenames."
            : "Choose a source folder and enter at least one valid filename."
    }
}

