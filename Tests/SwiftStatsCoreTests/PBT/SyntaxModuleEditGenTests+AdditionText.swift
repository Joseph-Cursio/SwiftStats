//
//  SyntaxModuleEditGenTests+AdditionText.swift
//  SwiftStatsCoreTests
//
//  What the growing addition's meta-test reads from a drafted package's
//  text and decisions, written apart from `SyntaxModuleEditGen+Additions`:
//  a growing addition is exactly one of an added import, an added
//  reference and a refusal, and a refusal leaves the draft. An added
//  import is one more line, `import` and another target's C99 name, in
//  one file of a target, every other line and file as before; never a
//  test target's from a library; "bumps a pair" counted exactly when that
//  file imported it before. Counted "from a file of its own", it is
//  instead one more file of the target, `Fresh.swift`, holding that line
//  alone and described with the target's sources, every other file as
//  before, and the target imported the other before. An added reference
//  is the draft's references
//  and one more, between two held slots, kept, every type still declared
//  once and the reference's line spelling its target; its classes are
//  counted as the decisions show them: into another target, adding a
//  module pair (no file of its target imported the other before, every
//  file does after), within one family, beside an old edge it adds a kind
//  to (`SyntaxModuleEditGen.kinds(of:from:)`), the reference giving an
//  edge itself, closing a cycle (`SyntaxModuleDraft.edgeCycles` holds both
//  ends in one cycle after the addition and in none before), joining two
//  old cycles. Here too is `declarations(in:)`, the count of declared
//  types the renames' and the additions' meta-tests share.
//

@testable import SwiftStatsCore

extension SyntaxModuleEditGenTests {
    /// The held types of `draft` declared in `files` outside twins, each
    /// as its target's name and its simple name's scalars in hex, with
    /// how many times: a line holding a kind's keyword, then a name, and
    /// ending `{`, a local type's left out.
    static func declarations(in files: [String: [(name: String, source: String)]]) -> [String: Int] {
        var declared: [String: Int] = [:]
        for (target, texts) in files {
            for (_, source) in texts {
                var inTwin = false
                for line in source.split(separator: "\n").map({ $0.trimmingCharacters(in: .whitespaces) }) {
                    inTwin = line == "#if TWIN" ? true : (line == "#endif" ? false : inTwin)
                    let words = line.split(separator: " ")
                    for kind in SyntaxModuleDraft.Kind.allCases where inTwin == false {
                        if let place = words.firstIndex(of: Substring(kind.rawValue)), place + 1 < words.count,
                           words.last == "{", words[place + 1].hasPrefix("Local") == false {
                            declared[key(target, String(words[place + 1].prefix { $0 != ":" })), default: 0] += 1
                        }
                    }
                }
            }
        }
        return declared
    }

    /// What is wrong with `edit`'s growing addition.
    static func growthFindings(_ edit: SyntaxModuleEdit) -> [String] {
        var findings = namesFindings(edit)
        let imported = edit.labels.contains(SyntaxModuleEditGen.importAdded)
        let referenced = edit.labels.contains(SyntaxModuleEditGen.referenceAdded)
        let refusals = edit.labels.filter { $0.contains(" refused: ") }
        if [imported, referenced].filter(\.self).count + refusals.count != 1 || edit.edited.fresh != nil {
            findings.append("classes \(edit.labels)")
        }
        if imported {
            return findings + importFindings(edit)
        }
        if referenced {
            return findings + referenceFindings(edit)
        }
        let same = edit.edited.testDescription == edit.draft.testDescription && edit.edited.addedImport == nil
            && edit.edited.references.count == edit.draft.references.count
        return findings + (same ? [] : ["a refused addition changes the draft"])
    }

    /// The lines of `text`, a rendered file ending in a line break: none
    /// when that is all it holds.
    static func textLines(_ text: String) -> [String] {
        let body = text.hasSuffix("\n") ? String(text.dropLast()) : text
        return body.isEmpty ? [] : body.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }

