//
//  SyntaxModuleDraft+Text.swift
//  SwiftStatsCoreTests
//
//  The drafted package as source text (M7b, design §9.4): which slots it
//  holds (a target past `targetCount` holds none), each held slot's name
//  (`Bool` for a `Shadow`'s, else its target's prefix and offset), dotted
//  path, parent, family root and file, the references between held
//  slots (none from another target into a test target's), the local types
//  as placed (a sibling takes the host and name of the local before it, and
//  most name a slot of their placed target), and each file's name, as
//  `fileNames(of:)` gives it, and text: the targets it names imported by
//  their C99 names, its extra import, its top-level declarations with their
//  nested ones inside them, the nested ones declared in an extension of
//  their parent, then the extensions, typealiases and free functions the
//  references, local types and groups place at file scope. Members and
//  extensions are numbered by their decision's place, so a reference keeps
//  its name when another is added. Every name is unique in its target.
//

@testable import SwiftStatsCore

extension SyntaxModuleDraft {
    /// A held slot.
    struct Resolved: Sendable {
        /// Its place in the pool.
        let place: Int
        /// Its target's index.
        let target: Int
        /// Its simple name.
        let name: String
        /// Its dotted path from the module.
        let path: String
        /// Its kind.
        let kind: Kind
        /// Its parent's place, when nested.
        let parent: Int?
        /// The place of its outermost enclosing slot, itself when top level.
        let root: Int
        /// The file holding its declaration, or the extension declaring it.
        let file: Int
        /// Whether it is declared in an extension of its parent.
        let inExtension: Bool
        /// Whether it is a `private` top-level type.
        let fileScoped: Bool
    }

    /// The targets' C99 module names, as imports spell them.
    static let c99Names = ["Alpha", "Beta", "gamma_kit"]

    /// Every held slot, by place.
    var resolved: [Int: Resolved] {
        var held: [Int: Resolved] = [:]
        for place in slots.indices where Self.target(of: place) < targetCount && slots[place].present {
            let slot = slots[place]
            let target = Self.target(of: place)
            let offset = place % Self.slotsPerTarget
            let candidate = target * Self.slotsPerTarget + slot.parent % Self.slotsPerTarget
            let parent = held[candidate].flatMap { $0.kind == .protocolType || candidate >= place ? nil : $0 }
            let name = place == shadowedPlace ? Self.platformName : Self.prefixes[target] + "\(offset)"
            let inExtension = parent != nil && slot.inExtension && held[parent?.root ?? place]?.fileScoped != true
            let ownFile = slot.file % fileCounts[target]
            held[place] = Resolved(
                place: place,
                target: target,
                name: name,
                path: parent.map { $0.path + "." + name } ?? name,
                kind: slot.kind,
                parent: parent?.place,
                root: parent?.root ?? place,
                file: parent.map { inExtension ? ownFile : $0.file } ?? ownFile,
                inExtension: inExtension,
                fileScoped: parent == nil && slot.fileScoped
            )
        }
        return held
    }

    /// The place of the slot named `platformName`, when the package has
    /// a `Shadow` and its target.
    var shadowedPlace: Int? {
        shadow.present && shadow.module < targetCount
            ? shadow.module * Self.slotsPerTarget + shadow.place % Self.slotsPerTarget
            : nil
    }

    /// The place of the slot that names the platform type spelled
    /// `Swift.<Name>`: another slot of the shadowed slot's target, when
    /// the package has a `Shadow` and its target. The use is placed only
    /// when that slot is held, whether or not the shadowed slot is.
    var shadowUser: Int? {
        shadowedPlace.map { shadowed in
            let width = Self.slotsPerTarget
            let offset = shadowed % width
            return shadowed - offset + (offset + 1 + shadow.source % (width - 1)) % width
        }
    }

    /// The references whose two ends are held and differ, and whose
    /// target its source may name, each with its place among the
    /// decisions.
    var keptReferences: [(index: Int, reference: Reference)] {
        let held = resolved
        return references.enumerated().compactMap { index, reference in
            held[reference.source] != nil && reference.source != reference.target
                && named(reference.target, from: Self.target(of: reference.source), held: held) != nil
                ? (index, reference) : nil
        }
    }

