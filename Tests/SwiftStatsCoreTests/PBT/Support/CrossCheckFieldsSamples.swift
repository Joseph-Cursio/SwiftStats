//
//  CrossCheckFieldsSamples.swift
//  SwiftStatsCoreTests
//
//  What the self-tests of `CrossCheckFieldsModel` build their hand-worked
//  facts from (M7b PBT round 2, design §4.1), in the reference's plain
//  values: a package's targets, keys, identities, rows and edges; the
//  endpoints and the comparison of their expectations.
//

@testable import SwiftStatsCore
import Testing

/// Hand-worked facts for the fields model, and what they should give.
enum CrossCheckFieldsSamples {
    typealias Facts = CrossCheckReference.Facts
    typealias Identity = CrossCheckReference.Identity
    typealias Key = CrossCheckReference.Key
    typealias Model = CrossCheckFieldsModel

    /// A package of two production targets, a plugin and two test targets.
    static let targets = [
        CrossCheckReference.Target(name: "Core", isTest: false, isPlugin: false),
        CrossCheckReference.Target(name: "Ext", isTest: false, isPlugin: false),
        CrossCheckReference.Target(name: "Tool", isTest: false, isPlugin: true),
        CrossCheckReference.Target(name: "CoreTests", isTest: true, isPlugin: false),
        CrossCheckReference.Target(name: "ExtTests", isTest: true, isPlugin: false)
    ]

    /// The holders of a key two types share.
    private static let sharers = 2

    /// The key of the nominal type `path` of `module`, in no file.
    static func key(_ module: String, _ path: String) -> Key {
        Key(module: module, typePath: path, typeFile: "", isGroup: false)
    }

    /// The identity of `key`, local to the function `function`, or not
    /// local when it is "".
    static func identity(_ key: Key, in function: String) -> Identity {
        Identity(key: key, localTo: function)
    }

    /// A syntax type.
    static func syntaxType(_ identity: Identity) -> CrossCheckReference.SyntaxType {
        .init(identity: identity, isTest: false, file: "Any.swift", line: 1)
    }

    /// A `typeEdge` row of an owner, its first reference at `place`.
    static func row(
        _ source: Key,
        _ target: Key,
        mask: Int,
        at place: Model.Place?
    ) -> CrossCheckReference.TypeEdgeRow {
        .init(
            target: target,
            source: source,
            container: nil,
            mask: mask,
            file: place?.file,
            line: place?.line,
            column: place?.column
        )
    }

    /// The endpoint of a nominal type in no file that one type at most
    /// holds on each side.
    static func end(_ module: String, _ path: String) -> Model.Endpoint {
        .init(module: module, typePath: path, typeFile: "", kindClass: "nominal", localTo: nil, sharedBy: nil)
    }

    /// The endpoint of a nominal type `path` of `Core`, in no file, that
    /// two types hold on one side.
    static func shared(_ path: String) -> Model.Endpoint {
        .init(module: "Core", typePath: path, typeFile: "", kindClass: "nominal", localTo: nil, sharedBy: sharers)
    }

    /// Whether the items of `family` that `facts` give are `expected`.
    static func gives(_ facts: Facts, family: String, _ expected: [Model.Item]) -> Bool {
        let found = Model.tally(Model.items(of: facts).filter { $0.family == family })
        for item in Set(found.keys).symmetricDifference(expected) {
            Issue.record("\(found[item] == nil ? "missing" : "unexpected"): \(item)")
        }
        return found == Model.tally(expected)
    }

    /// A stored syntax edge, its first credited reference at `place`, with
    /// one reference and the kind `body`.
    static func edge(
        _ source: Identity,
        _ target: Identity,
        alias: Bool,
        at place: Model.Place?,
        targetClass: String?
    ) -> CrossCheckReference.SyntaxEdge {
        .init(
            source: source,
            target: target,
            kinds: ["body"],
            targetClass: targetClass,
            aliasOnly: alias,
            references: 1,
            conditionalReferences: 0,
            file: place?.file,
            line: place?.line
        )
    }
}

extension CrossCheckFieldsModel.Place {
    /// A place by its file, line and column.
    init(_ file: String, _ line: Int, _ column: Int?) {
        self.init(file: file, line: line, column: column)
    }
}
