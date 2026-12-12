//
//  SyntaxModuleGen.swift
//  SwiftStatsCoreTests
//
//  Small drafted packages for the syntax coupling properties (M7b, design
//  §9.4): `SyntaxModuleDraft`'s decisions, drawn up front, since the engine
//  has no `flatMap`. A reference's source is drawn from the first target
//  more often than the others, and its target from the source's own target
//  mostly, so a package of one target still keeps most references, and
//  edges and cycles form inside a module (SwiftCodeMetrics' edges never
//  cross one, Spec §9.4); the first few references may be answered by one
//  back; a local type mostly takes the host, name and named slot of the one
//  before it, and mostly names a slot of its own target; a quarter of a
//  target's files import `_Concurrency`; the third target is a test target
//  half the time; two in five drafts name their files `Ze\u{301}ro.swift`
//  (NFD), `Zf.swift` and `Zed.swift`; three in five draw a `Shadow`, a slot
//  to name `Bool` and another slot of its target to spell `Swift.Bool`, and
//  about two in five hold the slot so named; three in ten group extensions
//  extend an external type, `Double`, and six in ten after the first take
//  the target and extended type of the one before them and another of that
//  target's files. Pairs for `TypeDiffPBT` are a draft and a few edits of
//  it (`SyntaxModulePair`): a slot held or dropped, a kind changed, a
//  reference added.
//

import PropertyBased

/// Generators of drafted packages.
enum SyntaxModuleGen {
    /// A group extension as drawn, before `siblingGroups(_:fileCounts:)`.
    struct GroupDraw: Sendable {
        /// Its own decisions.
        let group: SyntaxModuleDraft.Group
        /// Whether it takes the target and extended type of the group
        /// before it, and another of that target's files.
        let sibling: Bool
    }

