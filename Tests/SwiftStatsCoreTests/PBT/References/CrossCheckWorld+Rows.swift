//
//  CrossCheckWorld+Rows.swift
//  SwiftStatsCoreTests
//
//  The edits causes are made of: syntax edges, M7's referrers, the kinds a
//  cause states, and a type one side has no value for.
//

@testable import SwiftStatsCore

extension CrossCheckWorld {
    /// A plain written mention of a type.
    static let plain: TypeEdgeMask = [.typeMention, .sitePlain]
    /// A target of the package with no Swift source, which no scan holds.
    static let targetWithoutSwift = "CShim"

    /// A syntax edge of `referenceCount` references, `conditional` of them
    /// under an `#if` (nil when they weren't counted).
    static func edge(
        _ source: SyntaxTypeIdentity,
        _ target: SyntaxTypeIdentity,
        kinds: [String],
        isAlias: Bool,
        conditional: Int?
    ) -> CrossCheckFacts.SyntaxEdge {
        CrossCheckFacts.SyntaxEdge(
            source: source,
            target: target,
            kinds: kinds,
            targetClass: "concrete",
            aliasOnly: isAlias,
            references: referenceCount,
            conditionalReferences: conditional,
            file: file(of: label(source)),
            line: 1
        )
    }

    /// The bit saying whether code of `module` that names `target` is in
    /// its target.
    private static func scope(_ module: String, _ target: String) -> TypeEdgeMask {
        module == Self.module(of: target) ? .sameTarget : .otherTarget
    }

    /// `record`, under an `#if`.
    static func conditional(_ record: CrossCheckFacts.TypeRecord) -> CrossCheckFacts.TypeRecord {
        CrossCheckFacts.TypeRecord(
            module: record.module,
            name: record.name,
            file: record.file,
            isExtension: record.isExtension,
            isLocal: record.isLocal,
            range: record.range,
            hasIfConfig: true
        )
    }

    /// Adds the syntax edge from `source` to `target`, unless it is there.
    mutating func addSyntaxEdge(_ source: String, _ target: String) {
        if let from = syntaxIdentity(source), let into = syntaxIdentity(target) {
            addSyntaxEdge(from, into)
        }
    }

    /// Adds the syntax edge between two identities, unless it is there.
    mutating func addSyntaxEdge(_ source: SyntaxTypeIdentity, _ target: SyntaxTypeIdentity) {
        guard syntaxEdges.contains(where: { $0.source == source && $0.target == target }) == false else {
            return
        }
        syntaxEdges.append(
            Self.edge(source, target, kinds: ["signature"], isAlias: false, conditional: 0)
        )
    }

    /// Replaces the syntax edge from `source` to `target`, added when there
    /// is none, by what `change` makes of it.
    mutating func changeSyntaxEdge(
        _ source: String,
        _ target: String,
        _ change: (CrossCheckFacts.SyntaxEdge) -> CrossCheckFacts.SyntaxEdge
    ) {
        addSyntaxEdge(source, target)
        syntaxEdges = syntaxEdges.map { edge in
            let isIt = label(of: edge.source) == source && label(of: edge.target) == target
            return isIt ? change(edge) : edge
        }
    }

    /// Adds the bits `evidence` to M7's row from the type `source` to the
    /// type `target`, for a reference in code of the target `container`: of
    /// the type itself in its own target, of its extension in another, where
    /// a plain mention has a bit of its own.
    mutating func refer(_ source: String, _ target: String, from container: String, by evidence: TypeEdgeMask) {
        guard let from = usr(source), let into = usr(target) else {
            return
        }
        let isNested = Self.isNested(source, target)
        let placement: TypeEdgeMask = container == Self.module(of: source) ? .ownerTarget : .foreignTarget
        var mask: TypeEdgeMask = [evidence, isNested ? .nested : .edge, placement, Self.scope(container, target)]
        if placement == .foreignTarget, mask.remove(.sitePlain) != nil {
            mask.insert(.siteForeignPlain)
        }
        let abroad = "Sources/\(container)/\(Self.path(of: source))+Group.swift"
        let file = container == Self.module(of: source) ? Self.file(of: source) : abroad
        link(IndexLink(source: from, container: nil, target: into, mask: mask, file: file))
    }

