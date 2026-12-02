//
//  MergeCase.swift
//  SwiftStatsCoreTests
//
//  One drawn M1 case (test design §5.2): the commands acting on each path
//  (`MergeSlot`), at most one in the new tree and one in the base each, so
//  every command's precondition holds whatever else is drawn; the paths
//  SwiftMutator's selection holds; whether the run wrote a results file,
//  complete or not, and what it records of each path of the new tree (at
//  most one command each, its precondition read after the path's tree
//  command); which path of the new tree the
//  locality check edits again; and the keys that order the base's rows
//  and the selection for the stated-order check (each list sorted by its
//  keys, ties by position, so keys all zero leave it as it is).
//

import Testing

/// One drawn M1 case.
struct MergeCase: Sendable, CustomTestStringConvertible {
    /// What a run that wrote a results file records.
    struct Results: Hashable, Sendable {
        /// Whether its results are complete: its session finished and every
        /// mutant its header discovered has a line.
        let complete: Bool
        /// What it records of each path; a path absent has no result and
        /// isn't chosen.
        let commands: [MergeSlot: MergeSlot.ResultCommand]
    }

    /// The case with no command.
    static let unchanged = commands(tree: [:], held: [:], selected: [])

    /// What happens to each path in the new tree; a path absent is as the
    /// base left it (or absent, for a path the base lacks).
    let tree: [MergeSlot: MergeSlot.TreeCommand]
    /// What the base holds of each path; a path absent is as the recorded
    /// run left it.
    let held: [MergeSlot: MergeSlot.HeldCommand]
    /// The paths SwiftMutator's selection holds.
    let selected: Set<MergeSlot>
    /// What the run's results file records; nil when it wrote none.
    let results: Results?
    /// The raw pick of the path of the new tree the locality check edits,
    /// modulo how many paths the new tree holds.
    let local: Int
    /// The keys ordering the base's rows.
    let rowKeys: [Int]
    /// The keys ordering the selection, one per path in `MergeSlot` order.
    let selectionKeys: [Int]

    /// The case's commands in path order, the results file, then the
    /// locality pick and whether anything is reordered.
    var testDescription: String {
        let commands = MergeSlot.allCases.flatMap { slot in
            [
                tree[slot].map { "\($0.rawValue) \(slot.rawValue)" },
                held[slot].map { "\($0.rawValue) \(slot.rawValue)" },
                selected.contains(slot) ? "select \(slot.rawValue)" : nil,
                results?.commands[slot].map { "\($0.rawValue) \(slot.rawValue)" }
            ]
            .compactMap(\.self)
        }
        let reordered = rowKeys.contains { $0 != 0 } || selectionKeys.contains { $0 != 0 }
        let text = commands.isEmpty ? "no command" : commands.joined(separator: ", ")
        let file = results.map { "\($0.complete ? "complete" : "incomplete") results file" } ?? "no results file"
        return "\(text); \(file); local pick \(local)\(reordered ? "; rows or selection reordered" : "")"
    }

    /// A case of `tree`, `held`, `selected` and `results` (nil: no results
    /// file), editing the new tree's path picked by `local` for locality,
    /// with `rowKeys` and `selectionKeys` ordering the base's rows and the
    /// selection (no key: as they are).
    init(
        tree: [MergeSlot: MergeSlot.TreeCommand],
        held: [MergeSlot: MergeSlot.HeldCommand],
        selected: Set<MergeSlot>,
        results: Results?,
        local: Int,
        rowKeys: [Int],
        selectionKeys: [Int]
    ) {
        self.tree = tree
        self.held = held
        self.selected = selected
        self.results = results
        self.local = local
        self.rowKeys = rowKeys
        self.selectionKeys = selectionKeys
    }

    /// The case of `tree`, `held` and `selected`, its run writing no
    /// results file, editing the new tree's first path for locality and
    /// reordering nothing.
    static func commands(
        tree: [MergeSlot: MergeSlot.TreeCommand],
        held: [MergeSlot: MergeSlot.HeldCommand],
        selected: Set<MergeSlot>
    ) -> Self {
        commands(tree: tree, held: held, selected: selected, results: nil)
    }

    /// The case of `tree`, `held`, `selected` and `results` (nil: no
    /// results file), editing the new tree's first path for locality and
    /// reordering nothing.
    static func commands(
        tree: [MergeSlot: MergeSlot.TreeCommand],
        held: [MergeSlot: MergeSlot.HeldCommand],
        selected: Set<MergeSlot>,
        results: Results?
    ) -> Self {
        Self(tree: tree, held: held, selected: selected, results: results, local: 0, rowKeys: [], selectionKeys: [])
    }

    /// `items` sorted by `keys`, the item at position k taking key k (0
    /// past the keys), ties by position.
    static func ordered<Item>(_ items: [Item], by keys: [Int]) -> [Item] {
        items.enumerated()
            .sorted { lhs, rhs in
                let left = lhs.offset < keys.count ? keys[lhs.offset] : 0
                let right = rhs.offset < keys.count ? keys[rhs.offset] : 0
                return (left, lhs.offset) < (right, rhs.offset)
            }
            .map(\.element)
    }
}
