import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @Environment(AppState.self) private var state

    @State private var isSourceImporterPresented = false
    @State private var isDestinationImporterPresented = false
    @State private var isFilenameImporterPresented = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            Divider()

            HStack(alignment: .top, spacing: 16) {
                inputPanel
                    .frame(width: 340)

                Divider()

                resultsPanel
                    .frame(
                        maxWidth: .infinity,
                        maxHeight: .infinity
                    )
            }
            .frame(maxHeight: .infinity)

            Divider()

            footer
        }
        .padding(20)
        .background(Color(nsColor: .windowBackgroundColor))
        .font(DesignTokens.bodyFont)
        .tint(.primary)
        .fileImporter(
            isPresented: $isFilenameImporterPresented,
            allowedContentTypes: [.plainText, .commaSeparatedText]
        ) { result in
            state.handleFilenameImport(result)
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text("pick.")
                .font(DesignTokens.titleFont)
                .accessibilityAddTraits(.isHeader)

            Text("Find the RAWs that matter.")
                .font(DesignTokens.captionFont)
                .foregroundStyle(.secondary)

            Spacer()
        }
    }

    private var inputPanel: some View {
        @Bindable var state = state

        return VStack(alignment: .leading, spacing: 10) {
            FolderSelectionView(
                title: "SOURCE",
                prompt: "Choose an SD card or source folder.",
                selection: state.sourceFolder,
                buttonTitle: "Choose Source",
                isImporterPresented: $isSourceImporterPresented,
                onSelect: state.setSourceFolder
            )
            .disabled(state.isSelectionLocked)

            FilenameInputView(
                text: $state.filenameText,
                uniqueCount: state.uniqueFilenameCount,
                onClear: state.clearFilenames,
                onImport: {
                    isFilenameImporterPresented = true
                }
            )
            .disabled(state.isSelectionLocked)

            FolderSelectionView(
                title: "DESTINATION",
                prompt: "Choose a folder for matched RAWs.",
                selection: state.destinationFolder,
                buttonTitle: "Choose Destination",
                isImporterPresented: $isDestinationImporterPresented,
                onSelect: state.setDestinationFolder
            )
            .disabled(state.isSelectionLocked)

            Spacer(minLength: 0).frame(height: 0)
        }
    }

    private var resultsPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let error = state.errorMessage {
                StatusMessageView(
                    message: error,
                    tone: .error
                )
            }

            if state.phase == .cancelled {
                StatusMessageView(
                    message: "Matching was cancelled.",
                    tone: .warning
                )
            }

            if !state.scanWarnings.isEmpty {
                ScrollView {
                    ScanWarningsView(warnings: state.scanWarnings)
                }
                .frame(maxHeight: 100)
            }

            if let report = state.transferReport {
                ScrollView {
                    TransferReportView(
                        report: report,
                        onOpenDestination: state.openDestination,
                        onCopyReport: state.copyTransferReport,
                        onExportText: {
                            state.exportTransferReport(.text)
                        },
                        onExportCSV: {
                            state.exportTransferReport(.csv)
                        },
                        onStartNewSelection: state.startNewSelection
                    )
                }
            } else if let plan = state.pendingTransferPlan,
                      state.transferState == .awaitingConfirmation {
                ScrollView {
                    TransferConfirmationView(
                        plan: plan,
                        onConfirm: state.confirmTransfer,
                        onCancel: state.cancelTransfer
                    )
                }
            } else if state.transferState == .transferring {
                TransferProgressView(
                    progress: state.transferProgress,
                    onCancel: state.cancelTransfer
                )
            } else if state.transferState == .planning {
                HStack {
                    ProgressView()
                        .controlSize(.small)

                    Text("Validating transfer...")
                        .font(DesignTokens.bodyFont)

                    Spacer()

                    Button("Cancel", action: state.cancelTransfer)
                }
            } else if state.phase == .completed {
                MatchingResultsView(
                    results: state.matchingResults,
                    resolutions: state.ambiguousResolutions,
                    isSelectionDisabled: state.isSelectionLocked,
                    onSelectCandidate: state.selectAmbiguousCandidate,
                    onClearCandidate: state.clearAmbiguousResolution
                )
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text("RESULTS")
                        .font(DesignTokens.sectionFont)
                        .foregroundStyle(.secondary)

                    emptyResults
                }
            }
        }
        .frame(
            maxWidth: .infinity,
            maxHeight: .infinity,
            alignment: .topLeading
        )
    }

    private var emptyResults: some View {
        VStack(spacing: 12) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(.secondary)

            Text("No results yet.")
                .font(DesignTokens.bodyFont)

            Text("Choose a source and enter filenames.")
                .font(DesignTokens.captionFont)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(
            maxWidth: .infinity,
            maxHeight: .infinity
        )
        .overlay {
            RoundedRectangle(cornerRadius: 6)
                .stroke(
                    Color(nsColor: .separatorColor),
                    lineWidth: 1
                )
        }
    }

    private var footer: some View {
        VStack(spacing: 10) {
            SummaryView(summary: state.summary)

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Original files remain untouched.")
                        .font(DesignTokens.captionFont)
                        .foregroundStyle(.secondary)

                    if state.phase == .completed {
                        Text(
                            "RAW size: \(state.formattedMatchedFileSize)"
                        )
                        .font(DesignTokens.captionFont)
                        .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                if state.phase == .completed,
                   state.transferState == .idle,
                   state.transferReport == nil {
                    Button(copyButtonTitle, action: state.prepareTransfer)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .disabled(!state.canPrepareTransfer)
                } else if state.transferState == .idle,
                          state.transferReport == nil {
                    MatchingControlsView(
                        phase: state.phase,
                        canMatch: state.canMatch,
                        onMatch: state.startMatching,
                        onCancel: state.cancelMatching
                    )
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
    }

    private var copyButtonTitle: String {
        "Copy \(state.transferableFileCount) RAW Files"
    }
}

#Preview {
    ContentView()
        .environment(AppState())
        .frame(width: 900, height: 600)
}
