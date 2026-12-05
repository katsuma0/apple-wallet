import Foundation

/// A small CSV reader. Handles quoted cells, doubled quotes, Windows line endings and tab-separated pastes.
public enum CSV {
    public static func parse(_ text: String) -> [[String]] {
        let firstLine = text.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        let delimiter: Character = (firstLine.contains("\t") && !firstLine.contains(",")) ? "\t" : ","

        var rows: [[String]] = []
        var row: [String] = []
        var cell = ""
        var quoted = false
        var index = text.startIndex

        func endRow() {
            row.append(cell)
            cell = ""
            if !(row.count == 1 && row[0].trimmingCharacters(in: .whitespaces).isEmpty) { rows.append(row) }
            row = []
        }

        while index < text.endIndex {
            let character = text[index]
            let next = text.index(after: index)
            if quoted {
                if character == "\"" {
                    if next < text.endIndex, text[next] == "\"" {
                        cell.append("\"")
                        index = text.index(after: next)
                        continue
                    }
                    quoted = false
                } else {
                    cell.append(character)
                }
            } else if character == "\"" && cell.isEmpty {
                quoted = true
            } else if character == delimiter {
                row.append(cell)
                cell = ""
            } else if character.isNewline {
                endRow()
            } else {
                cell.append(character)
            }
            index = next
        }
        if !cell.isEmpty || !row.isEmpty { endRow() }
        return rows
    }

    /// First row is the header. Header names are trimmed and lowercased so {Name} and {name} both match.
    public static func records(_ text: String) -> (headers: [String], rows: [[String: String]]) {
        let table = parse(text)
        guard let first = table.first else { return ([], []) }
        let headers = first.map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        let rows = table.dropFirst().map { cells -> [String: String] in
            var record: [String: String] = [:]
            for (position, header) in headers.enumerated() where !header.isEmpty {
                record[header] = position < cells.count ? cells[position].trimmingCharacters(in: .whitespaces) : ""
            }
            return record
        }
        return (headers.filter { !$0.isEmpty }, Array(rows))
    }
}

extension PassDesign {
    /// A copy with every {column} token swapped for that row's value, and a fresh identity so Wallet keeps each one.
    public func filled(with values: [String: String]) -> PassDesign {
        func fill(_ text: String) -> String {
            guard text.contains("{") else { return text }
            var out = text
            for (key, value) in values {
                out = out.replacingOccurrences(of: "{\(key)}", with: value, options: .caseInsensitive)
            }
            return out
        }
        func fill(_ fields: [PassField]) -> [PassField] {
            fields.map { field in
                var copy = field
                copy.label = fill(field.label)
                copy.value = fill(field.value)
                return copy
            }
        }

        var copy = self
        copy.id = UUID()
        copy.serialNumber = UUID().uuidString
        copy.logoText = fill(logoText)
        copy.organizationName = fill(organizationName)
        copy.passDescription = fill(passDescription)
        copy.headerFields = fill(headerFields)
        copy.primaryFields = fill(primaryFields)
        copy.secondaryFields = fill(secondaryFields)
        copy.auxiliaryFields = fill(auxiliaryFields)
        copy.backFields = fill(backFields)
        if var code = barcode {
            code.message = fill(code.message)
            code.altText = fill(code.altText)
            copy.barcode = code
        }
        return copy
    }
}
