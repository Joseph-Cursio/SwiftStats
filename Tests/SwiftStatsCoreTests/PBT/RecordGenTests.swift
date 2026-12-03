import PropertyBased
@testable import SwiftStatsCore
import Testing

/// What P4.7 draws (design §3, D14): records built from drafts as laid out
/// and keyed, structurally valid for every draw, and, from a fixed seed,
/// how often a case reaches each class. The counts hold under this
/// engine's generator code and this standard library; a change to either,
/// or to a pool or range in `RecordGen`, redraws them.
@Suite("Record generator")
struct RecordGenTests {
    /// The cases each meta-test draws: D14's thousand, since a case is
    /// built from decisions alone.
    static let draws = 1_000

    /// A private root with two children of one declaration, the first with
    /// a child of its own and the second sharing the line of a third, then
    /// a root in the other file.
    static let drafts = [
        RecordDraft(file: 0, declaration: 0, isFileScoped: true, hash: 3, sharesLine: false, children: [
            RecordDraft(declaration: 0, hash: 0, sharesLine: false, children: [
                RecordDraft(declaration: 1, hash: 1, sharesLine: false, children: [])
            ]),
            RecordDraft(declaration: 1, hash: 0, sharesLine: false, children: []),
            RecordDraft(declaration: 0, hash: 1, sharesLine: true, children: [])
        ]),
        RecordDraft(file: 1, declaration: 4, isFileScoped: false, hash: 2, sharesLine: true, children: [])
    ]

    /// What breaks structural validity in `input`: a child outside its
    /// parent's range or not keyed under it, overlapping siblings, two
    /// starts at one place in a file, a key naming another file, a depth
    /// past three, body lines past the lines a range holds.
    static func structuralProblems(of input: RecordCase) -> [String] {
        let records = input.records
        var problems: [String] = []
        var starts = Set<String>()
        for (index, record) in records.enumerated() {
            let start = "\(record.file):\(record.range.start.line):\(record.range.start.column)"
            if starts.insert(start).inserted == false {
                problems.append("two records start at \(start)")
            }
            if let marker = record.key.range(of: RecordGen.fileMarker),
               record.key[marker.upperBound...].hasPrefix(record.file) == false {
                problems.append("\(record.key) names another file than \(record.file)")
            }
            if record.key.components(separatedBy: RecordGen.segmentSeparator).count > 3 {
                problems.append("\(record.key) is deeper than three")
            }
            let lines = record.range.end.line - record.range.start.line + 1
            if lines == 1 ? record.bodyLines != 1 : record.bodyLines > lines - 2 {
                problems.append("\(record.key) has \(record.bodyLines) body lines in \(lines) lines")
            }
            guard let parent = input.parents[index] else {
                continue
            }
            let outer = records[parent]
            if outer.file != record.file || outer.range.start.line >= record.range.start.line
                || outer.range.end.line <= record.range.end.line {
                problems.append("\(record.key) lies outside its parent's lines")
            }
            if record.parentKey != outer.key || record.key.hasPrefix(outer.key + RecordGen.segmentSeparator) == false {
                problems.append("\(record.key) isn't keyed under \(outer.key)")
            }
        }
        for parent in Set(input.parents.compactMap(\.self)) {
            let siblings = input.parents.indices.filter { input.parents[$0] == parent }.map { records[$0].range }
            for (first, second) in zip(siblings, siblings.dropFirst()) where second.start <= first.end {
                problems.append("siblings overlap at \(second.start.line):\(second.start.column)")
            }
        }
        return problems
    }

    /// How many `:number` groups follow the first ` @ <file>` in
    /// `record`'s key: the location numbers a matching form must drop there.
    static func locationNumbers(of record: FunctionRecord) -> Int {
        guard let marker = record.key.range(of: RecordGen.fileMarker + record.file) else {
            return 0
        }
        var rest = record.key[marker.upperBound...]
        var count = 0
        while rest.first == ":" {
            let digits = rest.dropFirst().prefix { $0.isASCII && $0.isNumber }
            guard digits.isEmpty == false else {
                break
            }
            rest = rest.dropFirst(1 + digits.count)
            count += 1
        }
        return count
    }

