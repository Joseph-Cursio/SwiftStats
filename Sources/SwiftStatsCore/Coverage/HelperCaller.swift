//
//  HelperCaller.swift
//  SwiftStatsCore
//
//  Where a call to a test helper is written (M5, `TestHelperExpansion`):
//  the caller's test target and file, and the types whose members it can
//  call bare or on `self` / `Self`. Those are the types around it, its own
//  and those enclosing it (Swift's unqualified lookup finds an enclosing
//  type's static members), and the types each of those inherits from in
//  the target, followed through the target's types by simple name (an
//  `XCTestCase` subclass reaches its base class's helpers).
//

/// Where a call to a test helper is written.
struct HelperCaller {
    /// The caller's test target.
    let module: String
    /// The caller's file.
    let file: String
    /// The names, without backticks, of the types and extensions around it,
    /// outermost first; empty at top level.
    let typePath: [String]
    /// The simple names, without backticks, of the types whose members it
    /// calls bare or on `self` / `Self`.
    let types: Set<String>

    /// The caller declared by `record`, in the test target `target`.
    init(_ record: FunctionRecord, target: HelperTarget) {
        self.init(
            module: record.module,
            file: record.file,
            typePath: record.typePath.map(TypePathMatch.components(of:)) ?? [],
            target: target
        )
    }

    /// The caller in the file at `file`, inside the types `typePath` names,
    /// outermost first, in the test target `target` called `module`.
    init(module: String, file: String, typePath: [String], target: HelperTarget) {
        self.module = module
        self.file = file
        self.typePath = typePath
        var reached = Set<String>()
        var pending = typePath
        while let name = pending.popLast() {
            guard reached.insert(name).inserted else {
                continue
            }
            pending += target.inherited[name] ?? []
        }
        types = reached
    }
}
