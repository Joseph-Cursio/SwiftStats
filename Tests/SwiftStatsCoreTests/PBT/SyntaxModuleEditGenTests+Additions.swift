//
//  SyntaxModuleEditGenTests+Additions.swift
//  SwiftStatsCoreTests
//
//  The drafted package edit generator's censuses and meta-tests of the
//  additions (design-v2 §4.2, the R2.8 and R2.9 cards): from the fixed
//  seed, a thousand unrelated additions and a thousand growing ones reach
//  each class `SyntaxModuleEditGen+Additions` names, refusals and their
//  reasons among them, an exact number of times; and every addition
//  renders files that parse with no error, under today's names. An
//  unrelated addition changes nothing but the draft's fresh types, leaves
//  every file and target described as before, and adds one file,
//  `Fresh.swift`, to one target, or one target, `Delta`, holding it alone;
//  read from its text, that file imports nothing and declares the fresh
//  types, each once, named clear of the vetting, each naming the next and
//  nothing the package holds, the last the first exactly when "a fresh
//  cycle" is counted, and that cycle numbered before an old one exactly
//  when "a fresh cycle renumbers an old one" is. A growing addition is
//  checked against its text in `+AdditionText`.
//

import PropertyBased
import SwiftParser
@testable import SwiftStatsCore
import Testing

extension SyntaxModuleEditGenTests {
    /// The identifiers `line` spells: its runs of letters, digits and `_`
    /// that start with a letter or `_`.
    static func identifiers(in line: String) -> [String] {
        line.split { $0.isLetter == false && $0.isNumber == false && $0 != "_" }
            .map(String.init)
            .filter { $0.first?.isNumber == false }
    }

    /// What is wrong with `edit`'s unrelated addition as a whole: names not
    /// today's; anything but fresh types added; another target's or file's
    /// text or description changed; not one fresh file, in the fresh target
    /// alone or in a target the package has, as counted; or its text not
    /// as `freshTextFindings(_:text:module:)` wants.
    static func freshFindings(_ edit: SyntaxModuleEdit) -> [String] {
        var findings = namesFindings(edit)
        guard let fresh = edit.edited.fresh else {
            return findings + ["no fresh types"]
        }
        var bare = edit.edited
        bare.fresh = nil
        if bare.testDescription != edit.draft.testDescription || edit.draft.fresh != nil
            || edit.edited.addedImport != nil || edit.edited.references.count != edit.draft.references.count {
            findings.append("more than fresh types added")
        }
        let newTarget = edit.labels.contains(SyntaxModuleEditGen.freshTarget)
        if newTarget == edit.labels.contains(SyntaxModuleEditGen.freshFile) {
            findings.append("target and file classes \(edit.labels)")
        }
        let (before, after) = (edit.draft.files, edit.edited.files)
        for (name, texts) in before {
            let now = (after[name] ?? []).filter { $0.name != SyntaxModuleDraft.freshFileName }
            if now.map(\.name) != texts.map(\.name) || now.map(\.source) != texts.map(\.source) {
                findings.append("target \(name) changed")
            }
        }
        let freshName = SyntaxModuleDraft.freshTargetName
        if Set(after.keys).subtracting(before.keys) != (newTarget ? [freshName] : []) {
            findings.append("targets \(after.keys.sorted())")
        }
        let freshFiles = after.flatMap { name, texts in
            texts.filter { $0.name == SyntaxModuleDraft.freshFileName }.map { (target: name, source: $0.source) }
        }
        guard freshFiles.count == 1, let file = freshFiles.first else {
            return findings + ["fresh files in \(freshFiles.map(\.target))"]
        }
        if newTarget != (file.target == freshName) || fresh.newTarget != newTarget {
            findings.append("fresh file in \(file.target)")
        }
        findings += describedFindings(edit, module: file.target)
        return findings + freshTextFindings(edit, text: file.source, module: file.target)
    }