    /// The local types as placed: a sibling after the first takes the
    /// host and name of the placed local before it, keeping its own
    /// target and form; a local whose target is in its own target names
    /// the slot of its drawn offset in its placed target.
    var placedLocals: [Local] {
        let held = resolved
        let width = Self.slotsPerTarget
        var placed: [Local] = []
        for local in locals {
            let before = local.sibling ? placed.last : nil
            let host = before?.host ?? local.host
            let module = placedTarget(ofHost: host, held: held)
            placed.append(Local(
                host: host,
                name: before?.name ?? local.name,
                target: local.sameTarget ? module * width + local.target % width : local.target,
                form: local.form,
                sibling: local.sibling,
                sameTarget: local.sameTarget
            ))
        }
        return placed
    }

    /// Each target's files, by target name: its file names and texts.
    var files: [String: [(name: String, source: String)]] {
        var rendering = SyntaxModuleRendering(self)
        rendering.place()
        var texts: [String: [(name: String, source: String)]] = [:]
        for target in 0..<targetCount {
            texts[Self.targetNames[target]] = fileNames(of: target).enumerated().map { file, name in
                (name: name, source: rendering.text(target: target, file: file))
            }
        }
        return texts
    }

    /// The package's targets as `swift package describe` lists them.
    var describedTargets: [DescribedTarget] {
        (0..<targetCount).map { target in
            let name = Self.targetNames[target]
            return DescribedTarget(
                name: name,
                type: isTest(target) ? "test" : "library",
                moduleType: "SwiftTarget",
                path: (isTest(target) ? "Tests/" : "Sources/") + name,
                sources: fileNames(of: target).sorted()
            )
        }
    }

    /// The held slot at `place` as a file of target `module` may name it:
    /// none when the slot is a test target's and `module` isn't one
    /// (SwiftPM lets no other target depend on a test target).
    func named(_ place: Int, from module: Int, held: [Int: Resolved]) -> Resolved? {
        held[place].flatMap { isTest($0.target) && isTest(module) == false ? nil : $0 }
    }

    /// Whether `type` and its twin in file `twinFile` are declared in
    /// `Ze\u{301}ro.swift` and `Zf.swift`, the two names whose NFC order
    /// (the walk's, so SwiftCodeMetrics' first declaration, M7b design
    /// §1.3) and code point order (the primary type record's, §3.2)
    /// disagree. Assumed bound, naming the defect "a twin's kinds read from
    /// two first declarations" (r2p1-04, on the owner's list): such a twin
    /// takes its type's own kind, since the scan warns that SwiftCodeMetrics
    /// and SwiftStats read the type as two kinds when they differ. The
    /// bound comes off with the owner's ruling.
    func spansNFDPair(_ type: Resolved, twinFile: Int) -> Bool {
        nfdFiles && Set([type.file, twinFile]) == Self.nfdPair
    }

    /// The file and kind `twin` of the held `type` is declared with:
    /// another file of its target when it has two or more, and another
    /// kind (`SyntaxModuleRendering.twinFile`, `twinKind`), except that
    /// across `Ze\u{301}ro.swift` and `Zf.swift` it takes its type's own
    /// kind (`spansNFDPair`'s assumed bound).
    func twinDeclaration(_ twin: Twin, of type: Resolved) -> (file: Int, kind: Kind) {
        let file = SyntaxModuleRendering.twinFile(twin.file, of: type, files: fileCounts[type.target])
        let bound = spansNFDPair(type, twinFile: file)
        return (file, bound ? type.kind : SyntaxModuleRendering.twinKind(twin.kind, of: type))
    }

    /// The target whose file holds `local`'s function, given the held
    /// slots: its host's when that is held and no protocol, else the
    /// host's place's target when the package has it, else the first.
    func placedTarget(of local: Local, held: [Int: Resolved]) -> Int {
        placedTarget(ofHost: local.host, held: held)
    }

    /// The target whose file holds a local's function in a function of
    /// the slot at `host`, as `placedTarget(of:held:)` says.
    func placedTarget(ofHost host: Int, held: [Int: Resolved]) -> Int {
        held[host].flatMap { $0.kind == .protocolType ? nil : $0.target }
            ?? (Self.target(of: host) < targetCount ? Self.target(of: host) : 0)
    }
}
