//
//  CrossCheckWorld+Asking.swift
//  SwiftStatsCoreTests
//
//  What `CrossCheckSite` asks of a world.
//

@testable import SwiftStatsCore

extension CrossCheckWorld {
    /// Whether exactly one syntax type and one USR have `label`, and none
    /// of the list's first five kinds holds for it.
    func isHeld(_ label: String) -> Bool {
        typeKinds[label] == nil && indexNodes.count { $0.label == label } == 1
            && syntaxTypes.count { self.label(of: $0.identity) == label } == 1
    }

    /// Whether `module` is a plugin target.
    func isPlugin(_ module: String) -> Bool {
        targets.contains { $0.name == module && $0.isPlugin }
    }

    /// Whether either side has the pair from `importer` to `imported`.
    func hasPair(_ importer: String, _ imported: String) -> Bool {
        let pair = Arrow(source: importer, target: imported)
        return syntaxPairs.contains(pair) || indexPairs.contains(pair)
    }

    /// Whether either side has an edge or M7 a row from `source` to
    /// `target`.
    func hasEdge(_ source: String, _ target: String) -> Bool {
        let labels = labelsByUSR
        return syntaxArrows.contains(Arrow(source: source, target: target))
            || indexLinks.contains { $0.source.flatMap { labels[$0] } == source && labels[$0.target] == target }
    }

    /// Whether both sides have the edge from `source` to `target`.
    func isAgreed(_ source: String, _ target: String) -> Bool {
        let arrow = Arrow(source: source, target: target)
        return syntaxArrows.contains(arrow) && indexArrows.contains(arrow)
    }

    /// Whether the edges both sides have lead from `source` to `target`.
    func hasPath(from source: String, to target: String) -> Bool {
        Self.reach(source, syntaxArrows.intersection(indexArrows)).contains(target)
    }

    /// Whether `label`'s type has no edge and no referrer on either side.
    func isIdle(_ label: String) -> Bool {
        let own = Set(indexNodes.filter { $0.label == label }.map(\.usr))
        return syntaxEdges.contains { [$0.source, $0.target].map(self.label(of:)).contains(label) } == false
            && indexLinks.contains { own.contains($0.target) || $0.source.map(own.contains) == true } == false
    }

    /// The first production target, other than `module`, that `importer`
    /// imports on both sides: the one a re-export of `module` goes through.
    func relay(from importer: String, to module: String) -> String? {
        targets.first { target in
            let pair = Arrow(source: importer, target: target.name)
            return target.isTest == false && target.isPlugin == false && target.name != module
                && syntaxPairs.contains(pair) && indexPairs.contains(pair)
                && canReexport(target.name, module)
        }?.name
    }

    /// Whether `importer` has the import of `module` on both sides or on
    /// neither, so that both can have it.
    private func canReexport(_ importer: String, _ module: String) -> Bool {
        let pair = Arrow(source: importer, target: module)
        return syntaxPairs.contains(pair) == indexPairs.contains(pair)
    }

    /// The first production target that imports `module`.
    func importer(of module: String) -> String? {
        let pairs = syntaxPairs
        return targets.first { target in
            target.isTest == false && target.isPlugin == false
                && pairs.contains(Arrow(source: target.name, target: module))
        }?.name
    }
}
