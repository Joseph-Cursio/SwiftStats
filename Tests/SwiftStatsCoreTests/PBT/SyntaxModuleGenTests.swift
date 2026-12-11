import Foundation
import PropertyBased
import SwiftParser
@testable import SwiftStatsCore
import Testing

/// What the drafted package generator draws (M7b design §9.4, census):
/// from a fixed seed, a thousand drafts reach each kind, nested, local and
/// extension types, each reference form, cycles of two and of three or
/// more, twins and the other classes `SyntaxModuleDraft+Labels` names an
/// exact number of times, read from the drafts alone; a thousand pairs
/// reach an added, a removed and a changed type and an added reference;
/// every draft's files parse with no error, and declare each held slot
/// once outside twins. The counts hold under this engine's generator code;
/// a change to a rate or pool in `SyntaxModuleGen`, or to the interpreter,
/// redraws them.
@Suite("Drafted package generator")
struct SyntaxModuleGenTests {
    /// The draws each meta-test makes.
    static let draws = 1_000
    /// The attempts allowed per draw: nothing rejects a value, so one is
    /// always enough.
    static let attempts = 10
    /// The fixed seed the meta-tests draw from.
    static let seeded = Xoshiro(seed: (1, 2, 3, 4))

    /// The census of drafts: how many of the thousand reach each label.
    static let census: [String: Int] = [
        "a 2-cycle": 406,
        "a conditional import": 641,
        "a cycle of three or more": 164,
        "a file-scoped type": 471,
        "a local type": 666,
        "a nested type": 880,
        "a reference into another target": 268,
        "a reference of form alias": 461,
        "a reference of form body": 452,
        "a reference of form conformance": 456,
        "a reference of form extensionMember": 474,
        "a reference of form inherit": 471,
        "a reference of form signature": 467,
        "a reference of form stored": 462,
        "a target with several files": 842,
        "a twin declaration": 183,
        "a type nested through an extension": 397,
        "a type of kind actor": 572,
        "a type of kind class": 801,
        "a type of kind enum": 807,
        "a type of kind protocol": 796,
        "a type of kind struct": 901,
        "an extension group": 497,
        "several targets": 673,
        "the dashed target": 353,
        "two cycles of one size": 93,
        "two local types sharing a name": 83
    ]

    /// The census of pairs.
    static let pairCensus: [String: Int] = [
        "a kind changed": 299,
        "a reference added": 337,
        "a type added": 192,
        "a type removed": 428
    ]

    @Test("a thousand drafts reach each kind, form, nesting, cycle and package shape exactly so often")
    func classes() throws {
        var random = Self.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            let draft = try SyntaxModuleGen.drafted.run(using: &random, limit: Self.attempts)
            for label in draft.labels {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == Self.census)
    }

    @Test("a thousand pairs reach an added, a removed and a changed type and an added reference exactly so often")
    func pairClasses() throws {
        var random = Self.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            let pair = try SyntaxModuleGen.pair.run(using: &random, limit: Self.attempts)
            for label in pair.labels {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == Self.pairCensus)
    }

    @Test("every draft's files parse with no error and declare each held slot once outside twins")
    func draftsParse() throws {
        var random = Self.seeded
        for _ in 0..<Self.draws {
            let draft = try SyntaxModuleGen.drafted.run(using: &random, limit: Self.attempts)
            let files = draft.files
            var declared: [String: Int] = [:]
            for (target, texts) in files {
                for (name, source) in texts {
                    #expect(Parser.parse(source: source).hasError == false, "\(target)/\(name)")
                    let lines = source.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
                    var inTwin = false
                    for line in lines {
                        inTwin = line == "#if TWIN" ? true : (line == "#endif" ? false : inTwin)
                        for kind in SyntaxModuleDraft.Kind.allCases where inTwin == false {
                            let words = line.split(separator: " ")
                            if let place = words.firstIndex(of: Substring(kind.rawValue)), place + 1 < words.count,
                               words.last == "{", words[place + 1].hasPrefix("Local") == false {
                                declared["\(target) \(words[place + 1].prefix { $0 != ":" })", default: 0] += 1
                            }
                        }
                    }
                }
            }
            let held = draft.resolved.values.map { "\(SyntaxModuleDraft.targetNames[$0.target]) \($0.name)" }
            #expect(declared == Dictionary(held.map { ($0, 1) }) { lhs, _ in lhs }, "\(draft.testDescription)")
        }
    }

    @Test("a twin goes in another file of its target when it has two or more, and takes another kind than its type")
    func twinsDiffer() {
        let type = SyntaxModuleDraft.Resolved(
            place: 0,
            target: 0,
            name: "A0",
            path: "A0",
            kind: .structType,
            parent: nil,
            root: 0,
            file: 1,
            inExtension: false,
            fileScoped: false
        )
        let files = (0..<6).map { SyntaxModuleRendering.twinFile($0, of: type, files: 3) }
        #expect(files == [2, 0, 2, 0, 2, 0])
        #expect(SyntaxModuleRendering.twinFile(4, of: type, files: 1) == 0)
        #expect(SyntaxModuleRendering.twinKind(.structType, of: type) == .actorType)
        #expect(SyntaxModuleRendering.twinKind(.enumType, of: type) == .enumType)
    }
}
