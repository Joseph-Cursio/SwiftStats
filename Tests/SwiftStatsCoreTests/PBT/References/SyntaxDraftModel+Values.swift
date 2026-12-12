//
//  SyntaxDraftModel+Values.swift
//  SwiftStatsCoreTests
//
//  The per-type coupling values a drafted package should store (M7b PBT
//  round 2, R2.3 `valuesFollowTheDraftsEdges`, the per-type half),
//  written from the words of the SwiftCodeMetrics Spec §2.2 (nesting
//  families, local types' keys, extension groups: "Its cohesion is
//  null"), §2.3 and §2.4 (members and stored properties), §2.6 (Part B
//  reads the members in every `#if` clause), §9.3 (LCOM4: null for enums,
//  protocols and groups, the null cases' order, "null, never 0"), §9.4
//  (`ce`: distinct module types named outside the nesting family; its
//  split, checked in order), §9.5
//  (`caWithinModule`) and §10.3 (the graph is the `ce` edges), and of the
//  M7b design §1.3 (a merged type's kind comes from its first
//  declaration), §3.2 (same-key declarations merge), §2.3 (the
//  `ce*`, `caWithinModule`, `lcom4` and `lcom4NullReason` columns, their
//  "null when" rules and the reasons' order), §2.4 (`ceTotal` = stored
//  out-edges, `caWithinModule` = distinct stored in-edge sources), §3.5
//  and §3.6 (each syntax type stored with its full identity), over the
//  draft's decisions, the lines its rendering reports, and the model's own
//  `types(of:)` and `edges(of:)`. Written apart from the product's
//  builder, joins and module mapper, which its author did not read.
//
//  - **`ceTotal`** is the number of the type's model out-edges: an edge
//    is one per (source, named module type outside the family), so the
//    out-edges are §9.4's distinct targets.
//  - **The split** puts each target in the first class that holds, in
//    §9.4's order: `ceProtocol` (a protocol), `ceView` (conforms to
//    `View`), `ceNamespace` (an enum with no `case` declarations whose
//    members are all `static` or `class`, nested types allowed),
//    `ceConcrete`. No draft spells `View`, so `ceView` is 0. No draft
//    declares a `static` or `class` member, so an enum target is a
//    namespace exactly when its declaration and the extensions merged
//    into it hold no case and no member: an enum with none at all is a
//    namespace, "all" of no members holding (the r2p1-10 bring-up saw
//    SwiftCodeMetrics agree). A case: a `stored` or `alias` reference
//    from it. A member: a `signature` or `body` reference from it, a
//    local type's function, an `extensionMember` whose extension merges
//    into it (its file can see it; else the extension forms a group, as
//    `types(of:)` reads it). The `Shadow`'s use is one or the other,
//    whatever its form. Clause entries, conformance extensions, nested
//    slots and empty twins add neither.
//  - **A twin read first** (r2p1-10 bring-up). A target is classed by its
//    merged kind, its first declaration's (design §1.3: "a merged type's
//    kind and inheritance come from its first declaration"; §3.2: SCM
//    merges every same-key declaration into one type), whatever kind the
//    slot declares. A merged enum declared as another kind holds that
//    declaration's content, twins being empty (Spec §2.6: Part B "reads
//    the members in every clause"). A method, a local type's function
//    (not a protocol's: that is a free function), a merged extension's
//    computed property, or a protocol's `{ get }` requirement (a computed
//    property, Spec §2.4) is a member that isn't `static` (Spec §2.3), so
//    the enum is concrete; with none of those and no stored property it
//    is a namespace, as an empty enum is. A struct's, class's or actor's
//    stored property (and an `alias`'s typealias) alone is *unspecified*:
//    Spec §2.3 counts neither as a member, while §9.4's "members are all
//    `static`" may mean every member-block declaration, and §2.4 says
//    enums have no stored properties at all (SwiftCodeMetrics reads them
//    as concrete).
//  - **`caWithinModule`** is the number of distinct model in-edge sources
//    by full identity (`Key`, `localTo` included): two locals of one name
//    in two functions are two sources (§3.5; Spec §2.2 keys a local by its
//    function's key plus its name).
//  - **LCOM4** is null exactly when a null reason is set, and the reason
//    is one of §2.3's four. An enum's, a protocol's and a group's (by
//    merged kind) is null with `not_applicable_kind`: Spec §9.3, "It is
//    null for enums, protocols and extension groups", and its null-case
//    table, where `notApplicableKind` ("enum, protocol or extension
//    group") is the first row and "the first in this table wins"
//    (r2p1-10 bring-up; Spec §2.2: a group's "cohesion is null"). Any
//    other type's reason is one of the other three; whether its LCOM4 is
//    null, and which of them, need §9.3's graph and are *unspecified*. A
//    defined LCOM4 is at least 1: §9.3, "`lcom4` is null, never 0" (it
//    counts components, so it is never negative either; r2p1-10 review).
//    `lcom4NullReasons` lists the reasons in §2.3's order.
//

