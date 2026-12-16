//
//  SyntaxModuleDraft+Text.swift
//  SwiftStatsCoreTests
//
//  The drafted package as source text (M7b, design §9.4): which slots it
//  holds (a target past `targetCount` holds none), each held slot's name
//  (`Bool` for a `Shadow`'s, else its target's prefix and offset, unless a
//  `SyntaxModuleNames` table renames it), dotted path, parent, family root
//  and file, the references between held slots (none from another target
//  into a test target's), the local types as placed (a sibling takes the
//  host, name and named slot of the local before it, and most name a slot
//  of their placed target), and each file's name, as `fileNames(of:)` gives
//  it, and text: the targets it names imported by their C99 names (the
//  table's, as the description gives them), its extra import, its top-level
//  declarations with their nested ones inside them, the nested ones
//  declared in an extension of their parent, then the extensions,
//  typealiases and free functions the references, local types and groups
//  place at file scope. Members and extensions are numbered by their
//  decision's place, so a reference keeps its name when another is added.
//  Under the standard table every name is unique in its target. Nothing
//  here checks a renaming table: it must keep every path unique, and every
//  name but two nested ones under different parents, and clear of the
//  names the text also spells (`Int`, `Array`, `String`, `Double`, `Bool`,
//  the targets'), which design-v2 §4.2's rename vetting does
//  (`SyntaxModuleEditGen.refusal(of:modules:taken:)`).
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

    /// Every held slot, by place, named as today (`SyntaxModuleNames.standard`).
    var resolved: [Int: Resolved] {
        resolved(names: .standard)
    }

    /// Each target's files, by target name, named as today: its file names
    /// and texts.
    var files: [String: [(name: String, source: String)]] {
        files(names: .standard)
    }

    /// The package's targets as `swift package describe` lists them, named
    /// as today.
    var describedTargets: [DescribedTarget] {
        describedTargets(names: .standard)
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
    /// host, name, named slot and `sameTarget` of the placed local before
    /// it, keeping its own form, so the two are two in-edge sources of one
    /// type that share a three-part key (design §3.5); any other local
    /// whose target is in its own target names the slot of its drawn
    /// offset in its placed target.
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
                target: before?.target ?? (local.sameTarget ? module * width + local.target % width : local.target),
                form: local.form,
                sibling: local.sibling,
                sameTarget: before?.sameTarget ?? local.sameTarget
            ))
        }
        return placed
    }

    /// Every held slot, by place, its name and path spelled from `names`.
    func resolved(names: SyntaxModuleNames) -> [Int: Resolved] {
        var held: [Int: Resolved] = [:]
        for place in slots.indices where Self.target(of: place) < targetCount && slots[place].present {
            let slot = slots[place]
            let target = Self.target(of: place)
            let candidate = target * Self.slotsPerTarget + slot.parent % Self.slotsPerTarget
            let parent = held[candidate].flatMap { $0.kind == .protocolType || candidate >= place ? nil : $0 }
            let name = names.slot(place, shadowed: place == shadowedPlace)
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

    /// Each target's files, by its name in `names`: its file names and
    /// texts, rendered through `names`.
    func files(names: SyntaxModuleNames) -> [String: [(name: String, source: String)]] {
        var rendering = SyntaxModuleRendering(self, names: names)
        rendering.place()
        var texts: [String: [(name: String, source: String)]] = [:]
        for target in 0..<targetCount {
            texts[names.targets[target]] = fileNames(of: target).enumerated().map { file, name in
                (name: name, source: rendering.text(target: target, file: file))
            }
        }
        if let fresh {
            let file = (name: Self.freshFileName, source: Self.freshText(fresh))
            texts[fresh.newTarget ? Self.freshTargetName : names.targets[fresh.module], default: []].append(file)
        }
        if let added = addedImport, added.ownFile {
            let file = (name: Self.freshFileName, source: "import \(names.c99Names[added.named])\n")
            texts[names.targets[added.module], default: []].append(file)
        }
        return texts
    }

    /// The package's targets as `swift package describe` lists them, each
    /// with its name and C99 name from `names`, and a fresh target, or a
    /// target's fresh file, when an addition gives one (fresh types, or an
    /// import in a file of its own).
    func describedTargets(names: SyntaxModuleNames) -> [DescribedTarget] {
        let ownImport = addedImport.flatMap { $0.ownFile ? $0.module : nil }
        let freshFile = fresh.flatMap { $0.newTarget ? nil : $0.module } ?? ownImport
        let described = (0..<targetCount).map { target in
            let name = names.targets[target]
            let added = freshFile == target ? [Self.freshFileName] : []
            return DescribedTarget(
                name: name,
                type: isTest(target) ? "test" : "library",
                moduleType: "SwiftTarget",
                path: (isTest(target) ? "Tests/" : "Sources/") + name,
                sources: (fileNames(of: target) + added).sorted(),
                c99name: names.c99Names[target]
            )
        }
        let freshTarget = fresh.map { $0.newTarget ? [Self.freshDescribed] : [] } ?? []
        return described + freshTarget
    }

    /// The package's files, readable, each under its target's folder, as
    /// rendered through `names`.
    func listing(names: SyntaxModuleNames) -> String {
        let rendered = files(names: names)
        return rendered.keys
            .sorted()
            .flatMap { target in
                let folder = isTest(names.targets.firstIndex(of: target) ?? 0) ? "Tests" : "Sources"
                return (rendered[target] ?? []).map { "// \(folder)/\(target)/\($0.name)\n\($0.source)" }
            }
            .joined(separator: "\n")
    }

    /// The held slot at `place` as a file of target `module` may name it:
    /// none when the slot is a test target's and `module` isn't one
    /// (SwiftPM lets no other target depend on a test target).
    func named(_ place: Int, from module: Int, held: [Int: Resolved]) -> Resolved? {
        held[place].flatMap { isTest($0.target) && isTest(module) == false ? nil : $0 }
    }

    /// The file and kind `twin` of the held `type` is declared with:
    /// another file of its target when it has two or more, and another
    /// kind (`SyntaxModuleRendering.twinFile`, `twinKind`).
    func twinDeclaration(_ twin: Twin, of type: Resolved) -> (file: Int, kind: Kind) {
        let file = SyntaxModuleRendering.twinFile(twin.file, of: type, files: fileCounts[type.target])
        return (file, SyntaxModuleRendering.twinKind(twin.kind, of: type))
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