    /// Adds M7's row from the container described `container`, in code of
    /// `module`, to the type `target`.
    mutating func refer(container: String, in module: String, to target: String) {
        guard let into = usr(target) else {
            return
        }
        let mask: TypeEdgeMask = [Self.plain, Self.scope(module, target)]
        let file = "Sources/\(module)/Free.swift"
        link(IndexLink(source: nil, container: container, target: into, mask: mask, file: file))
    }

    /// Adds `row`, or its bits and file to the row of its two ends.
    mutating func link(_ row: IndexLink) {
        let place = indexLinks.firstIndex { held in
            held.source == row.source && held.container == row.container && held.target == row.target
        }
        if let place {
            indexLinks[place].mask.formUnion(row.mask)
            indexLinks[place].file = min(indexLinks[place].file, row.file)
        } else {
            indexLinks.append(row)
        }
    }

    /// Takes the plain mention out of M7's row from the type `source` to the
    /// type `target`, whose other references stay.
    mutating func dropPlainMention(from source: String, to target: String) {
        changeMask(from: source, to: target) { mask in
            mask.remove(.sitePlain)
            if mask.isDisjoint(with: .sites) {
                mask.remove(.typeMention)
            }
        }
    }

    /// Leaves in M7's row from the type `source` to the type `target`, of one
    /// target, only what code of another target gives it.
    mutating func dropHomeCode(from source: String, to target: String) {
        changeMask(from: source, to: target) { $0.subtract([.ownerTarget, .sameTarget]) }
    }

    /// Has `change` edit the bits of M7's row from the type `source` to the type
    /// `target`.
    private mutating func changeMask(
        from source: String,
        to target: String,
        _ change: (inout TypeEdgeMask) -> Void
    ) {
        guard let from = usr(source), let into = usr(target) else {
            return
        }
        for place in indexLinks.indices where indexLinks[place].source == from && indexLinks[place].target == into {
            change(&indexLinks[place].mask)
        }
    }

    /// States that the item of `family` on `side` at `key` is of `kind`.
    mutating func state(_ kind: CrossCheckKind, _ family: CrossCheckFamily, _ side: CrossCheckSide, _ key: [String]) {
        stated[CrossCheckSlot(family, side, key), default: []].append(kind)
    }

    /// Takes the type `label` from M7, with the rows that name it.
    mutating func dropFromIndex(_ label: String) {
        let gone = Set(indexNodes.filter { $0.label == label }.map(\.usr))
        indexNodes.removeAll { gone.contains($0.usr) }
        indexLinks.removeAll { gone.contains($0.target) || $0.source.map(gone.contains) == true }
    }

    /// Takes the type `label` from the syntax side, with its edges. Its
    /// record stays.
    mutating func dropFromSyntax(_ label: String) {
        syntaxTypes = syntaxTypes.filter { self.label(of: $0.identity) != label }
        syntaxEdges = syntaxEdges.filter { [$0.source, $0.target].map(self.label(of:)).contains(label) == false }
    }

    /// Puts the record of `label`'s declaration under an `#if`.
    mutating func putUnderCondition(_ label: String) {
        let own = record(of: label)
        records = records.map { $0 == own ? Self.conditional($0) : $0 }
    }

    /// Adds the record of an extension of the type at `path`, in `module`.
    /// Gives the record.
    @discardableResult
    mutating func addExtension(
        of path: String,
        in module: String,
        file: String,
        range: SourceSpan
    ) -> CrossCheckFacts.TypeRecord {
        let record = CrossCheckFacts.TypeRecord(
            module: module,
            name: path,
            file: file,
            isExtension: true,
            isLocal: false,
            range: range,
            hasIfConfig: false
        )
        records.append(record)
        return record
    }

    /// Adds the extension group of the type at `path` that `module` gathers,
    /// with one extension's record, unless it is there. Gives its label.
    mutating func addGroup(of path: String, in module: String) -> String {
        let label = "\(module)/\(path)+"
        if syntaxIdentity(label) == nil {
            let file = "Sources/\(module)/\(path)+Group.swift"
            let range = nextBlock(in: file)
            addExtension(of: path, in: module, file: file, range: range)
            addSyntaxType(label, localTo: "", file: file, line: range.start.line)
        }
        return label
    }

    /// The first syntax type of `label`.
    func syntaxIdentity(_ label: String) -> SyntaxTypeIdentity? {
        syntaxTypes.first { self.label(of: $0.identity) == label }?.identity
    }

    /// The first USR of `label`.
    func usr(_ label: String) -> String? {
        indexNodes.first { $0.label == label }?.usr
    }
}
