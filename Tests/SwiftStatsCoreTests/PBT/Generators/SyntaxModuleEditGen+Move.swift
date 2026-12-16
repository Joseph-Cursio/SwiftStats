//
//  SyntaxModuleEditGen+Move.swift
//  SwiftStatsCoreTests
//
//  The move edit (design-v2 §4.2's `SyntaxModuleEditGen` row, the R2.7
//  card; surfaces B9 and, in part, J3): one held top-level slot moves to
//  another file of its target, picked among all of them, or, when steered
//  (`extendedMoveRate`) and there are any, among those it may move that
//  have an extension member's extension, to a file that parts it from one
//  or brings it to one. Its declaration and those textually inside it go
//  with it, with their members, local types and the file-scope blocks
//  placed in its file (a conformance, a protocol's bodies and
//  typealiases); an extension member's extension and a type declared in
//  an extension of it stay in their files. The edited draft is the draft
//  with that one slot's file changed, and both are rendered with today's
//  names. The move is refused, and counted with its reason, when no
//  top-level slot is held, or the slot's target has one file, or the slot
//  is `private`, or it is declared again under `#if TWIN`, or its family
//  (it and the slots nested in it) names a slot of a `private` family, or
//  is named by one, by a kept reference or by a local type in a function
//  of a family's slot. SwiftCodeMetrics resolves a `private` type only in
//  its own file, and merges a twin by walk order, so such a move could
//  change the block; round 2's move probe saw values change with each of
//  these refusals but the last left out. The classes read from the draft:
//  a move of a nesting parent (a type declared in an extension of it
//  included), a move with a conformance added in its file, and a move
//  that leaves a moving type's extension member's extension in the old
//  file or brings it to the file of one (the antecedent of R2.7's planted
//  join of extension facts only within the type's file).
//

import PropertyBased

extension SyntaxModuleEditGen {
    /// A move's decisions, drawn up front.
    struct MoveDraw: Sendable {
        /// Picks the held top-level slot to move, modulo their count.
        let pick: Int
        /// Picks its new file among its target's others, modulo their
        /// count.
        let file: Int
        /// Whether it picks among the slots it may move that have an
        /// extension member's extension, when there are any, and then a
        /// new file that parts the slot from one or brings it to one.
        let extended: Bool
    }

    /// When a move is made.
    static let moveKept = "a move kept"
    /// When the moved slot holds a nested slot, in its block or in an
    /// extension of it. An extension declaring a type stays in its file
    /// and counts toward none of the extension classes below: it is not
    /// the antecedent of R2.7's planted join of extension facts only within
    /// the type's file, which, planted in scratch, changed the block on no
    /// move with only such an extension (0 of 164, two seeds).
    static let nestingParent = "a move of a nesting parent"
    /// When a conformance added by an extension in the moved slot's file,
    /// or in a file of a slot moving with it, moves with it.
    static let inFileConformance = "a move with an in-file conformance"
    /// When an extension member's extension of a moving slot stays in the
    /// file it leaves.
    static let extensionLeft = "a move leaves an extension member's extension in its old file"
    /// When a moving slot comes to a file already holding an extension
    /// member's extension of it.
    static let extensionJoined = "a move brings a type to its extension member's extension"
    /// When a move leaves a type's extension member's extension in its old
    /// file or brings the type to the file of one, so the type and that
    /// extension share a file on one side of the move only.
    static let extensionCrossed = "a move parts a type from, or brings it to, an extension member's extension"
    /// A refused move's prefix, before the reason.
    static let moveRefused = "a move refused: "
    /// Why a move can't be made: no top-level slot is held.
    static let noTopLevel = "no top-level type"
    /// Why a move can't be made: its target has one file.
    static let oneFile = "a target with one file"
    /// Why a move can't be made: the slot is `private`.
    static let privateSlot = "a private type"
    /// Why a move can't be made: the slot is declared again.
    static let twinSlot = "a twin"
    /// Why a move can't be made: its family names a `private` family.
    static let namesPrivate = "its family names a private family"
    /// Why a move can't be made: a `private` family names its family.
    static let namedByPrivate = "a private family names its family"

    /// A move's decisions.
    static let moveDraw = zip(Gen<Int>.value(in: picks), Gen<Int>.value(in: picks), Gen.bool(extendedMoveRate))
        .map { pick, file, extended in
            MoveDraw(pick: pick, file: file, extended: extended)
        }
    /// How often a move is steered, when the draft holds a slot it may
    /// move that has an extension member's extension: it picks among those
    /// slots, and, when the slot's own file holds none of them, a new file
    /// that does. R2.7's planted join of extension facts only within the
    /// type's file can change values only on "a move parts a type from, or
    /// brings it to, an extension member's extension": in 51 of the
    /// census' 1,000 moves with no steering, 248 at 1.0 (155 at 0.5, 213
    /// at 0.8). Planted in scratch, it changed the block on 183 to 190
    /// of 1,000 moves at 1.0 (three seeds), below the 194 that R2.7's 100
    /// runs need with D14's 1.5× margin, and no weight reaches that: only
    /// about a quarter of drafts hold such a slot. So the weight is at its
    /// ceiling and R2.7's runs rise instead (r2p2-03's notes). "A move
    /// kept" is then 603, near the R2.7 card's half (530 with none).
    static let extendedMoveRate: Float = 1.0

    /// A drafted package and a move in it.
    static let moved = zip(SyntaxModuleGen.drafted, moveDraw).map { draft, draw in
        move(draft, draw)
    }