    /// What is wrong with `edit`'s added import, as its text shows.
    static func importFindings(_ edit: SyntaxModuleEdit) -> [String] {
        guard let added = edit.edited.addedImport else {
            return ["no import added"]
        }
        var findings: [String] = []
        var bare = edit.edited
        bare.addedImport = nil
        let sameReferences = edit.edited.references.count == edit.draft.references.count
        if bare.testDescription != edit.draft.testDescription || sameReferences == false {
            findings.append("more than an import added")
        }
        let draft = edit.draft
        if added.named == added.module || added.named >= draft.targetCount || added.module >= draft.targetCount
            || draft.isTest(added.named) && draft.isTest(added.module) == false {
            findings.append("import of \(added.named) into \(added.module)")
            return findings
        }
        let line = "import \(SyntaxModuleDraft.c99Names[added.named])"
        let target = SyntaxModuleDraft.targetNames[added.module]
        if added.ownFile {
            let imported = (draft.files[target] ?? []).contains { textLines($0.source).contains(line) }
            return findings + ownFileFindings(edit, line: line, imported: imported)
        }
        if edit.labels.contains(SyntaxModuleEditGen.importOwnFile) {
            findings.append("own file counted, the line in file \(added.file)")
        }
        return findings + describedFindings(edit, module: "") + inFileFindings(edit, line: line)
    }

    /// What is wrong with `edit`'s import into one of its target's files,
    /// `line`: not one more line in that file, every other line and file
    /// as before; "bumps a pair" counted other than when that file
    /// imported it before.
    static func inFileFindings(_ edit: SyntaxModuleEdit, line: String) -> [String] {
        guard let added = edit.edited.addedImport else {
            return ["no import added"]
        }
        var findings: [String] = []
        let target = SyntaxModuleDraft.targetNames[added.module]
        let (before, after) = (edit.draft.files, edit.edited.files)
        for (name, texts) in before {
            for (file, text) in texts.enumerated() {
                let now = (after[name] ?? []).indices.contains(file) ? after[name]?[file].source ?? "" : ""
                let (wasLines, nowLines) = (textLines(text.source), textLines(now))
                guard name == target, file == added.file else {
                    if now != text.source {
                        findings.append("\(name) file \(file) changed")
                    }
                    continue
                }
                let extra = nowLines.indices.filter { nowLines[$0] == line }.contains { place in
                    nowLines.enumerated().filter { $0.offset != place }.map(\.element) == wasLines
                }
                if extra == false {
                    findings.append("no one line \(line) added to \(name) file \(file)")
                }
                if wasLines.contains(line) != edit.labels.contains(SyntaxModuleEditGen.importBumpsPair)
                    || wasLines.contains(line) == edit.labels.contains(SyntaxModuleEditGen.importAddsPair) {
                    findings.append("bumps \(wasLines.contains(line)) \(edit.labels)")
                }
            }
        }
        return findings
    }

    /// What is wrong with `edit`'s import from a file of its own, `line`,
    /// its target importing the other before when `imported`: a target's
    /// files other than before, but for the importing target's gaining
    /// `Fresh.swift`, holding the line alone; the targets not described
    /// so; no pair bumped; or its classes not counted as such.
    static func ownFileFindings(_ edit: SyntaxModuleEdit, line: String, imported: Bool) -> [String] {
        guard let added = edit.edited.addedImport else {
            return ["no import added"]
        }
        var findings: [String] = []
        let target = SyntaxModuleDraft.targetNames[added.module]
        let (before, after) = (edit.draft.files, edit.edited.files)
        for (name, texts) in before {
            let gained = name == target ? [(name: SyntaxModuleDraft.freshFileName, source: line + "\n")] : []
            let (now, wanted) = (after[name] ?? [], texts + gained)
            if now.map(\.name) != wanted.map(\.name) || now.map(\.source) != wanted.map(\.source) {
                findings.append("\(name) files \(now.map(\.name))")
            }
        }
        if Set(after.keys) != Set(before.keys) {
            findings.append("targets \(after.keys.sorted())")
        }
        findings += describedFindings(edit, module: target)
        if imported == false {
            findings.append("no pair bumped")
        }
        let counted = [SyntaxModuleEditGen.importBumpsPair, SyntaxModuleEditGen.importOwnFile]
        let adds = edit.labels.contains(SyntaxModuleEditGen.importAddsPair)
        if counted.allSatisfy(edit.labels.contains) == false || adds {
            findings.append("own file classes \(edit.labels)")
        }
        return findings
    }

