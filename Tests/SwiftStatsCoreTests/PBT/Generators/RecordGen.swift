//
//  RecordGen.swift
//  SwiftStatsCoreTests
//
//  Structurally valid function records for P4.7 (design §3, §4.2): one to
//  five roots in one of two files, each maybe file-scoped, with up to three
//  children and each child up to two of its own (depth at most three), laid
//  out by `RecordCase`. Declarations come from small pools, so keys collide
//  often: roots across files and within one, a file-scoped root with a
//  non-scoped one that a collision renamed to the same key, and siblings
//  under one parent (the collector numbers same-named siblings ` #2`, but
//  `KeyCollisions.resolve` takes any records, and the pools hold a numbered
//  one too). Half the cases also open with a crowd: four one-line roots
//  of one declaration in one file, two of them file-scoped, each maybe on
//  the line of the one before. When one of each scope share a line and
//  each has a namesake of its scope on another line, round one renames
//  both to one `<key> @ <file>:<line>`, and round two adds the line and
//  column again: the file part and three location numbers (the four
//  location groups of PR 4's triage and of P4.7's example), all of which
//  the matching form must drop, and which the other roots alone gave in
//  0 of 8,000 cases (that triage). A record's body lines are drawn apart
//  from its body hash, so one hash comes with one body line and with
//  several (decision U7 settled whose body lines the matcher reads: both
//  sides'). Every decision shrinks toward no crowd, the first file, the
//  first declaration, no scope, the first hash, one body line, a line of
//  its own and no children, so a failure shrinks toward fewer, plainer
//  records.
//

import PropertyBased
@testable import SwiftStatsCore

/// Generators of structurally valid function records.
enum RecordGen {
    /// The records' module.
    static let module = "Lib"
    /// The files roots are drawn from, simplest first.
    static let files = ["Sources/Lib/Shelf.swift", "Sources/Lib/Store.swift"]
    /// The marker before a file-scoped key's file (PRD §6.1).
    static let fileMarker = " @ "
    /// The separator before a nested record's own segment (PRD §6.1).
    static let segmentSeparator = " / "
    /// The columns each depth indents a record's first line by.
    static let indentWidth = 4
    /// The columns between a record and the sibling it shares a line with.
    static let lineGap = 2
    /// The columns a one-line record spans past its start.
    static let width = 12
    /// The depth of the deepest records, whose pool any deeper draft
    /// takes: roots are at 0 (design §3: depth at most three).
    static let deepest = 2

    /// How many roots a case draws besides its crowd (assumed: enough for
    /// collisions across two files and within one; with at most 3 children
    /// of at most 2 children each, at most 50 records, 54 with a crowd, so
    /// a shrink stays short, D7).
    static let rootCount = 1...5
    /// How many roots a crowd holds (forced: two of each scope, the fewest
    /// that give three location numbers after the file part).
    static let crowdSize = 4
    /// Which of a crowd's roots are file-scoped (`F`) and which not (`o`):
    /// each of the six ways to pick two of four, those with the most line
    /// sharings that give three location numbers first (4 of the 8 for the
    /// alternating ones, 3 for one of each scope at both ends, 1 for two of
    /// a scope together).
    static let crowdScopes = ["oFoF", "FoFo", "oFFo", "FooF", "ooFF", "FFoo"].map { $0.map { $0 == "F" } }
    /// The index in `bodyLineCounts` of one body line, which every crowd
    /// root draws, so it fits on one line whatever its body hash.
    static let oneBodyLine = 0
    /// How many children a root draws (assumed: three, so two siblings can
    /// collide and a third tell them apart or not).
    static let childCount = 0...3
    /// How many children a child draws (assumed).
    static let grandchildCount = 0...2
    /// The extra draws that go to a root's first declaration, so about
    /// half the roots are `func run()` and roots collide across files and
    /// with a file-scoped twin often enough for P4.7 to require it (the
    /// meta-test measures the rates).
    static let rootBias = 4
    /// The extra draws that go to a child's first declaration, so siblings
    /// collide often, on one line too.
    static let childBias = 2

