import Foundation
import PropertyBased
import SwiftParser
@testable import SwiftStatsCore
import Testing

/// What the drafted package generator draws (M7b design §9.4, census):
/// from a fixed seed, a thousand drafts reach each kind, nested, local and
/// extension types, a struct nested in an extension group, each reference
/// form, cycles of two and of three or more, twins and the other classes
/// `SyntaxModuleDraft+Labels` names an exact number of times, read from the
/// drafts alone; a thousand pairs reach an added, a removed and a changed
/// type and an added reference; every draft's files parse with no error,
/// declare each held slot once outside twins, and declare each drawn
/// group struct once, one level inside its group's extension of `Array`
/// or `String`, in its group's target. The counts hold under this engine's
/// generator code; a change to a rate or pool in `SyntaxModuleGen`, or to
/// the interpreter, redraws them.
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
        "a 2-cycle": 385,
        "a conditional import": 641,
        "a cycle of three or more": 181,
        "a file-scoped type": 460,
        "a local type": 652,
        "a nested type": 856,
        "a reference into another target": 277,
        "a reference of form alias": 468,
        "a reference of form body": 470,
        "a reference of form conformance": 455,
        "a reference of form extensionMember": 463,
        "a reference of form inherit": 455,
        "a reference of form signature": 450,
        "a reference of form stored": 500,
        "a struct nested in an extension group": 129,
        "a target with several files": 832,
        "a twin declaration": 179,
        "a type nested through an extension": 392,
        "a type of kind actor": 566,
        "a type of kind class": 791,
        "a type of kind enum": 803,
        "a type of kind protocol": 791,
        "a type of kind struct": 896,
        "an extension group": 483,
        "several targets": 639,
        "the dashed target": 322,
        "two cycles of one size": 80,
        "two local types sharing a name": 108
    ]

    /// The census of pairs.
    static let pairCensus: [String: Int] = [
        "a kind changed": 299,
        "a reference added": 316,
        "a type added": 200,
        "a type removed": 400
    ]

    /// How many times `source`, a file of `target`, declares each group
    /// struct, keyed `"<target> <extended type>.Inner<number>"`. A
    /// `struct Inner` line counts under its extended type only when it sits
    /// one level inside an unindented `extension <Type> {` block; any other
    /// counts under `?`, so a struct rendered at file scope, deeper, or
    /// outside its extension never matches a drawn one.
    static func groupStructs(in source: String, target: String) -> [String: Int] {
        var counts: [String: Int] = [:]
        var extended: Substring?
        for line in source.split(separator: "\n") {
            if line.hasPrefix("extension "), line.hasSuffix(" {") {
                extended = line.dropFirst("extension ".count).dropLast(" {".count)
            } else if line == "}" {
                extended = nil
            }
            let words = line.split(separator: " ")
            guard words.first == "struct", words.count > 1, words[1].hasPrefix("Inner") else {
                continue
            }
            let inside = line.hasPrefix(SyntaxModuleRendering.indent + "struct") ? extended : nil
            counts["\(target) \(inside ?? "?").\(words[1])", default: 0] += 1
        }
        return counts
    }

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

    @Test("every draft's files parse with no error, declare each held slot once outside twins, and each group struct")
    func draftsParse() throws {
        var random = Self.seeded
        for _ in 0..<Self.draws {
            let draft = try SyntaxModuleGen.drafted.run(using: &random, limit: Self.attempts)
            let files = draft.files
            var declared: [String: Int] = [:]
            var inner: [String: Int] = [:]
            for (target, texts) in files {
                for (name, source) in texts {
                    #expect(Parser.parse(source: source).hasError == false, "\(target)/\(name)")
                    inner.merge(Self.groupStructs(in: source, target: target)) { $0 + $1 }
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
            let nested = draft.groups.enumerated().filter { $1.module < draft.targetCount && $1.nested }
            let drawn = nested.map { index, group in
                let extended = SyntaxModuleDraft.groupTypes[group.extended % SyntaxModuleDraft.groupTypes.count]
                return "\(SyntaxModuleDraft.targetNames[group.module]) \(extended).Inner\(index)"
            }
            #expect(inner == Dictionary(drawn.map { ($0, 1) }) { lhs, _ in lhs }, "\(draft.testDescription)")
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
