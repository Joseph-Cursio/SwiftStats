//
//  SyntaxDraftPBT+ValueChecks.swift
//  SwiftStatsCoreTests
//
//  The shared check of `valuesFollowTheDraftsEdges` (M7b PBT round 2,
//  R2.3), stating its law once and recording an issue per part that
//  fails: each stored local's `localTo` names one of the model's
//  functions, one to one (R2.1's map); each stored type's `ceTotal`, `ce`
//  split, `caWithinModule` and LCOM4 clause are the model's, and each
//  stored edge's target class one the model admits; the stored import
//  pairs are the model's, field by field and in the model's order; each
//  target's module values are the model's, `instability` by bit pattern;
//  and the stored unresolved extensions are the model's, none. Texts are
//  compared by their Unicode scalars.
//

@testable import SwiftStatsCore
import Testing

extension SyntaxDraftPBT {
    /// An import pair's two ends, by their Unicode scalars.
    private struct PairEnds: Hashable {
        /// The importing target's name.
        let importer: [Unicode.Scalar]
        /// The imported module.
        let imported: [Unicode.Scalar]

        /// The ends of a pair from `importer` to `imported`.
        init(_ importer: String, _ imported: String) {
            self.importer = Array(importer.unicodeScalars)
            self.imported = Array(imported.unicodeScalars)
        }
    }

    /// Whether the values, module values, import pairs and unresolved
    /// extensions a scan of `draft` stored (`report`, `moduleValues`) are
    /// `SyntaxDraftModel`'s (design §2.3–§2.5, §3.5; Spec §9.3–§9.5,
    /// §10.1–§10.3). Records an issue for each part that fails.
    static func checkValues(
        of draft: SyntaxModuleDraft,
        report: SyntaxCouplingReport,
        moduleValues: [String: SyntaxModuleValues]
    ) -> Bool {
        let types = SyntaxDraftModel.types(of: draft)
        let values = SyntaxDraftModel.values(of: draft, types: types, edges: SyntaxDraftModel.edges(of: draft))
        let modules = SyntaxDraftModel.modules(of: draft)
        let (functions, mapped) = localFunctions(stored: report.types, expected: types)
        let parts = [
            mapped,
            checkTypeValues(values, stored: report.types, functions: functions),
            checkTargetClasses(values, edges: report.typeEdges, functions: functions),
            checkPairs(modules.pairs, stored: report.moduleEdges),
            checkModuleValues(modules.modules, stored: moduleValues),
            checkUnresolved(modules.unresolvedExtensions, stored: report.unresolvedExtensions)
        ]
        return parts.allSatisfy(\.self)
    }

    /// Whether the stored types, by key, are `values`' types, none stored
    /// twice, each with its values. Records an issue for each that isn't.
    static func checkTypeValues(
        _ values: [SyntaxDraftModel.TypeValues],
        stored: [SyntaxTypeValues],
        functions: [[Unicode.Scalar]: SyntaxDraftModel.Enclosing]
    ) -> Bool {
        var found: [SyntaxDraftModel.Key: SyntaxTypeValues] = [:]
        var passed = true
        for type in stored {
            let key = key(of: type, functions: functions)
            if let first = found[key] {
                Issue.record("two stored types have one identity: \(describe(first)) and \(describe(type))")
                passed = false
            }
            found[key] = type
        }
        for value in values {
            guard let type = found[value.key] else {
                Issue.record("the model's type isn't stored: \(value)")
                passed = false
                continue
            }
            passed = checkTypeFields(value, type) && passed
        }
        let expected = Set(values.map(\.key))
        let extra = found.filter { expected.contains($0.key) == false }.map { describe($0.value) }.sorted()
        for type in extra {
            Issue.record("a stored type the model doesn't give: \(type)")
        }
        return passed && extra.isEmpty
    }

