//
//  SyntaxDraftImportText.swift
//  SwiftStatsCoreTests
//
//  A second reading of a drafted package's import pairs, for the module
//  model's self-test: from the rendered files' text, line by line, as Spec
//  §10.1 counts facts (one per `import` declaration, the enclosing `#if`
//  condition kept), with no use of the rendering's bookkeeping. A draft's
//  `import` and `#if` lines sit at column 0, and its `#if` blocks don't
//  nest. A pair's conditions are kept once by their Unicode scalars and
//  ordered by `SyntaxDraftModel.listPrecedes` (design §2.5: "the distinct
//  condition texts, sorted by `NFC.precedes`"), as the model keeps them:
//  whether "distinct" means by scalars or by canonical equivalence is
//  unspecified, and a draft writes one condition text, so no draft tells.
//

/// Import pairs read from a draft's text.
enum SyntaxDraftImportText {
    /// One pair's facts so far.
    private struct Tally {
        /// Its import declarations.
        var facts = 0
        /// Those under a condition.
        var conditional = 0
        /// Those marked `@_exported`.
        var exported = 0
        /// The condition texts, each once by its Unicode scalars.
        var conditions: [String] = []
        /// The importing files' names.
        var files: Set<String> = []
    }

    /// A pair's key.
    private struct Key: Hashable {
        /// The importing target's name.
        let importer: String
        /// The imported module, a target's name when it is one.
        let imported: String
    }

    /// The attribute that marks a re-exporting import.
    private static let exportAttribute = "@_exported "

    /// The pairs `draft`'s files import, in the model's listing order.
    static func pairs(of draft: SyntaxModuleDraft) -> [SyntaxDraftModel.ImportPair] {
        var tallies: [Key: Tally] = [:]
        for (target, files) in draft.files {
            for file in files {
                var condition: String?
                for text in file.source.split(separator: "\n") {
                    let exported = text.hasPrefix(Self.exportAttribute)
                    let line = exported ? text.dropFirst(Self.exportAttribute.count) : text
                    if line.hasPrefix("#if ") {
                        condition = String(line.dropFirst("#if ".count))
                    } else if line == "#endif" {
                        condition = nil
                    } else if line.hasPrefix("import ") {
                        let imported = String(line.dropFirst("import ".count))
                        let key = Key(importer: target, imported: module(imported, in: draft))
                        tallies[key, default: Tally()].facts += 1
                        tallies[key, default: Tally()].conditional += condition == nil ? 0 : 1
                        tallies[key, default: Tally()].exported += exported ? 1 : 0
                        if let condition, tallies[key]?.conditions.contains(where: { kept in
                            kept.unicodeScalars.elementsEqual(condition.unicodeScalars)
                        }) == false {
                            tallies[key]?.conditions.append(condition)
                        }
                        tallies[key, default: Tally()].files.insert(file.name)
                    }
                }
            }
        }
        return tallies.map { key, tally in
            SyntaxDraftModel.ImportPair(
                importer: key.importer,
                imported: key.imported,
                facts: tally.facts,
                conditionalFacts: tally.conditional,
                exportedFacts: tally.exported,
                conditions: tally.conditions.sorted(by: SyntaxDraftModel.listPrecedes),
                files: tally.files.count
            )
        }
        .sorted(by: SyntaxDraftModel.pairPrecedes)
    }

    /// The module an import of `imported` names: the target of that C99
    /// name when the package has it, else the name as written.
    private static func module(_ imported: String, in draft: SyntaxModuleDraft) -> String {
        guard let index = SyntaxModuleDraft.c99Names.firstIndex(of: imported), index < draft.targetCount else {
            return imported
        }
        return SyntaxModuleDraft.targetNames[index]
    }
}
