import Foundation
import PropertyBased
import SwiftParser
@testable import SwiftStatsCore
import Testing

/// What the drafted package edit generator draws (round 2, design-v2 §4.2,
/// census): from a fixed seed, a thousand renames reach each class
/// `SyntaxModuleEditGen+RenameLabels` names an exact number of times, each
/// counted by the branch that produced it, refusals and their reasons
/// among them; and every rename leaves the draft as drawn, gives each
/// target the C99 name SwiftPM derives from its name, renders files that
/// parse with no error and are today's with each renamed name replaced as
/// a whole word, describes the new names and reports today's lines, and
/// declares each held slot once under its new name in its new target,
/// byte for byte; and its names are vetted: no new name is a Swift
/// keyword, a name the text spells, a module's name, or a platform type,
/// two held types share a simple name only under two parents of one
/// target, as the sub-branch gives, and no two targets' folders fold to
/// one. A thousand moves likewise reach each class
/// `SyntaxModuleEditGen+Move` names, and every move is checked against its
/// text (`+Move`, `+MoveText`). A thousand unrelated additions and a
/// thousand growing ones reach each class `SyntaxModuleEditGen+Additions`
/// names, and every addition is checked against its text (`+Additions`,
/// `+AdditionText`). The counts hold under this engine's generator code; a
/// change to a rate or pool in `SyntaxModuleGen` or `SyntaxModuleEditGen`,
/// or to the interpreter, redraws them.
@Suite("Drafted package edit generator")
struct SyntaxModuleEditGenTests {
    /// The draws each meta-test makes.
    static let draws = 1_000
    /// The attempts allowed per draw: nothing rejects a value, so one is
    /// always enough.
    static let attempts = 10
    /// The fixed seed the meta-tests draw from.
    static let seeded = Xoshiro(seed: (1, 2, 3, 4))

    /// The census of renames: how many of the thousand reach each label.
    /// R2.6 (100 runs) needs its two sub-branches, "a simple name under two
    /// parents" and "a name re-spelled in NFD", in at least 194 each, D14's
    /// count for 100 runs with design-v2's 1.5× margin, and the class of
    /// its planted identities sorted in NFC, "two identities ordered apart
    /// by NFC", which the NFD sub-branch's partner gives
    /// (`SyntaxModuleEditGen+RenameApart`): 270. Its planted join of
    /// extension facts by last path component changes the block only on "a
    /// shared name on a type whose extension the block shows", a subset of
    /// "a shared name on an extended type" its calibration found, which the
    /// drafts hold too rarely (30 of 1,000 drawn as drafted), so a rename's
    /// draft is sometimes chosen for it, its pair given extension members
    /// (`SyntaxModuleEditGen+RenameAims`): 234. The cycle classes read the
    /// cycles SwiftCodeMetrics stores (`SyntaxModuleDraft.edgeCycles`); a
    /// draft is chosen for two cycles of one size likewise, and the
    /// rename's last step names a member to swap two such cycles
    /// (`SyntaxModuleEditGen+RenameReorder`), so "two cycles of one size
    /// reordered by the rename", the class of R2.6's planted cycle numbers
    /// kept from the old names and of its example
    /// `renameSwapsEqualCycleNumbers`, is 226 (12 as drafted, 68 on chosen
    /// drafts alone).
    static let census: [String: Int] = [
        "a cycle member renamed to reorder two cycles of one size": 156,
        "a draft chosen for a pair under two parents": 230,
        "a draft chosen for two cycles of one size": 405,
        "a name re-spelled in NFD": 379,
        "a nested slot renamed": 440,
        "a path renamed through its parent": 344,
        "a renamed target's C99 name differs from its name": 51,
        "a renamed type in a cycle": 693,
        "a reordering refused: no name swaps two cycles": 236,
        "a reordering refused: no two cycles of one size": 503,
        "a shared name on a type whose extension the block shows": 234,
        "a shared name on an extended type": 306,
        "a sibling named between an NFD name's two spellings": 269,
        "a simple name under two parents": 414,
        "a slot rename refused: a Swift keyword": 373,
        "a slot rename refused: a module name": 282,
        "a slot rename refused: a name already taken": 341,
        "a slot rename refused: a name taken in another normal form": 8,
        "a slot rename refused: a name the text spells": 452,
        "a slot rename refused: a platform type": 304,
        "a slot rename refused: a slot named like a platform type": 252,
        "a target rename refused: a module name": 47,
        "a target rename refused: a type's name": 28,
        "a target rename refused: another target's name": 79,
        "a target rename refused: the name it has": 20,
        "a target renamed": 235,
        "a top-level slot renamed": 840,
        "an NFD partner refused: no sibling to rename": 61,
        "an aimed draft not found": 72,
        "an extension member added to a pair under two parents": 198,
        "nothing renamed": 12,
        "two cycles of one size": 480,
        "two cycles of one size reordered by the rename": 226,
        "two identities ordered apart by NFC": 270,
        "two parents refused: no two nested types of one target under different parents": 457
    ]

