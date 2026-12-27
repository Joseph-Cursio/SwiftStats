//
//  CaughtErrorTests.swift
//  SwiftStatsCoreTests
//
//  Which markers an uncounted error that a `do` before them caught makes
//  unsure (PRD §7.8, issue 65). The compiler counts it twice after the `do`,
//  so what is left once something else leaves can be above 0 for code that
//  didn't run, as Swift 6.4.4's counts show for each.
//

@testable import SwiftStatsCore
import Testing

/// Telling whether something leaves after a `do` that caught an error.
@Suite("Caught errors")
struct CaughtErrorTests {
    /// What may have skipped each marker in `code`, a function's body, by
    /// how it is told: `after` a column, which something must have been taken
    /// off the count after, or none when something left. `isCaught` says
    /// whether it matters only if a `catch` ran.
    private struct Skip: Hashable {
        /// The column.
        let after: Int?
        /// Whether a `catch` that didn't run rules it out.
        let isCaught: Bool

        /// What `cause` says.
        init(_ cause: UncountedErrors.Cause) {
            let (error, start): (UncountedErrors.Cause, SourcePosition?) =
                if case let .caught(error, after: start) = cause { (error, start) } else { (cause, nil) }
            after = start?.column
            isCaught = if case .through = error { true } else { false }
        }
    }