    /// How many targets a package has.
    static let targetCounts = 1...SyntaxModuleDraft.targetNames.count
    /// How often the third target is a test target: often enough that a
    /// draft has one holding a type in at least 125 of the census' 1,000,
    /// D14's count for 160 runs with a 1.5× margin (the third target comes
    /// in about a third of drafts, so 0.3 gave 101).
    static let testTargetRate: Float = 0.5
    /// How many files a target has.
    static let fileCounts = 1...SyntaxModuleDraft.fileNames.count
    /// How often the files are named from `SyntaxModuleDraft.nfdFileNames`,
    /// so a target of two or more files holds `Ze\u{301}ro.swift` beside
    /// `Zf.swift`, whose NFC order and raw-byte order disagree: in 339 of
    /// the census' 1,000 drafts (a target of several files comes in about
    /// five drafts of six). The label counts names only: a file order
    /// shows in SwiftCodeMetrics' output for sure only when both files
    /// import a module, a narrower class R2.4 counts itself and needs in
    /// at least 194 of its census' 1,000 cases, D14's count for 100 runs
    /// with a 1.5× margin: 241 at 0.4. The design's 0.25 gave 222 drafts
    /// with an order disagreement here, but 192 among R2.4's cases and 149
    /// in the narrower class.
    static let nfdFileRate: Float = 0.4
    /// The pool's size: every target's slots.
    static let poolSize = SyntaxModuleDraft.targetNames.count * SyntaxModuleDraft.slotsPerTarget
    /// How often a slot is held.
    static let presentRate: Float = 0.85
    /// The kinds, weighted towards structs, then classes, enums and
    /// protocols, actors least; simplest first, so a draw shrinks to
    /// structs.
    static let kinds: [SyntaxModuleDraft.Kind] = [
        .structType, .structType, .structType, .classType, .classType, .enumType, .enumType, .protocolType,
        .protocolType, .actorType
    ]
    /// How often a nested slot is declared in an extension of its parent.
    static let inExtensionRate: Float = 0.25
    /// How often a top-level slot is `private`.
    static let fileScopedRate: Float = 0.1
    /// How many references are drawn, before those naming a slot the
    /// package doesn't hold are left out. Assumed: twenty-four close cycles of
    /// two and three in a good share of draws without making every type
    /// one cycle.
    static let referenceCount = 0...24
    /// How many of the first references are answered by one back, so
    /// 2-cycles, and two of them in one target (the numbering's
    /// tie-break), come often.
    static let echoCount = 0...6
    /// Each target as a reference's source, the first one most.
    static let sourceTargets = [0, 0, 0, 1, 1, SyntaxModuleDraft.dashedPlace]
    /// How often a reference names a slot of its source's own target.
    static let sameTargetRate: Float = 0.85
    /// How many local types are drawn.
    static let localCount = 0...2
    /// A local type's name numbers: two, so two can share one.
    static let localNames = 0...1
    /// How a local type's member names its target, each as often: the
    /// stored property first, so a draw shrinks to it.
    static let localForms: [SyntaxModuleDraft.Form] = [.stored, .signature]
    /// How often a local type takes the host, name and named slot of the
    /// one before it, so a type with two in-edge sources sharing a
    /// three-part key (two locals of one name naming it, design §3.5, a
    /// class read off `SyntaxDraftModel.edges(of:)`) comes in at least 125
    /// of the census seed's 1,000 drafts, D14's count for 160 runs with a
    /// 1.5× margin: 162. A sibling that kept its own drawn slot gave 17 at
    /// 0.3, since its slot is the one before's only one time in five;
    /// taking the slot at 0.3 gave 63, at 0.6 123, at 0.7 142. Two local
    /// types sharing a name come in 292 (166 at 0.3).
    static let siblingLocalRate: Float = 0.8
    /// How often a local type's member names a slot of its own placed
    /// target, so a local member of form signature that gives an edge
    /// comes in at least 140 of the census' 1,000 drafts: D14's count for
    /// R2.2's 142 runs with a 1.5× margin (drawn over the whole pool,
    /// about one in three names its own target, and 105 drafts had one).
    static let localSameTargetRate: Float = 0.75
    /// How many group extensions are drawn: up to three, since with up to
    /// two even a sibling at every second group (`groupSiblingRate`) gives
    /// a group extended in two files in only about 149 of 1,000 drafts,
    /// too near the 125 it must reach.
    static let groupCount = 0...3
    /// How often a group extension declares a struct nested in the
    /// extended type: often enough that a draft has one in at least 125 of
    /// the census' 1,000, D14's count for 160 runs with a 1.5× margin (0.2
    /// gave about 127 on average, too near it).
    static let groupNestedRate: Float = 0.3
    /// How often a group extension extends `SyntaxModuleDraft.externalName`,
    /// a type the fixture platform table leaves out, instead of `Array` or
    /// `String`: the design's 0.3.
    static let groupExternalRate: Float = 0.3
    /// How often a group extension after the first takes the target and
    /// extended type of the one before it, and another of that target's
    /// files when it has two or more (`siblingGroups(_:fileCounts:)`), so
    /// one target extends one type in two of its files, one group whose
    /// place is its first file's, in at least 125 of the census' 1,000
    /// drafts: D14's count for R2.1's 160 runs with a 1.5× margin. With
    /// up to two groups and no siblings, two groups so met in about 9
    /// drafts of 1,000.
    static let groupSiblingRate: Float = 0.6
    /// A file's extra imports, each a quarter of the time: none,
    /// `_Concurrency` (an implicit module, so a target's `ceAll` leaving
    /// it out is checked: in 634 of the census' 1,000 drafts), `Foundation`
    /// or a conditional `Darwin`. It took the place of a second `.bare`,
    /// so every draw, and every other import, is as before.
    static let importChoices: [SyntaxModuleDraft.Imports] = [.bare, .implicit, .foundation, .conditional]
    /// Every target's file slots, each with its imports.
    static let fileSlots = SyntaxModuleDraft.targetNames.count * SyntaxModuleDraft.fileNames.count
    /// How many second declarations are drawn.
    static let twinCount = 0...1
    /// How often a package names a slot like a platform type and has
    /// another slot of its target spell the platform type `Swift.<Name>`:
    /// often enough that the use is placed where the plain name would
    /// reach the module's type in at least 140 of the census' 1,000
    /// drafts, D14's count for R2.2's 142 runs with a 1.5× margin. That
    /// needs the target, both slots held, the shadowed one top level (or,
    /// rarely, nested in a class of a superclass chain around the use), in
    /// the use's file when `private`, and the use outside its family:
    /// about three in ten drafts drawing one, so the design's 0.2 gave 60.
    static let shadowRate: Float = 0.6
    /// How a `Shadow`'s use names the platform type, the stored property
    /// first, so a draw shrinks to it.
    static let shadowForms: [SyntaxModuleDraft.Form] = [.stored, .signature, .body]

