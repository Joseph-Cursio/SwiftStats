//
//  SyntaxRenameMap.swift
//  SwiftStatsCoreTests
//
//  The identity map of one rename (round 2's R2.6, `renamingMapsTheBlock`,
//  design-v2 §6 PR 2): read from the edit's two names tables and the
//  draft alone, never from the product. Each held slot's simple name
//  before the edit maps to its name after it, by place, and each target's
//  name and C99 name to its new ones, by index. A text maps part by part:
//  a module's name whole, a type path component by component (a component
//  no slot is named, `Array`, `Local1`, `Inner0`, is kept), a file path
//  folder by folder, a `localTo` key (`<target>::<path>::<function>`, then
//  ` @ <file>` when file-scoped) by its parts, and any other text (a
//  warning, a function's signature) word by word, a word being a run of
//  letters, digits, `_`, `-` and non-ASCII scalars. Old names are matched
//  by their scalars, so a file named `Ze\u{301}ro.swift` never maps
//  through a slot named `Z\u{E9}ro` before the edit. Old names never
//  collide: the standard ones are unique, the vetting keeps a renamed
//  slot's name clear of every module's, and a slot keeping a platform
//  type's name maps to itself.
//

import Foundation

/// How a rename maps a measured block's texts, from the edit's tables.
struct SyntaxRenameMap: Sendable {
    /// Each held slot's simple name after the edit, by its scalars before.
    let slots: [[UInt32]: String]
    /// Each target's name after the edit, by its scalars before.
    let targets: [[UInt32]: String]
    /// Each target's C99 name after the edit, by its scalars before: kept
    /// apart from `targets`, since a target's name may be its C99 name
    /// before the edit and not after it (`Alpha` to `delta-core`). Only
    /// `words(_:)` reads it, and there a target's name wins (see there).
    let c99Names: [[UInt32]: String]

    /// The map of `edit`: its draft rendered with `edit.before`, then
    /// with `edit.names`.
    init(_ edit: SyntaxModuleEdit) {
        let old = edit.draft.resolved(names: edit.before)
        let new = edit.edited.resolved(names: edit.names)
        var given: [[UInt32]: String] = [:]
        for (place, type) in old {
            if let renamed = new[place] {
                given[Self.key(type.name)] = renamed.name
            }
        }
        let renamed = { (before: [String], after: [String]) in
            Dictionary(zip(before, after).map { (Self.key($0), $1) }) { first, _ in first }
        }
        slots = given
        targets = renamed(edit.before.targets, edit.names.targets)
        c99Names = renamed(edit.before.c99Names, edit.names.c99Names)
    }

    /// `text`'s scalars, the key an old name is matched by.
    static func key(_ text: some StringProtocol) -> [UInt32] {
        text.unicodeScalars.map(\.value)
    }

    /// `text` in NFC, as every mapped text is compared.
    static func nfc(_ text: String) -> String {
        text.precomposedStringWithCanonicalMapping
    }

    /// Whether `scalar` belongs to a word: a letter, a digit, `_`, `-`,
    /// or any scalar past ASCII (a combining mark among them).
    static func isWordScalar(_ scalar: Unicode.Scalar) -> Bool {
        !scalar.isASCII || CharacterSet.alphanumerics.contains(scalar) || scalar == "_" || scalar == "-"
    }

    /// A module's name after the edit.
    func module(_ text: String) -> String {
        targets[Self.key(text)] ?? text
    }

    /// A dotted type path after the edit, component by component.
    func path(_ text: String) -> String {
        text.split(separator: ".", omittingEmptySubsequences: false)
            .map { slots[Self.key($0)] ?? String($0) }
            .joined(separator: ".")
    }

    /// A file path after the edit, its target folder renamed.
    func file(_ text: String) -> String {
        text.split(separator: "/", omittingEmptySubsequences: false)
            .map { targets[Self.key($0)] ?? String($0) }
            .joined(separator: "/")
    }

    /// A `localTo` key after the edit: its target, its type path parts,
    /// its function word by word, and its file.
    func localTo(_ text: String) -> String {
        guard text.isEmpty == false else {
            return text
        }
        let placed = text.components(separatedBy: " @ ")
        let parts = placed[0].components(separatedBy: "::")
        let mapped = parts.enumerated().map { index, part in
            if index == 0 {
                return module(part)
            }
            return index == parts.count - 1 ? words(part) : path(part)
        }
        let key = mapped.joined(separator: "::")
        return ([key] + placed.dropFirst().map(file)).joined(separator: " @ ")
    }

    /// Any text after the edit, each word mapped as a slot's name, else a
    /// target's, else a C99 name, else kept. A word that is both a target's
    /// name and its C99 name before the edit (`Alpha`) maps to the target's
    /// new name (`delta-core`), never its new C99 name (`delta_core`): every
    /// warning of a syntax block names a module by its target name
    /// (`ModuleSyntax.module`, `ModuleNames.target(of:)`), none by its C99
    /// name. A warning that printed a C99 name would need each field mapped
    /// by what it holds.
    func words(_ text: String) -> String {
        var result = ""
        var word = ""
        let flush = {
            if word.isEmpty == false {
                let key = Self.key(word)
                result += slots[key] ?? targets[key] ?? c99Names[key] ?? word
                word = ""
            }
        }
        for scalar in text.unicodeScalars {
            if Self.isWordScalar(scalar) {
                word.unicodeScalars.append(scalar)
            } else {
                flush()
                result.unicodeScalars.append(scalar)
            }
        }
        flush()
        return result
    }
}
