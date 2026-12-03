//
//  TestCaseClassIndex.swift
//  SwiftStatsCore
//
//  Finds the classes in a test target that descend from `XCTestCase`, even
//  through an intermediate base class declared in another file of the same
//  target, so their `test…` methods are recognised as tests. Classes are
//  known by their simple name, and a name is a test case class when any
//  class declared with it reaches `XCTestCase` (decided 2026-12-01), so
//  `Alpha.Probe: XCTestCase` and `Beta.Probe: NSObject` make `Probe` one,
//  whatever order the files are walked in.
//

import SwiftSyntax

/// Finds `XCTestCase` subclasses across one target's files.
final class TestCaseClassIndex: SyntaxVisitor {
    /// The first inherited types of every class declared with each bare
    /// name: one entry per distinct superclass, so no declaration of a
    /// name hides another's.
    private var superclassesOf: [String: Set<String>] = [:]

    /// Creates an empty index.
    init() {
        super.init(viewMode: .sourceAccurate)
    }

    /// Names of classes in `trees` that descend from `XCTestCase`: a name
    /// counts when any class declared with it does, so the set doesn't
    /// depend on the order of `trees`.
    static func testCaseClasses(in trees: [SourceFileSyntax]) -> Set<String> {
        let index = Self()
        for tree in trees {
            index.walk(tree)
        }
        return index.descendants(of: "XCTestCase")
    }

    override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
        if let first = node.inheritanceClause?.inheritedTypes.first {
            let rendered = CanonicalText.render(first.type)
            let superclass = rendered.split(separator: ".").last.map(String.init) ?? rendered
            superclassesOf[node.name.text, default: []].insert(superclass)
        }
        return .visitChildren
    }

    /// Classes some chain of whose superclasses reaches `root`.
    private func descendants(of root: String) -> Set<String> {
        Set(superclassesOf.keys.filter { reaches(root, from: $0) })
    }

    /// Whether some chain of superclasses leads from `name` to `root`,
    /// following every superclass declared for each name on the way. A
    /// name is visited once, so a cycle of superclasses ends the walk; as
    /// `name` is visited first, `root` itself is never its own descendant.
    private func reaches(_ root: String, from name: String) -> Bool {
        var pending = Array(superclassesOf[name] ?? [])
        var visited: Set<String> = [name]
        while let next = pending.popLast() {
            guard visited.insert(next).inserted else {
                continue
            }
            if next == root {
                return true
            }
            pending.append(contentsOf: superclassesOf[next] ?? [])
        }
        return false
    }

    deinit {
        // Nothing to release beyond stored properties.
    }
}
