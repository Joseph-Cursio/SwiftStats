//
//  ModuleNameModel.swift
//  SwiftStatsCoreTests
//
//  Which target a module name stands for, and the warnings when targets
//  share one: written from M7b design §1.2, the readings settled where its
//  words are open, and the type signatures. Its author had not read
//  `ModuleNames`, its tests or its history.
//
//  The readings settled for it:
//  - The first target in code point order is the one whose name is least
//    by its Unicode scalars: not the first given, nor the first in form C.
//  - Each later target of a clash gives one warning, and all of them name
//    the keeper.
//  - The warnings are ordered by the whole message in form C, and by its
//    own scalars when two are equal there.
//  - Texts are compared by their scalars, never by `String`'s `==`, which
//    takes two spellings of one text as equal. So C99 names that differ
//    only in spelling don't clash.
//
//  Two questions the words leave open, for lists no package gives (SwiftPM
//  rejects two targets of one name):
//  - A name given twice with one C99 name: each entry counts as a target
//    here, so the second gives a warning that names one target twice.
//  - A name given twice with two C99 names: `c99(of:)` gives the first
//    entry's here.
//  A generator should draw neither.
//

import Foundation

/// The two lookups between targets and C99 names, and the clash warnings.
struct ModuleNameModel {
    /// A target's name and its C99 name.
    typealias Target = (name: String, c99name: String)

    /// The targets, as given.
    private let targets: [Target]

    /// The warnings' messages, in order. None has a file.
    var messages: [String] {
        let clashes = targets.indices.flatMap { index in
            // Each C99 name once, at the first target that has it.
            let module = targets[index].c99name
            let isFirst = targets[..<index].contains { Self.isSame($0.c99name, module) } == false
            return isFirst ? messages(sharing: module) : []
        }
        return clashes.sorted(by: Self.isListedBefore)
    }

    /// The names of `targets`.
    init(_ targets: [Target]) {
        self.targets = targets
    }

    /// Whether `left` and `right` are one text, scalar by scalar.
    static func isSame(_ left: String, _ right: String) -> Bool {
        left.unicodeScalars.elementsEqual(right.unicodeScalars)
    }

    /// Whether `left` comes before `right` by their scalars.
    static func isBefore(_ left: String, _ right: String) -> Bool {
        left.unicodeScalars.lexicographicallyPrecedes(right.unicodeScalars)
    }

    /// Whether message `left` is listed before `right`: by their form C,
    /// then by their own scalars.
    static func isListedBefore(_ left: String, _ right: String) -> Bool {
        let leftForm = left.precomposedStringWithCanonicalMapping
        let rightForm = right.precomposedStringWithCanonicalMapping
        return isSame(leftForm, rightForm) ? isBefore(left, right) : isBefore(leftForm, rightForm)
    }

    /// The C99 name given for `target`, or nil when no target has that
    /// name. The product then computes one with `C99Identifier`, which the
    /// check has to call for itself.
    func c99(of target: String) -> String? {
        targets.first { Self.isSame($0.name, target) }?.c99name
    }

    /// The target `module` stands for: the keeper of that C99 name, or
    /// `module` itself when no target has it.
    func target(of module: String) -> String {
        names(sharing: module).first ?? module
    }

    /// The names of the targets whose C99 name is `module`, by their
    /// scalars, so the keeper is first.
    private func names(sharing module: String) -> [String] {
        targets.filter { Self.isSame($0.c99name, module) }.map(\.name).sorted(by: Self.isBefore)
    }

    /// One message for each target after the keeper of `module`.
    private func messages(sharing module: String) -> [String] {
        let names = names(sharing: module)
        return names.dropFirst().map { later in
            "targets \(names[0]) and \(later) share the C99 name \(module); coupling uses \(names[0])"
        }
    }
}
