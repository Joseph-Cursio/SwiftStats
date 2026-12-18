//
//  CrossCheckOrderKeyTests+Samples.swift
//  SwiftStatsCoreTests
//
//  The endpoints and item details `CrossCheckOrderKeyTests` orders (M7b,
//  design §6.6's item fields): the fields the order reads are the test's,
//  and the rest are fixed.
//

@testable import SwiftStatsCore

/// What the order's examples are made of.
extension CrossCheckOrderKeyTests {
    /// A first reference's file, line and column, any of them null.
    struct Place {
        /// No position.
        static let missing = Self(file: nil, line: nil, column: nil)

        /// The file.
        let file: String?
        /// The line.
        let line: Int?
        /// The column, which a syntax edge doesn't have.
        let column: Int?
    }

    /// A nominal endpoint, neither file-scoped nor local.
    static func endpoint(_ module: String, _ path: String) -> CrossCheckEndpoint {
        endpoint(module, path, file: "", kindClass: .nominal, localTo: nil)
    }

    /// The endpoint of the five parts given.
    static func endpoint(
        _ module: String,
        _ path: String,
        file: String,
        kindClass: SyntaxTypeIdentity.KindClass,
        localTo: String?
    ) -> CrossCheckEndpoint {
        CrossCheckEndpoint(
            module: module,
            typePath: path,
            typeFile: file,
            kindClass: kindClass,
            localTo: localTo,
            sharedBy: nil
        )
    }

    /// An index-only module pair imported by `files` files.
    static func pair(_ source: String, _ target: String, files: Int) -> CrossCheckItem.Detail {
        .indexPair(.init(fromModule: source, toModule: target, edgeKind: "package", references: 1, files: files))
    }

    /// A syntax-only module pair.
    static func syntaxPair(_ source: String, _ target: String) -> CrossCheckItem.Detail {
        .syntaxPair(
            .init(
                fromModule: source,
                toModule: target,
                facts: 1,
                conditionalFacts: 0,
                exportedFacts: 0,
                conditions: [],
                files: 1
            )
        )
    }

    /// A differing value `name` of `module`.
    static func value(_ module: String, _ name: String) -> CrossCheckItem.Detail {
        .moduleValue(.init(module: module, value: name, syntax: 1, index: 0, explainedBy: []))
    }

    /// An index-only edge first referenced at `place`.
    static func edge(
        _ source: CrossCheckEndpoint,
        _ target: CrossCheckEndpoint,
        at place: Place
    ) -> CrossCheckItem.Detail {
        .indexEdge(
            .init(
                source: source,
                target: target,
                rows: 1,
                mask: ["edge"],
                file: place.file,
                line: place.line,
                column: place.column
            )
        )
    }

    /// A syntax-only edge first referenced at `place`'s line.
    static func syntaxEdge(
        _ source: CrossCheckEndpoint,
        _ target: CrossCheckEndpoint,
        at place: Place
    ) -> CrossCheckItem.Detail {
        .syntaxEdge(
            .init(
                source: source,
                target: target,
                kinds: ["stored_property"],
                targetClass: "concrete",
                aliasOnly: false,
                references: 1,
                file: place.file,
                line: place.line
            )
        )
    }

    /// An index-only referrer of `target`: the type `source`.
    static func referrer(
        to target: CrossCheckEndpoint,
        from source: CrossCheckEndpoint,
        at place: Place
    ) -> CrossCheckItem.Detail {
        .indexReferrer(
            .init(
                target: target,
                source: source,
                fromContainer: nil,
                mask: ["sameTarget"],
                file: place.file,
                line: place.line,
                column: place.column
            )
        )
    }

    /// An index-only referrer of `target`: the container `name`.
    static func container(
        to target: CrossCheckEndpoint,
        from name: String,
        at place: Place
    ) -> CrossCheckItem.Detail {
        .indexReferrer(
            .init(
                target: target,
                source: nil,
                fromContainer: name,
                mask: ["sameTarget"],
                file: place.file,
                line: place.line,
                column: place.column
            )
        )
    }

    /// A one-sided cycle of `members`, as listed.
    static func cycle(_ members: [CrossCheckEndpoint]) -> CrossCheckItem.Detail {
        .cycle(.init(members: members, overlapping: []), side: .index)
    }

    /// The test module `name`.
    static func testModule(_ name: String) -> CrossCheckItem.Detail {
        .testModule(.init(module: name, syntaxEdges: 1))
    }
}
