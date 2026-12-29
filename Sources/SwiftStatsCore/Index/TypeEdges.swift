//
//  TypeEdges.swift
//  SwiftStatsCore
//
//  The index's type edges as M7b keeps them (design §5.1, §5.4): one row
//  per non-test referrer of a production type by USR, exactly the members
//  of M7's fan-in sets (`ReferenceGraph.typeReferrers`' same-module and
//  other-module referrers), each with the OR of its references' mask bits
//  and its first reference (`TypeEdgeEvidence`). An owner referrer names
//  its USR and identity, a container with no owner its identity's
//  description, in the first of its references' spellings in code point
//  order. Rows are in code point order of `[toModule, toTypePath,
//  toTypeFile, toUsr, fromKind, fromModule, fromTypePath, fromTypeFile,
//  fromUsr, fromContainer]`, `fromKind` "0" for an owner and "1" for a
//  container, absent parts empty; a row's ordinal is its place. Also each
//  target's system-module dependencies, from the units `ModuleEdges`
//  reads, and how many explicit type mentions had no token at their
//  position in SwiftStats' parse (their site class plain), which a scan
//  warns of. The rule the `index` collector's `edges:` option names
//  carries a version token, bumped whenever these rules change (§5.5). It
//  covers the module edges' importing files too, which no other option
//  names and which come from the same units.
//

/// The index's type-edge rows and system modules for one scan.
struct TypeEdges {
    /// What a row is referred from.
    enum Referrer: Hashable {
        /// A container with no owning type, by its identity's description.
        case container(String)
        /// An owning type, by USR, with its identity.
        case owner(usr: String, identity: TypeIdentity)
    }

    /// One referrer of one production type.
    struct Row: Hashable {
        /// The referenced type's USR.
        let toUsr: String
        /// Its identity.
        let toType: TypeIdentity
        /// The referrer.
        let from: Referrer
        /// The OR of the references' bits.
        let mask: TypeEdgeMask
        /// The first reference's file.
        let file: String
        /// Its line.
        let line: Int
        /// Its column.
        let column: Int

        /// The row's place in the order: its parts, absent ones empty.
        var orderKey: [String] {
            let toParts = [toType.module, toType.typePath, toType.typeFile, toUsr]
            switch from {
            case let .owner(usr, identity):
                return toParts + ["0", identity.module, identity.typePath, identity.typeFile, usr, ""]

            case .container(let description):
                return toParts + ["1", "", "", "", "", description]
            }
        }
    }

    /// A target and a system module one of its files imports.
    struct SystemModule: Hashable {
        /// The target.
        let module: String
        /// The system module, as stored.
        let systemModule: String
    }

    /// What the `index` collector's option naming `rule` starts with.
    static let optionLead = "edges: "
    /// The rule the rows are kept by, as the `index` collector's `edges:`
    /// option names it (design §5.5), versioned: v2 added the attribute-name
    /// site, which v1 rows call plain; v3 takes `nested` from the index
    /// rather than from type paths, finds a name written after a module
    /// selector, and spells a container without regard to the files' order;
    /// v4 counts imports, for the system modules and the module edges, in
    /// the scanned files alone; v5 tells a plain mention in an extension of
    /// the owner in another target from one at home; v6 classes the base of
    /// an enum case pattern (`catch Failure.missing`) and of an explicit
    /// `init` (`Ledger` in `Ledger.init(count: 1)`) by its own place, where
    /// v5 rows call it a qualifier, and finds such a pattern's base whatever
    /// it spells (`catch Boxed<Int>.missing`, or through a typealias), a
    /// module selector before the case included; it also calls the type a
    /// typealias is nested in a qualifier in an expression (`Depot` in
    /// `Depot.Away.make()`), where v5 rows call it plain.
    static let rule = "v6: every non-test referrer of a production type by USR, with the OR of: edge, same or "
        + "other target, owner or foreign target, nested, implicit, type mention (qualifier, signature, "
        + "attribute name, extension head, plain site, foreign plain site, from SwiftStats' parse), enum case "
        + "member, other member; and each target's system-module dependencies and its module edges' importing "
        + "files, among the scanned files"

