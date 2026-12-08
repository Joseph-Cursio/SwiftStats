@testable import SwiftStatsCore
import Testing

/// How records form families and when families match (PRD §6.6), where
/// the rules meet duplicates and properties: a key held twice on a side,
/// or on both, is warned of once, whichever side holds it, and left to
/// the later rules (decided 2026-12-04), so identical copies match
/// nothing and distinct bodies of two lines match by their body hashes;
/// a computed property renamed is
/// paired by its getter's body; a body hash pairs only when its body is
/// more than one stripped line on both sides, whichever side is older,
/// never when one side's is none; a
/// getter's nested function and local property belong to its family, not
/// as its root or its accessors; families come sorted; and a record whose
/// parent row is missing is its own family's root.
extension FamilyMatchingTests {
    /// A function of two body lines.
    private static let twoLines = "func f() -> Int {\n    let a = 1\n    return a\n}\n"

    /// A struct whose computed property `name` has a getter of two body
    /// lines.
    private static func property(named name: String) -> String {
        "struct S {\n    var \(name): Int {\n        let a = 1\n        return a + 2\n    }\n}\n"
    }

    /// A function `name` whose one statement, `[1, 2]` mapped and summed,
    /// is laid out over `lines` lines (one to three: the first `lines - 1`
    /// parts on lines of their own, the rest joined on the last), so its
    /// body hash is the same whatever `lines` is, and its body lines are
    /// `lines`.
    private static func summing(named name: String, over lines: Int) -> String {
        let parts = ["[1, 2]", ".map { $0 + 1 }", ".reduce(0, +)"]
        let laidOut = parts.prefix(lines - 1) + [parts.dropFirst(lines - 1).joined()]
        return "func \(name)() -> Int {\n" + laidOut.map { "    " + $0 + "\n" }.joined() + "}\n"
    }

    /// The families of a file holding `summing(named:over:)` once.
    private static func summingFamilies(named name: String, over lines: Int) -> [FunctionFamily] {
        FunctionFamily.families(Self.rows(["Sources/Lib/A.swift": Self.summing(named: name, over: lines)]))
    }

    @Test("""
        a key held by two records of one body on one side or both matches by nothing, leaves every family removed \
        or added, and is warned of once, whichever side holds it, even when the other side lacks the key
        """)
    func duplicateKeys() {
        let original = Self.rows(["Sources/Lib/A.swift": Self.twoLines])
        let copied = Self.rows(["Sources/Lib/A.swift": Self.twoLines, "Sources/Lib/B.swift": "\n\n" + Self.twoLines])
        let none = Self.rows(["Sources/Lib/A.swift": "\n"])
        let warning = "key held by several records, left to the later rules: Lib::func f() -> Int"

        #expect(none.isEmpty)
        for (old, new) in [(copied, original), (original, copied), (copied, copied), (copied, none), (none, copied)] {
            let result = FamilyMatcher.match(old: FunctionFamily.families(old), new: FunctionFamily.families(new))

            #expect(result.matches.isEmpty)
            #expect(result.removed.count == old.count && result.added.count == new.count)
            #expect(result.warnings == [warning])
        }
    }

    @Test("""
        a key held by two records of distinct bodies of two lines is left to the body hash, which matches each \
        body held once on each side, and is warned of once
        """)
    func sharedKeyMatchedByBody() {
        let other = "func f() -> Int {\n    let b = 2\n    return b * 3\n}\n"
        let original = Self.rows(["Sources/Lib/A.swift": Self.twoLines])
        let distinct = Self.rows(["Sources/Lib/A.swift": Self.twoLines, "Sources/Lib/B.swift": "\n\n" + other])
        let warning = FamilyMatcher.sharedKeyWarning("Lib::func f() -> Int")
        let families = FunctionFamily.families(distinct)

        let itself = FamilyMatcher.match(old: families, new: families)

        #expect(families.map(\.bodyLines) == [2, 2] && Set(families.map(\.bodyHash)).count == 2)
        #expect(itself.matches.map(\.method) == [.bodyHash, .bodyHash])
        #expect(itself.matches.allSatisfy { $0.old.file == $0.new.file })
        #expect(itself.removed.isEmpty && itself.added.isEmpty && itself.warnings == [warning])
        for (old, new) in [(original, distinct), (distinct, original)] {
            let result = FamilyMatcher.match(old: FunctionFamily.families(old), new: FunctionFamily.families(new))

            #expect(result.matches.map(\.method) == [.bodyHash])
            #expect(result.matches.map(\.old.file) == ["Sources/Lib/A.swift"])
            #expect(result.matches.map(\.new.file) == ["Sources/Lib/A.swift"])
            #expect(result.removed.count + result.added.count == 1 && result.warnings == [warning])
        }
    }

