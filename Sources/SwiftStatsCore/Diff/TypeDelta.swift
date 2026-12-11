//
//  TypeDelta.swift
//  SwiftStatsCore
//
//  One syntax type that changed between two snapshots (M7b, design §8.2;
//  the diff's `types` block): its identity, whether it was added, removed
//  or changed, its changed metrics, and the changes that are facts rather
//  than better or worse: a kind that changed, and LCOM4 becoming or
//  ceasing to be defined, or changing its null reason.
//

/// A syntax type's change.
public struct TypeDelta: Codable, Hashable, Sendable {
    /// What happened to the type.
    public enum Status: String, Codable, Hashable, Sendable {
        /// It is new.
        case added
        /// Its values changed.
        case changed
        /// It is gone.
        case removed
    }

    /// The type's identity (design §3.6), the same on both sides.
    public let identity: SyntaxTypeIdentity
    /// Added, removed or changed.
    public let status: Status
    /// Its changed metrics, sorted by name; empty when added or removed.
    public let metrics: [MetricDelta]
    /// Its changed facts: `kind: <old> → <new>`, then `lcom4: <old> →
    /// <new>` (a number, or the null reason); empty when added or removed.
    public let facts: [String]
}
