//
//  CrossCheckWorldGen+Locals.swift
//  SwiftStatsCoreTests
//
//  The parts of a world without a cause that make a type hard to find by
//  its name or its line: types of another target's extension, two records on
//  one line, a private type in another type's file, an extension under an
//  `#if`, and functions' local types. None of them has an edge that one side
//  alone would have, so none gives an item.
//

@testable import SwiftStatsCore

extension CrossCheckWorldGen {
    /// The columns of each of two records on one line.
    private static let halfLine = 40
    /// The names of the types that a target which imports the base nests in its
    /// extension of `Outer`.
    private static let groupedNames = ["Seal", "Stamp"]
    /// The names of the types on one line.
    static let lineNames = ["Cog", "Cam"]
    /// The private type's name.
    static let hiddenName = "Slip"

    /// Adds what `draft` says stands close together.
    static func addCrowd(to world: inout CrossCheckWorld, _ draft: CrossCheckWorldDraft) {
        let layers = layers(draft)
        addGrouped(to: &world, draft)
        addLine(to: &world, in: layers[0], draft.crowd.line)
        let idle = idleLabels(draft)
        if draft.crowd.hasHidden {
            world.declare("\(layers[0])/\(hiddenName)@\(CrossCheckWorld.file(of: idle[0]))")
        }
        if draft.crowd.hasGuarded {
            world.addConditionalExtension(of: idle[1])
        }
        addLocals(to: &world, draft)
    }

    /// Adds the extension of `Outer` with its nested types, the first of which
    /// names a type of its own target.
    private static func addGrouped(to world: inout CrossCheckWorld, _ draft: CrossCheckWorldDraft) {
        let count = draft.crowd.grouped
        guard count > 0 else {
            return
        }
        let named = importerBusyLabel(draft)
        let module = CrossCheckWorld.module(of: named)
        _ = world.addGroup(of: "Outer", in: module)
        let labels = groupedNames.prefix(count).map { "\(module)/Outer.\($0)" }
        for label in labels {
            world.declareInGroup(label, of: "Outer")
        }
        world.agree(labels[0], named)
    }

    /// Adds the records on one line of a file of the target `module`.
    private static func addLine(
        to world: inout CrossCheckWorld,
        in module: String,
        _ line: CrossCheckWorldDraft.Line
    ) {
        guard line != .absent else {
            return
        }
        let first = "\(module)/\(lineNames[0])"
        let file = CrossCheckWorld.file(of: first)
        let start = world.nextBlock(in: file).start.line
        let spans = [1, 1 + halfLine].map { CrossCheckWorld.columns($0, count: halfLine, on: start) }
        world.declare(first, file: file, range: spans[0])
        if line == .two {
            world.declare("\(module)/\(lineNames[1])", file: file, range: spans[1])
        } else {
            world.addExtension(of: lineNames[0], in: module, file: file, range: spans[1])
        }
    }

    /// How the functions of `draft`'s two `Step`s are named, those there are.
    static func stepNamings(_ draft: CrossCheckWorldDraft) -> [FunctionNaming] {
        Array(draft.crowd.namings.prefix(draft.crowd.locals))
    }

    /// Adds a local type of a method of the first path's first type, and
    /// one of its name in a free function. Both sides hold them, with no edge.
    /// They share a key when both sides can name neither function (§3.5).
    private static func addLocals(to world: inout CrossCheckWorld, _ draft: CrossCheckWorldDraft) {
        let base = layers(draft)[0]
        let owner = pathLabels(draft)[0]
        let namings = stepNamings(draft)
        let plain = world.fresh("Step", in: base)
        if namings.count > 1, namings.contains(where: \.isNamed) == false {
            world.share(plain)
        }
        if let naming = namings.first, let record = world.record(of: owner) {
            let key = world.addFunction(named: "make", of: owner, in: base, naming: naming)
            world.addLocal(plain, localTo: key, file: record.file, range: world.roomInside(record))
        }
        if namings.count > 1, let naming = namings.last {
            let key = world.addFunction(named: "start", of: nil, in: base, naming: naming)
            let file = "Sources/\(base)/Start.swift"
            world.addLocal(plain, localTo: key, file: file, range: world.nextBlock(in: file))
        }
    }
}
