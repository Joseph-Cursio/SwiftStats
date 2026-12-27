//
//  TopLevelEntry.swift
//  SwiftStatsCore
//
//  The names the coverage gives an executable's top-level code (M5).
//

/// The names of the entries of top-level code.
enum TopLevelEntry {
    /// Those any executable's can have. Top-level code that uses `await`
    /// is in `async_Main`, whatever its module; `<module>_main` only starts
    /// it and isn't instrumented.
    static let shared = ["main", "async_Main"]

    /// The one only `module`'s executable has.
    static func own(of module: String) -> String {
        C99Identifier.moduleName(of: module) + "_main"
    }

    /// Whether `name` is an entry `module`'s executable can have.
    static func isEntry(_ name: String, of module: String) -> Bool {
        name == own(of: module) || shared.contains(name)
    }
}
