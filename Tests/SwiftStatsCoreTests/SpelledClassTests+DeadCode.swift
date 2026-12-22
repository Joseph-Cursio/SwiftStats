//
//  SpelledClassTests+DeadCode.swift
//  SwiftStatsCoreTests
//
//  The members of two Objective-C classes whose names differ only in
//  Unicode form, unused: each entry's USR is its own class's member's,
//  though `String`'s `==` reads the two as equal (issue 71).
//

@testable import SwiftStatsCore
import Testing

extension SpelledClassTests {
    @Test("""
        an unused method or property of one class covers that class's record alone, by its USR or its accessors'
        """, arguments: SpelledTypeTests.orders)
    func deadMembers(names: [String]) throws {
        let library = try SpelledClasses(first: names[0], second: names[1])
        defer { library.remove() }
        let rules = DeadCodeRules(scan: library.scan, index: library.coupling.deadCode)
        let files = Dictionary(uniqueKeysWithValues: library.scan.records.map { ($0.key, $0.file) })

        for (place, name) in names.enumerated() {
            let file = SpelledClasses.files[place]
            for (member, kind) in [("(im)same", "function.method.instance"), ("(py)size", "var.instance")] {
                let entry = SpelledTypes.unused(
                    "c:@M@Lib@objc(cs)" + name + member,
                    (kind: kind, name: member),
                    at: SourcePosition(line: 1, column: 1),
                    of: file,
                    ordinal: 1
                )
                #expect(rules.cover(of: entry).keys.map { files[$0] } == [file], "\(member)")
            }
        }
    }

    @Test("an unused method matches a record by the bytes of its USR, not by a USR equal to it as a String")
    func matchedMembers() {
        let usrs = [SpelledFacts.composed, SpelledFacts.decomposed].map { "c:@M@Lib@objc(cs)\($0)(im)same" }
        let declarations = usrs.enumerated().map { place, usr in
            DeadCodeDeclaration(
                run: .production,
                ordinal: place,
                hint: DeadCodeMapper.unusedHint,
                hintText: nil,
                kind: "function.method.instance",
                name: "same()",
                accessibility: "internal",
                attributes: [],
                modifiers: [],
                ids: [usr],
                modules: ["Lib"],
                entryClass: .production,
                file: SpelledClasses.files[place],
                line: 1,
                column: 1,
                place: .function,
                owner: nil,
                module: "Lib",
                strippedLines: nil
            )
        }
        let report = DeadCodeReport(
            version: "3.28.0",
            runs: [],
            declarations: declarations,
            records: [],
            dropped: [:],
            deadLines: [:]
        )

        for usr in usrs {
            let dead = DeadDeclarations(report, usrs: [SpelledName(usr)])
            #expect(dead.count(.matchedFunction) == 1 && dead.count(.unmatchedFunction) == 1)
        }
    }
}