/// The per-type values the model gives.
extension SyntaxDraftModel {
    /// The class a `ce` target falls into (Spec §9.4's split).
    enum TargetClass: String, CaseIterable, Hashable, Sendable {
        /// `ceConcrete`: everything else.
        case concrete
        /// `ceNamespace`: an enum with no cases whose members are all
        /// `static` or `class`.
        case namespace
        /// `ceProtocol`: a protocol.
        case protocolTarget = "protocol"
        /// `ceView`: conforms to `View`.
        case view

        /// The classes in the order §9.4 checks them.
        static let checkOrder: [Self] = [.protocolTarget, .view, .namespace, .concrete]
    }

    /// One out-edge's target and the classes it may fall into.
    struct CeTarget: Hashable, Sendable, CustomStringConvertible {
        /// The named type.
        let key: Key
        /// Its admitted classes: one where the cited sections decide.
        let admitted: Set<TargetClass>

        /// The target, readable.
        var description: String {
            let classes = TargetClass.checkOrder.filter(admitted.contains).map(\.rawValue)
            return "\(SyntaxDraftModel.describe(key)) \(classes.joined(separator: "|"))"
        }
    }

    /// A type's `ce` split: its targets, each with its admitted classes.
    struct CeSplit: Hashable, Sendable, CustomStringConvertible {
        /// The targets, in `StoredEdge.precedes` order.
        let targets: [CeTarget]

        /// Whether every target's class is decided.
        var isSpecified: Bool {
            targets.allSatisfy { $0.admitted.count == 1 }
        }

        /// The split, readable.
        var description: String {
            "{\(targets.map(\.description).joined(separator: ", "))}"
        }

        /// Whether stored counts meet the split: they sum to the targets'
        /// number, and some choice of one admitted class per target gives
        /// them. That holds exactly when, for every set of classes, the
        /// targets that may fall in one of them are at least those
        /// classes' counts (Hall's condition).
        func admits(ceConcrete: Int, ceProtocol: Int, ceView: Int, ceNamespace: Int) -> Bool {
            let counts: [TargetClass: Int] = [
                .concrete: ceConcrete, .protocolTarget: ceProtocol, .view: ceView, .namespace: ceNamespace
            ]
            guard counts.values.allSatisfy({ $0 >= 0 }), counts.values.reduce(0, +) == targets.count else {
                return false
            }
            let classes = TargetClass.checkOrder
            return (1..<(1 << classes.count)).allSatisfy { mask in
                let chosen = Set(classes.indices.filter { mask & (1 << $0) != 0 }.map { classes[$0] })
                let demand = chosen.reduce(0) { $0 + (counts[$1] ?? 0) }
                return demand <= targets.count { $0.admitted.isDisjoint(with: chosen) == false }
            }
        }
    }

