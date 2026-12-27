//
//  CrossCheckWorld.swift
//  SwiftStatsCoreTests
//
//  An abstract package for the cross-check's planted causes (M7b PBT round
//  2): its targets, its types with their nesting and where each is
//  declared, the edges and imports each side holds, and the kinds the
//  planted causes state. With no cause planted the two sides hold the same
//  pairs, values, edges, referrers and cycles.
//
//  Written from `Docs/m7b-design-v2.md` §2.3–§2.5, §3.4–§3.6, §5.1–§5.3,
//  §6.2 and §6.3.1, without its deciding rules and without reading the
//  classifier. It shares with the product the declarations of the facts and
//  nothing that decides an item.
//
//  A type is named by its label: `Core/Outer.Inner`, with `@File.swift`
//  after it when it is file-scoped, `+` when it is an extension group, and
//  ` in ` and the function's key when it is local to one. Types that share a
//  key of the cross-check (§3.5) share a label, which then names no function.
//
//  `+Building` builds a world the two sides agree on, `+Functions` its
//  functions and their local types, `+Sample` is such a world, and
//  `+Rows`, `+Imports`, `+Twins`, `+Places`, `+Locals` and `+Closing` are
//  the edits causes are made of. `+Facts` writes a world as the
//  cross-check's input, and `+Items`, `+Values` and `+Cycles` say which
//  items it must give, over `+Graph`. `+Asking` is what sites ask.
//

@testable import SwiftStatsCore

/// An abstract package, as each side sees it, with its planted causes.
struct CrossCheckWorld: Sendable {
    /// A type M7 holds: one USR.
    struct IndexNode: Hashable, Sendable {
        /// Its USR.
        let usr: String
        /// Its label's parts.
        let identity: SyntaxTypeIdentity
        /// Its label.
        let label: String
    }

    /// One referrer of one USR.
    struct IndexLink: Hashable, Sendable {
        /// The owner's USR; nil for a container.
        let source: String?
        /// The container's description; nil for an owner.
        let container: String?
        /// The referenced USR.
        let target: String
        /// The OR of its references' bits.
        var mask: TypeEdgeMask
        /// The file of its first reference, in name order.
        var file: String
    }

    /// A module value, by its module and name.
    struct ValueSlot: Hashable, Sendable {
        /// The target.
        let module: String
        /// `ceAll`, `cePackage`, `caDirect`, `caTests` or `instability`.
        let value: String
    }

    /// The marks in a label: after the target's name, between the path's
    /// components, before the file, and of a group.
    private static let slash = UInt8(ascii: "/")
    private static let dot = UInt8(ascii: ".")
    private static let fileMark = UInt8(ascii: "@")
    private static let groupMark = UInt8(ascii: "+")
    private static let space = UInt8(ascii: " ")

    /// The targets of the scan.
    var targets: [CrossCheckFacts.Target] = []
    /// The syntax side's types.
    var syntaxTypes: [CrossCheckFacts.SyntaxType] = []
    /// The type records.
    var records: [CrossCheckFacts.TypeRecord] = []
    /// Each function record's enclosing type, by key.
    var functions: [String: CrossCheckFacts.FunctionType] = [:]
    /// The USRs of each function record.
    var functionUSRs: [IndexRecordUSR] = []
    /// What each function's local types' USRs begin with, by key.
    var functionStarts: [String: String] = [:]
    /// How the functions whose entry doesn't say are named, in turn.
    var namings: [FunctionNaming] = []
    /// The labels without a function that several types share.
    var shared: Set<String> = []
    /// The syntax side's edges.
    var syntaxEdges: [CrossCheckFacts.SyntaxEdge] = []
    /// Syntax cycles stored beside those the edges give.
    var looseCycles: [[SyntaxTypeIdentity]] = []
    /// M7's types.
    var indexNodes: [IndexNode] = []
    /// M7's referrers.
    var indexLinks: [IndexLink] = []
    /// The syntax side's import pairs.
    var imports: [SyntaxModuleEdge] = []
    /// M7's module edges.
    var moduleEdges: [IndexModuleEdge] = []
    /// The system modules M7 saw.
    var systemModules: [IndexSystemModule] = []
    /// How far a stored syntax value lies from the one its imports give.
    var shifts: [ValueSlot: Int] = [:]
    /// The kinds the planted causes give an item, by the item's slot.
    var stated: [CrossCheckSlot: [CrossCheckKind]] = [:]
    /// The kinds among the list's first five that hold for a type, by label.
    var typeKinds: [String: [CrossCheckKind]] = [:]
    /// The edges a planted cause says M7 lacks, which no later one may give.
    var missedByIndex: Set<Arrow> = []

    /// The label of `identity`, its `localTo` left out: that of a type that
    /// is no local one, and of types that share a key.
    static func label(_ identity: SyntaxTypeIdentity) -> String {
        let file = identity.typeFile.isEmpty ? "" : "@" + identity.typeFile
        return identity.module + "/" + identity.typePath + file + (identity.kindClass == .group ? "+" : "")
    }

    /// The target `label` names a type of.
    static func module(of label: String) -> String {
        String(label[..<(label.utf8.firstIndex(of: slash) ?? label.endIndex)])
    }

    /// The type path in `label`.
    static func path(of label: String) -> String {
        guard let mark = label.utf8.firstIndex(of: slash) else {
            return ""
        }
        let rest = label[label.utf8.index(after: mark)...]
        let end = rest.utf8.firstIndex { $0 == fileMark || $0 == groupMark || $0 == space }
        return String(rest[..<(end ?? rest.endIndex)])
    }

    /// The first component of the type path in `label`.
    static func family(of label: String) -> String {
        let path = path(of: label)
        return String(path[..<(path.utf8.firstIndex(of: dot) ?? path.endIndex)])
    }

    /// The file in `label`; empty when it names none.
    static func typeFile(of label: String) -> String {
        let plain = label[..<(label.utf8.firstIndex(of: space) ?? label.endIndex)]
        guard let mark = plain.utf8.firstIndex(of: fileMark) else {
            return ""
        }
        return String(plain[plain.utf8.index(after: mark)...])
    }

    /// Whether one of the two labels' types encloses the other.
    static func isNested(_ first: String, _ second: String) -> Bool {
        let paths = [path(of: first), path(of: second)]
        return module(of: first) == module(of: second)
            && (paths[0].hasPrefix(paths[1] + ".") || paths[1].hasPrefix(paths[0] + "."))
    }
}
