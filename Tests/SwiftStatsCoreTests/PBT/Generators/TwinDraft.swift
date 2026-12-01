//
//  TwinDraft.swift
//  SwiftStatsCoreTests
//
//  A record `RecordGen.placements` adds beside a generated one, as
//  decisions: which record it is the twin of, its shape (the same range
//  under a key before or after the record's, listed after or before it so
//  the array's order and the keys' disagree; the same start, ending one
//  column after the start under a key after the record's, or one past the
//  record's end under a key before it, so the ends' order and the keys'
//  disagree, or, when the draft says the keys agree, the other way round;
//  or the same end, starting one column after the record's start under a
//  key after the record's, so the starts' order and the keys' disagree),
//  and whether it is a test. Equal ranges make the placement's key
//  tie-break decide, a shared start its end tie-break, and a shared end
//  its start tie-break. A shared start whose keys agree with its ends
//  lists a longer holder after a shorter one in key order, so an end
//  tie-break that moves to any other end, not only an earlier one, names
//  the longer (CloneMapper 154:38, hardening PR).
//

/// A record added beside a generated one, as decisions.
struct TwinDraft: Sendable, Hashable {
    /// How a twin lies against its record.
    enum Shape: Sendable, Hashable, CaseIterable {
        /// The record's end, starting one column after the record's start,
        /// a key after the record's, listed after it.
        case endTwin
        /// The record's range, a key after the record's, listed before it.
        case equalAfter
        /// The record's range, a key before the record's, listed after it.
        case equalBefore
        /// The record's start, ending one column past the record's end, a
        /// key before the record's (after it when the keys agree).
        case longer
        /// The record's start, ending one column after it, a key after the
        /// record's (before it when the keys agree).
        case shorter
    }

    /// The index of the record it is the twin of, among the generated
    /// records, taken modulo their count.
    let record: Int
    /// How it lies against its record.
    let shape: Shape
    /// Whether it is a test, whatever its record's role.
    let isTest: Bool
    /// Whether a `longer` or `shorter` twin's key sorts on the side its end
    /// does, after the record's when longer and before it when shorter, so
    /// the keys' order and the ends' agree; other shapes ignore it.
    let keysAgree: Bool

    /// Whether the twin's key sorts before its record's: it does for
    /// `equalBefore`, and for `longer` or `shorter` as `keysAgree` says.
    var sortsBefore: Bool {
        switch shape {
        case .endTwin, .equalAfter:
            false

        case .equalBefore:
            true

        case .longer:
            keysAgree == false

        case .shorter:
            keysAgree
        }
    }

    /// Whether the twin is listed before its record: only `equalAfter`'s is.
    var isListedBefore: Bool {
        shape == .equalAfter
    }
}
