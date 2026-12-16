//
//  CopyFiles.swift
//  SwiftStatsCoreTests
//
//  Clone copies a test adds and edits one at a time: each is one function
//  in a file of its own, so a commit can create, change or move one copy
//  without touching another.
//

/// Copies of one function, each in its own file.
enum CopyFiles {
    /// The lines the function covers in its file: all of it.
    static let lines = 1...4
    /// The mass of a class when a test doesn't set one.
    private static let mass = 30

    /// The file holding the copy `name`.
    static func path(_ name: String) -> String {
        "Sources/Lib/\(name.capitalized).swift"
    }

    /// The files of the copies `names`, each function adding `tweak`.
    static func files(_ names: [String], tweak: Int) -> [String: String] {
        Dictionary(uniqueKeysWithValues: names.map { name in
            let source = """
            func \(name)(_ value: Int) -> Int {
                let doubled = value * 2
                return doubled + \(tweak)
            }

            """
            return (path(name), source)
        })
    }

    /// The subtree class of the copies `names`.
    static func cloneClass(_ names: [String]) -> FakeClone {
        cloneClass(names, run: "default", mass: mass)
    }

    /// The class of the copies `names`, as the run `run` reports it.
    static func cloneClass(_ names: [String], run: String, mass: Int) -> FakeClone {
        FakeClone(run: run, mass: mass, spans: names.map { (path($0), lines) })
    }
}