    /// The same for the only marker in `code`; none when no region can tell.
    private static func skips(_ code: String) throws -> [Skip] {
        guard case .afterReads(let causes) = try #require(MarkerBasisTests.bases(code).first) else {
            return []
        }
        return causes.map(Skip.init)
    }

    @Test("a marker is unsure when something in the statement of the do leaves after it", arguments: [
        "do { do { _ = try a.bad } catch { }; if b { return } }; c!",
        "if a { do { _ = try b.bad } catch { }; if c { return } }; d!",
        "if a { do { _ = try b.bad } catch { }; guard c else { return } }; d!",
        "if a { do { _ = try b.bad } catch { }; guard c else { fatalError() } }; d!",
        "if a { do { _ = try b.bad } catch { }; try c() }; d!",
        "switch a { case 1: do { _ = try b.bad } catch { }; if c { return }\ndefault: break }; d!",
        "switch a { case 1: do { _ = try b.bad } catch { }; fallthrough\ndefault: if c { return } }; d!",
        "switch a {\n#if A\ncase 1: do { _ = try b.bad } catch { }; fallthrough\n#endif\ndefault: if c { return }}; d!",
        "for a in b { do { _ = try c.bad } catch { }; if d { return } }; e!",
        "for a in b { if d { return }; do { _ = try c.bad } catch { } }; e!",
        "for a in b { if d { do { _ = try c.bad } catch { } } else { return } }; e!",
        "while a { do { if d { return }; _ = try c.bad } catch { } }; e!",
        "do { do { _ = try a.bad } catch { }; if b { throw c } } catch { return }; d!",
        "do { do { _ = try a.bad } catch { return }; b() } catch { }; c!",
        "do { _ = try a.bad } catch { return }; c!",
        "do { _ = try a.bad } catch { throw b }; c!",
        "do { _ = try a.bad } catch { try b() }; c!",
        "while a { do { _ = try b.bad } catch { continue }; c! }",
        "do { _ = try a.bad } catch { if b { return } }; c!",
        "for a in b { do { _ = try c.bad } catch { continue }; if d { return } }; e!"
    ])
    func leaves(_ code: String) throws {
        let skips = try Self.skips(code)
        #expect(skips.contains { $0.after == nil && $0.isCaught })
    }

    // The compiler works out how often a loop ended by how often each of
    // these ran, which is too often once.
    @Test("one is when a break or continue has too high a count and something else leaves the loop", arguments: [
        "for a in b { do { _ = try c.bad; continue } catch { }; return }; d!",
        "for a in b { do { _ = try c.bad; break } catch { }; return }; d!",
        "for a in b { do { _ = try c.bad } catch { }; if d { } else { break }; return }; e!",
        "for a in b { do { _ = try c.bad } catch { }; if d { } else { continue }; return }; e!",
        "a: do { do { _ = try c.bad; break a } catch { }; return }; d!"
    ])
    func jumps(_ code: String) throws {
        let skips = try Self.skips(code)
        #expect(skips.contains { $0.after == nil && $0.isCaught })
    }

    // The compiler adds the count of the `fallthrough` to that of the next
    // `case`, which starts on line 3 or, after two, on line 4.
    @Test("an error in a case that a fallthrough goes on from may have skipped a marker in the next", arguments: [
        ("_ = try a.bad; fallthrough\ndefault: c!", [nil]),
        ("_ = try a.bad; fallthrough\ncase 2: fallthrough\ndefault: c!", [nil]),
        ("do { _ = try a.bad } catch { }; fallthrough\ndefault: if b { return }; c!", [3]),
        ("do { _ = try a.bad } catch { }; fallthrough\ndefault: b ? 1 : c!", [3]),
        ("do { _ = try a.bad } catch { }; fallthrough\ndefault: let b = 1; _ = try c() + b!", [3]),
        ("do { _ = try a.bad } catch { }; fallthrough\ncase 2: if b { return }; fallthrough\ndefault: c!", [3]),
        ("do { _ = try a.bad } catch { }; if b { return }; fallthrough\ndefault: c!", [nil]),
        ("do { _ = try a.bad } catch { }; fallthrough\ndefault: c!", []),
        ("_ = try a.bad\ndefault: c!", []),
        ("_ = try a.bad; fallthrough\ncase 2: b\ndefault: c!", []),
        ("_ = try a.bad; fallthrough\ndefault: b { c! }", []),
        ("_ = try a.bad; fallthrough\ndefault: b ?? c!", [nil])
    ] as [(String, [Int?])])
    func fallsThrough(code: String, lines: [Int?]) throws {
        let bases = try MarkerBasisTests.bases("switch d { case 1: " + code + " }")
        let causes: [UncountedErrors.Cause] =
            if case .afterReads(let found) = try #require(bases.first) { found } else { [] }
        #expect(causes.map { cause -> Int? in
            guard case .through(.caught(_, after: let start), _) = cause else {
                return nil
            }
            return start.line
        } == lines)
        // It wasn't thrown when the `case` didn't run.
        #expect(causes.allSatisfy { cause in
            if case .through(_, let places) = cause { places.map(\.column) == [12] } else { false }
        })
    }

    // A `return` at the end takes all of the count.
    @Test("it isn't when all that could be counted too often ends in a return", arguments: [
        "do { return try a.bad } catch { }; if b { return }; c!",
        "do { return try a.bad } catch { if b { return } }; c!",
        "for a in b { do { return try c.bad } catch { } }; d!",
        "for a in b { do { _ = try c.bad } catch { continue }; return }; d!",
        "for a in b { do { _ = try c.bad } catch { }; return }; if d { return }; e!",
        "for a in b { do { _ = try c.bad } catch { }; if d { }; return }; e!",
        "for a in b { do { _ = try c.bad; break } catch { } }; d!",
        "if a { _ = try b.bad; return }; c!",
        "guard a else { _ = try b.bad; return }; c!",
        "for a in b { if c { _ = try d.bad; continue }; e! }",
        "switch a { case 1: _ = try b.bad; return\ndefault: break }; c!"
    ])
    func usedUp(_ code: String) throws {
        #expect(try MarkerBasisTests.bases(code) == [.region])
    }

    @Test("an error in a defer or an async let's value leaves neither", arguments: [
        "defer { do { _ = try a.bad } catch { } }; if b { return }; c!",
        "async let a = try b.bad; c!",
        "async let a = b.bad; c!",
        "if a { async let b = try c.bad }; d!"
    ])
    func stays(inside code: String) throws {
        #expect(try MarkerBasisTests.bases(code) == [.region])
    }

    // What could leave is caught, or on another way through the statement, or
    // on the only one.
    @Test("it isn't when nothing leaves after the do", arguments: [
        "do { _ = try a.bad } catch { }; do { try b() } catch { }; c!",
        "do { _ = try a.bad } catch { }; if b { do { throw c } catch { } }; d!",
        "do { _ = try a.bad } catch { do { try b() } catch { } }; c!",
        "do { do { _ = try a.bad } catch { throw b }; c() } catch { }; d!",
        "do { do { _ = try a.bad } catch { }; if b { throw c } } catch { }; d!",
        "do { do { _ = try a.bad } catch { }; guard b else { throw c } } catch { }; d!",
        "do { if b { return }; do { _ = try a.bad } catch { } }; c!",
        "if a { do { _ = try b.bad } catch { } } else { return }; c!",
        "if a { do { _ = try b.bad } catch { }; return }; c!",
        "switch a { case 1: do { _ = try b.bad } catch { }\ndefault: return }; c!",
        "for a in b { do { _ = try c.bad } catch { }; if d { continue } }; e!",
        "do { _ = try a.bad } catch { }; b(try? c() + (try d())); e!"
    ])
    func stays(_ code: String) throws {
        #expect(try MarkerBasisTests.bases(code) == [.region])
    }

    // Their columns are those of the end of the `do`, or of the `try`.
    @Test("a marker after a do is unsure once its region shows that something else was taken off", arguments: [
        ("do { _ = try a.bad } catch { }; if b { } else { c! }", 31),
        ("do { _ = try a.bad } catch { }; b ? 1 : c!", 31),
        ("do { _ = try a.bad } catch { }; guard b else { return }; c!", 31),
        ("do { _ = try a.bad } catch { }; do { if b { return }; c! }", 31),
        ("do { do { _ = try a.bad } catch { }; if b { throw c }; d! } catch { }", 36),
        ("do { _ = try a.bad } catch { }; let b = 1; try c(); b!", 31),
        ("do { _ = try a.bad } catch { }; let b = 1; _ = try c() + b!", 48),
        ("do { _ = try a.bad } catch { }; let b = 1; c(try? b!)", 46),
        ("do { _ = try a.bad } catch { }; return try b(try? c(d!))", 40)
    ])
    func takenOff(code: String, column: Int) throws {
        let causes = try Self.skips(code)
        #expect(causes.map(\.after) == [column])
        #expect(causes.map(\.isCaught) == [true])
    }

    @Test("a region that starts there or before shows nothing was, and one may show the error was counted")
    func ruledOut() {
        let place = { SourcePosition(line: 1, column: $0) }
        let isRuledOut = { (error: UncountedErrors.Cause, columns: [Range<Int>]) in
            let regions = columns.map { range in
                CoverageFileRegions.Entry(name: "$s3Lib", region: RegionFixture.region(range, 1))
            }
            return CoverageFileRegions(regions).rulesOut(.caught(error, after: place(20)), at: place(30))
        }

        #expect(isRuledOut(.certain, [1..<40]))
        #expect(isRuledOut(.certain, [1..<40, 20..<40]))
        #expect(isRuledOut(.certain, [1..<40, 21..<25]))
        #expect(isRuledOut(.certain, [1..<40, 21..<40]) == false)
        #expect(isRuledOut(.read(start: place(4), calls: [], end: place(10)), [1..<40, 21..<40]) == false)
        #expect(isRuledOut(.read(start: place(4), calls: [], end: place(10)), [1..<40, 10..<20, 21..<40]))
    }

    @Test("no error was caught when a region of its own says that no catch ran, or an #if left it out")
    func neverCaught() {
        let place = { SourcePosition(line: 1, column: $0) }
        let isRuledOut = { (counts: [(Range<Int>, Int64)], skipped: [Range<Int>]) in
            let regions = (counts.map { RegionFixture.region($0, $1) }
                + skipped.map { RegionFixture.region($0, 0, kind: CoverageRegion.skippedKind) })
                .map { CoverageFileRegions.Entry(name: "$s3Lib", region: $0) }
            let cause = UncountedErrors.Cause.through(.certain, places: [place(10), place(20)])
            return CoverageFileRegions(regions).rulesOut(cause, at: place(30))
        }

        #expect(isRuledOut([(1..<40, 1), (10..<15, 0), (20..<25, 0)], []))
        #expect(isRuledOut([(1..<40, 1), (10..<15, 0), (20..<25, 1)], []) == false)
        // As in a `defer`, whose `catch` has no region.
        #expect(isRuledOut([(1..<40, 1), (10..<15, 0)], []) == false)
        #expect(isRuledOut([(1..<40, 0)], []) == false)
        #expect(isRuledOut([(1..<40, 1), (10..<15, 0)], [18..<25]))
    }
}
