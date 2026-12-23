//
//  CoverageIndexLinksTests.swift
//  SwiftStatsCoreTests
//
//  Tests per public function by the coverage build's index (issue 57), on
//  the Links fixture's recorded index: which of its tests refer to each
//  function, themselves or through helpers and fixtures.
//

import Foundation
@testable import SwiftStatsCore
import Testing

/// The link rule by the coverage build's index.
@Suite("Coverage index links")
struct CoverageIndexLinksTests {
    /// The counts when `KitTests` ran every function and skipped nothing.
    private static func counts() throws -> [String: CoverageTestCount] {
        try LinksFixture.counts(ran: [LinksFixture.kitTests], skipPatterns: [])
    }

    /// `all` tests, `direct` of them referring to the function themselves.
    private static func tests(_ all: Int, direct: Int) -> CoverageTestCount {
        CoverageTestCount(all: all, direct: direct)
    }

    @Test("""
        overloads with the same labels each count their own tests: a call, a bare reference, and a test's nested \
        functions, closures and local types
        """)
    func overloads() throws {
        let counts = try Self.counts()

        #expect(counts["func pad(by: Int)"] == Self.tests(1, direct: 1))
        #expect(counts["func pad(by: String)"] == Self.tests(3, direct: 3))
    }

    @Test("""
        a call counts however it is written: an implicit `.init(…)` as an argument or before `as`, an operator, a \
        subscript; a member read through another type's property too
        """)
    func spellings() throws {
        let counts = try Self.counts()

        // `emitsImplicitly`, `casts` and `marked` write it; `readsGlobal`
        // and `adds` use the global it builds, `recurses` a helper.
        #expect(counts["Event::init(name: String)"] == Self.tests(6, direct: 3))
        #expect(counts["func emit(_: Event)"] == Self.tests(2, direct: 2))
        #expect(counts["Event::static func +(lhs: Event, rhs: Event) -> Event"] == Self.tests(1, direct: 1))
        #expect(counts["Event::static func -(lhs: Event, rhs: Event) -> Event"] == Self.tests(0, direct: 0))
        // `readsGlobal` itself, `recurses` through two helpers that call
        // each other.
        #expect(counts["Event::subscript(_: Int) -> Int"] == Self.tests(2, direct: 1))
        #expect(counts["Event::var shout: String { get }"] == Self.tests(2, direct: 1))
    }

    @Test("""
        what builds a fixture counts for the tests that read it, not as their own call; a parameterized test's \
        arguments are its own
        """)
    func fixtures() throws {
        // `takes` builds one in its arguments; `readsThroughFixture` and
        // `readsThroughHelper` read a stored one.
        #expect(try Self.counts()["Event::init(name: String, times: Int)"] == Self.tests(3, direct: 1))
    }

    @Test("a suite's or a test's traits don't count, on a line after a byte order mark too, but its arguments do")
    func traits() throws {
        #expect(try Self.counts()["func isReady() -> Bool"] == Self.tests(1, direct: 1))
    }

    @Test("what runs before each test counts for every test of its type alone, and never as their own call")
    func setUps() throws {
        let counts = try Self.counts()

        #expect(counts["Meter::init(level: Int)"] == Self.tests(2, direct: 0))
        #expect(counts["Meter::init(gauge: Int)"] == Self.tests(2, direct: 0))
        #expect(counts["Meter::init(first: Int)"] == Self.tests(0, direct: 0))
        #expect(counts["Meter::func read() -> Int"] == Self.tests(2, direct: 2))
    }

    @Test("""
        a call through a protocol or a superclass counts for the witness or override whose type the test or its \
        helpers use, and for no other; one that production code makes counts for none
        """)
    func requirements() throws {
        let counts = try Self.counts()

        #expect(counts["Dog::func speak() -> String"] == Self.tests(2, direct: 2))
        #expect(counts["Dog::init()"] == Self.tests(2, direct: 1))
        // `everySpeaker` names no type, but sits in `CatTests.swift`.
        #expect(counts["Cat::func speak() -> String"] == Self.tests(1, direct: 1))
        #expect(counts["Cat::init()"] == Self.tests(1, direct: 1))
        #expect(counts["func greet<Subject: Speaker>(_: Subject) -> String"] == Self.tests(1, direct: 1))
        #expect(counts["Speaker::func loud() -> String"] == Self.tests(0, direct: 0))
        #expect(counts["Shape::func area() -> Int"] == Self.tests(1, direct: 1))
        #expect(counts["Square::func area() -> Int"] == Self.tests(1, direct: 1))
        #expect(counts["Circle::func area() -> Int"] == Self.tests(0, direct: 0))
    }

    @Test("""
        a call through a protocol or a superclass counts for what the value's type inherits: a protocol extension's \
        member, a superclass's method, the nearest override, and nothing when the type has its own
        """)
    func inherited() throws {
        let counts = try Self.counts()

        #expect(counts["Box::func volume() -> Int"] == Self.tests(1, direct: 1))
        #expect(counts["Box::var label: String { get }"] == Self.tests(1, direct: 1))
        #expect(counts["Vase::func volume() -> Int"] == Self.tests(1, direct: 1))
        #expect(counts["Talker::func speak() -> String"] == Self.tests(1, direct: 1))
        // Declared for the type the call names, so it counts for both.
        #expect(counts["Engine::func start() -> Int"] == Self.tests(2, direct: 2))
        #expect(counts["Diesel::func start() -> Int"] == Self.tests(1, direct: 1))
        #expect(counts["Boat::func start() -> Int"] == Self.tests(1, direct: 1))
    }

