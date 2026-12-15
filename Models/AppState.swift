import Foundation
import Observation

@MainActor
@Observable
final class AppState {
    var filenameText = "" {
        didSet {
            if filenameText != oldValue {
                invalidateMatchingResults()
            }
        }
    }
    private(set) var sourceFolder: FolderSelection?
    private(set) var destinationFolder: FolderSelection?
    private(set) var errorMessage: String?
    private(set) var summary = MatchSummary.unavailable
    private(set) var phase = MatchingPhase.idle
    private(set) var matchingResults: [MatchingResult] = []
    private(set) var scanWarnings: [ScanWarning] = []
    private(set) var totalMatchedFileSize: Int64 = 0
    private(set) var ambiguousResolutions: [String: URL] = [:]
    private(set) var transferState = TransferState.idle
    private(set) var transferProgress = TransferProgress.zero
    private(set) var pendingTransferPlan: TransferPlan?
    private(set) var transferReport: TransferReport?

    @ObservationIgnored private var sourceAccess: SecurityScopedResource?
    @ObservationIgnored private var destinationAccess: SecurityScopedResource?
    @ObservationIgnored private let scanner: any RawDirectoryScanning
    @ObservationIgnored private let matchingEngine: MatchingEngine
    @ObservationIgnored private let transferPlanner: any TransferPlanning
    @ObservationIgnored private let transferService: FileTransferService
    @ObservationIgnored private var matchingTask: Task<Void, Never>?
    @ObservationIgnored private var transferTask: Task<Void, Never>?
    @ObservationIgnored private var operationID = UUID()
    @ObservationIgnored private var transferOperationID = UUID()

    init(
        scanner: any RawDirectoryScanning = RawDirectoryScanner(),
        matchingEngine: MatchingEngine = MatchingEngine(),
        transferPlanner: any TransferPlanning = TransferPlanner(),
        transferService: FileTransferService = FileTransferService()
    ) {
        self.scanner = scanner
        self.matchingEngine = matchingEngine
        self.transferPlanner = transferPlanner
        self.transferService = transferService
    }

    var requestedFilenames: [RequestedFilename] {
        FilenameInputParser.requests(from: filenameText)
    }

    var uniqueFilenames: [String] {
        requestedFilenames.map(\.original)
    }

    var uniqueFilenameCount: Int {
        requestedFilenames.count
    }

    var canMatch: Bool {
        sourceFolder != nil &&
            !requestedFilenames.isEmpty &&
            !phase.isRunning &&
            transferState == .idle &&
            transferReport == nil
    }

    var formattedMatchedFileSize: String {
        ByteCountFormatter.string(fromByteCount: totalMatchedFileSize, countStyle: .file)
    }

    var isSelectionLocked: Bool {
        transferState.isBusy
    }

    var unresolvedAmbiguousCount: Int {
        matchingResults.filter {
            $0.status == .ambiguous && ambiguousResolutions[$0.id] == nil
        }.count
    }

    var transferableFileCount: Int {
        Set(selectedRawFiles.map(\.url)).count
    }

    var canPrepareTransfer: Bool {
        phase == .completed &&
            transferableFileCount > 0 &&
            destinationFolder != nil &&
            transferState == .idle &&
            transferReport == nil
    }

    func setSourceFolder(_ url: URL) {
        guard !isSelectionLocked else { return }
        setFolder(url, kind: .source)
    }

    func setDestinationFolder(_ url: URL) {
        guard !isSelectionLocked else { return }
        setFolder(url, kind: .destination)
    }

    func clearFilenames() {
        guard !isSelectionLocked else { return }
        filenameText = ""
        errorMessage = nil
    }

    func handleFilenameImport(_ result: Result<URL, any Error>) {
        guard !isSelectionLocked else { return }
        do {
            let url = try result.get()
            let importedText = try FilenameImportService.readText(from: url)
            filenameText = FilenameInputParser.merging(filenameText, with: importedText)
            errorMessage = nil
        } catch {
            errorMessage = "Could not import that file. Choose a readable TXT or CSV file."
        }
    }