    /// The LCOM4 clause (design §2.3, Spec §9.3).
    struct Cohesion: Hashable, Sendable, CustomStringConvertible {
        /// Whether the type's kind has no cohesion: an enum, a protocol or
        /// a group, whose LCOM4 is null with `not_applicable_kind`.
        let notApplicable: Bool

        /// The clause, readable.
        var description: String {
            notApplicable ? "lcom4 null, not_applicable_kind" : "lcom4 null iff another reason"
        }

        /// Whether a stored LCOM4 and null reason meet the clause: exactly
        /// one is set; a set LCOM4 is at least 1 ("null, never 0") and only
        /// for a kind with cohesion; the reason is `not_applicable_kind`
        /// when the kind has none, else another of §2.3's.
        func admits(lcom4: Int?, nullReason: String?) -> Bool {
            guard (lcom4 == nil) != (nullReason == nil) else {
                return false
            }
            guard let nullReason else {
                return notApplicable == false && (lcom4 ?? 0) >= 1
            }
            let reasons = SyntaxDraftModel.lcom4NullReasons
            return notApplicable ? nullReason == reasons.first : reasons.dropFirst().contains(nullReason)
        }
    }

    /// One type's values.
    struct TypeValues: Hashable, Sendable, CustomStringConvertible {
        /// The type.
        let key: Key
        /// Its out-edges' number.
        let ceTotal: Int
        /// Its out-edges' targets, classed.
        let split: CeSplit
        /// Its in-edges' distinct sources' number.
        let caWithinModule: Int
        /// Its LCOM4 clause.
        let cohesion: Cohesion

        /// The values, readable.
        var description: String {
            "\(SyntaxDraftModel.describe(key)) ce \(ceTotal) \(split) caWithinModule \(caWithinModule) \(cohesion)"
        }
    }

    /// A draft read for its targets' classes.
    private struct SplitReading {
        /// The draft.
        let draft: SyntaxModuleDraft
        /// Its held slots.
        let held: [Int: SyntaxModuleDraft.Resolved]
        /// Where its rendering put each mark.
        let lines: [SyntaxModuleRendering.Mark: SyntaxModuleRendering.Line]
        /// Each type's merged kind, by key.
        let merged: [Key: String]
        /// Each held slot, by its key.
        let slots: [Key: SyntaxModuleDraft.Resolved]

        /// `draft` read, with its model `types`.
        init(_ draft: SyntaxModuleDraft, types: [StoredType]) {
            self.draft = draft
            held = draft.resolved
            lines = draft.lines
            merged = Dictionary(types.map { ($0.key, $0.kind) }) { first, _ in first }
            slots = Dictionary(
                held.values.map { slot in
                    let module = SyntaxModuleDraft.targetNames[slot.target]
                    return (Key(module: module, typePath: slot.path, kindClass: .nominal, localTo: nil), slot)
                }
            ) { first, _ in first }
        }

        /// The class of a target of `kind`, an enum's by whether it holds
        /// a case or a member (`filled`).
        static func targetClass(_ kind: String, filled: Bool) -> TargetClass {
            switch kind {
            case SyntaxModuleDraft.Kind.protocolType.rawValue:
                .protocolTarget
            case SyntaxModuleDraft.Kind.enumType.rawValue:
                filled ? .concrete : .namespace
            default:
                .concrete
            }
        }

        /// The classes the type at `key` may fall into as a target: its
        /// merged kind's (design §1.3), an enum's by its content.
        func classes(of key: Key) -> Set<TargetClass> {
            let kind = merged[key] ?? ""
            guard kind == SyntaxModuleDraft.Kind.enumType.rawValue else {
                return [Self.targetClass(kind, filled: true)]
            }
            guard let slot = slots[key] else {
                return [.namespace, .concrete]
            }
            guard slot.kind != .enumType else {
                return [Self.targetClass(kind, filled: isFilled(slot))]
            }
            return foreignClasses(slot)
        }

