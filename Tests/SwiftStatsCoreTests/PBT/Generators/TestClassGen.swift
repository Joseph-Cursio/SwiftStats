//
//  TestClassGen.swift
//  SwiftStatsCoreTests
//
//  Test targets for the test case class property (`TestClassDraft`): one
//  to three files of one to four class declarations, each a pool name,
//  at the top or in one of two enums, with one of the superclasses, a
//  pool name, or no inheritance clause. Every choice shrinks toward one
//  file of one top-level `class Probe: XCTestCase {}`.
//

import PropertyBased

/// Generators of test targets' class declarations.
enum TestClassGen {
    /// The simple names classes are declared with.
    static let names = ["Probe", "Base", "Deep", "Case"]
    /// Where a class may be declared: at the top, or in an enum.
    static let enclosings: [String?] = [nil, "Alpha", "Beta"]
    /// The superclasses that aren't pool names, then no clause (nil).
    static let roots: [String?] = ["XCTestCase", "XCTest.XCTestCase", "NSObject", nil]
    /// How many files a target has.
    static let fileCount = 1...3
    /// How many classes a file declares.
    static let declarationCount = 1...4

    /// A declaration: its name, enclosing enum, and superclass.
    static let declaration = zip(
        Pick.element(of: names),
        Pick.element(of: enclosings),
        Pick.element(of: roots + names.map(Optional.some))
    )
    .map { name, enclosing, superclass in
        TestClassDraft.Declaration(name: name, enclosing: enclosing, superclass: superclass)
    }

    /// A test target's files.
    static let targets = declaration.array(of: declarationCount).array(of: fileCount).map(TestClassDraft.init)
}