    /// The roots' declarations: two overloads, a member of a type, an
    /// initialiser, and one under a condition.
    static let rootDeclarations = [
        RecordDeclaration(text: "func run()", name: "run", kind: .function, parameterCount: 0, condition: nil),
        RecordDeclaration(
            text: "func put(_: Int) -> Int", name: "put", kind: .function, parameterCount: 1, condition: nil
        ),
        RecordDeclaration(text: "Shelf::func run()", name: "run", kind: .function, parameterCount: 0, condition: nil),
        RecordDeclaration(
            text: "init(count: Int)", name: "init", kind: .initializer, parameterCount: 1, condition: nil
        ),
        RecordDeclaration(
            text: "func run() #if DEBUG", name: "run", kind: .function, parameterCount: 0, condition: "DEBUG"
        )
    ]
    /// The children's declarations: two overloads and a numbered sibling.
    static let childDeclarations = [
        RecordDeclaration(text: "func help()", name: "help", kind: .function, parameterCount: 0, condition: nil),
        RecordDeclaration(text: "func help(_: Int)", name: "help", kind: .function, parameterCount: 1, condition: nil),
        RecordDeclaration(text: "func help() #2", name: "help", kind: .function, parameterCount: 0, condition: nil)
    ]
    /// The grandchildren's declarations: two overloads.
    static let grandchildDeclarations = [
        RecordDeclaration(text: "func deep()", name: "deep", kind: .function, parameterCount: 0, condition: nil),
        RecordDeclaration(text: "func deep(_: Int)", name: "deep", kind: .function, parameterCount: 1, condition: nil)
    ]
    /// The body hashes.
    static let bodyHashes = ["0a0a0a0a0a0a0a0a", "1b1b1b1b1b1b1b1b", "2c2c2c2c2c2c2c2c", "3d3d3d3d3d3d3d3d"]
    /// The most body lines a record draws (assumed).
    static let mostBodyLines = 3
    /// The body lines a record draws, by index, apart from its hash: one,
    /// one again, then two up to `mostBodyLines` (assumed: one line half
    /// the time, as the hashes gave before decision U7, so about half the
    /// leaves fit on one line).
    static let bodyLineCounts = [1] + Array(1...mostBodyLines)

    /// What the meta-test and P4.7's tally count when no key is shared.
    static let uniqueKeys = "keys unique"
    /// What they count when some key is shared.
    static let sharedKey = "a key shared"
    /// What they count when a shared key's members are in two files.
    static let acrossFiles = "a key shared across files"
    /// What they count when a shared key names its file.
    static let fileScopedShared = "a file-scoped key shared"
    /// What they count when a shared key is nested under a file-scoped
    /// one: B11's case.
    static let nestedUnderFile = "children of a file-scoped parent sharing a key"
    /// What they count when two members of a shared key start on one line.
    static let oneLine = "members of a shared key on one line"
    /// What they count when a shared key's member has children, whose keys
    /// must follow.
    static let withChildren = "a member of a shared key with children"
    /// What they count when two roots, one outside a file scope and its
    /// file-scoped twin, start on one line and each has a namesake of its
    /// own key in the file on another line, so their keys end in three
    /// location numbers after the file part (`hasTwiceRenamedTwins`).
    static let twiceRenamedTwins = "twins on one line renamed twice, to three location numbers"

    /// Draws `true` or `false`, shrinking toward `false`.
    static let flag = Gen<Int>.value(in: 0...1).map { $0 == 1 }

    /// A record of depth three, with no children.
    static let grandchildren = zip(
        Gen<Int>.value(in: grandchildDeclarations.indices),
        Gen<Int>.value(in: bodyHashes.indices),
        Gen<Int>.value(in: bodyLineCounts.indices),
        flag
    )
    .map { declaration, hash, lines, sharesLine in
        RecordDraft(declaration: declaration, hash: hash, lines: lines, sharesLine: sharesLine, children: [])
    }

    /// A record of depth two, with its children.
    static let children = zip(
        index(below: childDeclarations.count, extra: childBias),
        Gen<Int>.value(in: bodyHashes.indices),
        Gen<Int>.value(in: bodyLineCounts.indices),
        flag,
        grandchildren.array(of: grandchildCount)
    )
    .map { declaration, hash, lines, sharesLine, nested in
        RecordDraft(declaration: declaration, hash: hash, lines: lines, sharesLine: sharesLine, children: nested)
    }

    /// A root, with its children.
    static let roots = zip(
        Gen<Int>.value(in: files.indices),
        index(below: rootDeclarations.count, extra: rootBias),
        flag,
        Gen<Int>.value(in: bodyHashes.indices),
        Gen<Int>.value(in: bodyLineCounts.indices),
        flag,
        children.array(of: childCount)
    )
    .map { file, declaration, isFileScoped, hash, lines, sharesLine, nested in
        RecordDraft(
            file: file,
            declaration: declaration,
            isFileScoped: isFileScoped,
            hash: hash,
            lines: lines,
            sharesLine: sharesLine,
            children: nested
        )
    }

    /// A crowd root's body hash and whether it goes on the line of the
    /// crowd root before it.
    static let crowdRoots = zip(Gen<Int>.value(in: bodyHashes.indices), flag).map { hash, sharesLine in
        (hash: hash, sharesLine: sharesLine)
    }

