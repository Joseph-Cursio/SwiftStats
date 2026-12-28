import SwiftCodeMetrics
import Testing

/// The reference the search for the platform table is compared with, on
/// cases worked by hand from the M7b design's words on
/// `PlatformTableSource` and the readings `TableLocatorModel`'s header
/// lists. Paths and the warning are written out here, not built as the
/// model builds them.
@Suite("Platform table search reference")
struct TableLocatorModelTests {
    /// A whole table that `version` tells from the others.
    private static func table(_ version: String) -> TableLocatorModel.Holding {
        .table(PlatformTable(
            sdkVersion: version,
            types: ["String"],
            protocols: [],
            freeFunctions: [],
            xcTest: [],
            xcTestFreeFunctions: []
        ))
    }

    /// The directory at `path` with `nested` and `flat` at its places.
    private static func directory(
        _ path: String,
        nested: TableLocatorModel.Holding,
        flat: TableLocatorModel.Holding
    ) -> TableLocatorModel.Directory {
        TableLocatorModel.Directory(path: path, nested: nested, flat: flat)
    }

    /// The warning whose parentheses hold `searched`.
    private static func warning(_ searched: String) -> String {
        "SwiftCodeMetrics' platform table wasn't found beside swiftstats (" + searched
            + "): platform types count as external, and coupling records \"platform table: missing\", so it "
            + "doesn't compare with a scan that found the table. Copy SwiftCodeMetrics_SwiftCodeMetrics.bundle "
            + "from the build's products folder beside the binary."
    }

    @Test("with both layouts good in one directory the Swift Build one is read")
    func bothLayouts() {
        let outcome = TableLocatorModel.locate([
            Self.directory("/one", nested: Self.table("1"), flat: Self.table("2"))
        ])

        #expect(outcome.table.sdkVersion == "1")
        #expect(outcome.table.types == ["String"])
        #expect(
            outcome.file
                == "/one/SwiftCodeMetrics_SwiftCodeMetrics.bundle/Contents/Resources/PlatformTable.json"
        )
        #expect(outcome.messages.isEmpty)
    }

    @Test("a directory's flat place is tried before the next directory's")
    func directoryByDirectory() {
        let outcome = TableLocatorModel.locate([
            Self.directory("/one", nested: .nothing, flat: Self.table("1")),
            Self.directory("/two", nested: Self.table("2"), flat: .nothing)
        ])

        #expect(outcome.table.sdkVersion == "1")
        #expect(outcome.file == "/one/SwiftCodeMetrics_SwiftCodeMetrics.bundle/PlatformTable.json")
        #expect(outcome.messages.isEmpty)
    }

    @Test("files that can't be decoded are passed over for a good one, without a warning")
    func undecodableBeforeGood() {
        let sameDirectory = TableLocatorModel.locate([
            Self.directory("/one", nested: .otherFile, flat: Self.table("1"))
        ])
        #expect(sameDirectory.table.sdkVersion == "1")
        #expect(sameDirectory.file == "/one/SwiftCodeMetrics_SwiftCodeMetrics.bundle/PlatformTable.json")
        #expect(sameDirectory.messages.isEmpty)

        let nextDirectory = TableLocatorModel.locate([
            Self.directory("/one", nested: .directory, flat: .incomplete),
            Self.directory("/two", nested: Self.table("2"), flat: .otherFile)
        ])
        #expect(nextDirectory.table.sdkVersion == "2")
        #expect(
            nextDirectory.file
                == "/two/SwiftCodeMetrics_SwiftCodeMetrics.bundle/Contents/Resources/PlatformTable.json"
        )
        #expect(nextDirectory.messages.isEmpty)
    }

    @Test("with nothing decodable the table is the missing one, and the one warning names the two bad files")
    func twoBadFiles() {
        let outcome = TableLocatorModel.locate([
            Self.directory("/one", nested: .nothing, flat: .otherFile),
            Self.directory("/two", nested: .nothing, flat: .nothing),
            Self.directory("/three", nested: .directory, flat: .nothing)
        ])

        #expect(outcome.table.sdkVersion == "missing")
        #expect(outcome.table.types.isEmpty)
        #expect(outcome.table.protocols.isEmpty)
        #expect(outcome.table.freeFunctions.isEmpty)
        #expect(outcome.table.xcTest.isEmpty)
        #expect(outcome.table.xcTestFreeFunctions.isEmpty)
        #expect(outcome.file == nil)
        let expected = Self.warning(
            "looked in /one, /two, /three; couldn't decode "
                + "/one/SwiftCodeMetrics_SwiftCodeMetrics.bundle/PlatformTable.json, "
                + "/three/SwiftCodeMetrics_SwiftCodeMetrics.bundle/Contents/Resources/PlatformTable.json"
        )
        #expect(outcome.messages == [expected])
    }

    @Test("two bad files of one directory are named in the order they are tried, a table short of a key among them")
    func badFilesOfOneDirectory() {
        let outcome = TableLocatorModel.locate([
            Self.directory("/one", nested: .incomplete, flat: .otherFile)
        ])

        let expected = Self.warning(
            "looked in /one; couldn't decode "
                + "/one/SwiftCodeMetrics_SwiftCodeMetrics.bundle/Contents/Resources/PlatformTable.json, "
                + "/one/SwiftCodeMetrics_SwiftCodeMetrics.bundle/PlatformTable.json"
        )
        #expect(outcome.messages == [expected])
    }

    @Test("with nothing at any place the warning has no clause about files")
    func nothingAnywhere() {
        let outcome = TableLocatorModel.locate([
            Self.directory("/one", nested: .nothing, flat: .nothing),
            Self.directory("/two", nested: .nothing, flat: .nothing)
        ])

        #expect(outcome.table.sdkVersion == "missing")
        #expect(outcome.file == nil)
        #expect(outcome.messages == [Self.warning("looked in /one, /two")])
    }

    @Test("a directory given twice is named twice, and so is its bad file")
    func repeatedDirectory() {
        let twice = Self.directory("/one", nested: .nothing, flat: .otherFile)
        let outcome = TableLocatorModel.locate([twice, twice])

        let expected = Self.warning(
            "looked in /one, /one; couldn't decode "
                + "/one/SwiftCodeMetrics_SwiftCodeMetrics.bundle/PlatformTable.json, "
                + "/one/SwiftCodeMetrics_SwiftCodeMetrics.bundle/PlatformTable.json"
        )
        #expect(outcome.messages == [expected])
    }

    @Test("with no directory the warning names none")
    func noDirectory() {
        let outcome = TableLocatorModel.locate([])

        #expect(outcome.table.sdkVersion == "missing")
        #expect(outcome.messages == [Self.warning("looked in ")])
    }
}