    /// How many edits a pair's second draft makes.
    static let editCount = 1...4

    /// A slot's decisions.
    static let slot = zip(
        Gen.bool(presentRate),
        Pick.element(of: kinds),
        Gen<Int>.value(in: 0..<SyntaxModuleDraft.fileNames.count),
        Gen<Int>.value(in: 0..<SyntaxModuleDraft.slotsPerTarget),
        Gen.bool(inExtensionRate),
        Gen.bool(fileScopedRate)
    )
    .map { present, kind, file, parent, inExtension, fileScoped in
        SyntaxModuleDraft.Slot(
            present: present,
            kind: kind,
            file: file,
            parent: parent,
            inExtension: inExtension,
            fileScoped: fileScoped
        )
    }

    /// A reference's decisions: its source's target and slot, whether it
    /// stays in that target, the other target and slot, and its form.
    static let reference = zip(
        Pick.element(of: sourceTargets),
        Gen<Int>.value(in: 0..<SyntaxModuleDraft.slotsPerTarget),
        Gen.bool(sameTargetRate),
        Gen<Int>.value(in: 0..<SyntaxModuleDraft.targetNames.count),
        Gen<Int>.value(in: 0..<SyntaxModuleDraft.slotsPerTarget),
        Pick.element(of: SyntaxModuleDraft.Form.allCases)
    )
    .map { sourceTarget, sourceSlot, sameTarget, otherTarget, targetSlot, form in
        let width = SyntaxModuleDraft.slotsPerTarget
        return SyntaxModuleDraft.Reference(
            source: sourceTarget * width + sourceSlot,
            target: (sameTarget ? sourceTarget : otherTarget) * width + targetSlot,
            form: form
        )
    }

    /// A local type's decisions.
    static let local = zip(
        Gen<Int>.value(in: 0..<poolSize),
        Gen<Int>.value(in: localNames),
        Gen<Int>.value(in: 0..<poolSize),
        Pick.element(of: localForms),
        Gen.bool(siblingLocalRate),
        Gen.bool(localSameTargetRate)
    )
    .map { host, name, target, form, sibling, sameTarget in
        SyntaxModuleDraft.Local(
            host: host,
            name: name,
            target: target,
            form: form,
            sibling: sibling,
            sameTarget: sameTarget
        )
    }

    /// A group extension's decisions, and whether it takes the target and
    /// extended type of the one before it (shrinking to its own).
    static let group = zip(
        Gen<Int>.value(in: 0..<SyntaxModuleDraft.targetNames.count),
        Gen<Int>.value(in: 0..<SyntaxModuleDraft.groupTypes.count),
        Gen<Int>.value(in: 0..<SyntaxModuleDraft.fileNames.count),
        Gen<Int>.value(in: 0..<poolSize),
        Gen.bool(groupNestedRate),
        Gen.bool(groupExternalRate),
        Gen.bool(groupSiblingRate)
    )
    .map { module, extended, file, target, nested, external, sibling in
        let drawnGroup = SyntaxModuleDraft.Group(
            module: module,
            extended: extended,
            external: external,
            file: file,
            target: target,
            nested: nested
        )
        return GroupDraw(group: drawnGroup, sibling: sibling)
    }

    /// A second declaration's decisions.
    static let twin = zip(
        Gen<Int>.value(in: 0..<poolSize),
        Gen<Int>.value(in: 0..<SyntaxModuleDraft.fileNames.count),
        Pick.element(of: SyntaxModuleDraft.Kind.allCases)
    )
    .map { place, file, kind in
        SyntaxModuleDraft.Twin(place: place, file: file, kind: kind)
    }

