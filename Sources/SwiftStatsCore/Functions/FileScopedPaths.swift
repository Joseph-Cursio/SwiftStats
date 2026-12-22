//
//  FileScopedPaths.swift
//  SwiftStatsCore
//
//  The dotted paths of one file's file-scoped types, told apart by their
//  bytes. Swift compiles `É` written as one scalar and `E` with a
//  combining accent as two names, which `String`'s `==` reads as equal, so
//  in a `Set<String>` a `private struct` of one would make a visible one
//  of the other file-scoped (issue 77).
//

/// The paths of file-scoped types, such as `Book` or `Outer.Inner`.
struct FileScopedPaths: Hashable, Sendable, ExpressibleByArrayLiteral {
    /// Each path's UTF-8 bytes.
    private var spelled: Set<[UInt8]>

    /// The paths `elements`.
    init(arrayLiteral elements: String...) {
        spelled = Set(elements.map { Array($0.utf8) })
    }

    /// Adds `path`.
    mutating func insert(_ path: String) {
        spelled.insert(Array(path.utf8))
    }

    /// Whether `path` is one of them, byte for byte.
    func contains(_ path: String) -> Bool {
        spelled.contains(Array(path.utf8))
    }
}
