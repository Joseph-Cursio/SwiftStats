//
//  ModuleCouplingMapper.swift
//  SwiftStatsCore
//
//  The module side of the syntax coupling (M7b, design §2.5): each
//  target's import pairs, from every `import` SwiftCodeMetrics read,
//  self-imports and the implicit modules included, deduplicated by (from,
//  to) with every fact counted; its unresolved extensions; and its module
//  values from the package pass, with the number of its import pairs.
//  Every package module is named by its target (design §1.2); any other
//  module keeps the name it is imported by. Pairs and extensions are listed
//  by their texts in NFC order, code point order breaking ties.
//

import SwiftCodeMetrics

/// Maps SwiftCodeMetrics' imports and module coupling.
enum ModuleCouplingMapper {
    /// Every target's import pairs in `syntax`, named by `names`, by
    /// importing target, then imported module.
    static func moduleEdges(of syntax: PackageSyntax, names: ModuleNames) -> [SyntaxModuleEdge] {
        var facts: [[String]: [ImportFact]] = [:]
        for module in syntax.modules {
            for fact in module.analysis.imports {
                facts[[module.module, names.target(of: fact.module)], default: []].append(fact)
            }
        }
        return facts.map { pair, facts in
            SyntaxModuleEdge(
                fromModule: pair[0],
                toModule: pair[1],
                facts: facts.count,
                conditionalFacts: facts.count { $0.condition != nil },
                exportedFacts: facts.count(where: \.isExported),
                conditions: FunctionCouplingMapper.sorted(Array(Set(facts.compactMap(\.condition)))),
                files: Set(facts.map(\.file)).count
            )
        }
        .sorted { lhs, rhs in
            precedes([lhs.fromModule, lhs.toModule], [rhs.fromModule, rhs.toModule])
        }
    }

    /// Every target's unresolved extensions in `syntax`, their lines read
    /// through `offsets`, by target, file, line and extended type.
    static func unresolvedExtensions(of syntax: PackageSyntax, offsets: TreeOffsets) -> [SyntaxUnresolvedExtension] {
        sorted(syntax.modules.flatMap { module in
            module.analysis.unresolvedExtensions.map { fact in
                SyntaxUnresolvedExtension(
                    module: module.module,
                    extendedType: fact.extendedType,
                    file: fact.file,
                    line: offsets.line(of: fact.range.start, in: fact.file) ?? 0
                )
            }
        })
    }

    /// `extensions` by target, file, line and extended type.
    static func sorted(_ extensions: [SyntaxUnresolvedExtension]) -> [SyntaxUnresolvedExtension] {
        extensions.sorted { lhs, rhs in
            if precedes([lhs.module, lhs.file], [rhs.module, rhs.file]) {
                return true
            }
            if precedes([rhs.module, rhs.file], [lhs.module, lhs.file]) {
                return false
            }
            if lhs.line != rhs.line {
                return lhs.line < rhs.line
            }
            return FunctionCouplingMapper.textPrecedes(lhs.extendedType, rhs.extendedType)
        }
    }

    /// Each target's module values from `syntax`'s package pass, named by
    /// `names`, with the number of its pairs among `edges`.
    static func moduleValues(
        of syntax: PackageSyntax,
        names: ModuleNames,
        edges: [SyntaxModuleEdge]
    ) -> [String: SyntaxModuleValues] {
        var values: [String: SyntaxModuleValues] = [:]
        for coupling in syntax.package.modules {
            let target = names.target(of: coupling.module)
            values[target] = SyntaxModuleValues(
                ceAll: coupling.ceAll,
                cePackage: coupling.cePackage,
                ceWithReexports: coupling.ceWithReexports,
                caDirect: coupling.caDirect,
                caWithReexports: coupling.caWithReexports,
                caTests: coupling.caTests,
                instability: coupling.instability,
                importPairs: edges.count { $0.fromModule == target }
            )
        }
        return values
    }

    /// Whether the texts `lhs` come before `rhs`, element by element, each
    /// by `NFC.precedes` with code point order breaking a tie.
    private static func precedes(_ lhs: [String], _ rhs: [String]) -> Bool {
        lhs.lexicographicallyPrecedes(rhs, by: FunctionCouplingMapper.textPrecedes)
    }
}