    /// Whether `type`, stored under `value`'s key, has its `ceTotal`, a
    /// split it admits, its `caWithinModule` and an LCOM4 and null reason
    /// its clause admits. Records an issue for each field that differs.
    static func checkTypeFields(_ value: SyntaxDraftModel.TypeValues, _ type: SyntaxTypeValues) -> Bool {
        let split = value.split.admits(
            ceConcrete: type.ceConcrete, ceProtocol: type.ceProtocol, ceView: type.ceView, ceNamespace: type.ceNamespace
        )
        let cohesion = value.cohesion.admits(lcom4: type.lcom4, nullReason: type.lcom4NullReason?.rawValue)
        let fields: [(same: Bool, stored: String)] = [
            (value.ceTotal == type.ceTotal, "ceTotal \(type.ceTotal)"),
            (
                split,
                "split concrete \(type.ceConcrete), protocol \(type.ceProtocol), view \(type.ceView), "
                    + "namespace \(type.ceNamespace)"
            ),
            (value.caWithinModule == type.caWithinModule, "caWithinModule \(type.caWithinModule)"),
            (cohesion, "lcom4 \(type.lcom4.map(String.init) ?? "nil"), \(type.lcom4NullReason?.rawValue ?? "none")")
        ]
        for field in fields where field.same == false {
            Issue.record("\(value): stored with \(field.stored)")
        }
        return fields.allSatisfy(\.same)
    }

    /// Whether each stored edge the model gives has a target class the
    /// model admits for its target (Spec §9.4's order); an edge the model
    /// doesn't give is R2.2's. Records an issue for each that hasn't.
    static func checkTargetClasses(
        _ values: [SyntaxDraftModel.TypeValues],
        edges: [SyntaxTypeEdge],
        functions: [[Unicode.Scalar]: SyntaxDraftModel.Enclosing]
    ) -> Bool {
        var admitted: [EdgeEnds: Set<SyntaxDraftModel.TargetClass>] = [:]
        for value in values {
            for target in value.split.targets {
                admitted[EdgeEnds(source: value.key, target: target.key)] = target.admitted
            }
        }
        var passed = true
        for edge in edges {
            let ends = EdgeEnds(
                source: key(of: edge.source, functions: functions),
                target: key(of: edge.target, functions: functions)
            )
            guard let classes = admitted[ends] else {
                continue
            }
            let stored = edge.targetClass.flatMap { SyntaxDraftModel.TargetClass(rawValue: $0.rawValue) }
            if stored.map(classes.contains) != true {
                let allowed = SyntaxDraftModel.TargetClass.checkOrder.filter(classes.contains).map(\.rawValue)
                let found = edge.targetClass?.rawValue ?? "none"
                let message = "\(describe(edge)): stored with target class \(found), "
                    + "the model admits \(allowed.joined(separator: " or "))"
                Issue.record(Comment(rawValue: message))
                passed = false
            }
        }
        return passed
    }

    /// `edge`, readable: its ends and every field the law compares.
    private static func describe(_ edge: SyntaxModuleEdge) -> String {
        "\(edge.fromModule) -> \(edge.toModule): facts \(edge.facts), conditional \(edge.conditionalFacts), "
            + "exported \(edge.exportedFacts), conditions \(edge.conditions), files \(edge.files)"
    }

