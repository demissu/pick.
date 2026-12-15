import Foundation

enum FilenameInputParser {
    private static let filenameHeaders: Set<String> = [
        "filename",
        "file name",
        "file_name",
        "image filename",
        "image_filename"
    ]

    static func requests(from input: String) -> [RequestedFilename] {
        let rows = delimitedRows(from: input)
        let values = filenameColumnValues(from: rows)
        var seen = Set<String>()

        return values.compactMap { value in
            let original = cleaned(value)
            guard !original.isEmpty else { return nil }
            guard let normalized = FilenameNormalizer.normalizedBasename(from: original) else {
                return nil
            }
            guard seen.insert(normalized).inserted else { return nil }
            return RequestedFilename(original: original, normalizedBasename: normalized)
        }
    }

    static func uniqueFilenames(from input: String) -> [String] {
        requests(from: input).map(\.original)
    }

    static func merging(_ existing: String, with imported: String) -> String {
        guard !existing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return imported
        }
        guard !imported.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return existing
        }
        return existing + (existing.hasSuffix("\n") ? "" : "\n") + imported
    }

    private static func filenameColumnValues(from rows: [[String]]) -> [String] {
        guard let firstNonemptyIndex = rows.firstIndex(where: { row in
            row.contains { !cleaned($0).isEmpty }
        }) else {
            return []
        }

        let firstRow = rows[firstNonemptyIndex]
        if let filenameColumn = firstRow.firstIndex(where: { value in
            filenameHeaders.contains(headerKey(value))
        }) {
            return rows.dropFirst(firstNonemptyIndex + 1).compactMap { row in
                guard row.indices.contains(filenameColumn) else { return nil }
                return row[filenameColumn]
            }
        }

        return rows.flatMap { $0 }
    }

    private static func headerKey(_ value: String) -> String {
        cleaned(value)
            .precomposedStringWithCanonicalMapping
            .folding(options: [.caseInsensitive], locale: FilenameNormalizer.matchingLocale)
    }

    private static func cleaned(_ value: String) -> String {
        value.trimmingCharacters(
            in: CharacterSet(charactersIn: "\u{FEFF}").union(.whitespacesAndNewlines)
        )
    }

    private static func delimitedRows(from input: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var isInsideQuotes = false
        var index = input.startIndex

        func finishField() {
            row.append(field)
            field = ""
        }

        func finishRow() {
            finishField()
            rows.append(row)
            row = []
        }

        while index < input.endIndex {
            let character = input[index]

            if character == "\"" {
                let next = input.index(after: index)
                if isInsideQuotes, next < input.endIndex, input[next] == "\"" {
                    field.append("\"")
                    index = input.index(after: next)
                    continue
                }
                isInsideQuotes.toggle()
            } else if !isInsideQuotes, character == "," || character == ";" || character == "\t" {
                finishField()
            } else if !isInsideQuotes, character == "\n" || character == "\r" || character == "\r\n" {
                finishRow()
                if character == "\r" {
                    let next = input.index(after: index)
                    if next < input.endIndex, input[next] == "\n" {
                        index = next
                    }
                }
            } else {
                field.append(character)
            }

            index = input.index(after: index)
        }

        if !field.isEmpty || !row.isEmpty {
            finishRow()
        }

        return rows
    }
}

