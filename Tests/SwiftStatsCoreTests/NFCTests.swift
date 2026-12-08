@testable import SwiftStatsCore
import Testing

/// SwiftStats' NFC is the standard library's (decided 2026-12-08), the one
/// `String`'s `==` reads texts by. Foundation's leaves a Hangul syllable
/// followed by a final jamo, and some letters Unicode 16 added, uncomposed
/// on macOS 27.2.1, so a path could be `==` to another and still be
/// stored, hashed or sorted apart from it. These examples pin the
/// underscored API the helper stands on, the order of NFC's bytes, and the
/// places that normalised with Foundation and keep or print what they
/// made: mutant keys and paths, the package's real paths, the unit
/// filter's folders and dependency roots, and outskirts' test directories.
/// The unit filter's main files and Periphery's scratch folder are
/// normalised too, but only compared as `String`s, so no output shows
/// their bytes.
@Suite("NFC")
struct NFCTests {
    /// A Hangul LV syllable (가) followed by a final jamo (ᆨ): NFC is 각.
    private static let syllableAndJamo = "\u{AC00}\u{11A8}"
    /// 각, U+AC01, the two composed.
    private static let composedSyllable = "\u{AC01}"
    /// A missing folder under `/` whose name holds `syllableAndJamo`.
    private static let missingRoot = "/swiftstats-missing-" + syllableAndJamo
    /// The same in NFC.
    private static let missingRootNFC = "/swiftstats-missing-" + composedSyllable

    /// The UTF-8 bytes of `text` as spelled.
    private static func bytes(_ text: String?) -> [UInt8] {
        Array((text ?? "").utf8)
    }

    @Test("""
        the standard library's NFC composes a Hangul syllable and a final jamo, a Unicode 16 letter, a combining \
        accent and reordered marks, and keeps a leading U+FEFF and ASCII as they are
        """)
    func standardLibraryNFC() {
        let cases = [
            (Self.syllableAndJamo, Self.composedSyllable),
            ("cafe\u{301}", "caf\u{E9}"),
            ("e\u{301}\u{323}", "\u{1EB9}\u{301}"),
            ("\u{1100}\u{1161}", "\u{AC00}"),
            // Todhri, added in Unicode 16, which Foundation leaves apart.
            ("\u{105D2}\u{307}", "\u{105C9}"),
            ("\u{FEFF}Op", "\u{FEFF}Op"),
            ("\u{FEFF}cafe\u{301}", "\u{FEFF}caf\u{E9}"),
            ("Sources/Lib/a b.swift", "Sources/Lib/a b.swift"),
            ("", "")
        ]

        for (text, nfc) in cases {
            #expect(text._nfcCodeUnits == Self.bytes(nfc))
            #expect(NFC.bytes(text) == Self.bytes(nfc))
            #expect(Self.bytes(NFC.normalized(text)) == Self.bytes(nfc))
            #expect(text == nfc)
        }
    }

    @Test("""
        texts sort by their NFC bytes from either input order: a respelled text before one it begins, and \
        conjoining jamo before a syllable whose NFC they begin
        """)
    func byteOrder() {
        // `String <` leaves the first pair unordered, and puts the second
        // pair's longer text first.
        let pairs = [("cafe\u{301}", "caf\u{E9}s"), ("\u{1100}\u{1161}", "\u{AC00}zf")]

        for (shorter, longer) in pairs {
            for input in [[shorter, longer], [longer, shorter]] {
                let sorted = input.sorted(by: NFC.precedes)

                #expect(sorted.map(Self.bytes) == [Self.bytes(shorter), Self.bytes(longer)])
            }
            #expect(NFC.precedes(shorter, longer) && NFC.precedes(longer, shorter) == false)
        }
        #expect(NFC.precedes(Self.syllableAndJamo, Self.composedSyllable) == false)
        #expect(NFC.precedes(Self.composedSyllable, Self.syllableAndJamo) == false)
        #expect(NFC.precedes("a", "b") && NFC.precedes("ab", "a") == false)
        // P3.2's failure while this step was built: a leading U+FEFF (EF BB
        // BF) comes after a combining acute (CC 81), in NFCPath too.
        #expect(NFC.precedes("\u{301}Swap", "\u{FEFF}Op") && NFC.precedes("\u{FEFF}Op", "\u{301}Swap") == false)
        #expect(NFCPath("\u{301}Swap") < NFCPath("\u{FEFF}Op"))
    }