    /// Whether the stored import pairs are `pairs`, each (from, to) once,
    /// with its facts, conditional and exported facts, conditions (in
    /// order, by scalars) and files, and listed in `pairs`' order (design
    /// §2.5; the card's NFC, then code point, order). Records an issue for
    /// each pair that differs, and one for the order.
    static func checkPairs(_ pairs: [SyntaxDraftModel.ImportPair], stored: [SyntaxModuleEdge]) -> Bool {
        var found: [PairEnds: SyntaxModuleEdge] = [:]
        var passed = true
        for edge in stored {
            let ends = PairEnds(edge.fromModule, edge.toModule)
            if found[ends] != nil {
                Issue.record("two stored import pairs join one (from, to): \(describe(edge))")
                passed = false
            }
            found[ends] = edge
        }
        for pair in pairs {
            guard let edge = found[PairEnds(pair.importer, pair.imported)] else {
                Issue.record("the model's import pair isn't stored: \(pair)")
                passed = false
                continue
            }
            let same = edge.facts == pair.facts && edge.conditionalFacts == pair.conditionalFacts
                && edge.exportedFacts == pair.exportedFacts && edge.files == pair.files
                && edge.conditions.count == pair.conditions.count
                && zip(edge.conditions, pair.conditions).allSatisfy(spelledAlike)
            if same == false {
                Issue.record("the model's import pair \(pair) is stored as \(describe(edge))")
                passed = false
            }
        }
        let expected = pairs.map { PairEnds($0.importer, $0.imported) }
        let extra = stored.filter { Set(expected).contains(PairEnds($0.fromModule, $0.toModule)) == false }
        for edge in extra {
            Issue.record("a stored import pair the model doesn't give: \(describe(edge))")
        }
        let order = stored.map { PairEnds($0.fromModule, $0.toModule) }
        if passed, extra.isEmpty, order != expected {
            let listed = stored.map { "\($0.fromModule) -> \($0.toModule)" }
            Issue.record("the import pairs are stored in another order than the model's: \(listed)")
            passed = false
        }
        return passed && extra.isEmpty
    }

    /// `values`, readable, under its target's name.
    private static func describe(_ name: String, _ values: SyntaxModuleValues) -> String {
        let ratio = values.instability.map { "\($0) (bits \($0.bitPattern))" } ?? "nil"
        return "\(name): ceAll \(values.ceAll), cePackage \(values.cePackage), "
            + "ceWithReexports \(values.ceWithReexports), caDirect \(values.caDirect), "
            + "caWithReexports \(values.caWithReexports), caTests \(values.caTests), instability \(ratio), "
            + "importPairs \(values.importPairs)"
    }

    /// Whether the stored module values are `modules`' targets', each
    /// target once, every count exact, `instability` by bit pattern and
    /// `importPairs` as its clause admits. Records an issue for each
    /// target that differs.
    static func checkModuleValues(
        _ modules: [SyntaxDraftModel.ModuleValues],
        stored: [String: SyntaxModuleValues]
    ) -> Bool {
        var found: [[Unicode.Scalar]: (name: String, values: SyntaxModuleValues)] = [:]
        for (name, values) in stored {
            found[Array(name.unicodeScalars)] = (name, values)
        }
        var passed = true
        for module in modules {
            guard let (name, values) = found.removeValue(forKey: Array(module.module.unicodeScalars)) else {
                Issue.record("the model's module has no stored values: \(module)")
                passed = false
                continue
            }
            let same = values.ceAll == module.ceAll && values.cePackage == module.cePackage
                && values.ceWithReexports == module.ceWithReexports && values.caDirect == module.caDirect
                && values.caWithReexports == module.caWithReexports && values.caTests == module.caTests
                && values.instability?.bitPattern == module.instabilityBits
                && module.importPairs.admits(values.importPairs)
            if same == false {
                Issue.record("the model's module values \(module) are stored as \(describe(name, values))")
                passed = false
            }
        }
        for (name, values) in found.values.sorted(by: { $0.name < $1.name }) {
            Issue.record("stored module values the model doesn't give: \(describe(name, values))")
            passed = false
        }
        return passed
    }

    /// Whether the stored unresolved extensions are `expected`, in order
    /// (the model's are none on a draft). Records an issue for each that
    /// differs.
    static func checkUnresolved(
        _ expected: [SyntaxDraftModel.UnresolvedExtension],
        stored: [SyntaxUnresolvedExtension]
    ) -> Bool {
        let same = stored.count == expected.count && zip(stored, expected).allSatisfy { found, model in
            spelledAlike(found.module, model.module) && spelledAlike(found.extendedType, model.extendedType)
                && spelledAlike(found.file, model.file) && found.line == model.line
        }
        if same == false {
            let listed = stored.map { "\($0.module) \($0.extendedType) at \($0.file):\($0.line)" }
            Issue.record("the stored unresolved extensions \(listed) aren't the model's \(expected.count)")
        }
        return same
    }
}
