import SwiftUI

struct TransferConfirmationView: View {
    let plan: TransferPlan
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        SectionCard(title: "CONFIRM TRANSFER") {
            VStack(alignment: .leading, spacing: 10) {
                detail("Files to copy", "\(plan.items.count)")
                detail("Total size", ByteCountFormatter.string(fromByteCount: plan.totalBytes, countStyle: .file))
                detail("Destination", plan.destinationDirectory.path(percentEncoded: false))
                detail("Missing", "\(plan.missingCount)")
                detail("Unresolved", "\(plan.unresolvedCount)")
                detail("Conflicts", "\(plan.conflictCount)")

                if plan.isPartial {
                    StatusMessageView(
                        message: "This is a partial selection. Missing, unresolved, conflicting, or invalid files will not be copied.",
                        tone: .warning
                    )
                }

                HStack {
                    Button("Cancel", role: .cancel, action: onCancel)
                    Spacer()
                    Button(plan.isPartial ? "Copy Partial Selection" : "Begin Copy", action: onConfirm)
                        .buttonStyle(.borderedProminent)
                        .disabled(plan.items.isEmpty)
                }
            }
        }
    }

    private func detail(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value).multilineTextAlignment(.trailing).textSelection(.enabled)
        }
        .font(DesignTokens.captionFont)
    }
}

struct TransferProgressView: View {
    let progress: TransferProgress
    let onCancel: () -> Void

    var body: some View {
        SectionCard(title: "COPYING RAW FILES") {
            VStack(alignment: .leading, spacing: 10) {
                ProgressView(value: progress.fraction)

                if let filename = progress.currentFilename {
                    Text(filename)
                        .font(DesignTokens.bodyFont.weight(.semibold))
                        .lineLimit(1)
                }

                HStack {
                    Text("\(progress.completedFileCount) of \(progress.totalFileCount) files")
                    Spacer()
                    Text("\(byteProgress) · \(Int(progress.percentage.rounded()))%")
                }
                .font(DesignTokens.captionFont)
                .foregroundStyle(.secondary)

                HStack {
                    Spacer()
                    Button("Cancel", role: .cancel, action: onCancel)
                }
            }
        }
    }

    private var byteProgress: String {
        let done = ByteCountFormatter.string(fromByteCount: progress.bytesProcessed, countStyle: .file)
        let total = ByteCountFormatter.string(fromByteCount: progress.totalBytes, countStyle: .file)
        return "\(done) of \(total)"
    }
}

struct TransferReportView: View {
    let report: TransferReport
    let onOpenDestination: () -> Void
    let onCopyReport: () -> Void
    let onExportText: () -> Void
    let onExportCSV: () -> Void
    let onStartNewSelection: () -> Void

    var body: some View {
        SectionCard(title: "TRANSFER SUMMARY") {
            VStack(alignment: .leading, spacing: 12) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104))], spacing: 10) {
                    summary("Copied", .copied)
                    summary("Already Present", .alreadyPresent)
                    summary("Missing", .missing)
                    summary("Unresolved", .unresolved)
                    summary("Conflicts", .conflict)
                    summary("Failed", .failed)
                    summary("Cancelled / Not Processed", .cancelledNotProcessed)
                }

                HStack {
                    Button("Open Destination in Finder", action: onOpenDestination)
                    Button("Copy Report", action: onCopyReport)
                    Spacer()
                    Menu("Export Report") {
                        Button("Export as TXT", action: onExportText)
                        Button("Export as CSV", action: onExportCSV)
                    }
                }

                Button("Start New Selection", action: onStartNewSelection)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func summary(_ label: String, _ status: TransferItemStatus) -> some View {
        VStack(spacing: 3) {
            Text("\(report.count(status))")
                .font(DesignTokens.counterFont)
            Text(label)
                .font(DesignTokens.captionFont)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

