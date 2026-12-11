//
//  SyntaxModuleDraft+Text.swift
//  SwiftStatsCoreTests
//
//  The drafted package as source text (M7b, design §9.4): which slots it
//  holds (a target past `targetCount` holds none), each held slot's name,
//  dotted path, parent, family root and file, the references between held
//  slots, and each file's text: the targets it names imported by their
//  C99 names, its extra import, its top-level declarations with their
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
            let name = Self.prefixes[target] + "\(offset)"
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

    /// The references whose two ends are held and differ, each with its
    /// place among the decisions.
    var keptReferences: [(index: Int, reference: Reference)] {
        let held = resolved
        return references.enumerated().compactMap { index, reference in
            held[reference.source] != nil && held[reference.target] != nil && reference.source != reference.target
                ? (index, reference) : nil
        }
    }

    /// Each target's files, by target name: its file names and texts.
    var files: [String: [(name: String, source: String)]] {
        var rendering = SyntaxModuleRendering(self)
        rendering.place()
        var texts: [String: [(name: String, source: String)]] = [:]
        for target in 0..<targetCount {
            texts[Self.targetNames[target]] = (0..<fileCounts[target]).map { file in
                (name: Self.fileNames[file], source: rendering.text(target: target, file: file))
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
                type: "library",
                moduleType: "SwiftTarget",
                path: "Sources/\(name)",
                sources: Array(Self.fileNames.prefix(fileCounts[target])).sorted()
            )
        }
    }
}
