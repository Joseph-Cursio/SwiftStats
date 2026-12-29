import PropertyBased
import SwiftParser
@testable import SwiftStatsCore
import Testing

/// What the function body generator draws (test design D14): from a fixed
/// seed, a thousand files reach each form of function and each kind of
/// body an exact number of times; every file parses with no error, declares
/// what its pieces name and one thing they don't, and starts its drawn
/// members where it says. The counts hold under this engine's generator
/// code; a change to a rate or a pool in `FunctionBodyGen` redraws them.
@Suite("Function body generator")
struct FunctionBodyGenTests {
    /// The draws each meta-test makes.
    static let draws = 1_000
    /// The attempts allowed per draw: nothing rejects a value, so one is
    /// always enough.
    static let attempts = 10
    /// The fixed seed the meta-tests draw from.
    static let seeded = Xoshiro(seed: (1, 2, 3, 4))

    /// The thousand draws.
    private static func drafted() throws -> [FunctionBodyDraft] {
        var random = seeded
        return try (0..<draws).map { _ in try FunctionBodyGen.drafted.run(using: &random, limit: attempts) }
    }

    @Test("a thousand files reach each form of function and kind of body an exact number of times")
    func census() throws {
        var counts: [String: Int] = [:]
        for draft in try Self.drafted() {
            for label in FunctionBodyGen.labels(of: draft) {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == [
            "a base name of two keys": 610,
            "a call that is no key": 795,
            "a function in a macro's arguments": 203,
            "a function on line 1 after a byte order mark": 316,
            "a function on line 1 with no byte order mark": 199,
            "a key called twice": 843,
            "a nested function": 246,
            "a property's accessors": 227,
            "a scored initial value": 213,
            "a shorthand subscript": 229,
            "a subscript through its accessors": 423,
            "a subscript through its accessors with a parameter kind": 348,
            "accessors on one line": 284,
            "calls in a closure": 180
        ])
    }

    @Test("every file parses with no error, and its drawn members start where it says")
    func filesParse() throws {
        for draft in try Self.drafted() {
            let rendered = draft.rendered
            let lines = rendered.text.split(separator: "\n", omittingEmptySubsequences: false)
            let start = rendered.firstMemberLine - 1

            #expect(Parser.parse(source: rendered.text).hasError == false, "\(rendered.text)")
            #expect(Array(lines[..<start].suffix(FunctionBodyGen.hostHeader.count)).map(String.init)
                == FunctionBodyGen.hostHeader)
            #expect(rendered.macroLine.map { String(lines[$0 - 1]) }
                == (draft.hasMacroFunction ? FunctionBodyGen.macroFunction : nil))
        }
    }

    @Test("the scaffold declares what the file names, and one line that it doesn't")
    func scaffoldIsWhatIsNamed() throws {
        let declared = Set(FunctionBodyGen.scaffold.map(\.name))
        let host = FunctionBodyGen.hostHeader[0]
        #expect(declared.count == FunctionBodyGen.scaffold.count)
        #expect(FunctionBodyGen.pieces.flatMap(\.needs).allSatisfy(declared.contains))
        for draft in try Self.drafted() {
            let named = draft.named
            var owner = ""
            var written: Set<String> = []
            for line in draft.rendered.text.split(separator: "\n").prefix(while: { $0 != host }) {
                if let type = FunctionBodyGen.scaffoldTypes.first(where: { "\($0.header) {" == line }) {
                    owner = type.header
                } else if line == "}" {
                    owner = ""
                } else if let known = FunctionBodyGen.scaffold.first(where: { $0.owner == owner && $0.text == line }) {
                    #expect(written.insert(known.name).inserted, "\(known.name) is declared twice")
                }
            }

            #expect(named.isSubset(of: written))
            #expect(written.count == min(named.count + 1, declared.count))
        }
    }
}
