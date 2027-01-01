import Foundation
import Testing

// WHITEBOX: the prompt text is internal and must match the app's component declarations exactly.
@testable import SpindleClew

@Suite("Clew component prompt")
struct ClewComponentPromptTests {
    /// The app target needs a newer toolchain than the packages, so its component declarations are
    /// compared as text.
    private func declaredSignatures() throws -> Set<String> {
        let root = URL(fileURLWithPath: #filePath).pathComponents.dropLast(5).joined(separator: "/")
        let folder = URL(fileURLWithPath: root).appendingPathComponent("Apps/SpindleIOS/Sources/Clew")
        let components = try String(
            contentsOf: folder.appendingPathComponent("ClewComponents.swift"), encoding: .utf8
        )
        let registered = try #require(components.firstMatch(of: /components: \[([^\]]*)\]/)).1
        var signatures: Set<String> = []
        for file in ["ClewComponents.swift", "ClewChartComponents.swift"] {
            let source = try String(contentsOf: folder.appendingPathComponent(file), encoding: .utf8)
            for declaration in source.components(separatedBy: "@OpenUIName(\"").dropFirst() {
                let name = declaration.prefix { $0 != "\"" }
                let props = declaration.components(separatedBy: "\n").dropFirst()
                    .prefix { $0 != "}" && !$0.contains("var body") && !$0.contains("@Environment") }
                    .compactMap(Self.prop)
                // An unregistered type would be described to the model but never drawn.
                let type = try #require(declaration.firstMatch(of: /struct (\w+)/)).1
                #expect(
                    registered.contains("\(type).self"),
                    "\(type) is missing from ClewComponents.library"
                )
                signatures.insert("\(name)(\(props.joined(separator: ", ")))")
            }
        }
        return signatures
    }

    private static func prop(_ line: String) -> String? {
        guard line.hasPrefix("    var ") else { return nil }
        let parts = line.dropFirst(8).components(separatedBy: ": ")
        guard parts.count == 2 else { return nil }
        let isOptional = parts[1].hasSuffix("?")
        let type = isOptional ? String(parts[1].dropLast()) : parts[1]
        return "\(parts[0])\(isOptional ? "?" : ""): \(promptType(type))"
    }

    private static func promptType(_ type: String) -> String {
        if type.hasPrefix("["), type.hasSuffix("]") {
            return promptType(String(type.dropFirst().dropLast())) + "[]"
        }
        return switch type {
        case "String": "string"
        case "Double": "number"
        case "OpenUIChildren": "any[]"
        case "SpindlePillar": "Pillar"
        default: type.replacingOccurrences(of: "Clew", with: "")
        }
    }

    @Test("AC-1: the prompt lists exactly the components the app can draw")
    func promptMatchesApp() throws {
        #expect(try declaredSignatures() == Set(ClewComponentPrompt.signatures))
    }

    @Test("The system prompt explains the components and its example is a complete block")
    func promptCarriesRules() {
        let prompt = BYOKHarnessSystemPrompt.build(memories: [], trainingStyle: nil)
        #expect(ClewComponentPrompt.signatures.allSatisfy { prompt.contains($0) })
        let example = ClewReplySegment.split(prompt).compactMap { segment -> String? in
            guard case .component(let source, isComplete: true) = segment else { return nil }
            return source
        }
        #expect(example.count == 1 && example.first?.hasPrefix("root = Stack([") == true)
    }
}
