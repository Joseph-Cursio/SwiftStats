import Foundation
import PropertyBased
import SwiftParser
@testable import SwiftStatsCore
import Testing

/// What the drafted package generator draws (M7b design §9.4, census):
/// from a fixed seed, a thousand drafts reach each kind, nested, local and
/// extension types, two local types sharing a name, a local type's method
/// naming a type it gives an edge to, a struct nested in an extension
/// group, each reference form, cycles of two and of three or more, twins
/// and the other classes `SyntaxModuleDraft+Labels` names an exact number
/// of times, read from the drafts alone; a thousand pairs reach an added,
/// a removed and a changed type and an added reference; every draft's
/// files parse with no error, declare each held slot once outside twins,
/// declare each drawn group struct once, one level inside its group's
/// extension of `Array` or `String`, in its group's target, and declare
/// each placed local type's member once, of its form, inside its local
/// type and function, in its placed target. The counts hold under this
/// engine's generator code; a change to a rate or pool in
/// `SyntaxModuleGen`, or to the interpreter, redraws them.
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
        "a 2-cycle": 388,
        "a conditional import": 617,
        "a cycle of three or more": 172,
        "a file-scoped type": 472,
        "a local member of form signature": 270,
        "a local type": 648,
        "a nested type": 865,
        "a reference into another target": 270,
        "a reference of form alias": 430,
        "a reference of form body": 469,
        "a reference of form conformance": 441,
        "a reference of form extensionMember": 477,
        "a reference of form inherit": 447,
        "a reference of form signature": 466,
        "a reference of form stored": 459,
        "a struct nested in an extension group": 180,
        "a target with several files": 841,
        "a twin declaration": 185,
        "a type nested through an extension": 394,
        "a type of kind actor": 579,
        "a type of kind class": 808,
        "a type of kind enum": 790,
        "a type of kind protocol": 787,
        "a type of kind struct": 904,
        "an extension group": 477,
        "several targets": 654,
        "the dashed target": 354,
        "two cycles of one size": 88,
        "two local types sharing a name": 182
    ]

    /// The census of pairs.
    static let pairCensus: [String: Int] = [
        "a kind changed": 286,
        "a reference added": 326,
        "a type added": 197,
        "a type removed": 396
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

    /// How many times `source`, a file of `target`, declares each local
    /// type's member, keyed `"<target> <function> <struct> <member>"`: a
    /// `func local<number>() {` line, the `struct Local<number> {` line one
    /// level inside it, then the member one level inside that. A function
    /// whose next two lines aren't so counts under `?`.
    static func localMembers(in source: String, target: String) -> [String: Int] {
        var counts: [String: Int] = [:]
        let lines = source.split(separator: "\n", omittingEmptySubsequences: false)
        for (place, line) in lines.enumerated() {
            let trimmed = line.drop { $0 == " " }
            guard trimmed.hasPrefix("func local"), trimmed.hasSuffix("() {") else {
                continue
            }
            let pad = String(line.prefix(line.count - trimmed.count))
            let inner = SyntaxModuleRendering.indent
            let header = place + 1 < lines.count ? lines[place + 1] : ""
            let member = place + 2 < lines.count ? lines[place + 2] : ""
            let nested = header.hasPrefix(pad + inner + "struct Local") && header.hasSuffix(" {")
                && member.hasPrefix(pad + inner + inner) && member.dropFirst(pad.count + 2 * inner.count).first != " "
            let key = nested
                ? "\(trimmed.dropLast(" {".count)) \(header.drop { $0 == " " }.dropLast(" {".count)) "
                    + member.drop { $0 == " " }
                : "?"
            counts["\(target) \(key)", default: 0] += 1
        }
        return counts
    }

    /// Each placed local type's member as `localMembers(in:target:)` keys
    /// it, once: in its placed target, a method taking its held target
    /// when its form is `signature`, else a stored property of it, `Int`
    /// when the target isn't held.
    static func expectedLocalMembers(_ draft: SyntaxModuleDraft) -> [String: Int] {
        let held = draft.resolved
        let keys = draft.placedLocals.enumerated().map { index, local in
            let path = held[local.target]?.path ?? "Int"
            let member = local.form == .signature ? "func sig(_ value: \(path)) {}" : "let ref: \(path)"
            let target = SyntaxModuleDraft.targetNames[draft.placedTarget(of: local, held: held)]
            return "\(target) func local\(index)() struct Local\(local.name) \(member)"
        }
        return Dictionary(keys.map { ($0, 1) }) { lhs, _ in lhs }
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

    @Test("every draft's files parse, declare each held slot once outside twins, each group struct and local member")
    func draftsParse() throws {
        var random = Self.seeded
        for _ in 0..<Self.draws {
            let draft = try SyntaxModuleGen.drafted.run(using: &random, limit: Self.attempts)
            let files = draft.files
            var declared: [String: Int] = [:]
            var inner: [String: Int] = [:]
            var localMembers: [String: Int] = [:]
            for (target, texts) in files {
                for (name, source) in texts {
                    #expect(Parser.parse(source: source).hasError == false, "\(target)/\(name)")
                    inner.merge(Self.groupStructs(in: source, target: target)) { $0 + $1 }
                    localMembers.merge(Self.localMembers(in: source, target: target)) { $0 + $1 }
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
            #expect(localMembers == Self.expectedLocalMembers(draft), "\(draft.testDescription)")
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
