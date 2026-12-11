//
//  IndexTypeEdge.swift
//  SwiftStatsCore
//
//  One non-test referrer of a production type by USR, from the T1 build's
//  index (M7b, design §5.1, §5.4): exactly a member of M7's fan-in sets
//  (`IndexTypeRow`'s same-module and other-module referrers). The referrer
//  is an owning type, by USR and identity, or a container no type owns,
//  by its identity's description (`record:<key>`, `symbol:<usr>`,
//  `type:<module>|<typePath>|<typeFile>` or `file:<path>`), never both.
//  The mask ORs the pair's references' placement, reference and site
//  classes, spelled as bit names in bit order; the position is the first
//  reference's, by file in code point order, then line, then column. The
//  ordinal is the edge's place in design §5.4's order, from 0.
//

/// One referrer of one production type, with what its references were.
public struct IndexTypeEdge: Codable, Hashable, Sendable {
    /// A type at one end of the edge.
    public struct Endpoint: Codable, Hashable, Sendable {
        /// Its USR.
        public let usr: String
        /// Its target.
        public let module: String
        /// Its type path, as its type record names it.
        public let typePath: String
        /// Its file when it is `private` or `fileprivate`; nil otherwise.
        public let typeFile: String?

        /// Creates the endpoint. Fields are documented on their
        /// properties.
        public init(usr: String, module: String, typePath: String, typeFile: String?) {
            self.usr = usr
            self.module = module
            self.typePath = typePath
            self.typeFile = typeFile
        }
    }

    /// The JSON keys: `to` and `from` for the two ends.
    private enum CodingKeys: String, CodingKey {
        case ordinal
        case target = "to"
        case source = "from"
        case fromContainer
        case mask
        case file
        case line
        case column
    }

    /// Its place in design §5.4's order, from 0.
    public let ordinal: Int
    /// The referenced type.
    public let target: Endpoint
    /// The owning type referring to it; nil for a container.
    public let source: Endpoint?
    /// The referring container's description; nil for an owning type.
    public let fromContainer: String?
    /// The OR of its references' bits, as bit names in bit order.
    public let mask: [String]
    /// The first reference's file.
    public let file: String?
    /// Its line.
    public let line: Int?
    /// Its column.
    public let column: Int?

    /// Creates the edge. Fields are documented on their properties.
    public init(
        ordinal: Int,
        target: Endpoint,
        source: Endpoint?,
        fromContainer: String?,
        mask: [String],
        file: String?,
        line: Int?,
        column: Int?
    ) {
        self.ordinal = ordinal
        self.target = target
        self.source = source
        self.fromContainer = fromContainer
        self.mask = mask
        self.file = file
        self.line = line
        self.column = column
    }
}
