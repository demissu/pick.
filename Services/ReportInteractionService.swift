import AppKit
import Foundation
import UniformTypeIdentifiers

@MainActor
enum ReportInteractionService {
    enum ExportFormat {
        case text
        case csv

        var contentType: UTType {
            switch self {
            case .text: .plainText
            case .csv: .commaSeparatedText
            }
        }

        var fileExtension: String {
            switch self {
            case .text: "txt"
            case .csv: "csv"
            }
        }
    }

    static func openDestination(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    static func copyReport(_ report: TransferReport) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects([TransferReportFormatter.text(report) as NSString])
    }

    static func export(_ report: TransferReport, format: ExportFormat) throws {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [format.contentType]
        panel.nameFieldStringValue = "pick-transfer-report.\(format.fileExtension)"
        panel.canCreateDirectories = true

        guard panel.runModal() == .OK, let url = panel.url else { return }
        let content: String
        switch format {
        case .text: content = TransferReportFormatter.text(report)
        case .csv: content = TransferReportFormatter.csv(report)
        }
        try content.write(to: url, atomically: true, encoding: .utf8)
    }
}

