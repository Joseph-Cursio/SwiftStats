//
//  FollowedCopy.swift
//  SwiftStatsCore
//
//  Follows a copy into a later version of the function that held it, for
//  divergent clones (PRD §8), by lining up the two versions whole: the code
//  around the copy says where it is, so a statement put in it, one taken
//  from its end, or another block like it in the function doesn't mislead.
//  Of ways to line them up that cost the same, the one that puts and takes
//  tokens outside the copy is right more often: a new statement before a
//  copy that starts with `let` can start with `let` too.
//

/// Where a copy is in a later version of its function.
struct FollowedCopy {
    /// A way to line up the first tokens of the two versions.
    private struct Way {
        /// A way there is none of.
        static let impossible = Self(cost: .max, kept: 0, first: nil, last: nil)

        /// What its differences cost.
        var cost: Int
        /// How many of the copy's tokens are as they were.
        var kept: Int
        /// The first token lined up with one of the copy's.
        var first: Int?
        /// The last token lined up with one of the copy's.
        var last: Int?

        /// The best of `ways`: the one that costs least, then keeps the
        /// most of the copy, then the first.
        static func best(_ ways: Self...) -> Self {
            ways.dropFirst().reduce(ways[0]) { best, way in
                (way.cost, -way.kept) < (best.cost, -best.kept) ? way : best
            }
        }

        /// This way with a difference that costs `more`.
        func adding(_ more: Int) -> Self {
            var way = self
            way.cost = cost == .max ? .max : cost + more
            return way
        }

        /// This way with a token of the copy lined up with the later
        /// version's token at `index`, `same` when it is as it was.
        func holding(_ index: Int, same: Bool) -> Self {
            var way = self
            way.kept += same ? 1 : 0
            way.first = first ?? index
            way.last = index
            return way
        }
    }

    /// The best ways that end in the same place, by what they end with.
    private struct Ways {
        /// With two tokens lined up.
        var paired = Way.impossible
        /// With a token of the earlier version that is gone.
        var gone = Way.impossible
        /// With a token of the later version that is new.
        var new = Way.impossible

        /// The best of them.
        var best: Way {
            Way.best(paired, gone, new)
        }
    }

    /// What a token that became another costs: less than one that is gone
    /// and one that is new.
    private static let replacedCost = 3
    /// What each token that is gone or new costs.
    private static let tokenCost = 2
    /// What the first of several such tokens in a row costs besides, so
    /// that they stay together.
    private static let openingCost = 1
    /// The same, inside the copy.
    private static let openingInCopyCost = 2

    /// The copy's tokens in the later version; none when nothing is left.
    let tokens: [String]
    /// How many of the copy's tokens are as they were.
    let kept: Int

    /// Follows the tokens `copy` of `function` into `later`.
    init(_ copy: ClosedRange<Int>, of function: [String], in later: [String]) {
        var row = [Ways](repeating: Ways(), count: later.count + 1)
        row[0].paired = Way(cost: 0, kept: 0, first: nil, last: nil)
        Self.addNew(to: &row, opening: Self.openingCost)
        for (index, token) in function.enumerated() {
            let inCopy = copy.contains(index)
            var next = [Ways](repeating: Ways(), count: later.count + 1)
            let goneOpening = inCopy ? Self.openingInCopyCost : Self.openingCost
            for place in row.indices {
                next[place].gone = Way.best(
                    row[place].gone.adding(Self.tokenCost),
                    row[place].best.adding(goneOpening + Self.tokenCost)
                )
            }
            for (place, other) in later.enumerated() {
                let same = token == other
                let paired = row[place].best.adding(same ? 0 : Self.replacedCost)
                next[place + 1].paired = inCopy && paired.cost < .max ? paired.holding(place, same: same) : paired
            }
            let inside = inCopy && index < copy.upperBound
            Self.addNew(to: &next, opening: inside ? Self.openingInCopyCost : Self.openingCost)
            row = next
        }
        let way = row[later.count].best
        kept = way.kept
        if let first = way.first, let last = way.last {
            tokens = Array(later[first...last])
        } else {
            tokens = []
        }
    }

    /// Adds to `row` the ways that end with a new token, the first of
    /// several in a row costing `opening` besides.
    private static func addNew(to row: inout [Ways], opening: Int) {
        for place in row.indices.dropFirst() {
            row[place].new = Way.best(
                row[place - 1].new.adding(tokenCost),
                row[place - 1].best.adding(opening + tokenCost)
            )
        }
    }
}
