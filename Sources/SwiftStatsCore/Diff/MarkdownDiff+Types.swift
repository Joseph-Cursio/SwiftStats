//
//  MarkdownDiff+Types.swift
//  SwiftStatsCore
//
//  The diff's "Types" table (M7b, design §8.2): each syntax type added,
//  removed or changed, by name, with its metric deltas as arrows and its
//  facts, after the functions; at most `MarkdownList.limit` rows, the
//  JSON listing all. Names use M7's form (`MarkdownTypeName`),
//  `module::typePath`, with the file when the type is file-scoped, and
//  say when the type is an extension group or local to a record. Nothing
//  is printed when no type changed.
//

extension MarkdownDiff {
    /// The "Types" section of `types`; nothing when it is empty.
    static func types(_ types: [TypeDelta]) -> [String] {
        guard types.isEmpty == false else {
            return []
        }
        let table = MarkdownList.lines(types, header: ["Type", "Change", "Metrics", "Facts"], empty: "") { type in
            let deltas = type.metrics.map { delta in
                "\(delta.metric) \(number(delta.before)) → \(number(delta.after))"
            }
            let facts = type.facts.joined(separator: "; ")
            return [MarkdownTypeName.name(type.identity), type.status.rawValue, deltas.joined(separator: ", "), facts]
        }
        return ["", "## Types", ""] + table
    }
}
