//
//  TestClassDraft.swift
//  SwiftStatsCoreTests
//
//  The class declarations of a test target's files as the test case class
//  property draws them (`TestCaseClassIndex`, design B37, decision U23):
//  one to three files of one to four `class N: S {}` each, `N` a simple
//  name from a pool of four, at the top or nested in `enum Alpha` or
//  `enum Beta` (so one simple name is declared more than once), and `S`
//  one of `XCTestCase`, `XCTest.XCTestCase`, `NSObject` or a pool name
//  (so chains and cycles come up), or no inheritance clause at all. The
//  expected names come from the draft: a graph from each simple name to
//  the simple names of every superclass declared for it, and a name is a
//  test case class when the graph's closure takes it to `XCTestCase`,
//  computed by iterating to a fixed point rather than by a walk.
//

import Testing

/// A test target's class declarations, drafted.
struct TestClassDraft: Sendable, CustomTestStringConvertible {
    /// One class declaration.
    struct Declaration: Sendable {
        /// Its simple name.
        let name: String
        /// The enum it is nested in, or nil.
        let enclosing: String?
        /// Its superclass as written, or nil for no inheritance clause.
        let superclass: String?

        /// The declaration written out, on one line.
        var text: String {
            let declaration = "class \(name)\(superclass.map { ": " + $0 } ?? "") {}"
            return enclosing.map { "enum \($0) { \(declaration) }" } ?? declaration
        }
    }

    /// The root every test case class descends from.
    static let root = "XCTestCase"

    /// Each file's declarations, in order.
    let files: [[Declaration]]

    /// Each file's source.
    var sources: [String] {
        files.map { declarations in declarations.map { $0.text + "\n" }.joined() }
    }

    /// Each declared simple name with an inheritance clause, and the
    /// simple names of every superclass declared for it.
    var graph: [String: Set<String>] {
        var edges: [String: Set<String>] = [:]
        for declaration in files.joined() {
            guard let superclass = declaration.superclass else {
                continue
            }
            let simple = superclass.split(separator: ".").last.map(String.init) ?? superclass
            edges[declaration.name, default: []].insert(simple)
        }
        return edges
    }

    /// The names whose closure of superclasses holds `XCTestCase`.
    var expected: Set<String> {
        let edges = graph
        return Set(edges.keys.filter { closure(of: $0, in: edges).contains(Self.root) })
    }

    /// The files' sources, in ASCII.
    var testDescription: String {
        PBTTrace.ascii("files \(sources.map(\.debugDescription).joined(separator: ", "))")
    }

    /// Every name `edges` take `name` to in one step or more, by widening
    /// the set until a step adds nothing.
    func closure(of name: String, in edges: [String: Set<String>]) -> Set<String> {
        var reached = edges[name] ?? []
        while true {
            let wider = reached.union(reached.flatMap { edges[$0] ?? [] })
            if wider == reached {
                return reached
            }
            reached = wider
        }
    }
}