    /// The census of moves: how many of the thousand reach each label.
    /// R2.7 needs "a move kept" in at least 194, D14's count for 100 runs
    /// with design-v2's 1.5× margin. Its planted join of extension facts
    /// only within the type's file needs "a move parts a type from, or
    /// brings it to, an extension member's extension", here 248 with the
    /// steering at its ceiling (`SyntaxModuleEditGen.extendedMoveRate`),
    /// but changes the block on fewer (183 of these 1,000, planted in
    /// scratch), so R2.7's runs rise to D14's count for that rate. "A
    /// move of a nesting parent" and "a move with an in-file conformance"
    /// are the classes of R2.7's examples. No draft of the thousand holds
    /// no top-level type, so that refusal has no count
    /// (`moveRefusesEachReason` has one).
    static let moveCensus: [String: Int] = [
        "a move brings a type to its extension member's extension": 154,
        "a move kept": 603,
        "a move leaves an extension member's extension in its old file": 102,
        "a move of a nesting parent": 187,
        "a move parts a type from, or brings it to, an extension member's extension": 248,
        "a move refused: a private family names its family": 12,
        "a move refused: a private type": 56,
        "a move refused: a target with one file": 279,
        "a move refused: a twin": 13,
        "a move refused: its family names a private family": 37,
        "a move with an in-file conformance": 72
    ]

    /// The census of unrelated additions. R2.8 needs "a fresh target", "a
    /// fresh file" and "a fresh cycle" in at least 194 each, D14's count
    /// for 100 runs with design-v2's 1.5× margin, and so does its planted
    /// reading of cycle members by the number they had before, which only
    /// "a fresh cycle renumbers an old one" can show: 203, with three fresh
    /// types drawn three times in five and a cycle at 0.7
    /// (`SyntaxModuleEditGen.freshCycleRate`). Reading them by number from
    /// the list before it is ordered shows on fewer (175 of these 1,000,
    /// and 168 for the lowest of three seeds, planted in scratch), so
    /// R2.8's runs rise to D14's count for 168
    /// (`SyntaxMetamorphicPBT.additionRuns`).
    static let freshCensus: [String: Int] = [
        "a fresh cycle": 573,
        "a fresh cycle renumbers an old one": 203,
        "a fresh file": 683,
        "a fresh target": 317,
        "a lone fresh type": 188
    ]

