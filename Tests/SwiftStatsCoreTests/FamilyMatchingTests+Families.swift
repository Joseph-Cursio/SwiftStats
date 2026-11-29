@testable import SwiftStatsCore
import Testing

/// How records form families and when families match (PRD §6.6), where
/// the rules meet duplicates and properties: a key held twice on a side
/// matches nothing and is warned of once; a computed property renamed is
/// paired by its getter's body; a getter's nested function and local
/// property belong to its family, not as its root or its accessors;
/// families come sorted; and a record whose parent row is missing heads a
/// family under its own key.
extension FamilyMatchingTests {
    /// A function of two body lines.
    private static let twoLines = "func f() -> Int {\n    let a = 1\n    return a\n}\n"

    /// A struct whose computed property `name` has a getter of two body
    /// lines.
    private static func property(named name: String) -> String {
        "struct S {\n    var \(name): Int {\n        let a = 1\n        return a + 2\n    }\n}\n"
    }

    @Test("""
        a key held by two records on one side matches by nothing, leaves every family removed or added, and is \
        warned of once, on either side
        """)
    func duplicateKeys() {
        let original = Self.rows(["Sources/Lib/A.swift": Self.twoLines])
        let copied = Self.rows(["Sources/Lib/A.swift": Self.twoLines, "Sources/Lib/B.swift": "\n\n" + Self.twoLines])
        let warning = "key held by several records, matched by location instead: Lib::func f() -> Int"

        for (old, new) in [(copied, original), (original, copied)] {
            let result = FamilyMatcher.match(old: FunctionFamily.families(old), new: FunctionFamily.families(new))

            #expect(result.matches.isEmpty)
            #expect(result.removed.count == old.count && result.added.count == new.count)
            #expect(result.warnings == [warning])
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

    @Test("a nested record whose parent row is missing forms a family under its own key")
    func orphanFamily() {
        let rows = Self.rows(["Sources/Lib/A.swift": "func outer() {\n    func inner() {}\n}\n"])
        let orphans = rows.filter { $0.parentKey != nil }

        #expect(FunctionFamily.families(orphans).map(\.id) == ["Lib::func outer() / func inner()"])
    }
}