    @Test("""
        a call through a protocol runs the override nearest to a class that inherits its conformance, and a \
        protocol extension's default only for a type with no function of its own; a `super` call runs no override
        """)
    func nearest() throws {
        let counts = try Self.counts()

        #expect(counts["CachedLoader::func load() -> Int"] == Self.tests(1, direct: 1))
        // Only `super.load()` in the double, which can't run `SlowLoader`'s.
        #expect(counts["NetLoader::func load() -> Int"] == Self.tests(1, direct: 0))
        #expect(counts["SlowLoader::func load() -> Int"] == Self.tests(0, direct: 0))
        #expect(counts["Sized::func size() -> Int"] == Self.tests(1, direct: 1))
        #expect(counts["Large::func size() -> Int"] == Self.tests(1, direct: 1))
    }

    @Test("a property that only watches the one it overrides counts for that one's accessors")
    func observers() throws {
        let counts = try Self.counts()

        #expect(counts["Dial::var turn: Int { get }"] == Self.tests(1, direct: 1))
        #expect(counts["Dial::var turn: Int { set }"] == Self.tests(1, direct: 1))
        #expect(counts["Watched::var turn: Int { didSet }"] == Self.tests(1, direct: 1))
    }

    @Test("""
        building a class that inherits its initialiser counts for the superclass's, however far up it is, when it is \
        a requirement too, and when it is called through that requirement
        """)
    func inheritedInitializers() throws {
        let counts = try Self.counts()

        #expect(counts["Frame::init(length: Int)"] == Self.tests(2, direct: 1))
        #expect(counts["Panel::init(length: Int)"] == Self.tests(2, direct: 1))

        #expect(counts["Talker::init(name: String)"] == Self.tests(1, direct: 1))
        #expect(counts["Engine::init()"] == Self.tests(2, direct: 2))
        #expect(counts["Shape::init()"] == Self.tests(1, direct: 1))
    }

    @Test("what a test double's method calls counts for the test that calls it through a protocol")
    func doubles() throws {
        #expect(try Self.counts()["func depth() -> Int"] == Self.tests(1, direct: 0))
    }

    @Test("""
        a suite's initialiser runs before its own tests, not a static one's nor those of another file's suite of the \
        same name; `setUp()` is a helper like any other outside XCTest
        """)
    func setUpsByFramework() throws {
        let counts = try Self.counts()

        #expect(counts["func warmUp() -> Int"] == Self.tests(1, direct: 0))
        #expect(counts["func coolDown() -> Int"] == Self.tests(2, direct: 0))
        #expect(counts["func prepare() -> Int"] == Self.tests(1, direct: 0))
        #expect(counts["func arrange() -> Int"] == Self.tests(1, direct: 0))
        // An initialiser whose every parameter has a default is the suite's
        // own, unless it has an `init()` too.
        #expect(counts["func unfold() -> Int"] == Self.tests(1, direct: 0))
        #expect(counts["func stow() -> Int"] == Self.tests(0, direct: 0))
    }

    @Test("only the tests of the targets that ran the function count, and none the run skipped")
    func ranTests() throws {
        let pad = "func pad(by: Int)"
        let both = [LinksFixture.kitTests, LinksFixture.otherTests]

        #expect(try LinksFixture.counts(ran: both, skipPatterns: [])[pad] == Self.tests(2, direct: 2))
        #expect(try LinksFixture.counts(ran: both, skipPatterns: ["padsByCount"])[pad] == Self.tests(1, direct: 1))
        #expect(try LinksFixture.counts(ran: [], skipPatterns: [])[pad] == Self.tests(0, direct: 0))
    }

    @Test("""
        a function the index has no symbol for is counted by names, with no count of the tests that call it \
        themselves, and so is every function when there is no index
        """)
    func byNames() throws {
        let links = try LinksFixture()
        defer { links.fixture.remove() }
        let partial = IndexSnapshot(
            units: links.snapshot.units,
            records: links.snapshot.records.filter { $0.path.hasSuffix("Kit.swift") == false }
        )

        let indexed = try links.mapped(index: links.snapshot)
        let mixed = try links.mapped(index: partial)
        let named = try links.mapped(index: nil)

        let pad = "Kit::func pad(by: Int)"
        let bark = "Kit::Dog::init()"
        #expect(indexed[pad]?.linkedTests == 1 && indexed[pad]?.directTests == 1)
        #expect(indexed[bark]?.linkedTests == 2 && indexed[bark]?.directTests == 1)
        // By names, `padsByText` and `padsInside` count too.
        #expect(mixed[pad]?.linkedTests == 3 && mixed[pad]?.directTests == nil)
        #expect(mixed[bark]?.linkedTests == 2 && mixed[bark]?.directTests == 1)
        #expect(named[pad]?.linkedTests == 3)
        #expect(named.values.allSatisfy { $0.directTests == nil })
        #expect(indexed.values.filter { $0.link != nil && $0.link != .witness }.allSatisfy { $0.directTests != nil })
    }

    @Test("the recorded index is of the fixture's files as they are")
    func fresh() throws {
        let fixture = RecordedFixture.links
        let files = try JSONDecoder().decode(IndexFixture.DumpFiles.self, from: fixture.data("reader.json")).files
        #expect(files.isEmpty == false)
        for file in files {
            let path = file.path.replacingOccurrences(of: IndexFixture.rootToken, with: fixture.directory.path)
            let hash = ContentHash.sha256(try Data(contentsOf: URL(fileURLWithPath: path)))
            #expect(hash == file.sha256, "\(file.path) changed: re-record with \(fixture.script)")
        }
    }
}