    func startMatching() {
        guard canMatch, let sourceResource = sourceAccess else { return }

        let sourceURL = sourceResource.url
        let requests = requestedFilenames
        let currentOperationID = UUID()
        operationID = currentOperationID
        matchingTask?.cancel()
        matchingResults = []
        scanWarnings = []
        totalMatchedFileSize = 0
        summary = .unavailable
        errorMessage = nil
        phase = .scanning

        matchingTask = Task { [weak self] in
            guard let self else { return }
            defer { _ = sourceResource }

            do {
                let index = try await scanner.scan(directory: sourceURL)
                try Task.checkCancellation()
                guard operationID == currentOperationID else { return }

                scanWarnings = index.warnings
                phase = .matching

                let output = try await matchingEngine.matchOffMain(
                    requests: requests,
                    index: index
                )
                try Task.checkCancellation()
                guard operationID == currentOperationID else { return }

                matchingResults = output.results
                refreshResolvedSummary()
                phase = .completed
                matchingTask = nil
            } catch is CancellationError {
                guard operationID == currentOperationID else { return }
                phase = .cancelled
                matchingTask = nil
            } catch {
                guard operationID == currentOperationID else { return }
                errorMessage = error.localizedDescription
                phase = .failed
                matchingTask = nil
            }
        }
    }

    func cancelMatching() {
        guard phase.isRunning else { return }
        operationID = UUID()
        matchingTask?.cancel()
        matchingTask = nil
        matchingResults = []
        scanWarnings = []
        totalMatchedFileSize = 0
        summary = .unavailable
        phase = .cancelled
    }

    func selectAmbiguousCandidate(resultID: String, candidateURL: URL) {
        guard !isSelectionLocked,
              let result = matchingResults.first(where: { $0.id == resultID }),
              result.status == .ambiguous,
              result.candidates.contains(where: { $0.url == candidateURL }) else {
            return
        }
        ambiguousResolutions[resultID] = candidateURL
        invalidateTransferState()
        refreshResolvedSummary()
    }

    func clearAmbiguousResolution(resultID: String) {
        guard !isSelectionLocked else { return }
        ambiguousResolutions.removeValue(forKey: resultID)
        invalidateTransferState()
        refreshResolvedSummary()
    }

    func prepareTransfer() {
        guard canPrepareTransfer,
              let sourceResource = sourceAccess,
              let destinationResource = destinationAccess else { return }

        let currentID = UUID()
        transferOperationID = currentID
        transferState = .planning
        transferProgress = .zero
        pendingTransferPlan = nil
        errorMessage = nil

        let results = matchingResults
        let resolutions = ambiguousResolutions
        transferTask = Task { [weak self] in
            guard let self else { return }
            defer {
                _ = sourceResource
                _ = destinationResource
            }

            do {
                let plan = try await transferPlanner.plan(
                    results: results,
                    resolutions: resolutions,
                    sourceDirectory: sourceResource.url,
                    destinationDirectory: destinationResource.url
                )
                try Task.checkCancellation()
                guard transferOperationID == currentID else { return }

                if plan.items.isEmpty {
                    transferReport = reportFromPreflight(plan)
                    transferState = .completed
                } else {
                    pendingTransferPlan = plan
                    transferState = .awaitingConfirmation
                }
                transferTask = nil
            } catch is CancellationError {
                guard transferOperationID == currentID else { return }
                transferState = .idle
                transferTask = nil
            } catch {
                guard transferOperationID == currentID else { return }
                errorMessage = error.localizedDescription
                transferState = .failed
                transferTask = nil
            }
        }
    }

    func confirmTransfer() {
        guard transferState == .awaitingConfirmation,
              let plan = pendingTransferPlan,
              let sourceResource = sourceAccess,
              let destinationResource = destinationAccess else { return }

        let currentID = transferOperationID
        pendingTransferPlan = nil
        transferState = .transferring
        transferProgress = TransferProgress(
            currentFilename: nil,
            completedFileCount: 0,
            totalFileCount: plan.items.count,
            bytesProcessed: 0,
            totalBytes: plan.totalBytes
        )

        transferTask = Task { [weak self] in
            guard let self else { return }
            defer {
                _ = sourceResource
                _ = destinationResource
            }

            let report = await transferService.transfer(plan: plan) { [weak self] progress in
                await self?.applyTransferProgress(
                    progress,
                    operationID: currentID
                )
            }

            guard transferOperationID == currentID else { return }
            transferReport = report
            transferState = report.wasCancelled ? .cancelled : .completed
            transferTask = nil
        }
    }

