//
//  SyntaxModuleDraft+EdgeModel.swift
//  SwiftStatsCoreTests
//
//  Which of a drafted package's references give SwiftCodeMetrics a type
//  edge, and the cycles those edges close (round 2's source metamorphics,
//  design-v2 §4.2's `SyntaxModuleEditGen` row): a reference gives an edge
//  between two held types of one target in two nesting families, unless
//  its target's family is `private` and the reference's text sits outside
//  that family's file, or it is an extension member of a `private` family
//  placed outside the family's file. Unlike `draftCycles`, which leaves
//  out every reference into a `private` family, this keeps one from the
//  family's own file, so its cycles are the stored ones: round 2's
//  addition probe compared them with SwiftCodeMetrics' on 2,000 drafts and
//  found none apart, where `draftCycles` differed on about one in ten.
//

extension SyntaxModuleDraft {
    /// The kept references that give an edge, each with its place among
    /// the references (`givesEdge(_:index:held:)`).
    var edgeReferences: [(index: Int, reference: Reference)] {
        let held = resolved
        return keptReferences.filter { givesEdge($0.reference, index: $0.index, held: held) }
    }

    /// The cycles of `edgeReferences`, by `ReachabilityModel`: unlike
    /// `draftCycles`, through a `private` family where its file sees it.
    var edgeCycles: [Set<Int>] {
        let edges = edgeReferences.map { ($0.reference.source, $0.reference.target) }
        return ReachabilityModel.components(nodes: Array(resolved.keys), edges: edges)
    }

    /// The file of `source`'s target holding the text of `reference`,
    /// numbered `index`, from it: an extension member's extension's, else
    /// the source's own (its declaration, a conformance's extension, a
    /// protocol's file-scope body or typealias).
    func textFile(of reference: Reference, index: Int, source: Resolved) -> Int {
        reference.form == .extensionMember ? index % fileCounts[source.target] : source.file
    }

    /// Whether `reference`, numbered `index` among the references, gives
    /// an edge, among the held slots `held`: its two ends held, in one
    /// target (SwiftCodeMetrics' edges never cross a module, Spec §9.4), in
    /// two nesting families (a family's own references are no edges); the
    /// target's family not `private` unless the text is in its file
    /// (SwiftCodeMetrics resolves a `private` type only there); and not an
    /// extension member of a `private` family placed outside the family's
    /// file, an extension of a type its file can't see.
    func givesEdge(_ reference: Reference, index: Int, held: [Int: Resolved]) -> Bool {
        guard let source = held[reference.source], let target = held[reference.target],
              source.target == target.target, source.root != target.root,
              let sourceRoot = held[source.root], let targetRoot = held[target.root] else {
            return false
        }
        let file = textFile(of: reference, index: index, source: source)
        let hidden = targetRoot.fileScoped && file != targetRoot.file
        let unjoined = reference.form == .extensionMember && sourceRoot.fileScoped && file != sourceRoot.file
        return hidden == false && unjoined == false
    }
}
