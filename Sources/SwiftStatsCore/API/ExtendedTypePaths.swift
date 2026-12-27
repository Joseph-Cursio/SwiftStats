//
//  ExtendedTypePaths.swift
//  SwiftStatsCore
//
//  Which of a module's types an extension names (PRD §7.5), so that what
//  one extension of a type adds is found from another that spells the type
//  another way: with its module (`Lib.Table`, `Lib::Table`, `Swift.Array`),
//  by a typealias of the module, itself declared anywhere, or with
//  backticks. A path is resolved from the file it is written in, whose own
//  `private` names it sees. One no typealias is declared at stays as it is,
//  as does one that an `#if` declares in more than one way.
//

import SwiftSyntax

/// The paths a module's types are declared at, and its typealiases.
struct ExtendedTypePaths {
    /// The module that `Swift.Array` names.
    private static let standardLibrary = "Swift"
    /// What a module selector ends with.
    private static let selector = "::"

    /// The module's name; nil when unknown.
    private let module: String?
    /// What is declared at each path.
    private var declared: [[SpelledName]: [NamedType]] = [:]

    /// The paths of `names`, all that the files of `module` declare.
    init(_ names: [NamedType], module: String?) {
        self.module = module
        // What an extension of a typealias declares is first at the path as
        // written, and then, those typealiases known, at the one that gives.
        declared = grouped(names)
        declared = grouped(names)
    }

    /// The path `type` is written with, its generic arguments left out and
    /// `[Int]` being `Swift.Array`, whatever the module calls `Array`.
    static func written(_ type: TypeSyntax) -> String {
        switch type.kind {
        case .arrayType:
            "Swift.Array"

        case .dictionaryType:
            "Swift.Dictionary"

        case .optionalType:
            "Swift.Optional"

        default:
            TypeAccessIndex.unspecialized(CanonicalText.render(type))
        }
    }

    /// The path `written`, without generic arguments, has in `file`, its
    /// names without their backticks.
    func path(of written: String, in file: String) -> [SpelledName] {
        path(of: names(in: written), in: file, following: [])
    }

    /// `names` by the paths they are declared at, as far as those are known.
    private func grouped(_ names: [NamedType]) -> [[SpelledName]: [NamedType]] {
        Dictionary(grouping: names) { name in
            let parent = name.parent.map { path(of: $0, in: name.file) } ?? []
            return parent + [SpelledName(EscapedPath.bare(name.name))]
        }
    }

    /// The names of `written`, a selector of the module left out and that
    /// of another a name of its own.
    private func names(in written: String) -> [SpelledName] {
        var names = EscapedPath.components(of: written)
        if let first = names.first, first.hasPrefix("`") == false, let end = first.firstRange(of: Self.selector) {
            let selected = String(first[..<end.lowerBound])
            names[0] = String(first[end.upperBound...])
            names = (selected == module ? [] : [selected]) + names
        }
        return names.map { SpelledName(EscapedPath.bare($0)) }
    }

    /// `path(of:in:)` of `names`, met after the typealiases at `followed`.
    private func path(
        of names: [SpelledName],
        in file: String,
        following followed: Set<[SpelledName]>
    ) -> [SpelledName] {
        withoutModule(names, in: file).reduce(into: []) { path, name in
            let outer = path
            path.append(name)
            let seen = seen(at: path, in: file)
            guard seen.allSatisfy({ $0.value != nil }), followed.contains(path) == false else {
                return
            }
            let next = followed.union([path])
            let values = Set(seen.map { value(of: $0, in: outer, following: next) })
            if let value = values.first, values.count == 1 {
                path = value
            }
        }
    }

    /// The path of what the typealias `alias`, declared in the type at
    /// `outer`, names: looked for in that type, then in each around it, but
    /// from an extension not in those around the type it extends, as Swift
    /// does.
    private func value(
        of alias: NamedType,
        in outer: [SpelledName],
        following followed: Set<[SpelledName]>
    ) -> [SpelledName] {
        let names = names(in: alias.value ?? "")
        let depth = min(alias.depthInExtension ?? outer.count, outer.count)
        let scopes = (0...depth).map { Array(outer.dropLast($0)) }
        let scope = scopes.first { seen(at: $0 + names.prefix(1), in: alias.file).isEmpty == false } ?? []
        return path(of: scope + names, in: alias.file, following: followed)
    }

    /// `names` without the module they start with, unless a type of that
    /// name hides it. `Swift` stays before the name of one of the module's
    /// own types.
    private func withoutModule(_ names: [SpelledName], in file: String) -> [SpelledName] {
        guard names.count > 1, seen(at: [names[0]], in: file).isEmpty else {
            return names
        }
        let isOwn = names[0].text == module
        let isStandard = names[0].text == Self.standardLibrary && seen(at: [names[1]], in: file).isEmpty
        return isOwn || isStandard ? Array(names.dropFirst()) : names
    }

    /// What `file` sees declared at `path`.
    private func seen(at path: [SpelledName], in file: String) -> [NamedType] {
        (declared[path] ?? []).filter { $0.file == file || $0.isShared }
    }
}
