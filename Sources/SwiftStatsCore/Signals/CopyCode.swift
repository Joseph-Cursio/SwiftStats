//
//  CopyCode.swift
//  SwiftStatsCore
//
//  The code divergent clones (PRD §8) compares, where history and the diff
//  can't tell: whether a commit edited a copy that a hunk touches, or the
//  copy only moved or a sweep edited it, and whether functions paired by
//  signature are alike. The files are the ones `CopyCodeFiles` names, read
//  at the two snapshots' commits and on each side of the commits between.
//  Code that couldn't be read settles nothing: the copy counts as edited,
//  and the functions as alike.
//

/// The code of the files whose copies are compared.
struct CopyCode: Hashable, Sendable {
    /// No code, which settles nothing.
    static let unread = Self(earlier: [:], now: [:], between: [:])
    /// The least percentage of their shapes two functions share to be
    /// alike. Measured for issue 38 on two packages: of the 13,047 pairs of
    /// functions SwiftCloneDetector called near misses, 36 share less, and
    /// the pairs that made false members share 52% or less.
    static let leastSharedPercent = 60
    /// What `leastSharedPercent` is of.
    private static let percent = 100
    /// How many tokens in a row make one shape.
    private static let shapeLength = 3
    /// Dice's coefficient counts what two sides share once for each.
    private static let sides = 2

    /// The files at the earlier snapshot's commit, by path.
    let earlier: [String: FileCode]
    /// The files at the snapshot's commit, by path.
    let now: [String: FileCode]
    /// What each commit between them did to the files it changed, by hash.
    let between: [String: CommitStep]

    /// How many times `part` is in `code`, each token counting once.
    private static func count(of part: [String], in code: [String]) -> Int {
        guard part.isEmpty == false else {
            return 0
        }
        var found = 0
        var start = 0
        while start + part.count <= code.count {
            if code[start..<(start + part.count)].elementsEqual(part) {
                found += 1
                start += part.count
            } else {
                start += 1
            }
        }
        return found
    }

    /// The texts of the tokens of the function known by one of `names` in
    /// `files`: each name in its own file or the others', since different
    /// commits can rename a function and move it; none when no file holds it.
    private static func function(_ names: [FunctionFamily], in files: [String: FileCode]) -> [String] {
        let found = names.lazy.flatMap { name in
            names.lazy.map { files[$0.file]?.tokens(of: name) ?? [] }
        }
        return (found.first { $0.isEmpty == false } ?? []).map(\.text)
    }

    /// The shapes of `tokens`: each run of `shapeLength` of them, with how
    /// often it occurs; all of them as one run when there are fewer.
    private static func shapes(of tokens: [CodeToken]) -> [[String]: Int] {
        let shapes = tokens.map(\.shape)
        guard shapes.count > shapeLength else {
            return [shapes: 1]
        }
        let runs = (0...(shapes.count - shapeLength)).map { Array(shapes[$0..<($0 + shapeLength)]) }
        return Dictionary(runs.map { ($0, 1) }, uniquingKeysWith: +)
    }

    /// Whether a commit that turned one version of a function into another,
    /// `versions`, edited the tokens `copy` of `function`, the version of the
    /// earlier snapshot. A sweep before the commit can have edited the
    /// copy, so unless the function still holds the copy as it was, it is
    /// followed there. True when less than half of the copy is left, so
    /// what the commit edited may be what the copy became.
    private static func edits(
        _ copy: ClosedRange<Int>,
        of function: [String],
        in versions: (before: [String], after: [String])
    ) -> Bool {
        var held = Array(function[copy])
        if count(of: held, in: versions.before) == 0 {
            let followed = FollowedCopy(copy, of: function, in: versions.before)
            guard followed.kept * Self.sides >= copy.count else {
                return true
            }
            held = followed.tokens
        }
        return count(of: held, in: versions.after) < count(of: held, in: versions.before)
    }

    /// Whether one of `commits`, the non-sweep commits that changed the
    /// function holding `unit` since the earlier snapshot, edited `unit`;
    /// `family` is the function now, and `swept` says that sweeps changed
    /// it too. A family covered whole wasn't when it is what it was, nor a
    /// fragment when the function now holds its tokens in a row as many
    /// times as it did, wherever it is. Else, with no sweep, those commits
    /// made the difference; with one, each is asked whether it did. True
    /// when the code isn't known.
    func isEdited(_ unit: CloneUnit, now family: FunctionFamily, by commits: [HistoryLogEntry], swept: Bool) -> Bool {
        // An uncommitted move leaves the function where it was in the commit.
        let names = [family, unit.family]
        let before = earlier[unit.family.file]?.tokens(of: unit.family) ?? []
        let after = Self.function(names, in: now)
        guard before.isEmpty == false, after.isEmpty == false else {
            return true
        }
        let function = before.map(\.text)
        let places = before.indices.filter { unit.fragment?.contains(before[$0].position) ?? true }
        guard let first = places.first, let last = places.last else {
            return true
        }
        let isWhole = unit.fragment == nil
        let copy = Array(function[first...last])
        guard isWhole ? function != after : Self.count(of: copy, in: after) < Self.count(of: copy, in: function) else {
            return false
        }
        return swept == false || commits.contains { commit in
            let step = between[commit.hash] ?? .empty
            let versions = (before: Self.function(names, in: step.before), after: Self.function(names, in: step.after))
            guard versions.before.isEmpty == false, versions.after.isEmpty == false else {
                return true
            }
            return isWhole
                ? versions.before != versions.after
                : Self.edits(first...last, of: function, in: versions)
        }
    }

    /// Whether two units' families were alike in the earlier snapshot:
    /// they share at least `leastSharedPercent` of their shapes. True when either
    /// one's code isn't known.
    func areAlike(_ lhs: CloneUnit, _ rhs: CloneUnit) -> Bool {
        let left = earlier[lhs.family.file]?.tokens(of: lhs.family) ?? []
        let right = earlier[rhs.family.file]?.tokens(of: rhs.family) ?? []
        guard left.isEmpty == false, right.isEmpty == false else {
            return true
        }
        let (leftShapes, rightShapes) = (Self.shapes(of: left), Self.shapes(of: right))
        let shared = leftShapes.reduce(0) { $0 + min($1.value, rightShapes[$1.key] ?? 0) }
        let all = leftShapes.values.reduce(0, +) + rightShapes.values.reduce(0, +)
        return Self.percent * Self.sides * shared >= Self.leastSharedPercent * all
    }
}
