//
//  CrossCheckRenameMap.swift
//  SwiftStatsCoreTests
//
//  A rename of modules and types (M7b PBT round 2, `renamingTheWorldMapsTheItems`):
//  one new name for each old one, a module's or a type path component's
//  alike. It renames the cross-check's facts, in `+Facts`, and the items it
//  gave for the old ones, in `+Items`, and knows nothing of what either
//  mean.
//
//  A text is renamed word by word, so that `Core.Frame.Nail`, a type record's
//  name, and `Core::Frame.func run0()`, a function's key, follow the module
//  and the types they name. Left as they are:
//  - a file's path, in a key too, since a rename needn't move a file. So a
//    type found by its file's name, and not by its target, shows;
//  - a USR. The facts already say which local type each is (§3.5), so
//    nothing reads one but as a mark of its own;
//  - every number, bit and flag.
//

@testable import SwiftStatsCore

/// New names for modules and types.
struct CrossCheckRenameMap: Sendable {
    /// The map that renames nothing.
    static let unchanged = Self(names: [:])
    /// What stands before the file in the key of a file-scoped record.
    private static let fileMark = " @ "

    /// Each renamed name's new one. No two are the same.
    let names: [String: String]

    /// Whether `character` belongs to a word: a letter with its marks, a
    /// digit or `_`.
    private static func isWord(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "_"
    }

    /// `text` with each whole word that has a new name replaced by it.
    func words(_ text: String) -> String {
        var renamed = ""
        var rest = text[...]
        while let first = rest.first {
            guard Self.isWord(first) else {
                renamed.append(rest.removeFirst())
                continue
            }
            let word = String(rest.prefix(while: Self.isWord))
            renamed += names[word] ?? word
            rest = rest.dropFirst(word.count)
        }
        return renamed
    }

    /// A function's key, or a container's description, under the new names,
    /// less the file it may end with.
    func key(_ text: String) -> String {
        guard let mark = text.range(of: Self.fileMark) else {
            return words(text)
        }
        return words(String(text[..<mark.lowerBound])) + text[mark.lowerBound...]
    }
}
