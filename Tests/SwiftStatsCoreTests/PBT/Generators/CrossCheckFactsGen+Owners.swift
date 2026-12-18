//
//  CrossCheckFactsGen+Owners.swift
//  SwiftStatsCoreTests
//
//  The local types `CrossCheckFactsGen` draws where rule 13's owner (M7b,
//  design §6.3 row 13, erratum E5) is easily given to a wrong type. At most
//  one shape is drawn, with the local type's edge to a drawn type and an
//  index row to the same type from the one a wrong owner would be:
//  - **An extension of another target's type.** `Gust` is in the initial
//    value of a static stored property of Core's extension of `Delta`,
//    which only `Ext` declares. It has no owner.
//  - **An extension of one of two namesakes.** `Wisp` is in an extension of
//    the file-scoped `Quill`, in its file, and a `Quill` that isn't
//    file-scoped is in another. Its owner is the file-scoped one.
//  - **An extension named as a local type.** `Husk` is in an extension of
//    some `Scratch`, and Core's only `Scratch` is local to a free function.
//    It has no owner.
//  - **A record two keys stand on.** `String.Spool` and `Int.Spool` are
//    declared on one line, in extensions that spell the types `Swift.String`
//    and `Swift.Int`. Neither record is named as its type's path, so both
//    types read the first one (a known limit, erratum E11), which holds
//    `Reed`. It has no owner, neither of the two nor the type of the method
//    its function is nested in.
//  A record no key stands on is the second `Collector`'s, in
//  `CrossCheckFactsGen+Crowding`.
//
//  A scan of source that compiles gives each of them when the drawn type is
//  one of `Core` that the local type can name. A draw with any other type is
//  synthetic, such as one of another target, into which SwiftCodeMetrics has
//  no edge, one local to another function or one private to another file.
//  Swift takes two `Quill`s in one target as a redeclaration, so the
//  second is under an `#if` that leaves it out, and the index holds one.
//  The two `Spool`s have index rows under their paths only when the line is
//  left out too and the other branch declares both as `extension String` and
//  `extension Int`. When the line is compiled, the index names the first as
//  its record does, `Swift.String.Spool`. Left out here: the extensions'
//  records around the `Spool`s', which are never the innermost; the records
//  of the other branch; and `Ext`'s `Scratch`, or whatever type the third
//  extension extends. The types are in no other draw. The labels are in
//  `CrossCheckFactsGen+OwnerLabels`.
//

import PropertyBased
@testable import SwiftStatsCore

extension CrossCheckFactsGen {
    /// Which local type is added.
    enum OwnerForm: String, CaseIterable, Sendable {
        /// `Gust`, in an extension of another target's type.
        case foreignExtension
        /// `Wisp`, in an extension of the file-scoped one of two namesakes.
        case scopedExtension
        /// `Husk`, in an extension named as a local type.
        case localNamesake
        /// `Reed`, in a record two keys stand on, the line left out.
        case twoKeys
        /// `Reed`, in a record two keys stand on, the line compiled.
        case twoKeysCompiled
    }

    /// One draw of the added local type.
    struct OwnerShape: Sendable, CustomStringConvertible {
        /// Which local type; nil for none.
        let form: OwnerForm?
        /// The type it names, an index into the pool.
        let target: Int

        /// The shape, as an input's description prints it.
        var description: String {
            "owner shape \(form?.rawValue ?? "absent")"
        }

        /// The added local type's place in the pool.
        var local: Int? {
            switch form {
            case .foreignExtension:
                gustPlace
            case .scopedExtension:
                wispPlace
            case .localNamesake:
                huskPlace
            case .twoKeys, .twoKeysCompiled:
                reedPlace
            case nil:
                nil
            }
        }

        /// The places of the types whose index rows reach `target`: the one
        /// a wrong owner would be, or `Wisp`'s right one.
        var credited: [Int] {
            switch form {
            case .foreignExtension:
                [cyclePair.ext]
            case .scopedExtension:
                [scopedQuillPlace]
            case .localNamesake:
                [scratchPlace]
            case .twoKeys:
                [stringSpoolPlace, intSpoolPlace]
            case .twoKeysCompiled:
                [respelledSpoolPlace]
            case nil:
                []
            }
        }

        /// The local type's edge.
        var edges: [EdgeDraw] {
            local.map { [localEdge((local: $0, owner: $0), into: target)] } ?? []
        }

        /// The credited types' rows, as a scan's: the local type's own
        /// mention, counted from the type around it, or a member used where
        /// the syntax side has no edge.
        var rows: [RowDraw] {
            credited.map { source in
                switch form {
                case .foreignExtension:
                    foreignRow(from: source, into: target)
                case .localNamesake, .twoKeys:
                    ownRow(from: source, to: target, reference: .member, sameTarget: true)
                case .scopedExtension, .twoKeysCompiled, nil:
                    plainRow(from: source, into: target)
                }
            }
        }