    /// A slot named like a platform type, and the platform type's use
    /// (shrinking to none).
    static let shadow = zip(
        Gen.bool(shadowRate),
        Pick.element(of: sourceTargets),
        Gen<Int>.value(in: 0..<SyntaxModuleDraft.slotsPerTarget),
        Gen<Int>.value(in: 0..<(SyntaxModuleDraft.slotsPerTarget - 1)),
        Pick.element(of: shadowForms)
    )
    .map { present, module, place, source, form in
        SyntaxModuleDraft.Shadow(present: present, module: module, place: place, source: source, form: form)
    }

    /// A package's names declared twice: its second declarations, and a
    /// slot named like a platform type.
    static let renamings = zip(twin.array(of: twinCount), shadow)

    /// A package's targets: how many, and whether the third is a test
    /// target (shrinking to a library).
    static let targets = zip(Gen<Int>.value(in: targetCounts), Gen.bool(testTargetRate))

    /// A package's files: each target's count, and whether they are named
    /// from `SyntaxModuleDraft.nfdFileNames` (shrinking to `fileNames`).
    static let files = zip(
        Gen<Int>.value(in: fileCounts).array(of: SyntaxModuleDraft.targetNames.count),
        Gen.bool(nfdFileRate)
    )

    /// A drafted package.
    static let drafted = zip(
        targets,
        files,
        slot.array(of: poolSize),
        reference.array(of: referenceCount),
        local.array(of: localCount),
        group.array(of: groupCount),
        Pick.element(of: importChoices).array(of: fileSlots),
        renamings,
        Gen<Int>.value(in: echoCount)
    )
    .map { targets, files, slots, references, locals, groups, imports, renamings, echoes in
        let answers = references.prefix(echoes).map { reference in
            SyntaxModuleDraft.Reference(source: reference.target, target: reference.source, form: reference.form)
        }
        return SyntaxModuleDraft(
            targetCount: targets.0,
            thirdIsTest: targets.1,
            fileCounts: files.0,
            nfdFiles: files.1,
            slots: slots,
            references: references + answers,
            locals: locals,
            groups: siblingGroups(groups, fileCounts: files.0),
            imports: imports,
            twins: renamings.0,
            shadow: renamings.1
        )
    }

    /// A drafted package and a seed for the order it is measured in.
    static let ordered = zip(drafted, Gen<Int>.value(in: 0...Int.max)).map { draft, seed in
        SyntaxModuleOrder(draft: draft, seed: seed)
    }

    /// One edit of a pair's second draft.
    static let edit = zip(
        Pick.element(of: SyntaxModulePair.Action.allCases),
        Gen<Int>.value(in: 0..<poolSize),
        Pick.element(of: SyntaxModuleDraft.Kind.allCases),
        reference
    )
    .map { action, place, kind, reference in
        SyntaxModulePair.Edit(action: action, place: place, kind: kind, reference: reference)
    }

    /// A draft and a few edits of it.
    static let pair = zip(drafted, edit.array(of: editCount)).map { first, edits in
        SyntaxModulePair(first: first, edits: edits)
    }

    /// The groups of `drawn`, each sibling after the first taking the
    /// target, extended type and `external` of the group before it (as
    /// taken), and its file another of that target's `fileCounts` when it
    /// has two or more, picked by its own drawn file: the group before's
    /// file, wrapped, plus one plus the drawn file modulo one less than
    /// the count, wrapped. Its member's target and struct stay its own.
    static func siblingGroups(_ drawn: [GroupDraw], fileCounts: [Int]) -> [SyntaxModuleDraft.Group] {
        var groups: [SyntaxModuleDraft.Group] = []
        for draw in drawn {
            guard draw.sibling, let before = groups.last else {
                groups.append(draw.group)
                continue
            }
            let count = fileCounts[before.module]
            let file = count > 1 ? (before.file % count + 1 + draw.group.file % (count - 1)) % count : draw.group.file
            groups.append(SyntaxModuleDraft.Group(
                module: before.module,
                extended: before.extended,
                external: before.external,
                file: file,
                target: draw.group.target,
                nested: draw.group.nested
            ))
        }
        return groups
    }
}
