//
//  TestOnlyTargets.swift
//  SwiftStatsCore
//
//  The targets only test targets depend on, directly or through each other
//  (issue 183): mostly test helpers, whose code only tests should use, so
//  test-only production code and dead but tested (PRD §8) leave their
//  functions out. They keep the production role, since a real module that
//  no product offers yet looks the same in `Package.swift`; a report
//  therefore names them and doesn't call them test helpers. A target
//  without Swift files isn't stored, so a Swift library that only a C
//  target and tests depend on reads as one of these.
//

/// The targets only test targets depend on.
enum TestOnlyTargets {
    /// The SwiftPM type of a library target. A target of any other type is
    /// used without another target depending on it.
    private static let libraryType = "library"

    /// Their names among `targets`, with `libraryModules` the targets whose
    /// public API library products offer: every target but the test targets
    /// and those that a product, a target of another type than a library, or
    /// a library nothing depends on reaches. The last may be dead, but "only
    /// tests depend on it" would be false.
    static func names(in targets: [TargetSummary], libraryModules: Set<String>) -> Set<String> {
        let dependencies = Dictionary(targets.map { ($0.name, $0.dependencies) }) { first, _ in first }
        let used = Set(targets.flatMap(\.dependencies))
        let production = targets.filter { $0.isTest == false }
        let roots = production.filter { target in
            target.type != libraryType || libraryModules.contains(target.name) || used.contains(target.name) == false
        }
        var pending = roots.map(\.name)
        var reached = Set(pending)
        while let name = pending.popLast() {
            for dependency in dependencies[name, default: []] where reached.insert(dependency).inserted {
                pending.append(dependency)
            }
        }
        return Set(production.map(\.name)).subtracting(reached)
    }

    /// A funnel's term for the `count` functions in the targets `names`.
    static func term(_ count: Int, names: Set<String>) -> String {
        "\(count) in targets only test targets depend on" + (names.isEmpty ? "" : " (\(list(names)))")
    }

    /// `names` as a report writes them, in order.
    static func list(_ names: Set<String>) -> String {
        names.sorted(by: NFC.precedes).joined(separator: ", ")
    }
}