    /// `draft` and the move `draw` decides, vetted.
    static func move(_ draft: SyntaxModuleDraft, _ draw: MoveDraw) -> SyntaxModuleEdit {
        let held = draft.resolved
        let tops = held.values.filter { $0.parent == nil }.sorted { $0.place < $1.place }
        let unmoved = { (reason: String) in
            let labels = [moveRefused + reason]
            return SyntaxModuleEdit(draft: draft, before: .standard, edited: draft, names: .standard, labels: labels)
        }
        guard tops.isEmpty == false else {
            return unmoved(noTopLevel)
        }
        let extended = tops.filter { top in
            moveRefusal(top, in: draft, held: held) == nil
                && memberFiles(of: top.place, in: draft, held: held).isEmpty == false
        }
        let steered = draw.extended && extended.isEmpty == false
        let pool = steered ? extended : tops
        let type = pool[draw.pick % pool.count]
        if let reason = moveRefusal(type, in: draft, held: held) {
            return unmoved(reason)
        }
        let files = draft.fileCounts[type.target]
        let others = (1 ..< files).map { (type.file + $0) % files }
        let members = memberFiles(of: type.place, in: draft, held: held)
        let crossing = steered && members.contains(type.file) == false ? others.filter(members.contains) : others
        let slot = draft.slots[type.place]
        var slots = draft.slots
        slots[type.place] = SyntaxModuleDraft.Slot(
            present: slot.present,
            kind: slot.kind,
            file: crossing[draw.file % crossing.count],
            parent: slot.parent,
            inExtension: slot.inExtension,
            fileScoped: slot.fileScoped
        )
        let edited = draft.with(slots: slots)
        let labels = moveLabels(draft, edited: edited, place: type.place).union([moveKept]).sorted()
        return SyntaxModuleEdit(draft: draft, before: .standard, edited: edited, names: .standard, labels: labels)
    }

    /// Why the held top-level `type` of `draft`, among its held slots
    /// `held`, may not move: nil when it may.
    static func moveRefusal(
        _ type: SyntaxModuleDraft.Resolved,
        in draft: SyntaxModuleDraft,
        held: [Int: SyntaxModuleDraft.Resolved]
    ) -> String? {
        if draft.fileCounts[type.target] <= 1 {
            return oneFile
        }
        if type.fileScoped {
            return privateSlot
        }
        if draft.twins.contains(where: { $0.place == type.place }) {
            return twinSlot
        }
        let family = Set(held.values.filter { $0.root == type.place }.map(\.place))
        let privates = Set(held.values.filter { held[$0.root]?.fileScoped == true }.map(\.place))
        let links = namings(draft, held: held)
        if links.contains(where: { family.contains($0.source) && privates.contains($0.target) }) {
            return namesPrivate
        }
        if links.contains(where: { privates.contains($0.source) && family.contains($0.target) }) {
            return namedByPrivate
        }
        return nil
    }

    /// Each slot of `draft`, among its held slots `held`, that names
    /// another, by place: a kept reference's source and target, and a
    /// placed local type's host, when held and no protocol (whose
    /// function holds it), and the slot its member names, when its target
    /// may name it.
    static func namings(
        _ draft: SyntaxModuleDraft,
        held: [Int: SyntaxModuleDraft.Resolved]
    ) -> [(source: Int, target: Int)] {
        let kept = draft.keptReferences.map { (source: $0.reference.source, target: $0.reference.target) }
        let locals = draft.placedLocals.compactMap { local -> (source: Int, target: Int)? in
            guard let host = held[local.host], host.kind != .protocolType,
                  let target = draft.named(local.target, from: host.target, held: held) else {
                return nil
            }
            return (host.place, target.place)
        }
        return kept + locals
    }

    /// The places of the slots that move with the top-level slot at
    /// `place` among `held`: it and those declared inside it, not in an
    /// extension.
    static func movingPlaces(of place: Int, held: [Int: SyntaxModuleDraft.Resolved]) -> [Int] {
        held.keys.filter { slot in
            sequence(first: slot) { held[$0].flatMap { $0.inExtension ? nil : $0.parent } }.contains(place)
        }
    }

    /// The files of `draft` holding an extension member's extension of a
    /// slot moving with the top-level slot at `place`
    /// (`movingPlaces(of:held:)`).
    static func memberFiles(
        of place: Int,
        in draft: SyntaxModuleDraft,
        held: [Int: SyntaxModuleDraft.Resolved]
    ) -> Set<Int> {
        let moving = movingPlaces(of: place, held: held)
        let files = draft.fileCounts[SyntaxModuleDraft.target(of: place)]
        let members = draft.keptReferences.filter { kept in
            moving.contains(kept.reference.source) && kept.reference.form == .extensionMember
        }
        return Set(members.map { $0.index % files })
    }

    /// The classes of the move from `draft` to `edited` of the slot at
    /// `place`: a nesting parent, a conformance moving with its type, an
    /// extension member's extension of a moving type left in the old file
    /// or met in the new.
    static func moveLabels(_ draft: SyntaxModuleDraft, edited: SyntaxModuleDraft, place: Int) -> Set<String> {
        let held = draft.resolved
        let moving = movingPlaces(of: place, held: held)
        let (from, into) = (held[place]?.file ?? 0, edited.resolved[place]?.file ?? 0)
        let extensions = memberFiles(of: place, in: draft, held: held)
        let conforms = draft.keptReferences.contains { kept in
            kept.reference.form == .conformance && moving.contains(kept.reference.source)
        }
        let checks: [(Bool, String)] = [
            (held.values.contains { $0.parent == place }, nestingParent),
            (conforms, inFileConformance),
            (extensions.contains(from), extensionLeft),
            (extensions.contains(into), extensionJoined),
            (extensions.contains(from) || extensions.contains(into), extensionCrossed)
        ]
        return Set(checks.filter(\.0).map(\.1))
    }
}
