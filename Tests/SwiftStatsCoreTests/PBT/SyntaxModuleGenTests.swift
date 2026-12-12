import Foundation
import PropertyBased
import SwiftParser
@testable import SwiftStatsCore
import Testing

/// What the drafted package generator draws (M7b design §9.4, census): from
/// a fixed seed, a thousand drafts reach each kind, nested, local and
/// extension types, two local types sharing a name, a local type's method
/// naming a type it gives an edge to, a struct nested in an extension
/// group, a group extending an external type and one extended in two
/// files, a test target, a file name in NFD and two whose NFC and raw-byte
/// orders disagree, a platform name spelled `Swift.<Name>` where the
/// module declares `<Name>`, each reference form, cycles of two and of
/// three or more, twins and the other classes `SyntaxModuleDraft+Labels`
/// names an exact number of times, read from the drafts alone; a thousand pairs
/// reach an added, a removed and a changed type and an added reference;
/// every draft's files parse with no error, declare each held slot once
/// outside twins, declare each placed group's member once, one level inside
/// its extension of `Array`, `String` or `Double`, in its group's target and
/// file, and each drawn group struct once after that member in the same
/// extension block, and
/// declare each placed local type's member once, of its form, inside its
/// local type and function, in its placed target; and every draft describes
/// its third target as a test target exactly when drawn, which no other
/// target's file imports or names a type of, and names its files, byte for
/// byte, from the table drawn (`Ze\u{301}ro.swift`, spelled in NFD, then
/// `Zf.swift`, in a quarter of drafts), and declares a slot named `Bool`
/// once and spells `Swift.Bool` once, in its target, exactly as its
/// `Shadow` says; a test target is labelled only when it holds a type, an
/// NFD name and an order disagreement are labelled from the names, a
/// `Swift.Bool` spelling only where the plain name would reach the
/// module's `Bool`, and a group in two files only when one target extends
/// one type in two of its files; a sibling group takes the target,
/// type and another file of the group before it; and every draft reports
/// exactly the declarations and references its decisions place, each on a
/// line that reads as its mark says (`+Lines`). The counts hold under this engine's generator code; a
/// change to a rate or pool in `SyntaxModuleGen`, or to the interpreter,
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
        "NFC order differs from raw-byte order": 222,
        "a 2-cycle": 424,
        "a conditional import": 613,
        "a cycle of three or more": 156,
        "a file name in NFD": 261,
        "a file-scoped type": 474,
        "a group extended in two files": 168,
        "a group extending an unknown external type": 195,
        "a local member of form signature": 250,
        "a local type": 686,
        "a nested type": 872,
        "a platform name spelled Swift.<Name>": 206,
        "a reference into another target": 237,
        "a reference of form alias": 468,
        "a reference of form body": 478,
        "a reference of form conformance": 473,
        "a reference of form extensionMember": 492,
        "a reference of form inherit": 475,
        "a reference of form signature": 458,
        "a reference of form stored": 462,
        "a struct nested in an extension group": 241,
        "a target with several files": 833,
        "a test target": 175,
        "a twin declaration": 180,
        "a type nested through an extension": 388,
        "a type of kind actor": 561,
        "a type of kind class": 795,
        "a type of kind enum": 782,
        "a type of kind protocol": 786,
        "a type of kind struct": 887,
        "an extension group": 526,
        "an import of an implicit module": 634,
        "several targets": 653,
        "the dashed target": 318,
        "two cycles of one size": 80,
        "two local types sharing a name": 292
    ]

    /// The census of pairs.
    static let pairCensus: [String: Int] = [
        "a kind changed": 265,
        "a reference added": 303,
        "a type added": 178,
        "a type removed": 380
    ]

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
    /// when the target isn't held or is the slot of a test third target
    /// and the local is placed in another target. The drop is worked out
    /// here, not read from the interpreter's `named(_:from:held:)`.
    static func expectedLocalMembers(_ draft: SyntaxModuleDraft) -> [String: Int] {
        let held = draft.resolved
        let third = SyntaxModuleDraft.dashedPlace
        let hasTest = draft.thirdIsTest && draft.targetCount > third
        let keys = draft.placedLocals.enumerated().map { index, local in
            let module = draft.placedTarget(of: local, held: held)
            let dropped = hasTest && local.target / SyntaxModuleDraft.slotsPerTarget == third && module != third
            let path = dropped ? "Int" : held[local.target]?.path ?? "Int"
            let member = local.form == .signature ? "func sig(_ value: \(path)) {}" : "let ref: \(path)"
            let target = SyntaxModuleDraft.targetNames[module]
            return "\(target) func local\(index)() struct Local\(local.name) \(member)"
        }
        return Dictionary(keys.map { ($0, 1) }) { lhs, _ in lhs }
    }

    /// Whether `draft` describes its third target as a test target under
    /// `Tests/` exactly when it drew one, every other target as a library
    /// under `Sources/`, and no file of another target imports a test
    /// target or names one of its types as a whole word, given its
    /// `files`.
    static func testTargetHolds(_ draft: SyntaxModuleDraft, files: [String: [(name: String, source: String)]]) -> Bool {
        let third = SyntaxModuleDraft.dashedPlace
        let isTest = draft.thirdIsTest && draft.targetCount > third
        let expected = (0..<draft.targetCount).map { target in
            let name = SyntaxModuleDraft.targetNames[target]
            return target == third && isTest ? "test Tests/\(name)" : "library Sources/\(name)"
        }
        let imported = "import \(SyntaxModuleDraft.c99Names[third])"
        let testNames = Set(draft.resolved.values.filter { $0.target == third }.map(\.name))
        let leaks = files.filter { target, texts in
            target != SyntaxModuleDraft.targetNames[third] && texts.contains { text in
                text.source.split(separator: "\n").contains { $0 == imported }
                    || text.source.split { $0.isLetter == false && $0.isNumber == false && $0 != "_" }
                        .contains { testNames.contains(String($0)) }
            }
        }
        let described = draft.describedTargets.map { "\($0.type) \($0.path)" }
        return described == expected && (isTest == false || leaks.isEmpty)
    }

    /// A draft of three targets, the third a test target, one struct in
    /// each of the first two and, when `heldInThird`, one in the third:
    /// nothing else.
    static func testTargetDraft(heldInThird: Bool) -> SyntaxModuleDraft {
        let width = SyntaxModuleDraft.slotsPerTarget
        let slots = (0..<(3 * width)).map { place in
            SyntaxModuleDraft.Slot(
                present: place.isMultiple(of: width) && (place < 2 * width || heldInThird),
                kind: .structType,
                file: 0,
                parent: 0,
                inExtension: false,
                fileScoped: false
            )
        }
        return SyntaxModuleDraft(
            targetCount: 3,
            thirdIsTest: true,
            fileCounts: [1, 1, 1],
            nfdFiles: false,
            slots: slots,
            references: [],
            locals: [],
            groups: [],
            imports: Array(repeating: .bare, count: 3 * SyntaxModuleDraft.fileNames.count),
            twins: [],
            shadow: .absent
        )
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
            var groupMembers: [String: Int] = [:]
            for (target, texts) in files {
                for (name, source) in texts {
                    #expect(Parser.parse(source: source).hasError == false, "\(target)/\(name)")
                    inner.merge(Self.groupStructs(in: source, file: "\(target)/\(name)")) { $0 + $1 }
                    groupMembers.merge(Self.groupMembers(in: source, file: "\(target)/\(name)")) { $0 + $1 }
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
            #expect(inner == Self.expectedGroupStructs(draft), "\(draft.testDescription)")
            #expect(groupMembers == Self.expectedGroupMembers(draft), "\(draft.testDescription)")
            #expect(localMembers == Self.expectedLocalMembers(draft), "\(draft.testDescription)")
            #expect(Self.testTargetHolds(draft, files: files), "\(draft.testDescription)")
            #expect(Self.namesHold(draft, files: files), "\(draft.testDescription)")
            #expect(Self.shadowHolds(draft, files: files, declared: declared), "\(draft.testDescription)")
        }
    }

    @Test("a test third target is labelled only when it holds a type")
    func testTargetNeedsAType() {
        #expect(Self.testTargetDraft(heldInThird: false).labels.contains(SyntaxModuleDraft.testTarget) == false)
        #expect(Self.testTargetDraft(heldInThird: true).labels.contains(SyntaxModuleDraft.testTarget))
    }

    @Test("an NFD file name, and two names whose NFC and raw-byte orders disagree, are labelled from the names")
    func nfdNamesAreLabelled() {
        let alone = Self.namedDraft(nfd: true, files: 1, twins: []).labels
        #expect(alone.contains(SyntaxModuleDraft.nfdFileName))
        #expect(alone.contains(SyntaxModuleDraft.nfcOrderDiffers) == false)
        let beside = Self.namedDraft(nfd: true, files: 2, twins: []).labels
        #expect(beside.contains(SyntaxModuleDraft.nfdFileName))
        #expect(beside.contains(SyntaxModuleDraft.nfcOrderDiffers))
        let plain = Self.namedDraft(nfd: false, files: 3, twins: []).labels
        #expect(plain.contains(SyntaxModuleDraft.nfdFileName) == false)
        #expect(plain.contains(SyntaxModuleDraft.nfcOrderDiffers) == false)
        let names = Self.namedDraft(nfd: true, files: 2, twins: []).fileNames(of: 0).map { Array($0.utf8) }
        #expect(names == [Array("Ze\u{301}ro.swift".utf8), Array("Zf.swift".utf8)])
        #expect(names.first?.contains(0xCC) == true)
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
