//
//  SyntaxModuleEditGenTests+RenameShown.swift
//  SwiftStatsCoreTests
//
//  The rename meta-test's check of "a shared name on a type whose
//  extension the block shows" (`SyntaxModuleEditGen.sharedShown`), read
//  from the rendered text after the rename: either of the two types
//  sharing a simple name has, in a file of its target, an extension block
//  (`extension <path> {` to the next `}` at the line's start) that
//  declares a type, or that names a type of another family which the
//  draft's edge model gives the shared type an edge to.
//

import Testing

extension SyntaxModuleEditGenTests {
    /// The declaration heads a nested type's line in an extension block
    /// begins with.
    static let nestedHeads = ["    struct ", "    class ", "    enum ", "    actor ", "    protocol "]

    /// The extension blocks of `path` in `lines`: the lines after each
    /// `extension <path> {` up to the next `}` alone.
    static func extensionBlocks(of path: String, in lines: [Substring]) -> [[Substring]] {
        var blocks: [[Substring]] = []
        var current: [Substring] = []
        var inside = false
        for line in lines {
            if inside, line == "}" {
                blocks.append(current)
                inside = false
            } else if inside {
                current.append(line)
            } else if line == "extension \(path) {" {
                current = []
                inside = true
            }
        }
        return blocks
    }

    /// Whether `text` holds `word` as a whole word, ends at neither a
    /// letter, a digit, `_` nor `.`.
    static func holdsWord(_ text: Substring, _ word: String) -> Bool {
        let isWord = { (character: Character) in character.isLetter || character.isNumber || character == "_" }
        var rest = text[...]
        while let range = rest.range(of: word) {
            let before = range.lowerBound == text.startIndex ? nil : text[text.index(before: range.lowerBound)]
            let after = range.upperBound == text.endIndex ? nil : text[range.upperBound]
            let starts = before.map { isWord($0) == false && $0 != "." } ?? true
            let ends = after.map { isWord($0) == false && $0 != "." } ?? true
            if starts, ends {
                return true
            }
            rest = text[range.upperBound...]
        }
        return false
    }

    /// What is wrong with `edit`'s "a shared name on a type whose
    /// extension the block shows" against its rendering after the rename,
    /// `files`.
    static func shownFindings(_ edit: SyntaxModuleEdit, files: [String: [(name: String, source: String)]]) -> [String] {
        let held = edit.edited.resolved(names: edit.names)
        let byName = Dictionary(grouping: held.values) { $0.name.precomposedStringWithCanonicalMapping }
        let pair = byName.values.first { $0.count > 1 } ?? []
        let edges = edit.edited.edgeReferences.map(\.reference)
        let shown = pair.contains { type in
            let lines = (files[edit.names.targets[type.target]] ?? []).flatMap { $0.source.split(separator: "\n") }
            let named = held.values.filter { other in
                other.target == type.target && other.root != type.root
                    && edges.contains { $0.source == type.place && $0.target == other.place }
            }
            return extensionBlocks(of: type.path, in: lines).contains { block in
                block.contains { line in
                    nestedHeads.contains { line.hasPrefix($0) } || named.contains { holdsWord(line, $0.path) }
                }
            }
        }
        guard edit.labels.contains(SyntaxModuleEditGen.sharedShown) != shown else {
            return []
        }
        return ["an extension the block shows on \(pair.map(\.path)): \(shown)"]
    }

    @Test("a shared name's extension counts as shown only when it declares a type or gives an edge")
    func sharedShownNeedsAnExtensionTheBlockShows() {
        let pairDraft = { (reference: SyntaxModuleDraft.Reference) in
            Self.movable(
                files: 1,
                slots: [
                    0: Self.top(file: 0, fileScoped: false), 1: Self.nested(under: 0, inExtension: false),
                    2: Self.top(file: 0, fileScoped: false), 3: Self.nested(under: 2, inExtension: false)
                ],
                references: [reference]
            )
        }
        let fired = SyntaxModuleEditGen.Pick(fires: true, pick: 0, name: 0)
        let rename = { (draft: SyntaxModuleDraft) in
            SyntaxModuleEditGen.rename(draft, Self.draw(pool: [:], shared: fired, nfd: .unfired)).labels
        }

        let outward = rename(pairDraft(Self.ref(1, 2, .extensionMember)))
        let inward = rename(pairDraft(Self.ref(1, 0, .extensionMember)))

        #expect(outward.contains(SyntaxModuleEditGen.sharedShown))
        #expect(outward.contains(SyntaxModuleEditGen.sharedExtended))
        #expect(inward.contains(SyntaxModuleEditGen.sharedShown) == false)
        #expect(inward.contains(SyntaxModuleEditGen.sharedExtended))
    }
}