    /// What is wrong with `edit`'s added reference, as its text and the
    /// draft's decisions show.
    static func referenceFindings(_ edit: SyntaxModuleEdit) -> [String] {
        let draft = edit.draft
        let index = draft.references.count
        guard edit.edited.references.count == index + 1, let reference = edit.edited.references.last,
              draft.adding([reference]).testDescription == edit.edited.testDescription,
              edit.edited.addedImport == nil else {
            return ["not one reference added"]
        }
        var findings: [String] = []
        let held = draft.resolved
        guard let source = held[reference.source], let target = held[reference.target],
              edit.edited.keptReferences.last?.index == index else {
            return ["reference \(reference) not kept"]
        }
        if declarations(in: edit.edited.files) != declarations(in: draft.files) {
            findings.append("declarations differ")
        }
        let lines = edit.edited.lines
        let spelled = lines[.reference(index)].map { line in
            let text = edit.edited.files[SyntaxModuleDraft.targetNames[line.target]]?[line.file].source ?? ""
            let all = text.split(separator: "\n", omittingEmptySubsequences: false)
            return all.indices.contains(line.line - 1) && all[line.line - 1].contains(target.path)
        }
        if spelled != true {
            findings.append("reference line \(String(describing: lines[.reference(index)]))")
        }
        return findings + referenceClassFindings(edit, source: source, target: target, form: reference.form)
    }

    /// What is wrong with the classes of `edit`'s added reference, of
    /// `form`, from `source` to `target`.
    static func referenceClassFindings(
        _ edit: SyntaxModuleEdit,
        source: SyntaxModuleDraft.Resolved,
        target: SyntaxModuleDraft.Resolved,
        form: SyntaxModuleDraft.Form
    ) -> [String] {
        let draft = edit.draft
        let line = "import \(SyntaxModuleDraft.c99Names[target.target])"
        let sourceName = SyntaxModuleDraft.targetNames[source.target]
        let importing = { (files: [String: [(name: String, source: String)]]) in
            (files[sourceName] ?? []).map { $0.source.split(separator: "\n").contains { $0 == line } }
        }
        let cross = source.target != target.target
        let addsPair = cross && importing(draft.files).contains(true) == false
            && importing(edit.edited.files).allSatisfy(\.self)
        let along = draft.edgeReferences.map(\.reference).filter { other in
            other.source == source.place && other.target == target.place
        }
        let kinds = { (form: SyntaxModuleDraft.Form) in SyntaxModuleEditGen.kinds(of: form, from: source.kind) }
        let index = draft.references.count
        let added = SyntaxModuleDraft.Reference(source: source.place, target: target.place, form: form)
        let beside = along.isEmpty == false && kinds(form).isSubset(of: along.flatMap { kinds($0.form) }) == false
            && draft.givesEdge(added, index: index, held: draft.resolved)
        let together = { (cycles: [Set<Int>]) in
            cycles.contains { $0.contains(source.place) && $0.contains(target.place) }
        }
        let (old, new) = (draft.edgeCycles, edit.edited.edgeCycles)
        let closes = together(new) && together(old) == false
        let joins = old.contains { $0.contains(source.place) } && old.contains { $0.contains(target.place) }
            && together(old) == false
        let checks: [(Bool, String)] = [
            (cross, SyntaxModuleEditGen.crossReference),
            (addsPair, SyntaxModuleEditGen.referenceAddsPair),
            (source.root == target.root, SyntaxModuleEditGen.familyReference)
        ]
        var findings = checks.compactMap { truth, label in
            truth == edit.labels.contains(label) ? nil : "\(label): \(truth)"
        }
        let subBranches: [(Bool, String)] = [
            (beside, SyntaxModuleEditGen.besideEdge),
            (closes, SyntaxModuleEditGen.closesCycle),
            (closes && joins, SyntaxModuleEditGen.joinsCycles)
        ]
        for (truth, label) in subBranches where edit.labels.contains(label) && truth == false {
            findings.append("\(label) counted, untrue")
        }
        let joinsCounted = edit.labels.contains(SyntaxModuleEditGen.joinsCycles)
        if edit.labels.contains(SyntaxModuleEditGen.closesCycle), joins != joinsCounted {
            findings.append("joins \(joins)")
        }
        return findings
    }
}