    @Test("drafts become keyed records laid out top down, a shared line two columns after its sibling")
    func layout() {
        let input = RecordCase(drafts: Self.drafts)
        let root = "Lib::func run() @ Sources/Lib/Shelf.swift"
        let places = input.records.map { record in
            let range = record.range
            return "\(range.start.line):\(range.start.column)-\(range.end.line):\(range.end.column)"
        }

        #expect(input.records.map(\.key) == [
            root,
            root + " / func help()",
            root + " / func help() / func deep(_: Int)",
            root + " / func help(_: Int)",
            root + " / func help()",
            "Lib::func run() #if DEBUG"
        ])
        #expect(places == ["1:1-6:2", "2:5-4:6", "3:9-3:21", "5:5-5:17", "5:19-5:31", "1:1-4:2"])
        #expect(input.parents == [nil, 0, 1, 0, 0, nil])
        #expect(input.records.map(\.parentKey) == [nil, root, root + " / func help()", root, root, nil])
        #expect(input.records.map(\.access) == [.private, .local, .local, .local, .local, .internal])
        #expect(input.records.map(\.ifConfig) == [nil, nil, nil, nil, nil, "DEBUG"])
        #expect(input.records.map(\.bodyLines) == [3, 1, 1, 1, 1, 2])
        #expect(RecordGen.labels(of: input) == [
            RecordGen.sharedKey, RecordGen.nestedUnderFile, RecordGen.fileScopedShared, RecordGen.withChildren
        ].sorted())
    }

    @Test("twins on one line, each with a namesake of its scope on another line, are read as renamed twice")
    func twiceRenamedTwinsRead() {
        let crowd = FunctionIdentityPBT.fourRootDrafts
        let alone = Array(crowd.dropLast())
        let input = RecordCase(drafts: crowd)

        #expect(RecordGen.hasTwiceRenamedTwins(input))
        #expect(KeyCollisions.resolve(input.records).records.map { Self.locationNumbers(of: $0) } == [3, 3, 1, 1])
        #expect(RecordGen.hasTwiceRenamedTwins(RecordCase(drafts: alone)) == false)
        #expect(KeyCollisions.resolve(RecordCase(drafts: alone).records).records.map { Self.locationNumbers(of: $0) }
            == [1, 0, 1])
    }

    @Test("""
        every draw is structurally valid: nested ranges, distinct starts, its own file; each hash comes with one \
        body line and with several
        """)
    func structure() throws {
        var random = Xoshiro(seed: (5, 6, 7, 8))
        var linesByHash: [String: Set<Int>] = [:]
        var problems: [String] = []
        for _ in 0..<Self.draws {
            let input = try RecordGen.cases.run(using: &random, limit: 1)
            problems += Self.structuralProblems(of: input)
            for record in input.records {
                linesByHash[record.bodyHash, default: []].insert(record.bodyLines)
            }
        }

        #expect(problems.isEmpty, "\(problems.prefix(3))")
        #expect(linesByHash.values.allSatisfy { $0.contains(1) && $0.contains { $0 > 1 } }, "\(linesByHash)")
        #expect(linesByHash.count == RecordGen.bodyHashes.count)
    }

    @Test("the classes of a thousand draws from a fixed seed, twins renamed twice where resolving gives three numbers")
    func classes() throws {
        var random = Xoshiro(seed: (1, 2, 3, 4))
        var counts: [String: Int] = [:]
        var misread: [String] = []
        for _ in 0..<Self.draws {
            let input = try RecordGen.cases.run(using: &random, limit: 1)
            let resolved = KeyCollisions.resolve(input.records)
            for label in FunctionIdentityPBT.collisionLabels(of: input, warnings: resolved.warnings) {
                counts[label, default: 0] += 1
            }
            let reached = resolved.records.contains { Self.locationNumbers(of: $0) > 2 }
            if reached != RecordGen.hasTwiceRenamedTwins(input) {
                misread.append(input.testDescription)
            }
        }

        #expect(misread.isEmpty, "\(misread.count) misread, first: \(misread.prefix(1))")

        #expect(counts == [
            FunctionIdentityPBT.laterRound: 542,
            RecordGen.acrossFiles: 185,
            RecordGen.fileScopedShared: 747,
            RecordGen.nestedUnderFile: 503,
            RecordGen.oneLine: 357,
            RecordGen.sharedKey: 886,
            RecordGen.twiceRenamedTwins: 164,
            RecordGen.uniqueKeys: 114,
            RecordGen.withChildren: 710
        ])
    }
}