        /// The draws of `ownerTypes`: the local type, with a USR unless it
        /// is left out, and the `Spool`s around `Reed`.
        var added: [TypeDraw] {
            let leftOut = form == .twoKeys
            let spools = leftOut || form == .twoKeysCompiled
            return ownerTypes.indices.map { ownerStart + $0 }.map { place in
                switch place {
                case stringSpoolPlace, intSpoolPlace:
                    TypeDraw(onSyntax: spools, usrs: leftOut ? 1 : 0, underIf: leftOut)
                case respelledSpoolPlace:
                    TypeDraw(onSyntax: false, usrs: form == .twoKeysCompiled ? 1 : 0, underIf: false)
                default:
                    TypeDraw(onSyntax: place == local, usrs: place == local && !leftOut ? 1 : 0, underIf: leftOut)
                }
            }
        }

        /// The draws `drawn` of `drawnTypes`, with the type that is easily
        /// taken for the owner on the syntax side, where rule 13 looks for
        /// it; and when `Wisp` is there, with both `Quill`s on that side and
        /// only the file-scoped one in the index.
        func types(_ drawn: [TypeDraw]) -> [TypeDraw] {
            var types = drawn
            for place in credited where drawnTypes.indices.contains(place) {
                types[place] = TypeDraw(onSyntax: true, usrs: drawn[place].usrs, underIf: drawn[place].underIf)
            }
            if form == .scopedExtension {
                types[scopedQuillPlace] = TypeDraw(onSyntax: true, usrs: 1, underIf: drawn[scopedQuillPlace].underIf)
                types[plainQuillPlace] = TypeDraw(onSyntax: true, usrs: 0, underIf: true)
            }
            return types
        }
    }

    /// The method of the first `Spool`, which its record names.
    static let spoolRecord = "Core.\(respelledSpools.first).make()"
    /// `Reed`'s record, a function nested in that method.
    static let reedRecord = spoolRecord + " / inner()"
    /// The names of the `Spool`s' records, the first one's also the first
    /// one's in the index when the line is compiled.
    static let respelledSpools = (first: "Swift.String.Spool", second: "Swift.Int.Spool")
    /// The shapes' types, which no other draw names.
    static let ownerTypes = [
        CrossCheckSamples.local("Core", "Gust", in: initialValue(in: "Delta")),
        CrossCheckSamples.local("Core", "Wisp", in: initialValue(in: "Quill") + " @ Quill.swift"),
        CrossCheckSamples.local("Core", "Husk", in: initialValue(in: "Scratch")),
        CrossCheckSamples.local("Core", "Reed", in: reedRecord),
        CrossCheckSamples.nominal("Core", "String.Spool"),
        CrossCheckSamples.nominal("Core", "Int.Spool"),
        CrossCheckSamples.nominal("Core", respelledSpools.first)
    ]
    /// Their places in the pool, after the cycles' types.
    static let ownerStart = drawnTypes.count + cycleTypes.count
    static let gustPlace = ownerStart
    static let wispPlace = gustPlace + 1
    static let huskPlace = wispPlace + 1
    static let reedPlace = huskPlace + 1
    static let stringSpoolPlace = reedPlace + 1
    static let intSpoolPlace = stringSpoolPlace + 1
    static let respelledSpoolPlace = intSpoolPlace + 1

    /// How many times no shape is listed among the forms: three draws in
    /// eight have none, and each shape comes in one of eight, so that its
    /// label, for which the drawn type must allow both edges, comes in 21 of
    /// 1,000 draws or more (design D14 with a margin of a half).
    static let noOwnerWeight = 3
    /// The forms, weighted towards none.
    static let ownerForms = Array(repeating: OwnerForm?.none, count: noOwnerWeight) + OwnerForm.allCases
    /// A drawn shape.
    static let ownerShape = zip(Pick.element(of: ownerForms), Gen<Int>.value(in: drawnTypes.indices))
        .map { form, target in
            OwnerShape(form: form, target: target)
        }

    /// The key context of a static stored property's initial value in an
    /// extension of `name`, which no record has. The value is a closure that
    /// doesn't branch, so it has a `<context>` token (see `sparkContext`).
    static func initialValue(in name: String) -> String {
        "Core::<context> Core::\(name)::static let value: Int = <initializer>"
    }

    /// A row from `Delta`, or another type of `Ext`, to `target`, of a plain
    /// mention in `Core`'s extension of it.
    static func foreignRow(from source: Int, into target: Int) -> RowDraw {
        RowDraw(
            target: target,
            source: source,
            reference: .plain,
            sameTarget: pool[target].module == "Core",
            ownerTarget: false,
            foreignTarget: true,
            nested: false,
            alsoImplicit: false,
            mix: .plain,
            places: .plain
        )
    }
}