        /// The classes of a merged enum whose slot declares another kind:
        /// concrete with a member, unspecified with a stored property or
        /// typealias alone, else a namespace.
        private func foreignClasses(_ slot: SyntaxModuleDraft.Resolved) -> Set<TargetClass> {
            let isProtocol = slot.kind == .protocolType
            var stores = false
            let ownMember = draft.keptReferences.contains { index, reference in
                guard reference.source == slot.place else {
                    return false
                }
                switch reference.form {
                case .body, .signature:
                    return true
                case .alias, .stored:
                    stores = true
                    return isProtocol
                case .extensionMember:
                    return lines[.head(.reference(index))].map { merges(at: $0, into: slot) } ?? false
                case .conformance, .inherit:
                    return false
                }
            }
            let shadowMember = draft.shadowUser == slot.place
                && (isProtocol || draft.shadow.form == .signature || draft.shadow.form == .body)
            stores = stores || draft.shadowUser == slot.place
            let hostsLocal = isProtocol == false && draft.placedLocals.contains { $0.host == slot.place }
            if ownMember || shadowMember || hostsLocal {
                return [.concrete]
            }
            return stores ? [.namespace, .concrete] : [.namespace]
        }

        /// Whether the held `slot`'s declaration, or an extension merged
        /// into it, holds a case or a member.
        private func isFilled(_ slot: SyntaxModuleDraft.Resolved) -> Bool {
            let ownReference = draft.keptReferences.contains { index, reference in
                guard reference.source == slot.place else {
                    return false
                }
                switch reference.form {
                case .alias, .body, .signature, .stored:
                    return true
                case .extensionMember:
                    return lines[.head(.reference(index))].map { merges(at: $0, into: slot) } ?? false
                case .conformance, .inherit:
                    return false
                }
            }
            let hostsLocal = draft.placedLocals.contains { $0.host == slot.place }
            return ownReference || hostsLocal || draft.shadowUser == slot.place
        }

        /// Whether an extension of `slot` whose head is at `line` merges
        /// into it: its family isn't `private`, or is declared in that
        /// file.
        private func merges(at line: SyntaxModuleRendering.Line, into slot: SyntaxModuleDraft.Resolved) -> Bool {
            guard let root = held[slot.root], root.fileScoped else {
                return true
            }
            return root.file == line.file
        }
    }

    /// The kinds whose LCOM4 is null with `not_applicable_kind` (Spec
    /// §9.3): enum, protocol and extension group.
    static let cohesionless: Set<String> = [
        SyntaxModuleDraft.Kind.enumType.rawValue, SyntaxModuleDraft.Kind.protocolType.rawValue, groupKind
    ]

    /// LCOM4's null reasons' raw texts, in §2.3's order: the order they
    /// are listed in wherever reasons are listed.
    static let lcom4NullReasons = [
        "not_applicable_kind", "no_stored_properties", "fewer_than_two_members", "no_state_use"
    ]

    /// Every type's values, in `types(of:)` order.
    static func values(of draft: SyntaxModuleDraft) -> [TypeValues] {
        values(of: draft, types: types(of: draft), edges: edges(of: draft))
    }

    /// Every type of `types` with its values over `edges`, both the
    /// model's for `draft`.
    static func values(of draft: SyntaxModuleDraft, types: [StoredType], edges: [StoredEdge]) -> [TypeValues] {
        let reading = SplitReading(draft, types: types)
        let outgoing = Dictionary(grouping: edges, by: \.source)
        let incoming = Dictionary(grouping: edges, by: \.target)
        return types.map { type in
            let out = outgoing[type.key] ?? []
            return TypeValues(
                key: type.key,
                ceTotal: out.count,
                split: CeSplit(targets: out.map { CeTarget(key: $0.target, admitted: reading.classes(of: $0.target)) }),
                caWithinModule: Set((incoming[type.key] ?? []).map(\.source)).count,
                cohesion: Cohesion(notApplicable: Self.cohesionless.contains(type.kind))
            )
        }
    }
}