    /// A crowd, as the header describes, or none: drawn in half the cases.
    static let crowds = zip(
        flag,
        Gen<Int>.value(in: files.indices),
        Gen<Int>.value(in: rootDeclarations.indices),
        Gen<Int>.value(in: crowdScopes.indices),
        crowdRoots.array(of: crowdSize)
    )
    .map { isDrawn, file, declaration, scopes, crowd in
        guard isDrawn else {
            return [RecordDraft]()
        }
        return crowd.enumerated().map { index, root in
            RecordDraft(
                file: file,
                declaration: declaration,
                isFileScoped: crowdScopes[scopes][index],
                hash: root.hash,
                lines: oneBodyLine,
                sharesLine: root.sharesLine,
                children: []
            )
        }
    }

    /// Structurally valid records: a crowd or none, then the other roots.
    static let cases = zip(crowds, roots.array(of: rootCount)).map { crowd, drafts in
        RecordCase(drafts: crowd + drafts)
    }

    /// An index below `count`, drawn with `extra` more draws going to 0, so
    /// it shrinks toward 0 too.
    static func index(below count: Int, extra: Int) -> Generator<Int, Shrink.Integer<Int>> {
        Gen<Int>.value(in: 0...(count - 1 + extra)).map { max(0, $0 - extra) }
    }

    /// The declaration `index` (taken modulo the pool's size) of the pool
    /// for `depth`: roots at 0, children at 1, deeper records at `deepest`.
    static func declaration(_ index: Int, depth: Int) -> RecordDeclaration {
        let pool = [rootDeclarations, childDeclarations, grandchildDeclarations][min(depth, deepest)]
        return pool[index % pool.count]
    }

    /// The body hash `index` (taken modulo the count) names.
    static func bodyHash(of index: Int) -> String {
        bodyHashes[index % bodyHashes.count]
    }

    /// The body lines `index` (taken modulo the count) names.
    static func bodyLines(of index: Int) -> Int {
        bodyLineCounts[index % bodyLineCounts.count]
    }

    /// The keys more than one record of `records` holds, each with its
    /// holders' indices, in key order.
    static func sharedKeys(of records: [FunctionRecord]) -> [(key: String, members: [Int])] {
        Dictionary(grouping: records.indices) { records[$0].key }
            .filter { $0.value.count > 1 }
            .sorted { $0.key < $1.key }
            .map { (key: $0.key, members: $0.value) }
    }

    /// The classes `input` falls in, for the meta-test and P4.7's tally.
    static func labels(of input: RecordCase) -> [String] {
        let records = input.records
        let shared = sharedKeys(of: records)
        guard shared.isEmpty == false else {
            return [uniqueKeys]
        }
        let hasChildren = Set(input.parents.compactMap(\.self))
        let classes = [
            (true, sharedKey),
            (shared.contains { Set($0.members.map { records[$0].file }).count > 1 }, acrossFiles),
            (shared.contains { $0.key.contains(fileMarker) }, fileScopedShared),
            (shared.contains { group in
                guard let marker = group.key.range(of: fileMarker) else {
                    return false
                }
                return group.key[marker.upperBound...].contains(segmentSeparator)
            }, nestedUnderFile),
            (shared.contains { group in
                let places = group.members.map { "\(records[$0].file):\(records[$0].range.start.line)" }
                return Set(places).count < places.count
            }, oneLine),
            (shared.contains { $0.members.contains(where: hasChildren.contains) }, withChildren),
            (hasTwiceRenamedTwins(input), twiceRenamedTwins)
        ]
        return classes.filter(\.0).map(\.1).sorted()
    }

    /// Whether some root of `input` outside a file scope and a file-scoped
    /// root of the same declaration, its twin, start on one line of one
    /// file, and each has a root of its own key in that file on another
    /// line and none on its line besides itself. Round one then gives both
    /// `<key> @ <file>:<line>` (the line, since a namesake shares the file;
    /// no column, since none shares the line), so they collide again, and
    /// round two adds `:<line>:<column>`: three location numbers after the
    /// file part. Read from the input alone, so a resolver's defect can't
    /// hide the case; `RecordGenTests` checks it against the resolution.
    static func hasTwiceRenamedTwins(_ input: RecordCase) -> Bool {
        let rootRecords = input.records.indices.filter { input.parents[$0] == nil }.map { input.records[$0] }
        return rootRecords.contains { root in
            guard root.key.contains(fileMarker) == false else {
                return false
            }
            let line = root.range.start.line
            return [root.key, root.key + fileMarker + root.file].allSatisfy { key in
                let starts = rootRecords.filter { $0.key == key && $0.file == root.file }.map(\.range.start.line)
                return starts.filter { $0 == line }.count == 1 && starts.contains { $0 != line }
            }
        }
    }
}