    /// What is wrong with the names `edit` is rendered with: not today's,
    /// before or after it.
    static func namesFindings(_ edit: SyntaxModuleEdit) -> [String] {
        let standard = SyntaxModuleNames.standard
        return [edit.before, edit.names].compactMap { names in
            let today = names.targets == standard.targets && names.c99Names == standard.c99Names
            return today && names.slots.isEmpty ? nil : "names \(names.targets) \(names.slots)"
        }
    }

    /// What is wrong with `edit`'s described targets, its fresh file in
    /// the target named `module`: the draft's targets not as before, but
    /// for that target's sources gaining the file; the fresh target, when
    /// `module` is it, not after them as a library holding the file alone.
    static func describedFindings(_ edit: SyntaxModuleEdit, module: String) -> [String] {
        let (was, now) = (edit.draft.describedTargets, edit.edited.describedTargets)
        var findings: [String] = []
        for (old, new) in zip(was, now) {
            let gained = old.name == module ? [SyntaxModuleDraft.freshFileName] : []
            if new.name != old.name || new.type != old.type || new.path != old.path || new.c99name != old.c99name
                || new.sources != (old.sources + gained).sorted() {
                findings.append("described \(new.name) \(new.sources)")
            }
        }
        let added = now.dropFirst(was.count)
        let freshName = SyntaxModuleDraft.freshTargetName
        if module == freshName {
            let delta = added.first
            if added.count != 1 || delta?.name != freshName || delta?.type != "library"
                || delta?.path != "Sources/\(freshName)" || delta?.c99name != freshName
                || delta?.sources != [SyntaxModuleDraft.freshFileName] {
                findings.append("fresh target described \(added.map(\.name))")
            }
        } else if added.isEmpty == false {
            findings.append("targets added \(added.map(\.name))")
        }
        return findings
    }

    /// What is wrong with `text`, the fresh file of the target named
    /// `module` in `edit`: an import; a fresh type declared other than
    /// once, or named other than `Fresh` then its place, from 0, or a name
    /// the vetting refuses; a name the package holds spelled, or a type
    /// naming a fresh type other than the next, or the first from the last
    /// other than when counted "a fresh cycle"; "a lone fresh type" counted
    /// other than for one; "a fresh cycle renumbers an old one" counted
    /// other than when its cycle comes before an old one.
    static func freshTextFindings(_ edit: SyntaxModuleEdit, text: String, module: String) -> [String] {
        var findings: [String] = []
        let lines = text.split(separator: "\n").map(String.init)
        if lines.contains(where: { $0.hasPrefix("import") }) {
            findings.append("an import")
        }
        let held = edit.draft.resolved
        let standard = SyntaxModuleNames.standard
        let spelled = Set(held.values.map(\.name) + standard.targets + standard.c99Names)
        let blocks = blocks(in: text) { line in line.first?.isLetter == true && declaredName(line) != nil }
        let names = blocks.compactMap { $0.first.flatMap(declaredName) }
        let count = names.count
        if names != (0..<count).map({ "Fresh\($0)" }) || count != blocks.count || count == 0 {
            findings.append("declared \(names)")
        }
        let modules = Set(standard.targets + standard.c99Names + [SyntaxModuleDraft.freshTargetName])
        for name in names + [SyntaxModuleDraft.freshTargetName] {
            let modulesBeside = name == SyntaxModuleDraft.freshTargetName ? Set(standard.targets) : modules
            if SyntaxModuleEditGen.refusal(of: name, modules: modulesBeside, taken: Array(spelled)) != nil {
                findings.append("\(name) refused")
            }
        }
        var links: [(Int, Int)] = []
        for (place, block) in blocks.enumerated() {
            let words = block.dropFirst().flatMap(identifiers(in:))
            if let clash = words.first(where: spelled.contains) {
                findings.append("Fresh\(place) spells \(clash)")
            }
            links += words.compactMap { word in names.firstIndex(of: word).map { (place, $0) } }
        }
        let cyclic = count > 1 && links.contains { $0 == (count - 1, 0) }
        let expected = (0..<max(count - 1, 0)).map { ($0, $0 + 1) } + (cyclic ? [(count - 1, 0)] : [])
        if links.map({ [$0.0, $0.1] }) != expected.map({ [$0.0, $0.1] }) {
            findings.append("links \(links)")
        }
        if cyclic != edit.labels.contains(SyntaxModuleEditGen.freshCycle) {
            findings.append("cyclic \(cyclic)")
        }
        if (count == 1) != edit.labels.contains(SyntaxModuleEditGen.loneFresh) {
            findings.append("\(count) fresh types")
        }
        let renumbers = cyclic && comesBefore(size: count, first: [module, "Fresh0"], anyOf: edit.draft)
        if renumbers != edit.labels.contains(SyntaxModuleEditGen.freshRenumbers) {
            findings.append("renumbers \(renumbers)")
        }
        return findings
    }

