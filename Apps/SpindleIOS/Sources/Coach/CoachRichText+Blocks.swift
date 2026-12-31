import SwiftUI

extension CoachRichText {
    enum Block {
        case text(String), heading(String, Int), code(String, String), table([[String]]), divider
    }

    var blocks: [Block] {
        let lines = Array(source.split(separator: "\n", omittingEmptySubsequences: false)).map(String.init)
        var blocks: [Block] = []
        var index = 0
        while index < lines.count {
            let line = lines[index]
            index += 1
            if line.hasPrefix("```") {
                let code = consumeLines(lines, from: &index) { !$0.hasPrefix("```") }
                index += 1
                blocks.append(.code(code.joined(separator: "\n"), String(line.dropFirst(3))))
            } else if line.contains("|"), index < lines.count, isTableSeparator(lines[index]) {
                index += 1
                let rows = consumeLines(lines, from: &index) { $0.contains("|") }
                blocks.append(.table(([line] + rows).map { cells(in: $0) }))
            } else if line == "---" || line == "***" {
                blocks.append(.divider)
            } else if let block = parseLine(line) {
                blocks.append(block)
            }
        }
        return blocks
    }

    private func consumeLines(
        _ lines: [String], from index: inout Int, while shouldConsume: (String) -> Bool
    ) -> [String] {
        let start = index
        while index < lines.count, shouldConsume(lines[index]) {
            index += 1
        }
        return Array(lines[start ..< index])
    }

    private func parseLine(_ line: String) -> Block? {
        let level = line.prefix(while: { $0 == "#" }).count
        let content = line.dropFirst(level)
        if (1 ... 6).contains(level), content.first == " " {
            return .heading(String(content.dropFirst()), level)
        }
        guard !line.isEmpty else { return nil }
        return .text(line.replacingOccurrences(
            of: #"^(\s*)[-*] "#,
            with: "$1• ",
            options: .regularExpression
        ))
    }

    func cells(in row: String) -> [String] {
        var trimmed = row.trimmingCharacters(in: .whitespaces)
        if trimmed.first == "|" {
            trimmed.removeFirst()
        }
        if trimmed.last == "|" {
            trimmed.removeLast()
        }
        return trimmed.split(separator: "|", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    func isTableSeparator(_ row: String) -> Bool {
        guard row.contains("|") else { return false }
        let columns = cells(in: row)
        return !columns.isEmpty && columns.allSatisfy {
            $0.trimmingCharacters(in: CharacterSet(charactersIn: ":")).range(
                of: #"^-{3,}$"#,
                options: .regularExpression
            ) !=
                nil
        }
    }
}
