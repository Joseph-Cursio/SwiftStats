import Foundation
import Testing

/// Without its issue, an open scenario's question has nowhere to be settled.
struct OpenScenarioTests {
    /// Every `@wip` and `@undecided` scenario has the link of its issue
    /// between its comment and its tag.
    @Test
    func everyOpenScenarioLinksToItsIssue() throws {
        let features = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Features")
        let files = try FileManager.default.subpathsOfDirectory(atPath: features.path)
            .filter { $0.hasSuffix(".feature") }
        #expect(files.isEmpty == false, "No features found in \(features.path)")

        for file in files {
            let text = try String(contentsOf: features.appendingPathComponent(file), encoding: .utf8)
            // The tags and comments since the last line that is neither.
            var above: [String] = []
            for (index, rawLine) in text.components(separatedBy: "\n").enumerated() {
                let line = rawLine.trimmingCharacters(in: .whitespaces)
                guard line.hasPrefix("#") || line.hasPrefix("@") else {
                    above = []
                    continue
                }
                above.append(line)
                let tags = line.hasPrefix("@") ? line.components(separatedBy: " ") : []
                guard tags.contains("@wip") || tags.contains("@undecided") else {
                    continue
                }
                let hasLink = above.contains { $0.contains("/issues/") }
                #expect(hasLink, "\(file):\(index + 1) has no issue link above its tag")
            }
        }
    }
}
