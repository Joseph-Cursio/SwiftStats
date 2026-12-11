//
//  DescribedTarget.swift
//  coupling-probe
//
//  One target of `swift package describe --type json`.
//

/// A described target.
struct DescribedTarget: Decodable {
    /// The JSON keys describe writes.
    private enum CodingKeys: String, CodingKey {
        case name
        case c99name
        case type
        case path
        case sources
    }

    /// The target's name.
    let name: String
    /// The module name `import` uses, when describe gives one.
    let c99name: String?
    /// `library`, `executable`, `test`, `macro`, `plugin`, …
    let type: String
    /// The target's directory, relative to the package root.
    let path: String
    /// The target's sources, relative to `path`, as describe lists them.
    let sources: [String]

    /// Decodes a target; a target with no sources (a binary target) has none.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        c99name = try container.decodeIfPresent(String.self, forKey: .c99name)
        type = try container.decode(String.self, forKey: .type)
        path = try container.decode(String.self, forKey: .path)
        sources = try container.decodeIfPresent([String].self, forKey: .sources) ?? []
    }
}