    /// Whether a cycle of `size` members whose least identity is `first`
    /// (target name, then path) is numbered before one of `draft`'s
    /// cycles (`SyntaxModuleDraft.edgeCycles`): it is larger, or as large
    /// with a least identity before the other's, part by part, each part
    /// by its scalars.
    static func comesBefore(size: Int, first: [String], anyOf draft: SyntaxModuleDraft) -> Bool {
        let held = draft.resolved
        let scalarsBefore = { (lhs: [String], rhs: [String]) in
            lhs.lexicographicallyPrecedes(rhs) { $0.unicodeScalars.lexicographicallyPrecedes($1.unicodeScalars) }
        }
        return draft.edgeCycles.contains { cycle in
            let identities = cycle.compactMap { place in
                held[place].map { [SyntaxModuleDraft.targetNames[$0.target], $0.path] }
            }
            guard let least = identities.min(by: scalarsBefore) else {
                return false
            }
            return size > cycle.count || size == cycle.count && scalarsBefore(first, least)
        }
    }

    @Test("a thousand unrelated additions reach each place, cycle and renumbering class exactly so often")
    func freshAdditions() throws {
        var random = Self.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            let edit = try SyntaxModuleEditGen.freshAdded.run(using: &random, limit: Self.attempts)
            for label in edit.labels {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == Self.freshCensus)
    }

    @Test("every unrelated addition parses, adds one fresh file of fresh types naming only each other, as counted")
    func freshAdditionsRenderAsDrawn() throws {
        var random = Self.seeded
        for _ in 0..<Self.draws {
            let edit = try SyntaxModuleEditGen.freshAdded.run(using: &random, limit: Self.attempts)
            var parsed = true
            for texts in edit.edited.files.values {
                parsed = parsed && texts.allSatisfy { Parser.parse(source: $0.source).hasError == false }
            }
            let found = Self.freshFindings(edit)

            #expect(parsed, "\(edit.testDescription)")
            #expect(found.isEmpty, "\(found)\n\(edit.testDescription)")
        }
    }

    @Test("a thousand growing additions reach each class, sub-branch and refusal exactly so often")
    func growths() throws {
        var random = Self.seeded
        var counts: [String: Int] = [:]
        for _ in 0..<Self.draws {
            let edit = try SyntaxModuleEditGen.grown.run(using: &random, limit: Self.attempts)
            for label in edit.labels {
                counts[label, default: 0] += 1
            }
        }

        #expect(counts == Self.growthCensus)
    }

    @Test("every growing addition parses, adds one import or one reference as its text shows, as counted")
    func growthsRenderAsDrawn() throws {
        var random = Self.seeded
        for _ in 0..<Self.draws {
            let edit = try SyntaxModuleEditGen.grown.run(using: &random, limit: Self.attempts)
            var parsed = true
            for texts in edit.edited.files.values {
                parsed = parsed && texts.allSatisfy { Parser.parse(source: $0.source).hasError == false }
            }
            let found = Self.growthFindings(edit)

            #expect(parsed, "\(edit.testDescription)")
            #expect(found.isEmpty, "\(found)\n\(edit.testDescription)")
        }
    }
}
