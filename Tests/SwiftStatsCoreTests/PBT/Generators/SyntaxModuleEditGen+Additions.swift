//
//  SyntaxModuleEditGen+Additions.swift
//  SwiftStatsCoreTests
//
//  The addition edits (design-v2 §4.2's `SyntaxModuleEditGen` row; the
//  R2.8 and R2.9 cards; surfaces B8, B10, M5 and, in part, M4), each the
//  draft with one thing added and both rendered with today's names. An
//  unrelated addition (`freshAdded`, R2.8): one to three fresh types naming
//  only each other, closing a cycle or not, in a fresh file of a target the
//  package has or in a fresh target, `Delta`, with no new import
//  (`SyntaxModuleDraft+Additions`). A growing addition (`grown`, R2.9): an
//  import of another target added to one file of a target (a library never
//  imports a test target, which SwiftPM forbids); in its "from a file of
//  its own" sub-branch, of a target the importing one names already, alone
//  in a file added to it, so the pair gains an importing file (each file
//  of a target imports every target it names), or, where no target names
//  another, into a file as before, so an import is never refused for it;
//  or one reference added
//  after the draft's own, so it keeps every other reference's number,
//  between two held slots, the second one the first may name; in its
//  "close a cycle" sub-branch, from B to A in one target where the draft's
//  edges already lead from A to B and none from B to A, the reference
//  giving an edge itself; in its "beside an old edge" sub-branch, along an
//  edge the draft has, of a kind the edge lacks (`kinds(of:from:)`). Edges
//  are `SyntaxModuleDraft.edgeReferences`'s. An addition that finds
//  nothing to add is refused, leaves the draft, and counts its reason. The
//  other classes are read from the draft and the addition: a fresh cycle
//  that renumbers an old one (ordered as the M7b design §2.4 numbers
//  cycles: largest first, then by first member), a closed path between
//  two old cycles, an import or a reference that adds a module pair or
//  bumps one, a reference into another target or within one family.
//

import PropertyBased

extension SyntaxModuleEditGen {
    /// An unrelated addition's decisions, drawn up front.
    struct FreshDraw: Sendable {
        /// Whether the fresh types go to a fresh target.
        let newTarget: Bool
        /// Picks the target gaining a fresh file, modulo the count.
        let module: Int
        /// How many fresh types.
        let count: Int
        /// Each fresh type's kind, by its place in `Kind.allCases`; the
        /// first `count` are used.
        let kinds: [Int]
        /// Whether each fresh type names the next by a method's parameter,
        /// else by a stored property.
        let signatures: [Bool]
        /// Whether the last names the first.
        let closed: Bool
    }

    /// A growing addition's decisions, drawn up front.
    struct GrowthDraw: Sendable {
        /// Whether it adds an import, else a reference.
        let imports: Bool
        /// Whether an added import bumps a pair from a file of its own.
        let ownFile: Bool
        /// Whether an added reference closes a cycle.
        let closes: Bool
        /// Whether an added reference that closes no cycle runs beside an
        /// old edge.
        let beside: Bool
        /// Picks the importing target or the reference's source, modulo
        /// the count.
        let source: Int
        /// Picks the imported target or the reference's target.
        let target: Int
        /// Picks an import's file.
        let file: Int
        /// An added reference's form.
        let form: SyntaxModuleDraft.Form
    }

    /// When the fresh types are a fresh target's.
    static let freshTarget = "a fresh target"
    /// When they are in a fresh file of a target the package has.
    static let freshFile = "a fresh file"
    /// When two or three fresh types close a cycle.
    static let freshCycle = "a fresh cycle"
    /// When the fresh cycle comes before an old one in the numbering, so
    /// the old one's number grows.
    static let freshRenumbers = "a fresh cycle renumbers an old one"
    /// When one fresh type is added, naming nothing.
    static let loneFresh = "a lone fresh type"
    /// When an import is added.
    static let importAdded = "an added import"
    /// When the importing target imported the named one in no file.
    static let importAddsPair = "an added import adds a pair"
    /// When it did, in every file.
    static let importBumpsPair = "an added import bumps a pair"
    /// When the import bumps a pair alone in a file of its own, so the
    /// pair gains an importing file (the sub-branch).
    static let importOwnFile = "an added import bumps a pair from a file of its own"
    /// When a reference is added.
    static let referenceAdded = "a reference added"
    /// When the added reference closes a cycle (the sub-branch).
    static let closesCycle = "closes a cycle"
    /// When the path it closes runs between two old cycles.
    static let joinsCycles = "a closed cycle joins two old cycles"
    /// When the added reference names a slot of another target.
    static let crossReference = "an added reference into another target"
    /// When its source's target named the target's target in no file.
    static let referenceAddsPair = "an added reference adds a module pair"
    /// When it runs within one nesting family, so gives no edge.
    static let familyReference = "an added reference within a family"
    /// When the draft has an edge from its source to its target and the
    /// added reference gives it a kind it lacks (the sub-branch).
    static let besideEdge = "an added reference of a new kind beside an old edge"
    /// A refused import's prefix, before the reason.
    static let importRefused = "an import refused: "
    /// A refused reference's prefix.
    static let referenceRefused = "a reference refused: "
    /// A refused closing reference's prefix.
    static let closeRefused = "a closing reference refused: "
    /// A refused reference beside an old edge's prefix.
    static let besideRefused = "a reference beside an edge refused: "
    /// Why an import can't be added: one target, or none a library may
    /// import.
    static let noImport = "no other target to import"
    /// Why a reference can't be added: no held slot may name another.
    static let noNaming = "no two types one may name"
    /// Why a closing reference can't be added: no path to close.
    static let noPath = "no path to close"
    /// Why a reference beside an old edge can't be added: no edge it adds
    /// a kind to.
    static let noEdge = "no edge it adds a kind to"

