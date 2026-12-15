import Foundation

enum TransferReportFormatter {
    static func text(_ report: TransferReport) -> String {
        var lines = [
            "pick. transfer report",
            "Date: \(isoDate(report.operationDate))",
            "Source: \(report.sourceDirectory)",
            "Destination: \(report.destinationDirectory)",
            ""
        ]

        for entry in report.entries {
            lines.append("[\(entry.status.rawValue)] \(entry.requestedFilename)")
            if let raw = entry.matchedRawFilename { lines.append("  RAW: \(raw)") }
            if let path = entry.relativeSourcePath { lines.append("  Source path: \(path)") }
            if let size = entry.fileSize { lines.append("  Size: \(formatBytes(size))") }
            if let error = entry.errorDescription { lines.append("  Error: \(error)") }
        }

        return lines.joined(separator: "\n") + "\n"
    }

    static func csv(_ report: TransferReport) -> String {
        let header = [
            "operation_date", "source", "destination", "requested_filename",
            "raw_filename", "relative_source_path", "file_size", "status", "error"
        ].joined(separator: ",")

        let rows = report.entries.map { entry in
            [
                isoDate(entry.operationDate),
                entry.sourceDirectory,
                entry.destinationDirectory,
                entry.requestedFilename,
                entry.matchedRawFilename ?? "",
                entry.relativeSourcePath ?? "",
                entry.fileSize.map(String.init) ?? "",
                entry.status.rawValue,
                entry.errorDescription ?? ""
            ].map(csvEscape).joined(separator: ",")
        }

        return ([header] + rows).joined(separator: "\r\n") + "\r\n"
    }

    private static func csvEscape(_ value: String) -> String {
        guard value.contains(",") || value.contains("\"") || value.contains("\n") || value.contains("\r") else {
            return value
        }
        return "\"\(value.replacingOccurrences(of: "\"", with: "\"\""))\""
    }

    private static func isoDate(_ date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }

    private static func formatBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}

