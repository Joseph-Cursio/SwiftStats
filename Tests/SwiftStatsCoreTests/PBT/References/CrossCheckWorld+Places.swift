//
//  CrossCheckWorld+Places.swift
//  SwiftStatsCoreTests
//
//  The edits of a `CrossCheckWorld` that credit code to an extension, a
//  function or a local type.
//

@testable import SwiftStatsCore

extension CrossCheckWorld {
    /// Has an extension of `source`'s type, in the target of `target`, name
    /// `target`, and states the two edges that gives.
    mutating func extendAbroad(_ source: String, naming target: String) {
        let abroad = Self.module(of: target)
        let group = addGroup(of: Self.path(of: source), in: abroad)
        addSyntaxEdge(group, target)
        state(.extensionPlacement, .edges, .syntax, [group, target])
        refer(source, target, from: abroad, by: Self.plain)
        state(.crossModule, .edges, .index, [source, target])
    }

    /// Has an extension of `source`'s type, in a third target, name `target`.
    /// The syntax side has no edge for it.
    mutating func extendElsewhere(_ source: String, naming target: String) {
        guard let other = importer(of: Self.module(of: source)) else {
            return
        }
        _ = addGroup(of: Self.path(of: source), in: other)
        refer(source, target, from: other, by: Self.plain)
    }

    /// Declares `label` in its target's extension of the type at `path`.
    mutating func declareInGroup(_ label: String, of path: String) {
        let module = Self.module(of: label)
        let around = records.first { $0.module == module && $0.name == path && $0.isExtension }
        if let around {
            declare(label, file: around.file, range: roomInside(around))
        }
    }

    /// A line in `record`'s range after the types that are in it, or some
    /// columns of its line when it has only one.
    func roomInside(_ record: CrossCheckFacts.TypeRecord) -> SourceSpan {
        let start = record.range.start
        guard start.line < record.range.end.line else {
            return Self.columns(start.column + 1, count: Self.innerBlock, on: start.line)
        }
        let inside = records.filter { other in
            other.file == record.file && other.range != record.range && record.range.contains(other.range)
        }
        let last = inside.map(\.range.end.line).max() ?? start.line
        return Self.lines(from: last + 1, count: 1)
    }

    /// Has the container described `container`, in `module`, refer to
    /// `target`, and states the referrer that gives.
    mutating func addContainer(_ container: String, in module: String, naming target: String) {
        refer(container: container, in: module, to: target)
        state(.ownerlessReferrer, .referrers, .index, [target, container])
    }

    /// Adds a local type of a new name in the lines of `record`, local to
    /// `localTo`, with one stored property of `target`'s type: the syntax
    /// side has the edge from the local type. Gives its label.
    mutating func addLocal(
        in record: CrossCheckFacts.TypeRecord,
        localTo: String,
        storing target: String,
        statedAs kind: CrossCheckKind
    ) -> String {
        let plain = fresh("Local", in: record.module)
        return addLocal(plain, in: record, localTo: localTo, storing: target, statedAs: kind)
    }

    /// The same of the name in `plain`, a label with no function.
    @discardableResult
    mutating func addLocal(
        _ plain: String,
        in record: CrossCheckFacts.TypeRecord,
        localTo: String,
        storing target: String,
        statedAs kind: CrossCheckKind
    ) -> String {
        let label = addLocal(plain, localTo: localTo, file: record.file, range: roomInside(record))
        if let into = syntaxIdentity(target) {
            let own = Self.identity(plain, localTo: localTo)
            syntaxEdges.append(Self.edge(own, into, kinds: ["stored_property"], isAlias: false, conditional: 0))
        }
        state(kind, .edges, .syntax, [label, target])
        return label
    }

    /// Gives the syntax side the edge of `label`'s stored property of
    /// `target`'s type, stated as `kind`.
    mutating func store(_ target: String, in label: String, statedAs kind: CrossCheckKind) {
        changeSyntaxEdge(label, target) { edge in
            Self.edge(edge.source, edge.target, kinds: ["stored_property"], isAlias: false, conditional: 0)
        }
        state(kind, .edges, .syntax, [label, target])
    }
}
