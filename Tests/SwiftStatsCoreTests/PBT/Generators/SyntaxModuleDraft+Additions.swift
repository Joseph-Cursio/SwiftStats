//
//  SyntaxModuleDraft+Additions.swift
//  SwiftStatsCoreTests
//
//  What an addition edit puts in a drafted package (round 2's source
//  metamorphics, design-v2 §4.2's `SyntaxModuleEditGen` row, the R2.8 and
//  R2.9 cards); a drawn draft has neither, so how drafts are drawn and
//  rendered doesn't change. Fresh types: one to three, `Fresh0` on, each
//  naming the next by a stored property (a case payload, a requirement)
//  or a method's parameter, the last naming the first when they close a
//  cycle, in one file, `Fresh.swift`, that imports nothing and names
//  nothing else: a fresh file of a target the package has, or the only
//  file of a fresh library target, `Delta`. An added import: one more
//  `import` line naming another target by its C99 name, whether the
//  target imports it already or not, in one file of the target, or alone
//  in a file of its own, `Fresh.swift`, added to the target.
//

@testable import SwiftStatsCore

extension SyntaxModuleDraft {
    /// Fresh types, naming only each other.
    struct Fresh: Sendable {
        /// Whether they are the only types of a fresh target,
        /// `freshTargetName`; else they are in a fresh file of the target
        /// at `module`.
        let newTarget: Bool
        /// The target gaining the fresh file, when not `newTarget`.
        let module: Int
        /// Each fresh type's kind, `Fresh0`'s first: one to three.
        let kinds: [Kind]
        /// How each fresh type names the next, by type: `stored` or
        /// `signature` (any other renders as `stored`).
        let forms: [Form]
        /// Whether the last names the first, so two or three close a
        /// cycle (one names nothing).
        let closed: Bool

        /// The references among them, by place: each to the next, and the
        /// last to the first when they close a cycle of two or more.
        var links: [(source: Int, target: Int)] {
            let chain = kinds.indices.dropLast().map { (source: $0, target: $0 + 1) }
            return chain + (closed && kinds.count > 1 ? [(source: kinds.count - 1, target: 0)] : [])
        }
    }

    /// One more `import` line.
    struct AddedImport: Sendable {
        /// The importing target.
        let module: Int
        /// Its file holding the line, unless `ownFile`.
        let file: Int
        /// The target it imports, by its C99 name.
        let named: Int
        /// Whether the line is alone in a file of its own,
        /// `freshFileName`, added to the importing target.
        let ownFile: Bool
    }

    /// The fresh target's name, and its C99 name: neither a name the
    /// package holds nor one the rename pool gives.
    static let freshTargetName = "Delta"
    /// The fresh types' file, in either place, and an added import's file
    /// of its own: first in every target's file order, by raw bytes and by
    /// NFC alike (`F` before `M`, `Z` and `e`).
    static let freshFileName = "Fresh.swift"
    /// The fresh types' names' prefix, before their place.
    static let freshPrefix = "Fresh"

    /// The fresh target as `swift package describe` lists it.
    static var freshDescribed: DescribedTarget {
        DescribedTarget(
            name: freshTargetName,
            type: "library",
            moduleType: "SwiftTarget",
            path: "Sources/\(freshTargetName)",
            sources: [freshFileName],
            c99name: freshTargetName
        )
    }

    /// The name of the fresh type at `place`.
    static func freshName(_ place: Int) -> String {
        freshPrefix + "\(place)"
    }

    /// The text of `fresh`'s file: each fresh type in place order, its
    /// member naming the next as its form says, no import.
    static func freshText(_ fresh: Fresh) -> String {
        let pad = SyntaxModuleRendering.indent
        let declarations = fresh.kinds.enumerated().map { place, kind in
            let named = fresh.links.filter { $0.source == place }.map { link in
                let member = "next\(place)"
                let type = freshName(link.target)
                let form = fresh.forms.indices.contains(place) ? fresh.forms[place] : .stored
                guard form == .signature else {
                    return pad + SyntaxModuleRendering.stored(member, type, in: kind)
                }
                return pad + "func \(member)(_ value: \(type))" + (kind == .protocolType ? "" : " {}")
            }
            return (["\(kind.rawValue) \(freshName(place)) {"] + named + ["}"]).joined(separator: "\n")
        }
        return declarations.joined(separator: "\n\n") + "\n"
    }
}