    /// The rows, in order.
    let rows: [Row]
    /// Each target's system modules, by target, then module, in NFC by
    /// bytes, code point order breaking a tie.
    let systemModules: [SystemModule]
    /// How many explicit type mentions had no token at their position.
    let siteNotFound: Int

    /// The rows as the scan JSON's `index.typeEdges` writes them, each at
    /// its place from 0, an absent file-scoped file nil.
    var report: [IndexTypeEdge] {
        rows.enumerated().map { ordinal, row in
            let endpoint = { (usr: String, identity: TypeIdentity) in
                IndexTypeEdge.Endpoint(
                    usr: usr,
                    module: identity.module,
                    typePath: identity.typePath,
                    typeFile: identity.writtenFile
                )
            }
            var source: IndexTypeEdge.Endpoint?
            var container: String?
            switch row.from {
            case let .owner(usr, identity):
                source = endpoint(usr, identity)

            case .container(let description):
                container = description
            }
            return IndexTypeEdge(
                ordinal: ordinal,
                target: endpoint(row.toUsr, row.toType),
                source: source,
                fromContainer: container,
                mask: row.mask.names,
                file: row.file,
                line: row.line,
                column: row.column
            )
        }
    }

    /// The system modules as the scan JSON's `index.systemModules` writes
    /// them.
    var systemModuleReport: [IndexSystemModule] {
        systemModules.map { IndexSystemModule(module: $0.module, systemModule: $0.systemModule) }
    }

    /// The rows and system modules as the scan JSON's `index` block holds
    /// them.
    var lists: IndexEdgeLists {
        IndexEdgeLists(typeEdges: report, systemModules: systemModuleReport)
    }

    /// The warning that `siteNotFound` type mentions had no token at their
    /// position (design §5.1), on no file and led by `index: ` so a carry
    /// keeps it; nil when every token was found.
    var siteNotFoundWarning: ScanWarning? {
        guard siteNotFound > 0 else {
            return nil
        }
        return ScanWarning(
            file: nil,
            message: "\(IndexAdapter.name): \(siteNotFound) type mentions had no token at their position in "
                + "SwiftStats' parse; their site class is plain"
        )
    }

    /// The rows `graph`'s evidence gives, named through `ownership`, with
    /// the system modules that `snapshot`'s units of the files at `scanned`
    /// import.
    init(graph: ReferenceGraph, ownership: TypeOwnership, snapshot: IndexSnapshot, scanned: Set<String>) {
        rows = Self.ordered(graph.typeEdgeEvidence.map { pair, evidence in
            let from: Referrer = switch pair.referrer {
            case .owner(let usr):
                .owner(usr: usr.text, identity: ownership.types[usr]?.identity ?? TypeIdentity.unknown)

            case .container(let identity):
                .container(evidence.container ?? identity.description)
            }
            return Row(
                toUsr: pair.referenced.text,
                toType: ownership.types[pair.referenced]?.identity ?? TypeIdentity.unknown,
                from: from,
                mask: evidence.mask,
                file: evidence.file,
                line: evidence.line,
                column: evidence.column
            )
        })
        systemModules = Self.systemModules(of: snapshot, scanned: scanned)
        siteNotFound = graph.siteNotFound
    }

    /// `rows` in code point order of their order keys.
    static func ordered(_ rows: [Row]) -> [Row] {
        rows.sorted { CodePointOrder.precedes($0.orderKey, $1.orderKey) }
    }

    /// The distinct system modules each target's files import: the system
    /// dependencies of the units `ModuleEdges` reads (the package's
    /// modules' whose main file is one of `scanned`).
    static func systemModules(of snapshot: IndexSnapshot, scanned: Set<String>) -> [SystemModule] {
        var found: Set<SystemModule> = []
        for unit in ModuleEdges.importingUnits(of: snapshot, scanned: scanned) {
            for dependency in unit.moduleDependencies where dependency.isSystem {
                found.insert(SystemModule(module: unit.module, systemModule: dependency.module))
            }
        }
        return found.sorted { lhs, rhs in
            [lhs.module, lhs.systemModule].lexicographicallyPrecedes(
                [rhs.module, rhs.systemModule],
                by: FunctionCouplingMapper.textPrecedes
            )
        }
    }
}
