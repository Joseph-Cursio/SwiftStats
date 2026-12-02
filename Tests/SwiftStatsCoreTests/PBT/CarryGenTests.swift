import PropertyBased
import Testing

/// What the carry models draw, walk and check (design §5.1, D14): raw
/// draws read as distinct indices of any catalogue, the walk of the base,
/// every single and every ordered pair, and the refusal laws over effects.
/// The counts hold under this engine's generator code and this standard
/// library; a change to either, or to `CarryGen`'s ranges, redraws them.
@Suite("Carry perturbation draws")
struct CarryGenTests {
    /// The draws the meta-test takes: design D14's thousand.
    static let draws = 1_000
    /// A catalogue size near the coverage carry's.
    static let catalogueSize = 22
    /// An effect of the first check, naming no key.
    static let state = CarryEffect(rank: 0, key: nil, words: "no git commit")
    /// An effect of the second check, on key `b`.
    static let heldB = CarryEffect(rank: 1, key: "b", words: "names no record now")
    /// An effect of the second check, on key `c`.
    static let heldC = CarryEffect(rank: 1, key: "c", words: "spans other lines now")
    /// An effect of the third check, on key `a`.
    static let addedA = CarryEffect(rank: 2, key: "a", words: "has no coverage")
    /// An effect of the second check, on key `b`'s second field.
    static let movedB = CarryEffect(rank: 1, key: "b", words: "spans other lines or columns now", field: 1)
    /// An effect of the second check, on key `b`'s first field.
    static let refiledB = CarryEffect(rank: 1, key: "b", words: "is in another file now", field: 0)

    @Test("picks read as a Lehmer code name distinct indices in drawn order, stopping when the catalogue runs out")
    func lehmerCode() {
        let draw = CarryDraw(base: 7, picks: [7, 0, 9, 4])

        #expect(draw.indices(among: 5) == [2, 0, 1, 3])
        #expect(draw.indices(among: 3) == [1, 0, 2])
        #expect(draw.base(among: 2) == 1)
        #expect(CarryDraw(base: 0, picks: [0, 0, 0]).indices(among: 5) == [0, 1, 2])
    }

    @Test("""
        a thousand draws name three to six distinct indices of a catalogue, each size and base an exact number of \
        times, and every index
        """)
    func drawCounts() throws {
        var random = Xoshiro(seed: (1, 2, 3, 4))
        var sizes: [Int: Int] = [:]
        var indices: [Int: Int] = [:]
        var bases: [Int: Int] = [:]
        for _ in 0..<Self.draws {
            let draw = try CarryGen.draws.run(using: &random, limit: 1)
            let picked = draw.indices(among: Self.catalogueSize)
            #expect(Set(picked).count == picked.count)
            #expect(CarryGen.setSizes.contains(picked.count))
            sizes[picked.count, default: 0] += 1
            bases[draw.base(among: 2), default: 0] += 1
            for index in picked {
                indices[index, default: 0] += 1
            }
        }

        #expect(sizes == [3: 249, 4: 247, 5: 248, 6: 256])
        #expect(bases == [0: 524, 1: 476])
        #expect(indices.keys.sorted() == Array(0..<Self.catalogueSize))
        #expect(indices.values.min() ?? 0 > 0)
    }

    @Test("over no first index and every index, the walk visits the base, each single and each ordered pair once")
    func walkVisitsPairs() {
        let count = 4
        let lists = [CarryGen.walk(count: count, first: nil)]
            + (0..<count).map { CarryGen.walk(count: count, first: $0) }
        let visited = lists.flatMap(\.self)

        #expect(CarryGen.walk(count: count, first: 2) == [[2], [2, 0], [2, 1], [2, 3]])
        #expect(visited.count == 1 + count + count * (count - 1))
        #expect(Set(visited).count == visited.count)
        #expect(visited.allSatisfy { Set($0).count == $0.count })
    }

    @Test("""
        the first effect is the least rank, then the least key, then the least field, and a reason names it by its \
        words and its key
        """)
    func firstEffect() {
        #expect(CarryEffect.earliest(among: [Self.addedA, Self.heldC, Self.heldB]) == Self.heldB)
        #expect(CarryEffect.earliest(among: [Self.heldB, Self.state]) == Self.state)
        #expect(CarryEffect.earliest(among: [Self.movedB, Self.heldC, Self.refiledB]) == Self.refiledB)
        #expect(CarryEffect.earliest(among: [Self.heldC, Self.movedB]) == Self.movedB)
        #expect(CarryEffect.earliest(among: []) == nil)
        #expect(Self.heldB.isNamed(by: "`b` names no record now"))
        #expect(Self.heldB.isNamed(by: "`bb` names no record now") == false)
        #expect(Self.heldB.isNamed(by: "`b` spans other lines now") == false)
        #expect(Self.state.isNamed(by: "no git commit to compare against"))
    }

    @Test("""
        the laws accept no refusal without effects and a refusal naming the first effect, and name each breach: a \
        refusal without effects, none with them, and one naming another key or field
        """)
    func lawBreaches() {
        let effects = [Self.addedA, Self.heldB]

        #expect(CarryLaws.breaches(reason: nil, effects: []).isEmpty)
        #expect(CarryLaws.breaches(reason: "`b` names no record now", effects: effects).isEmpty)
        #expect(CarryLaws.breaches(reason: "`a` has no coverage", effects: []) == [
            "refused though nothing it compares changed: `a` has no coverage"
        ])
        #expect(CarryLaws.breaches(reason: nil, effects: effects) == [
            "carried though check 1 (`b` names no record now) should refuse it"
        ])
        #expect(CarryLaws.breaches(reason: "`a` has no coverage", effects: effects) == [
            "refused naming \"`a` has no coverage\", not the first check that fails, check 1 (`b` names no record now)"
        ])
        #expect(CarryLaws.breaches(reason: "`b` spans other lines now", effects: effects).count == 1)
    }
}