    @MainActor
    private func applyTransferProgress(
        _ progress: TransferProgress,
        operationID: UUID
    ) {
        guard transferOperationID == operationID else { return }
        transferProgress = progress
    }

    func cancelTransfer() {
        guard transferState.isBusy else { return }
        if transferState == .awaitingConfirmation {
            pendingTransferPlan = nil
            transferState = .idle
            return
        }
        transferTask?.cancel()
    }

    func startNewSelection() {
        guard !transferState.isBusy else { return }
        matchingTask?.cancel()
        transferTask?.cancel()
        sourceAccess = nil
        destinationAccess = nil
        sourceFolder = nil
        destinationFolder = nil
        filenameText = ""
        errorMessage = nil
        invalidateMatchingResults()
    }

    func openDestination() {
        guard let destinationAccess else { return }
        ReportInteractionService.openDestination(destinationAccess.url)
    }

    func copyTransferReport() {
        guard let transferReport else { return }
        ReportInteractionService.copyReport(transferReport)
    }

    func exportTransferReport(_ format: ReportInteractionService.ExportFormat) {
        guard let transferReport else { return }
        do {
            try ReportInteractionService.export(transferReport, format: format)
            errorMessage = nil
        } catch {
            errorMessage = "The report could not be exported: \(error.localizedDescription)"
        }
    }

    private enum FolderKind {
        case source
        case destination
    }

    private func setFolder(_ url: URL, kind: FolderKind) {
        let access = SecurityScopedResource(url: url)

        guard FileSystemValidation.isDirectory(url) else {
            errorMessage = "The dropped item is not a folder."
            return
        }

        let selection = FolderSelection(url: url)

        switch kind {
        case .source:
            invalidateMatchingResults()
            sourceAccess = access
            sourceFolder = selection
        case .destination:
            invalidateTransferState()
            destinationAccess = access
            destinationFolder = selection
        }

        errorMessage = nil
    }

    private func invalidateMatchingResults() {
        operationID = UUID()
        matchingTask?.cancel()
        matchingTask = nil
        matchingResults = []
        ambiguousResolutions = [:]
        scanWarnings = []
        totalMatchedFileSize = 0
        summary = .unavailable
        phase = .idle
        invalidateTransferState()
    }

    private var selectedRawFiles: [RawFile] {
        matchingResults.compactMap { result in
            if let matched = result.matchedFile { return matched }
            guard let selectedURL = ambiguousResolutions[result.id] else { return nil }
            return result.candidates.first { $0.url == selectedURL }
        }
    }

    private func refreshResolvedSummary() {
        let resolvedCount = ambiguousResolutions.count
        let directlyMatched = matchingResults.filter { $0.status == .matched }.count
        let missing = matchingResults.filter { $0.status == .missing }.count
        let ambiguous = matchingResults.filter { $0.status == .ambiguous }.count

        summary = MatchSummary(
            matched: directlyMatched + resolvedCount,
            missing: missing,
            ambiguous: max(ambiguous - resolvedCount, 0),
            total: matchingResults.count
        )
        totalMatchedFileSize = selectedRawFiles.reduce(0) { $0 + $1.fileSize }
    }

    private func invalidateTransferState() {
        transferOperationID = UUID()
        transferTask?.cancel()
        transferTask = nil
        transferState = .idle
        transferProgress = .zero
        pendingTransferPlan = nil
        transferReport = nil
    }

    private func reportFromPreflight(_ plan: TransferPlan) -> TransferReport {
        TransferReport(
            operationDate: plan.operationDate,
            sourceDirectory: plan.sourceDirectory.path(percentEncoded: false),
            destinationDirectory: plan.destinationDirectory.path(percentEncoded: false),
            entries: plan.preliminaryEntries.sorted { $0.order < $1.order },
            wasCancelled: false
        )
    }
}