    @Test("a computed property renamed with a getter of two body lines is paired by its body hash")
    func propertyRenamePaired() throws {
        let old = Self.rows(["Sources/Lib/A.swift": Self.property(named: "original")])
        let new = Self.rows(["Sources/Lib/A.swift": Self.property(named: "renamed")])
        let families = FunctionFamily.families(old)
        let result = FamilyMatcher.match(old: families, new: FunctionFamily.families(new))

        #expect(result.matches.map(\.method) == [.bodyHash])
        let family = try #require(families.first)
        #expect(family.bodyLines == 2 && family.bodyHash.isEmpty == false)
    }

    @Test("a body hash whose body is one stripped line on either side pairs nothing, whichever side is older")
    func oneSideOneLineUnpaired() {
        let split = Self.summingFamilies(named: "total", over: 2)
        let joined = Self.summingFamilies(named: "sum", over: 1)

        #expect(split.map(\.bodyLines) == [2] && joined.map(\.bodyLines) == [1])
        #expect(split.map(\.bodyHash) == joined.map(\.bodyHash))
        for (old, new) in [(split, joined), (joined, split)] {
            let result = FamilyMatcher.match(old: old, new: new)

            #expect(result.matches.isEmpty, "\(old.map(\.id)) -> \(new.map(\.id))")
            #expect(result.removed.map(\.id) == old.map(\.id) && result.added.map(\.id) == new.map(\.id))
        }
    }

    @Test("a body of no stripped line on one side pairs with nothing, whichever side is older")
    func noLineOneSideUnpaired() {
        let split = Self.summingFamilies(named: "total", over: 2)
        var emptied = Self.rows(["Sources/Lib/A.swift": Self.summing(named: "sum", over: 2)])
        for index in emptied.indices {
            emptied[index].bodyLines = 0
        }
        let empty = FunctionFamily.families(emptied)

        #expect(split.map(\.bodyLines) == [2] && empty.map(\.bodyLines) == [0])
        #expect(split.map(\.bodyHash) == empty.map(\.bodyHash))
        for (old, new) in [(split, empty), (empty, split)] {
            let result = FamilyMatcher.match(old: old, new: new)

            #expect(result.matches.isEmpty, "\(old.map(\.id)) -> \(new.map(\.id))")
            #expect(result.removed.map(\.id) == old.map(\.id) && result.added.map(\.id) == new.map(\.id))
        }
    }

    @Test("a body hash whose body is several stripped lines on both sides pairs, though their counts differ")
    func severalLinesBothSidesPaired() {
        let three = Self.summingFamilies(named: "total", over: 3)
        let two = Self.summingFamilies(named: "sum", over: 2)

        #expect(three.map(\.bodyLines) == [3] && two.map(\.bodyLines) == [2])
        for (old, new) in [(three, two), (two, three)] {
            let result = FamilyMatcher.match(old: old, new: new)

            #expect(result.matches.map(\.method) == [.bodyHash], "\(old.map(\.id)) -> \(new.map(\.id))")
            #expect(result.removed.isEmpty && result.added.isEmpty)
        }
    }

    @Test("a getter's nested function and local property join its property's family, as neither root nor accessor")
    func getterHoldingDeclarations() throws {
        let source = """
            struct S {
                var total: Int {
                    func helper() -> Int { 1 }
                    var local: Int { 2 }
                    return helper() + local
                }
            }

            """
        let families = FunctionFamily.families(Self.rows(["Sources/Lib/A.swift": source]))
        let family = try #require(families.first)

        #expect(families.count == 1)
        #expect(family.root == nil && family.id == "Lib::S::var total: Int")
        #expect(family.accessors.map(\.key) == ["Lib::S::var total: Int { get }"])
    }

    @Test("families come sorted by key, file and first line, whatever order their records come in")
    func familiesSorted() {
        let source = (["h", "c", "a", "g", "b", "f", "e", "d"].map { "func \($0)() {}" }).joined(separator: "\n")
        let ids = FunctionFamily.families(Self.rows(["Sources/Lib/A.swift": source])).map(\.id)

        #expect(ids.count == 8)
        #expect(ids == ids.sorted())
    }

    @Test("a nested record whose parent row is missing is its own family's root, with its own nested records")
    func orphanFamily() throws {
        let source = "func outer() {\n    func inner() {\n        func deep() {}\n        deep()\n    }\n}\n"
        let rows = Self.rows(["Sources/Lib/A.swift": source])
        let orphans = rows.filter { $0.parentKey != nil }
        let inner = try #require(orphans.first { $0.key == "Lib::func outer() / func inner()" })
        let families = FunctionFamily.families(orphans)
        let family = try #require(families.first)

        #expect(families.map(\.id) == [inner.key])
        #expect(family.root?.key == inner.key)
        #expect(family.kind == .function && family.bodyHash == inner.bodyHash && family.accessors.isEmpty)
        #expect(family.members.map(\.key) == [inner.key, inner.key + " / func deep()"])
    }
}
