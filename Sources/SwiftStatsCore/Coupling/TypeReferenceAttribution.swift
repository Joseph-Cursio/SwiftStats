//
//  TypeReferenceAttribution.swift
//  SwiftStatsCore
//
//  Credits SwiftCodeMetrics' type references to the stored edges (M7b,
//  design §2.4). Every reference to a module type that SwiftCodeMetrics
//  resolved counts, from two sources, which carry no file:
//  - a function's references are in its record's file, known by the
//    walk's per-file counting, and are credited from the innermost type
//    record holding their offset: a nominal record's type, or the type
//    holding an extension record's fact; one in no type record, or in one
//    that maps to no stored type, credits nothing;
//  - a type's declaration references are credited from the type itself,
//    and have a position only when exactly one of its candidate ranges
//    (its joined records' and its extension facts', each in its own file)
//    holds the offset.
//  A reference counts for the edge from its source to its target when
//  that edge is stored. It spells through a typealias when the last dotted
//  component of its spelling is neither the target's last path component
//  nor `Self`; where a name in backticks may hold a dot, that component is
//  read from the source (`TreeOffsets.lastName`). The edge's first
//  position is its first positioned reference by file in code point order,
//  then offset. A reference inside an `#if` counts as a conditional one
//  too, by the files that spell it at its offset (issue 147).
//

import SwiftCodeMetrics

/// Credits type references to syntax edges.
enum TypeReferenceAttribution {
    /// What is credited to one edge.
    struct Credit: Hashable, Sendable {
        /// The references.
        var references = 0
        /// Those that spell the target through a typealias.
        var aliases = 0
        /// Those inside an `#if`.
        var conditional = 0
        /// The first positioned reference's file and tree offset; nil when
        /// none has a position.
        var first: Place?

        /// The credit with `reference` added, spelling through an alias
        /// when `isAlias`, at `place` when it has one, inside an `#if` when
        /// `isConditional`.
        mutating func add(isAlias: Bool, isConditional: Bool, at place: Place?) {
            references += 1
            aliases += isAlias ? 1 : 0
            conditional += isConditional ? 1 : 0
            if let place, first.map({ place.precedes($0) }) ?? true {
                first = place
            }
        }
    }

    /// Where a reference is: a file and a tree offset.
    struct Place: Hashable, Sendable {
        /// The file.
        let file: String
        /// The tree offset.
        let offset: Int

        /// Whether this place comes before `other`: by file in code point
        /// order, then offset.
        func precedes(_ other: Self) -> Bool {
            if file.unicodeScalars.elementsEqual(other.file.unicodeScalars) == false {
                return CodePointOrder.precedes(file, other.file)
            }
            return offset < other.offset
        }
    }

    /// Whether a reference spelled `spelling` to a type whose last path
    /// component is `name` spells it through a typealias, by its text. Both
    /// are written without backticks, so a raw identifier's `name` may hold
    /// dots.
    static func spellsThroughAlias(_ spelling: String, name: String) -> Bool {
        [name, "Self"].allSatisfy { spelling != $0 && spelling.hasSuffix("." + $0) == false }
    }

    /// Whether `reference`, to a type whose last path component is `name`,
    /// spells it through a typealias: by its last name as `files`, those
    /// that may hold it, have it at its offset, or by its text when none
    /// has one or two differ.
    private static func isAlias(
        _ reference: TypeReference,
        name: String,
        in files: [String],
        offsets: TreeOffsets
    ) -> Bool {
        let spelling = reference.spelling
        guard spelling.contains(".") else {
            return spellsThroughAlias(spelling, name: name)
        }
        let escaped = files.filter(offsets.escapedFiles.contains)
        let written = Set(escaped.compactMap { offsets.lastName(of: spelling, at: reference.utf8Offset, in: $0) })
        guard written.count == 1, let last = written.first else {
            return spellsThroughAlias(spelling, name: name)
        }
        return last != name && last != "Self"
    }

    /// The credits of the stored `edges`, from the references of
    /// `context`'s walk, placed through its join, endpoints named by
    /// `identities`.
    static func credits(
        _ context: SyntaxCouplingBuilder.Context,
        identities: SyntaxTypeIdentities,
        edges: Set<SyntaxCouplingBuilder.Pair>
    ) -> [SyntaxCouplingBuilder.Pair: Credit] {
        let (syntax, joined, placed) = (context.syntax, context.joined, context.placed)
        var credits: [SyntaxCouplingBuilder.Pair: Credit] = [:]
        let credit = { (module: Int, source: SyntaxTypeIdentity, reference: TypeReference, files: [String]) in
            guard reference.bucket == .module, let target = reference.target,
                  let destination = identities.byKey[module][target] else {
                return
            }
            let pair = SyntaxCouplingBuilder.Pair(source: source, target: destination)
            guard edges.contains(pair) else {
                return
            }
            let place = files.count == 1 ? Place(file: files[0], offset: reference.utf8Offset) : nil
            let isAlias = isAlias(reference, name: target.path.last ?? "", in: files, offsets: context.offsets)
            let isConditional = context.offsets
                .isConditional(reference.spelling, at: reference.utf8Offset, in: files)
            credits[pair, default: Credit()].add(isAlias: isAlias, isConditional: isConditional, at: place)
        }
        for (index, module) in syntax.modules.enumerated() {
            for file in module.files {
                for record in file.records {
                    for reference in module.analysis.functions[record].typeReferences {
                        let holding = placed.holding(reference.utf8Offset, in: file.path)
                        guard let innermost = SyntaxTypeJoin.innermost(holding, ranges: placed.ranges),
                              let source = identities.byRecord[innermost] else {
                            continue
                        }
                        credit(index, source, reference, [file.path])
                    }
                }
            }
        }
        for stored in identities.stored {
            let entry = joined.entries[stored.entry]
            let candidates = entry.records.compactMap { record in
                placed.ranges[record].map { (file: placed.types[record].file, range: $0) }
            } + entry.facts.map { (file: joined.facts[$0].file, range: joined.facts[$0].range) }
            let result = syntax.modules[entry.module].analysis.types[entry.result]
            for reference in result.declarationTypeReferences {
                let holding = candidates.filter { $0.range.contains(reference.utf8Offset) }
                credit(entry.module, stored.identity, reference, holding.map(\.file))
            }
        }
        return credits
    }
}
