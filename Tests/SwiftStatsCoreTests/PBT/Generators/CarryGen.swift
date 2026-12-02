//
//  CarryGen.swift
//  SwiftStatsCoreTests
//
//  What the carry models draw and walk (design §5.1, D14): each carry has
//  a catalogue of perturbations of a held snapshot and of a rescan, in an
//  extension of this namespace (`CarryGen+<Carry>.swift`). The
//  properties sample sets of three to six of a catalogue's perturbations
//  from `draws`, and the walks visit, deterministically, the unperturbed
//  base, every single perturbation and every ordered pair (`walk`).
//

import PropertyBased

/// The draws and walks every carry's catalogue reads.
enum CarryGen {
    /// How many perturbations a sampled set holds: design §5.1's three to
    /// six. Forced: fewer would leave the pair walk nothing to add, and six
    /// already names every check of a carry several times over.
    static let setSizes = 3...6
    /// The largest raw decision. Forced: a catalogue reads a decision
    /// modulo a few dozen at most, and 65,536 values keep that within
    /// about one part in a thousand of uniform.
    static let largestDecision = 65_535
    /// A base and three to six picks, as raw decisions; each carry's
    /// catalogue reads them (`CarryDraw`).
    static let draws = zip(
        Gen<Int>.value(in: 0...largestDecision),
        Gen<Int>.value(in: 0...largestDecision).array(of: setSizes)
    )
    .map { base, picks in CarryDraw(base: base, picks: picks) }

    /// The index lists the walk visits for a catalogue of `count`
    /// perturbations from `first`: with no first, the unperturbed base
    /// alone; otherwise `first` alone, then `first` followed by each other
    /// perturbation, in catalogue order. Over `nil` and every index, each
    /// single and each ordered pair is visited once.
    static func walk(count: Int, first: Int?) -> [[Int]] {
        guard let first else {
            return [[]]
        }
        return [[first]] + (0..<count).filter { $0 != first }.map { [first, $0] }
    }
}