    /// The census of growing additions. R2.9 needs "closes a cycle" and
    /// "an added import" in at least 194 each, D14's count for 100 runs
    /// with design-v2's 1.5× margin. Its planted defects need their own
    /// classes: replacing an edge's kinds, "an added reference of a new
    /// kind beside an old edge" (156); counting an import per file rather
    /// than per pair, "an added import bumps a pair from a file of its
    /// own" (145), which no weights lift to 194 beside the other three
    /// (a target names another in 391 drafts of the thousand;
    /// `SyntaxModuleEditGen.importRate`, `ownFileRate`, `closeRate`,
    /// `besideRate`), so R2.9's runs rise to D14's count for it with the
    /// margin, 136, and again to 285 for the planted defect that shows
    /// least often (`SyntaxMetamorphicPBT.growthRuns`).
    static let growthCensus: [String: Int] = [
        "a closed cycle joins two old cycles": 3,
        "a closing reference refused: no path to close": 113,
        "a reference added": 461,
        "a reference beside an edge refused: no edge it adds a kind to": 54,
        "an added import": 247,
        "an added import adds a pair": 98,
        "an added import bumps a pair": 149,
        "an added import bumps a pair from a file of its own": 145,
        "an added reference adds a module pair": 27,
        "an added reference into another target": 43,
        "an added reference of a new kind beside an old edge": 156,
        "an added reference within a family": 13,
        "an import refused: no other target to import": 125,
        "closes a cycle": 202
    ]

    /// `target` and `name`'s scalars, in hex, so two spellings of one NFC
    /// stay apart.
    static func key(_ target: String, _ name: String) -> String {
        "\(target) " + name.unicodeScalars.map { String($0.value, radix: 16) }.joined(separator: ",")
    }

    /// What is wrong with `edit`'s rendering after the rename against its
    /// rendering before it: a target's files not the files before, under
    /// its new name, each text the text before with each held slot's name
    /// and each C99 name replaced as a whole word, byte for byte; a
    /// described target not the one before with the new name, path and C99
    /// name; a line moved; or a line's path not the one before with its
    /// target's new name.
    static func renameFindings(_ edit: SyntaxModuleEdit) -> [String] {
        let draft = edit.draft
        let (before, after) = (edit.before, edit.names)
        let newNames = edit.edited.resolved(names: after)
        var words: [String: String] = [:]
        for (place, type) in draft.resolved(names: before) {
            words[type.name] = newNames[place]?.name
        }
        for (target, c99Name) in before.c99Names.enumerated() {
            words[c99Name] = after.c99Names[target]
        }
        var findings: [String] = []
        let old = draft.files(names: before)
        let new = edit.edited.files(names: after)
        for target in 0..<draft.targetCount {
            let expected = (old[before.targets[target]] ?? []).map { file in
                Array("\(file.name)\n\(SyntaxModuleGenTests.replacingWords(in: file.source, words))".utf8)
            }
            if (new[after.targets[target]] ?? []).map({ Array("\($0.name)\n\($0.source)".utf8) }) != expected {
                findings.append("target \(target): files differ")
            }
        }
        if new.count != draft.targetCount {
            findings.append("\(new.count) targets' files")
        }
        let described = zip(draft.describedTargets(names: before), edit.edited.describedTargets(names: after))
        for (target, (was, now)) in described.enumerated() {
            let folder = was.path.prefix { $0 != "/" }
            let same = was.type == now.type && was.moduleType == now.moduleType && was.sources == now.sources
            if same == false || now.name != after.targets[target] || now.path != "\(folder)/\(now.name)"
                || now.c99name != after.c99Names[target] {
                findings.append("target \(target): described \(now.name) \(now.path) \(now.c99name)")
            }
        }
        let lines = edit.edited.lines(names: after)
        if lines != draft.lines(names: before) {
            findings.append("lines moved")
        }
        for line in Set(lines.values) {
            let spelled = draft.path(of: line, names: before)
            var parts = spelled.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
            parts[1] = after.targets[line.target]
            if edit.edited.path(of: line, names: after) != parts.joined(separator: "/") {
                findings.append("path of \(line): \(edit.edited.path(of: line, names: after))")
            }
        }
        return findings
    }