    /// How many fresh types an addition may declare.
    static let freshCounts = 1...3
    /// The fresh type counts drawn from, each equally often: every count
    /// once but the largest, which comes as often as there are counts
    /// (1, 2, 3, 3, 3), so a cycle large enough to come first in the
    /// numbering is common.
    static let freshCountChoices = freshCounts.flatMap { count in
        Array(repeating: count, count: count == freshCounts.upperBound ? freshCounts.count : 1)
    }
    /// How often the fresh types go to a fresh target: the R2.8 card's.
    static let freshTargetRate: Float = 0.3
    /// How often two or three fresh types close a cycle.
    static let freshCycleRate: Float = 0.7
    /// How often a fresh type names the next by a method's parameter.
    static let signatureRate: Float = 0.5
    /// How often a growing addition adds an import: above the R2.9 card's
    /// 0.3, so the sub-branch from a file of its own is common.
    static let importRate: Float = 0.4
    /// How often an added import bumps a pair from a file of its own,
    /// where a target names another.
    static let ownFileRate: Float = 0.9
    /// How often an added reference closes a cycle.
    static let closeRate: Float = 0.5
    /// How often an added reference that closes no cycle runs beside an
    /// old edge.
    static let besideRate: Float = 0.7

    /// An unrelated addition's decisions.
    static let freshDraw = zip(
        Gen.bool(freshTargetRate),
        Gen<Int>.value(in: picks),
        Gen<Int>.value(in: freshCountChoices.indices).map { freshCountChoices[$0] },
        Gen<Int>.value(in: SyntaxModuleDraft.Kind.allCases.indices).array(of: freshCounts.upperBound),
        Gen.bool(signatureRate).array(of: freshCounts.upperBound),
        Gen.bool(freshCycleRate)
    )
    .map { newTarget, module, count, kinds, signatures, closed in
        FreshDraw(
            newTarget: newTarget,
            module: module,
            count: count,
            kinds: kinds,
            signatures: signatures,
            closed: closed
        )
    }

    /// A growing addition's decisions.
    static let growthDraw = zip(
        Gen.bool(importRate),
        Gen.bool(ownFileRate),
        Gen.bool(closeRate),
        Gen.bool(besideRate),
        Gen<Int>.value(in: picks),
        Gen<Int>.value(in: picks),
        Gen<Int>.value(in: picks),
        Gen<Int>.value(in: SyntaxModuleDraft.Form.allCases.indices)
    )
    .map { imports, ownFile, closes, beside, source, target, file, form in
        GrowthDraw(
            imports: imports,
            ownFile: ownFile,
            closes: closes,
            beside: beside && closes == false,
            source: source,
            target: target,
            file: file,
            form: SyntaxModuleDraft.Form.allCases[form]
        )
    }

    /// A drafted package and an unrelated addition to it.
    static let freshAdded = zip(SyntaxModuleGen.drafted, freshDraw).map { draft, draw in
        addFresh(draft, draw)
    }
    /// A drafted package and a growing addition to it.
    static let grown = zip(SyntaxModuleGen.drafted, growthDraw).map { draft, draw in
        grow(draft, draw)
    }

    /// `draft` and the unrelated addition `draw` decides.
    static func addFresh(_ draft: SyntaxModuleDraft, _ draw: FreshDraw) -> SyntaxModuleEdit {
        let kinds = SyntaxModuleDraft.Kind.allCases
        let count = min(max(draw.count, freshCounts.lowerBound), freshCounts.upperBound)
        let fresh = SyntaxModuleDraft.Fresh(
            newTarget: draw.newTarget,
            module: draw.module % draft.targetCount,
            kinds: (0..<count).map { kinds[draw.kinds[$0] % kinds.count] },
            forms: (0..<count).map { draw.signatures[$0] ? .signature : .stored },
            closed: draw.closed && count > 1
        )
        var edited = draft
        edited.fresh = fresh
        let checks: [(Bool, String)] = [
            (fresh.newTarget, freshTarget),
            (fresh.newTarget == false, freshFile),
            (count == 1, loneFresh),
            (fresh.closed, freshCycle),
            (renumbers(draft, by: fresh), freshRenumbers)
        ]
        let labels = checks.filter(\.0).map(\.1).sorted()
        return SyntaxModuleEdit(draft: draft, before: .standard, edited: edited, names: .standard, labels: labels)
    }

