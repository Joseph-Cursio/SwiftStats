//
//  ModuleNames.swift
//  SwiftStatsCore
//
//  The two names of each package target (M7b, design §1.2): SwiftCodeMetrics
//  is given C99 module names, since imports name C99 modules
//  (`import coupling_base`) and its package pass matches import names
//  against the scanned module names, and every package module name it
//  returns is mapped back to the target name SwiftStats stores. A name that
//  isn't a package module's C99 name (`Foundation`, another package's
//  module) is kept as it is, as M7's module edges keep a dependency's C99
//  name. SwiftPM rejects two targets with one C99 name, so the map is a
//  bijection; should a clash appear, the scan warns and the first target in
//  code point order keeps the name. The warnings only list, so they are in
//  NFC order, code point order breaking ties.
//

/// Target names and C99 module names, both ways round.
struct ModuleNames: Hashable, Sendable {
    /// Each target's C99 module name, by target name.
    private let c99ByTarget: [String: String]
    /// The target owning each package C99 module name.
    private let targetByC99: [String: String]
    /// A warning for each target whose C99 name an earlier target, in code
    /// point order, already has, sorted by message in NFC order with code
    /// point order breaking ties.
    let warnings: [ScanWarning]

    /// The names of `targets`, from each one's `name` and `c99name`.
    init(targets: [DescribedTarget]) {
        var byTarget: [String: String] = [:]
        var byC99: [String: String] = [:]
        var clashes: [ScanWarning] = []
        let ordered = targets.sorted { CodePointOrder.precedes($0.name, $1.name) }
        for target in ordered where byTarget[target.name] == nil {
            byTarget[target.name] = target.c99name
            if let first = byC99[target.c99name] {
                let message = "targets \(first) and \(target.name) share the C99 name \(target.c99name); "
                    + "coupling uses \(first)"
                clashes.append(ScanWarning(file: nil, message: message))
            } else {
                byC99[target.c99name] = target.name
            }
        }
        c99ByTarget = byTarget
        targetByC99 = byC99
        warnings = clashes.sorted { lhs, rhs in
            NFC.precedes(lhs.message, rhs.message)
                || !NFC.precedes(rhs.message, lhs.message) && CodePointOrder.precedes(lhs.message, rhs.message)
        }
    }

    /// The C99 module name of target `target`; for a name no target has,
    /// the one SwiftPM's rule gives it.
    func c99(of target: String) -> String {
        c99ByTarget[target] ?? C99Identifier.moduleName(of: target)
    }

    /// The target name of `module` when it is a package target's C99 module
    /// name, else `module` as it is.
    func target(of module: String) -> String {
        targetByC99[module] ?? module
    }
}
