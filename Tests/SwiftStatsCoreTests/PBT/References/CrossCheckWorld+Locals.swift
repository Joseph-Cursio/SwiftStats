//
//  CrossCheckWorld+Locals.swift
//  SwiftStatsCoreTests
//
//  The edits of a `CrossCheckWorld` that put a local type somewhere.
//

@testable import SwiftStatsCore

extension CrossCheckWorld {
    /// The span of `count` columns from `first` on `line`.
    static func columns(_ first: Int, count: Int, on line: Int) -> SourceSpan {
        SourceSpan(
            start: SourcePosition(line: line, column: first),
            end: SourcePosition(line: line, column: first + count - 1)
        )
    }

    /// Puts a local type in the lines of `record`, local to `localTo`, with
    /// a stored property of the type `site` names second. M7 credits it to
    /// the type `site` names first. States both edges `localTypePlacement`
    /// and gives the local type's label.
    @discardableResult
    mutating func placeLocal(
        in record: CrossCheckFacts.TypeRecord,
        localTo: String,
        at site: CrossCheckSite
    ) -> String {
        refer(site.from, site.into, from: record.module, by: Self.plain)
        state(.localTypePlacement, .edges, .index, site.key)
        return addLocal(in: record, localTo: localTo, storing: site.into, statedAs: .localTypePlacement)
    }

    /// Puts a local type of one name in the lines of `record` for each of
    /// `functions`, each with a stored property of the type `site` names
    /// second, as `placeLocal` does. They share a key when `isShared`.
    mutating func placeLocals(
        in record: CrossCheckFacts.TypeRecord,
        localTo functions: [String],
        at site: CrossCheckSite,
        isShared: Bool
    ) {
        let plain = fresh("Local", in: record.module)
        if isShared {
            share(plain)
            typeKinds[plain] = [.identityShared]
        }
        refer(site.from, site.into, from: record.module, by: Self.plain)
        state(.localTypePlacement, .edges, .index, site.key)
        for function in functions {
            addLocal(plain, in: record, localTo: function, storing: site.into, statedAs: .localTypePlacement)
        }
    }

    /// Puts two local types of the names in `labels` that name each other in
    /// the free function `localTo` of `module`. M7 credits their code to the
    /// function, a container. States their edges `unclassified` and the
    /// container's references `ownerlessReferrer`.
    mutating func addLocalCycle(of labels: [String], in module: String, localTo: String) {
        let file = "Sources/\(module)/Free.swift"
        let own = labels.map { plain in
            addLocal(plain, localTo: localTo, file: file, range: nextBlock(in: file))
        }
        let identities = labels.map { Self.identity($0, localTo: localTo) }
        let container = "record:\(localTo)"
        for (source, target) in [(0, 1), (1, 0)] {
            addSyntaxEdge(identities[source], identities[target])
            state(.unclassified, .edges, .syntax, [own[source], own[target]])
            state(.ownerlessReferrer, .referrers, .index, [own[target], container])
        }
        for node in indexNodes where identities.contains(node.identity) {
            let mask: TypeEdgeMask = [Self.plain, .sameTarget]
            link(IndexLink(source: nil, container: container, target: node.usr, mask: mask, file: file))
        }
    }

    /// Adds M7's row from the type `owner` to each USR of `label`, a plain
    /// mention in the type's own code.
    mutating func referToLocals(_ label: String, from owner: String) {
        guard let from = usr(owner) else {
            return
        }
        let mask: TypeEdgeMask = [.edge, .sameTarget, .ownerTarget, Self.plain]
        for node in indexNodes where node.label == label {
            link(IndexLink(source: from, container: nil, target: node.usr, mask: mask, file: Self.file(of: owner)))
        }
    }

    /// Adds an extension of the type at `path` of `module`, in a file of
    /// its own. Gives its record.
    mutating func addExtension(of path: String, in module: String) -> CrossCheckFacts.TypeRecord {
        let file = "Sources/\(module)/\(path)+Values.swift"
        return addExtension(of: path, in: module, file: file, range: nextBlock(in: file))
    }

    /// Adds a local type of the free function `localTo`, with a stored
    /// property of `target`'s type that nothing explains.
    mutating func addFreeLocal(localTo: String, storing target: String) {
        let module = Self.module(of: target)
        let file = "Sources/\(module)/Free.swift"
        let label = addLocal(
            fresh("Local", in: module), localTo: localTo, file: file, range: nextBlock(in: file)
        )
        store(target, in: label, statedAs: .unclassified)
    }

    /// Declares a private type and a visible one of one name on one line of
    /// `module`, the private one first. Gives the private one's label.
    mutating func declareLineQuills(in module: String) -> String {
        let file = "Sources/\(module)/Quills.swift"
        let line = nextBlock(in: file).start.line
        let visible = fresh("Quill", in: module)
        let hidden = "\(visible)@\(file)"
        for (place, label) in [hidden, visible].enumerated() {
            declare(label, file: file, range: Self.columns(1 + place * Self.block, count: Self.block - 1, on: line))
        }
        return hidden
    }

    /// Declares `label` on one line with an extension of it and a function's
    /// local type of its name, both before it. The function's record has the
    /// USRs that `naming` says, and the two types share a key when both sides
    /// can't name it. `label`'s record is the last one.
    mutating func declareAfterNamesakes(_ label: String, naming: FunctionNaming) {
        let module = Self.module(of: label)
        let file = "Sources/\(module)/Namesakes.swift"
        let line = nextBlock(in: file).start.line
        let second = 1 + Self.block
        let extended = Self.columns(1, count: Self.block - 1, on: line)
        addExtension(of: Self.path(of: label), in: module, file: file, range: extended)
        let function = addFunction(named: "make", of: nil, in: module, naming: naming)
        if naming.isNamed == false {
            share(label)
            typeKinds[label] = [.identityShared]
        }
        addLocal(label, localTo: function, file: file, range: Self.columns(second, count: Self.block - 1, on: line))
        declare(label, file: file, range: Self.columns(second + Self.block, count: Self.block - 1, on: line))
    }

    /// Declares two enums on one line of `module`, each with a nested type
    /// `Pair`, the second enum's being the last record. Gives the two nested
    /// types' labels.
    mutating func declareLinePairs(in module: String) -> [String] {
        let file = "Sources/\(module)/Pairs.swift"
        let line = nextBlock(in: file).start.line
        return ["One", "Two"].enumerated().map { place, name in
            let outer = fresh(name, in: module)
            let first = 1 + place * Self.block
            declare(outer, file: file, range: Self.columns(first, count: Self.block - 1, on: line))
            let inner = "\(outer).Pair"
            let start = first + Self.innerBlock
            declare(inner, file: file, range: Self.columns(start, count: Self.block - Self.innerBlock - 1, on: line))
            return inner
        }
    }
}
