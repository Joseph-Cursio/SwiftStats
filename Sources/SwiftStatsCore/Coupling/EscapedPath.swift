//
//  EscapedPath.swift
//  SwiftStatsCore
//
//  Type paths whose components may be escaped (M7b, design §3.2, erratum
//  E12). SwiftStats' type records write a name as its declaration does,
//  backticks included (`` `Default`.Inner ``); SwiftCodeMetrics' paths hold
//  the names alone (`Default`, `Inner`). A raw identifier may hold a dot or
//  a space between its backticks (`` `v1.0` ``), so a path splits only at
//  the dots outside them. Paths are read scalar by scalar, as the parser
//  reads a name, so a name starting with a combining mark keeps its
//  backtick.
//

/// Reads and spells type paths with escaped components.
enum EscapedPath {
    /// What escapes a name.
    private static let backtick: Unicode.Scalar = "`"
    /// The same as a byte.
    private static let escape = UInt8(ascii: "`")
    /// What separates two components.
    private static let separator: Unicode.Scalar = "."
    /// The scalars an escaped name has besides its own.
    private static let fences = 2

    /// `path`'s components as written, split at each dot outside backticks;
    /// an empty component is kept.
    static func components(of path: String) -> [String] {
        var components: [String] = []
        var current = String.UnicodeScalarView()
        var isEscaped = false
        for scalar in path.unicodeScalars {
            if scalar == separator, isEscaped == false {
                components.append(String(current))
                current = String.UnicodeScalarView()
                continue
            }
            if scalar == backtick {
                isEscaped.toggle()
            }
            current.append(scalar)
        }
        return components + [String(current)]
    }

    /// `component` without the backticks that escape it.
    static func bare(_ component: String) -> String {
        let scalars = component.unicodeScalars
        guard scalars.count > fences, scalars.first == backtick, scalars.last == backtick else {
            return component
        }
        return String(String.UnicodeScalarView(scalars.dropFirst().dropLast()))
    }

    /// `path`'s components, each without the backticks that escape it.
    static func bareComponents(of path: String) -> [String] {
        components(of: path).map(bare)
    }

    /// Whether `inner` is `outer`'s path followed by more components, each
    /// name the same bytes with its backticks left out: Swift takes
    /// `` `Loose` `` and `Loose` as one name, and two canonically equal
    /// spellings as two.
    static func isPath(_ inner: String, inside outer: String) -> Bool {
        guard inner.utf8.contains(escape) || outer.utf8.contains(escape) else {
            return inner.utf8.starts(with: (outer + String(separator)).utf8)
        }
        let innerNames = bareComponents(of: inner)
        let outerNames = bareComponents(of: outer)
        return outerNames.count < innerNames.count
            && zip(innerNames, outerNames).allSatisfy { $0.utf8.elementsEqual($1.utf8) }
    }

    /// The last names of `written` that `path` gives split at each dot they
    /// hold, as SwiftCodeMetrics splits the name of another module's type
    /// (`` `v1.0` `` is `v1` and `0`); empty when it splits none of them.
    static func names(splitAs path: [String], in written: String) -> [String] {
        let names = bareComponents(of: written)
        return names.indices.lazy
            .map { Array(names[$0...]) }
            .first { last in
                last.count < path.count
                    && last.flatMap { $0.split(separator: Character(separator)).map(String.init) } == path
            } ?? []
    }

    /// The path `names`, spelled `fallback` (component for component), with
    /// the components that `written` ends with spelled as it spells them:
    /// compared from the last back, up to the first that names another.
    static func spelled(_ names: [String], as written: String, fallback: [String]) -> [String] {
        var spelled = fallback
        for (place, component) in zip(names.indices.reversed(), components(of: written).reversed()) {
            let name = bare(component)
            guard name == names[place] else {
                break
            }
            let isEscaped = name.unicodeScalars.count < component.unicodeScalars.count
            spelled[place] = isEscaped ? component : names[place]
        }
        return spelled
    }
}
