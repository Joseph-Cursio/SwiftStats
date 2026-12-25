//
//  SyntaxTypeJoinState+Paths.swift
//  SwiftStatsCore
//
//  The paths the type join compares and stores (M7b, design §3.2, §3.6,
//  erratum E12). The join compares names without backticks, component by
//  component: a record's expected path is its name's components, or, when
//  an extension record holds it, the path SwiftCodeMetrics gives the type
//  holding the outermost one's fact, followed by the record's components
//  after the extension's name. The stored path is SwiftCodeMetrics', spelled
//  as the primary record's name spells it, from the last component back.
//  The components that name doesn't give, since its extension names the type
//  another way (a typealias, generic arguments), are spelled as the extended
//  type's own stored path. An extension group has no record of its own, so
//  its path is SwiftCodeMetrics', which splits another module's type name at
//  every dot, a raw identifier's too. When its extensions write the name in
//  canonically equal spellings, SwiftCodeMetrics keeps the first file's and
//  the stored path has the first in code point order. A type nested in such an extension is
//  matched by the names its extension gives.
//

extension SyntaxTypeJoinState {
    /// What a record and a type are matched by: a target and a path.
    struct PathKey: Hashable {
        /// The target.
        let module: String
        /// The path's components, without backticks.
        let path: [String]
    }

    /// The outermost extension record holding the record at `index`, and
    /// the entry of the type holding its fact; nil when no extension holds
    /// the record or no type holds the fact.
    func extended(around index: Int) -> SyntaxTypeJoin.Extended? {
        let enclosing = placed.extensions(in: placed.types[index].file)
            .filter { $0 != index && placed.contains($0, index) }
        let outermost = enclosing.min { lhs, rhs in
            guard let left = placed.ranges[lhs], let right = placed.ranges[rhs] else {
                return false
            }
            if left.lowerBound != right.lowerBound {
                return left.lowerBound < right.lowerBound
            }
            return left.upperBound > right.upperBound
        }
        guard let outermost, let factIndex = factOfRecord[outermost], let holder = facts[factIndex].holder else {
            return nil
        }
        return SyntaxTypeJoin.Extended(record: outermost, entry: firstEntry[facts[factIndex].module] + holder)
    }

    /// SwiftCodeMetrics' path of the type of the entry at `index`.
    private func namedPath(ofEntry index: Int) -> [String] {
        syntax.modules[entries[index].module].analysis.types[entries[index].result].key.path
    }

    /// The expected SwiftCodeMetrics path of the non-local record at
    /// `index`: its name's, unless an extension record holds it, when
    /// the path of the type holding the outermost one's fact, followed
    /// by the record's components after that extension's name.
    func expectedPath(of index: Int) -> [String] {
        let name = placed.types[index].name
        guard let around = extendedAround[index] else {
            return EscapedPath.bareComponents(of: name)
        }
        let prefix = placed.types[around.record].name + "."
        guard name.hasPrefix(prefix) else {
            return EscapedPath.bareComponents(of: name)
        }
        let rest = EscapedPath.bareComponents(of: String(name.dropFirst(prefix.count)))
        return namedPath(ofEntry: around.entry) + rest
    }

    /// The path stored for the type of the entry at `index`, once the
    /// entries' records are in order.
    func storedPath(ofEntry index: Int) -> [String] {
        spelling(ofEntry: index).written
    }

    /// The path of the extension group at `index`, which SwiftCodeMetrics
    /// names `path`: the first in code point order of the canonically equal
    /// spellings its extension records write, so it doesn't depend on which
    /// file is read first; `path` when none writes it.
    private func groupPath(ofEntry index: Int, named path: [String]) -> [String] {
        entries[index].facts
            .compactMap { facts[$0].record }
            .map { Array(EscapedPath.bareComponents(of: placed.types[$0].name).suffix(path.count)) }
            .filter { $0 == path }
            .min { CodePointOrder.precedes($0, $1) } ?? path
    }

    /// The names of the type of the entry at `index`, and its path as
    /// stored, component for component. An extended type's path is shorter
    /// than that of a type nested in its extension, so this ends.
    private func spelling(ofEntry index: Int) -> (names: [String], written: [String]) {
        let path = namedPath(ofEntry: index)
        if entries[index].isGroup {
            let written = groupPath(ofEntry: index, named: path)
            return (written, written)
        }
        guard let primary = entries[index].records.first else {
            return (path, path)
        }
        let name = placed.types[primary].name
        guard let around = extendedAround[primary] else {
            return (path, EscapedPath.spelled(path, as: name, fallback: path))
        }
        let held = namedPath(ofEntry: around.entry)
        var outer = spelling(ofEntry: around.entry)
        if entries[around.entry].isGroup {
            let whole = EscapedPath.names(splitAs: held, in: placed.types[around.record].name)
            outer = whole.isEmpty ? outer : (whole, whole)
        }
        let names = outer.names + path.dropFirst(held.count)
        let fallback = outer.written + path.dropFirst(held.count)
        return (names, EscapedPath.spelled(names, as: name, fallback: fallback))
    }
}
