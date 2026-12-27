//
//  FileCode.swift
//  SwiftStatsCore
//
//  One Swift file as a commit holds it, as divergent clones (PRD §8)
//  compares code: its tokens, without comments, whitespace or trailing
//  commas, so moving or reformatting code leaves them as they were, and
//  where each function family is. A family is found by its key without the
//  file's part, since a file read alone has no keys that name other files;
//  one the file holds twice under that form isn't found.
//

import SwiftSyntax

/// The tokens and function families of one version of a file.
struct FileCode: Hashable, Sendable {
    /// Its tokens, in source order.
    private let tokens: [CodeToken]
    /// Where each family is, by its key without the file's part.
    private let spans: [String: SourceSpan]

    /// The code of `file`, a file of target `module`.
    init(_ file: ParsedFile, module: String) {
        let context = SourceDecoding.context(
            of: file,
            module: module,
            isTestTarget: false,
            testCaseClasses: [],
            typeAccess: SourceDecoding.typeAccess(of: [file], module: module)
        )
        tokens = CanonicalText.significant(file.tree.tokens(viewMode: .sourceAccurate)).map { token in
            let location = context.converter.location(for: token.positionAfterSkippingLeadingTrivia)
            return CodeToken(token, position: context.position(location))
        }
        let records = KeyCollisions.resolve(FunctionCollector.collect(file.tree, context: context)).records
        let ranges = Dictionary(records.map { ($0.key, $0.range) }) { first, _ in first }
        let families = FunctionFamily.families(records.map { FunctionRow($0, snapshotId: 0) })
        let byForm = Dictionary(grouping: families, by: Self.form)
        spans = byForm.compactMapValues { sharing in
            guard sharing.count == 1 else {
                return nil
            }
            let own = (sharing[0].root.map { [$0] } ?? sharing[0].accessors).compactMap { ranges[$0.key] }
            guard let start = own.map(\.start).min(), let end = own.map(\.end).max() else {
                return nil
            }
            return SourceSpan(start: start, end: end)
        }
    }

    /// What a family is found by: its key without the file's part.
    private static func form(_ family: FunctionFamily) -> String {
        KeyForm.withoutFile(family.id, file: family.file)
    }

    /// The tokens of `family`, a family of this file; none when the file
    /// doesn't hold it, or holds several that it could be.
    func tokens(of family: FunctionFamily) -> [CodeToken] {
        spans[Self.form(family)].map(tokens(in:)) ?? []
    }

    /// The tokens that start inside `span`.
    func tokens(in span: SourceSpan) -> [CodeToken] {
        tokens.filter { span.contains($0.position) }
    }
}
