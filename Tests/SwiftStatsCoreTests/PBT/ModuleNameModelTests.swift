import Testing

/// The reference the module names are compared with, on cases worked by
/// hand from M7b design §1.2 and the readings `ModuleNameModel`'s header
/// lists. Texts are compared by their scalars, since `==` would take two
/// spellings of one text as equal.
@Suite("Module names reference")
struct ModuleNameModelTests {
    /// `é`, precomposed. Its scalar comes after `f`.
    private static let joined = "\u{E9}"
    /// `é` as two scalars, the first of which comes before `f`.
    private static let split = "e\u{301}"

    /// The scalars of each of `texts`.
    private static func scalars(_ texts: [String]) -> [[Unicode.Scalar]] {
        texts.map { Array($0.unicodeScalars) }
    }

    @Test("without a clash each target and its C99 name lead to each other, and other names stay as they are")
    func lookups() {
        let model = ModuleNameModel([("swift-stats", "swift_stats"), ("Core", "Core")])

        #expect(model.messages.isEmpty)
        #expect(model.c99(of: "swift-stats") == "swift_stats")
        #expect(model.c99(of: "Core") == "Core")
        #expect(model.target(of: "swift_stats") == "swift-stats")
        #expect(model.target(of: "Core") == "Core")
        // Neither is a target's C99 name.
        #expect(model.target(of: "Foundation") == "Foundation")
        #expect(model.target(of: "swift-stats") == "swift-stats")
        // Neither is a target's name.
        #expect(model.c99(of: "Foundation") == nil)
        #expect(model.c99(of: "swift_stats") == nil)
    }

    @Test("a name that is one target's and another's C99 name is read as what it is asked for")
    func crossedNames() {
        let model = ModuleNameModel([("One", "Two"), ("Two", "Three")])

        #expect(model.messages.isEmpty)
        #expect(model.target(of: "Two") == "One")
        #expect(model.c99(of: "Two") == "Three")
        #expect(model.target(of: "One") == "One")
    }

    @Test("of three names given out of order the least by its scalars is kept, and each other gives a warning")
    func clashOfThree() {
        // `-` is U+002D, `.` is U+002E and `_` is U+005F.
        let model = ModuleNameModel([("a_b", "a_b"), ("a.b", "a_b"), ("other", "other"), ("a-b", "a_b")])

        #expect(model.messages == [
            "targets a-b and a.b share the C99 name a_b; coupling uses a-b",
            "targets a-b and a_b share the C99 name a_b; coupling uses a-b"
        ])
        #expect(model.target(of: "a_b") == "a-b")
        #expect(["a_b", "a.b", "a-b"].map { model.c99(of: $0) } == ["a_b", "a_b", "a_b"])
        #expect(model.target(of: "other") == "other")
    }

    @Test("the keeper is the least by its own scalars where form C would keep another")
    func keeperIsNotFormC() {
        // By scalars e comes before f; in form C é comes after it.
        let model = ModuleNameModel([("f", "same"), (Self.split, "same")])

        #expect(Self.scalars([model.target(of: "same")]) == Self.scalars([Self.split]))
        #expect(Self.scalars(model.messages) == Self.scalars([
            "targets \(Self.split) and f share the C99 name same; coupling uses \(Self.split)"
        ]))
    }

    @Test("two spellings of one text are two targets, and two C99 names")
    func spellings() {
        let clash = ModuleNameModel([(Self.joined, "same"), (Self.split, "same")])
        #expect(Self.scalars(clash.messages) == Self.scalars([
            "targets \(Self.split) and \(Self.joined) share the C99 name same; coupling uses \(Self.split)"
        ]))

        let apart = ModuleNameModel([("one", Self.joined), ("two", Self.split)])
        #expect(apart.messages.isEmpty)
        #expect(apart.target(of: Self.joined) == "one")
        #expect(apart.target(of: Self.split) == "two")

        let single = ModuleNameModel([(Self.joined, "one")])
        #expect(single.c99(of: Self.joined) == "one")
        #expect(single.c99(of: Self.split) == nil)
    }

    @Test("the warnings of two clashes are ordered by their messages, not by C99 name or as given")
    func messagesOfTwoClashes() {
        let model = ModuleNameModel([("m", "B"), ("n", "B"), ("c", "Z"), ("a", "Z")])

        #expect(model.messages == [
            "targets a and c share the C99 name Z; coupling uses a",
            "targets m and n share the C99 name B; coupling uses m"
        ])
    }

    @Test("messages are ordered in form C, where their own scalars would order them the other way")
    func messagesInFormC() {
        let model = ModuleNameModel([(Self.split, "One"), ("x", "One"), ("f", "Two"), ("y", "Two")])

        #expect(Self.scalars(model.messages) == Self.scalars([
            "targets f and y share the C99 name Two; coupling uses f",
            "targets \(Self.split) and x share the C99 name One; coupling uses \(Self.split)"
        ]))
    }

    @Test("messages equal in form C are ordered by their own scalars")
    func messagesEqualInFormC() {
        let model = ModuleNameModel([(Self.joined, "same"), ("a", "same"), (Self.split, "same")])

        #expect(Self.scalars(model.messages) == Self.scalars([
            "targets a and \(Self.split) share the C99 name same; coupling uses a",
            "targets a and \(Self.joined) share the C99 name same; coupling uses a"
        ]))
    }
}