    /// Whether `fresh`, added to `draft`, closes a cycle that the
    /// numbering puts before one of the draft's: larger, or as large with
    /// a first member, `Fresh0`, whose identity (its target's name, then
    /// its path) comes first in code point order.
    static func renumbers(_ draft: SyntaxModuleDraft, by fresh: SyntaxModuleDraft.Fresh) -> Bool {
        guard fresh.closed else {
            return false
        }
        let held = draft.resolved
        let identity = { (place: Int) -> [String] in
            held[place].map { [SyntaxModuleDraft.targetNames[$0.target], $0.path] } ?? []
        }
        let module = fresh.newTarget ? SyntaxModuleDraft.freshTargetName : SyntaxModuleDraft.targetNames[fresh.module]
        let first = [module, SyntaxModuleDraft.freshName(0)]
        return draft.edgeCycles.contains { cycle in
            let oldFirst = cycle.map(identity).min(by: precedes) ?? []
            return fresh.kinds.count > cycle.count || fresh.kinds.count == cycle.count && precedes(first, oldFirst)
        }
    }

    /// `draft` and the growing addition `draw` decides.
    static func grow(_ draft: SyntaxModuleDraft, _ draw: GrowthDraw) -> SyntaxModuleEdit {
        let unchanged = { (label: String) in
            SyntaxModuleEdit(draft: draft, before: .standard, edited: draft, names: .standard, labels: [label])
        }
        let named = importedTargets(draft)
        if draw.imports {
            return addImport(draft, draw, named: named) ?? unchanged(importRefused + noImport)
        }
        let held = draft.resolved
        let pairs = draw.closes ? closingPairs(draft, held: held, form: draw.form)
            : draw.beside ? besidePairs(draft, held: held, form: draw.form) : namingPairs(draft, held: held)
        guard let (source, target) = picked(pairs, draw) else {
            let refusal = draw.closes ? closeRefused + noPath : draw.beside ? besideRefused + noEdge
                : referenceRefused + noNaming
            return unchanged(refusal)
        }
        let reference = SyntaxModuleDraft.Reference(source: source, target: target, form: draw.form)
        let modules = (SyntaxModuleDraft.target(of: source), SyntaxModuleDraft.target(of: target))
        let cycles = draft.edgeCycles
        let joins = cycles.contains { $0.contains(source) } && cycles.contains { $0.contains(target) }
            && cycles.contains { $0.contains(source) && $0.contains(target) } == false
        let checks: [(Bool, String)] = [
            (true, referenceAdded),
            (draw.closes, closesCycle),
            (draw.closes && joins, joinsCycles),
            (modules.0 != modules.1, crossReference),
            (modules.0 != modules.1 && (named[modules.0] ?? []).contains(modules.1) == false, referenceAddsPair),
            (held[source]?.root == held[target]?.root, familyReference),
            (draw.beside, besideEdge)
        ]
        let labels = checks.filter(\.0).map(\.1).sorted()
        let edited = draft.adding([reference])
        return SyntaxModuleEdit(draft: draft, before: .standard, edited: edited, names: .standard, labels: labels)
    }

    /// `draft` and the import `draw` decides, among the targets each
    /// target names, `named`: from a file of its own when the draw says so
    /// and a target names another, else into one of the importing
    /// target's files; nil when there is no other target to import.
    static func addImport(_ draft: SyntaxModuleDraft, _ draw: GrowthDraw, named: [Int: Set<Int>]) -> SyntaxModuleEdit? {
        let pairs = importPairs(draft)
        let bumpable = pairs.filter { (named[$0.source] ?? []).contains($0.target) }
        let ownFile = draw.ownFile && bumpable.isEmpty == false
        guard let (module, target) = picked(ownFile ? bumpable : pairs, draw) else {
            return nil
        }
        var edited = draft
        edited.addedImport = SyntaxModuleDraft.AddedImport(
            module: module,
            file: draw.file % draft.fileCounts[module],
            named: target,
            ownFile: ownFile
        )
        let bumps = (named[module] ?? []).contains(target)
        let checks: [(Bool, String)] = [
            (true, importAdded),
            (bumps, importBumpsPair),
            (bumps == false, importAddsPair),
            (ownFile, importOwnFile)
        ]
        let labels = checks.filter(\.0).map(\.1).sorted()
        return SyntaxModuleEdit(draft: draft, before: .standard, edited: edited, names: .standard, labels: labels)
    }
}
