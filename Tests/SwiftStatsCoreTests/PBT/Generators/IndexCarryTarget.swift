//
//  IndexCarryTarget.swift
//  SwiftStatsCoreTests
//
//  The records of the index carry model's package (`IndexCarryBase`) the
//  index carry catalogue perturbs, by key: records of each kind the carry
//  compares (a method of a type, a function local to it, free functions,
//  accessors, a method of a file-scoped type, records of the test target),
//  and the records an added one copies. The carry checks a held key's
//  fields in order (gone, file, span, family, type), so two compared
//  perturbations of one set touch one record only to change two of its
//  fields, one pair for each two fields checked one after the other:
//  `alpha()`'s file and span, `inner()`'s span and family, `peek()`'s
//  family and owning type's file, and `open()`'s span and owning type.
//

@testable import SwiftStatsCore

/// A record of the index carry model's package.
enum IndexCarryTarget: CaseIterable, Sendable {
    /// `alpha()` in `More.swift`, a free function.
    case alpha
    /// `Alpha.area()` in `Shapes.swift`, a method, which `peek()` is
    /// nested in by a perturbation.
    case area
    /// `delta(_:)` in `More.swift`, whose label a rename changes.
    case delta
    /// `gamma()` in `More.swift`.
    case gamma
    /// `inner()`, local to `Box.open()` and so in its family.
    case inner
    /// `Box.open()` in `Lib.swift`, whose family the held index's family
    /// references name.
    case open
    /// `Hidden.peek()`, a method of a file-scoped type.
    case peek
    /// The setter of `Alpha.size`, an accessor.
    case sizeSetter
    /// `testOne()`, a record of the test target.
    case testOne
    /// `testTwo()`, a record of the test target.
    case testTwo
    /// `two()` in `Lib.swift`.
    case two

    /// The target's key.
    var key: String {
        switch self {
        case .alpha:
            return "Lib::func alpha() -> Int"

        case .area:
            return "Lib::Alpha::func area() -> Int"

        case .delta:
            return "Lib::func delta(_: Int) -> Int"

        case .gamma:
            return "Lib::func gamma() -> Int"

        case .inner:
            return "Lib::Box::func open() -> Int / func inner() -> Int"

        case .open:
            return "Lib::Box::func open() -> Int"

        case .peek:
            return "Lib::Hidden::func peek() -> Int @ Sources/Lib/Shapes.swift"

        case .sizeSetter:
            return "Lib::Alpha::var size: Int { set }"

        case .testOne:
            return "LibTests::func testOne()"

        case .testTwo:
            return "LibTests::func testTwo()"

        case .two:
            return "Lib::func two()"
        }
    }

    /// Whether `record` is this target.
    func matches(_ record: FunctionRecord) -> Bool {
        record.key == key
    }
}