    /// What is wrong with the names `edit`'s draft is rendered with before
    /// the rename: targets and C99 names not today's, or a slot named
    /// other than as today unless the rename re-spells it in NFD, its name
    /// before in NFC and after in NFD, one name by canonical equivalence
    /// and two spellings by their scalars; such a slot exactly when the
    /// rename counts "a name re-spelled in NFD".
    static func beforeFindings(_ edit: SyntaxModuleEdit) -> [String] {
        let standard = SyntaxModuleNames.standard
        var findings: [String] = []
        if edit.before.targets != standard.targets || edit.before.c99Names != standard.c99Names {
            findings.append("targets before \(edit.before.targets) \(edit.before.c99Names)")
        }
        for (place, nfc) in edit.before.slots {
            let nfd = edit.names.slots[place] ?? ""
            let spelled = nfc.precomposedStringWithCanonicalMapping.unicodeScalars.elementsEqual(nfc.unicodeScalars)
                && nfd.decomposedStringWithCanonicalMapping.unicodeScalars.elementsEqual(nfd.unicodeScalars)
                && nfc.unicodeScalars.elementsEqual(nfd.unicodeScalars) == false && nfc == nfd
            if spelled == false {
                findings.append("slot \(place) before \(nfc), after \(nfd)")
            }
        }
        if edit.before.slots.isEmpty == edit.labels.contains(SyntaxModuleEditGen.nfdName) {
            findings.append("\(edit.before.slots.count) names re-spelled")
        }
        return findings
    }

    /// Whether `name` is a keyword, a name the text spells (one of its
    /// spelled names, or a local type's, a group's struct's or an alias's:
    /// `Local`, `Inner` or `Alias` then a number), a module's name of
    /// `modules` or a platform type.
    static func hazardous(_ name: String, modules: Set<String>) -> Bool {
        let numbered = ["Alias", "Inner", "Local"].contains { prefix in
            name.hasPrefix(prefix) && Int(name.dropFirst(prefix.count)) != nil
        }
        return SyntaxModuleEditGen.keywords.contains(name) || SyntaxModuleEditGen.spelledNames.contains(name)
            || numbered || modules.contains(name) || SyntaxModuleEditGen.platformNames.contains(name)
    }

    /// What is wrong with `edit`'s names as the vetting promises them: a
    /// held type named like a platform type renamed; a held type's new
    /// name, or a renamed target's name or C99 name, that is a keyword, a
    /// name the text spells, a module's name (a target's, for a slot) or a
    /// platform type; two held types sharing a simple name (by NFC) other
    /// than one pair of nested types of one target under different
    /// parents; two targets whose names fold to one.
    static func vettingFindings(_ edit: SyntaxModuleEdit) -> [String] {
        let names = edit.names
        let held = edit.draft.resolved(names: names)
        let standard = SyntaxModuleNames.standard
        let modules = Set(standard.targets + standard.c99Names + names.targets + names.c99Names)
            .union(SyntaxModuleEditGen.importedModules)
        var findings: [String] = []
        let standardNames = edit.draft.resolved
        for (place, name) in names.slots where held[place] != nil {
            if let was = standardNames[place]?.name, SyntaxModuleEditGen.platformNames.contains(was)
                || SyntaxModuleEditGen.spelledNames.contains(was) {
                findings.append("slot \(place), named like a platform type, renamed \(name)")
            }
            if hazardous(name, modules: modules) {
                findings.append("slot \(place) named \(name)")
            }
        }
        for target in 0..<edit.draft.targetCount where names.targets[target] != standard.targets[target] {
            for name in [names.targets[target], names.c99Names[target]]
            where hazardous(name, modules: SyntaxModuleEditGen.importedModules) {
                findings.append("target \(target) named \(name)")
            }
        }
        let byName = Dictionary(grouping: held.values) { $0.name.precomposedStringWithCanonicalMapping }
        for (name, types) in byName where types.count > 1 {
            let apart = types.count == 2 && types.allSatisfy { $0.parent != nil } && types[0].target == types[1].target
                && types[0].parent != types[1].parent
            let given = names.slots[types[0].place] != nil && edit.labels.contains(SyntaxModuleEditGen.sharedName)
            if apart == false || given == false {
                findings.append("\(types.count) types named \(name)")
            }
        }
        let folders = names.targets.prefix(edit.draft.targetCount).map { $0.lowercased() }
        if Set(folders).count < folders.count {
            findings.append("targets \(names.targets) fold")
        }
        return findings
    }

