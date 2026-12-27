//
//  ReportWriter+Syntax.swift
//  SwiftStatsCoreTests
//
//  The report's `syntaxCoupling` block (M7b design §2.3–§2.5, §6.1): the
//  facts' types, type edges, cycles and import pairs, each in the facts'
//  order. A cycle's number is its place, from 1, and a type has the number
//  of the first cycle holding it. Every other value of a type is filled in.
//

@testable import SwiftStatsCore

extension ReportWriter {
    /// The block holding `facts`' syntax side.
    static func syntaxCoupling(of facts: CrossCheckFacts) throws -> SyntaxCouplingReport {
        let cycles = facts.syntaxCycles.enumerated().map { place, members in
            SyntaxCouplingReport.TypeCycle(number: place + 1, members: members)
        }
        let numbered = cycles.flatMap { cycle in cycle.members.map { ($0, cycle.number) } }
        let numbers = Dictionary(numbered) { first, _ in first }
        return SyntaxCouplingReport(
            types: facts.syntaxTypes.map { syntaxType($0, cycle: numbers[$0.identity]) },
            typeEdges: try facts.syntaxEdges.map(typeEdge),
            typeCycles: cycles,
            moduleEdges: facts.syntaxPairs,
            unresolvedExtensions: [],
            crossCheck: .notCompared(.indexAbsent)
        )
    }

    /// The edge `edge` is.
    private static func typeEdge(_ edge: CrossCheckFacts.SyntaxEdge) throws -> SyntaxTypeEdge {
        SyntaxTypeEdge(
            source: edge.source,
            target: edge.target,
            kinds: try edge.kinds.map { try value($0, SyntaxTypeEdge.Kind.init(rawValue:)) },
            targetClass: try edge.targetClass.map { try value($0, SyntaxTypeEdge.TargetClass.init(rawValue:)) },
            weakOrUnowned: false,
            references: edge.references,
            aliasOnly: edge.aliasOnly,
            conditionalReferences: edge.conditionalReferences,
            file: edge.file,
            line: edge.line
        )
    }

    /// What `text` spells, as `read` reads it; it throws when that is
    /// nothing.
    private static func value<Value>(_ text: String, _ read: (String) -> Value?) throws -> Value {
        guard let value = read(text) else {
            throw UnknownText(text: text)
        }
        return value
    }

    /// The values of `type`, in the syntax cycle `cycle`.
    private static func syntaxType(_ type: CrossCheckFacts.SyntaxType, cycle: Int?) -> SyntaxTypeValues {
        let identity = type.identity
        return SyntaxTypeValues(
            module: identity.module,
            typePath: identity.typePath,
            typeFile: identity.typeFile,
            kindClass: identity.kindClass,
            localTo: identity.localTo,
            kind: identity.kindClass == .group ? .extensionGroup : .structType,
            isTest: type.isTest,
            file: type.file,
            line: type.line,
            nom: filler,
            instanceMembers: filler,
            staticMembers: filler,
            initialisers: filler,
            computedProperties: filler,
            subscripts: filler,
            noa: filler,
            caseCount: nil,
            wmcCognitive: filler,
            wmcDecisions: filler,
            wmcIsDefaults: false,
            lcom4: filler,
            lcom4NullReason: nil,
            ceTotal: filler,
            ceConcrete: filler,
            ceProtocol: 0,
            ceView: 0,
            ceNamespace: 0,
            ceFamily: filler,
            internalRefs: filler,
            externalNameCount: filler,
            platformNameCount: filler,
            caWithinModule: filler,
            unresolvedTypeRefs: [],
            ambiguousTypeRefs: [],
            hasKnownAttachedMacro: false,
            cycle: cycle
        )
    }
}