    @Test("a Hangul syllable and a final jamo is one NFCPath with its composed spelling, neither before the other")
    func path() {
        let spelledApart = NFCPath(Self.syllableAndJamo)
        let composed = NFCPath(Self.composedSyllable)

        #expect(spelledApart == composed)
        #expect(spelledApart.hashValue == composed.hashValue)
        #expect(Self.bytes(spelledApart.spelling) == Self.bytes(Self.composedSyllable))
        #expect((spelledApart < composed) == false && (composed < spelledApart) == false)
    }

    @Test("mutant keys whose paths or operators are a Hangul syllable and a final jamo, and 각, are == and not <")
    func mutantKeys() {
        let paths = [Self.syllableAndJamo, Self.composedSyllable].map { path in
            MutantKey(path: path + ".swift", operatorID: "Op", line: 1, column: 1, occurrence: 0)
        }
        let operators = [Self.syllableAndJamo, Self.composedSyllable].map { operatorID in
            MutantKey(path: "a.swift", operatorID: operatorID, line: 1, column: 1, occurrence: 0)
        }

        for keys in [paths, operators] {
            #expect(keys[0] == keys[1])
            #expect((keys[0] < keys[1]) == false && (keys[1] < keys[0]) == false)
        }
    }

    @Test("the package's real paths and its sources' paths are in the standard library's NFC")
    func realPaths() {
        let paths = SourcePaths(root: Self.missingRoot, sources: [])
        let package = DescribedPackage(name: "Probe", targets: [
            DescribedTarget(
                name: "Lib",
                type: "library",
                moduleType: "SwiftTarget",
                path: "Sources/Lib",
                sources: [Self.syllableAndJamo + ".swift"]
            )
        ])

        #expect(Self.bytes(paths.root) == Self.bytes(Self.missingRootNFC))
        #expect(
            Self.bytes(paths.packagePath(of: Self.missingRoot + "/a.swift", in: nil))
                == Self.bytes("a.swift")
        )
        #expect(
            Self.bytes(paths.packagePath(of: Self.missingRoot + "/" + Self.syllableAndJamo, in: nil))
                == Self.bytes(Self.composedSyllable)
        )
        #expect(
            SourcePaths.sources(of: package).map(\.path).map(Self.bytes)
                == [Self.bytes("Sources/Lib/" + Self.composedSyllable + ".swift")]
        )
        #expect(
            Self.bytes(IndexStoreReader.realPath(Self.missingRoot + "/a.swift"))
                == Self.bytes(Self.missingRootNFC + "/a.swift")
        )
        #expect(Self.bytes(IndexStoreReader.realPath(Self.syllableAndJamo)) == Self.bytes(Self.composedSyllable))
    }

    @Test("""
        the unit filter's root, scratch folder and dependency roots, and outskirts' test directories, are in the \
        standard library's NFC
        """)
    func folders() throws {
        let tests = DescribedTarget(
            name: "ProbeTests",
            type: PeripheryOutput.testType,
            moduleType: "SwiftTarget",
            path: "Tests/" + Self.syllableAndJamo,
            sources: []
        )
        let vendor = DescribedDependency(
            identity: "vendor",
            type: "fileSystem",
            location: "Vendor/" + Self.syllableAndJamo,
            requirement: nil
        )
        let package = DescribedPackage(name: "Probe", targets: [tests], dependencies: [vendor])
        let scratch = Self.missingRoot + "/.swiftstats/index-build"
        let filter = try UnitFilter(root: Self.missingRoot, scratch: scratch, package: package)
        let context = PeripheryOutput.Context(
            root: Self.missingRoot,
            scratch: scratch,
            package: package,
            modules: try BuildSession.moduleMap(of: package),
            files: [:],
            changedFiles: [],
            records: [],
            localUSRs: []
        )

        #expect(Self.bytes(filter.root) == Self.bytes(Self.missingRootNFC))
        #expect(Self.bytes(filter.scratch) == Self.bytes(Self.missingRootNFC + "/.swiftstats/index-build"))
        #expect(
            filter.dependencyRoots.map(Self.bytes)
                == [Self.bytes(Self.missingRootNFC + "/Vendor/" + Self.composedSyllable)]
        )
        #expect(context.testDirectories.map(Self.bytes) == [Self.bytes("Tests/" + Self.composedSyllable)])
    }
}