    /// What is wrong with `edit`'s shared-name classes against its
    /// rendering after the rename, `files`: "a simple name under two
    /// parents" counted, or not, as two held types share a simple name (by
    /// NFC); "a shared name on an extended type" counted, or not, as a file
    /// of their target opens an extension of either (its head `extension`,
    /// then the type's path, then `{` or `:`).
    static func sharedFindings(
        _ edit: SyntaxModuleEdit,
        files: [String: [(name: String, source: String)]]
    ) -> [String] {
        let held = edit.edited.resolved(names: edit.names)
        let byName = Dictionary(grouping: held.values) { $0.name.precomposedStringWithCanonicalMapping }
        let pair = byName.values.first { $0.count == 2 } ?? []
        let lines = pair.first.map { type in
            (files[edit.names.targets[type.target]] ?? []).flatMap { $0.source.split(separator: "\n") }
        } ?? []
        let extended = pair.contains { type in
            lines.contains { $0.hasPrefix("extension \(type.path) {") || $0.hasPrefix("extension \(type.path):") }
        }
        var findings: [String] = []
        if edit.labels.contains(SyntaxModuleEditGen.sharedName) == pair.isEmpty {
            findings.append("\(pair.count) types share a name")
        }
        if edit.labels.contains(SyntaxModuleEditGen.sharedExtended) != extended {
            findings.append("an extension of \(pair.map(\.path)): \(extended)")
        }
        return findings
    }

    @Test("a thousand renames reach each rename, sub-branch, refusal and cycle class exactly so often")
    func classes() throws {
        var random = Self.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            let edit = try SyntaxModuleEditGen.renamed.run(using: &random, limit: Self.attempts)
            for label in edit.labels {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == Self.census)
    }

    @Test("every rename leaves its draft, parses, renders its names through and passes its own vetting")
    func renamesRenderAsDrawn() throws {
        var random = Self.seeded
        for _ in 0..<Self.draws {
            let edit = try SyntaxModuleEditGen.renamed.run(using: &random, limit: Self.attempts)
            let files = edit.edited.files(names: edit.names)
            var parsed = true
            for texts in files.values {
                parsed = parsed && texts.allSatisfy { Parser.parse(source: $0.source).hasError == false }
            }
            let held = edit.edited.resolved(names: edit.names).values
            let expected = Dictionary(held.map { (Self.key(edit.names.targets[$0.target], $0.name), 1) }) { $0 + $1 }

            #expect(edit.edited.testDescription == edit.draft.testDescription)
            #expect(Self.beforeFindings(edit).isEmpty, "\(Self.beforeFindings(edit))\n\(edit.testDescription)")
            #expect(edit.names.c99NamesFollowTargets, "\(edit.testDescription)")
            #expect(parsed, "\(edit.testDescription)")
            #expect(Self.renameFindings(edit).isEmpty, "\(Self.renameFindings(edit))\n\(edit.testDescription)")
            #expect(Self.declarations(in: files) == expected, "\(edit.testDescription)")
            #expect(Self.vettingFindings(edit).isEmpty, "\(Self.vettingFindings(edit))\n\(edit.testDescription)")
            let shared = Self.sharedFindings(edit, files: files) + Self.shownFindings(edit, files: files)
            #expect(shared.isEmpty, "\(shared)\n\(edit.testDescription)")
        }
    }
}
