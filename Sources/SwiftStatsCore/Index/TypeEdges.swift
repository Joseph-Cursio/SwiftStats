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
//  description. Rows are in code point order of `[toModule, toTypePath,
//  toTypeFile, toUsr, fromKind, fromModule, fromTypePath, fromTypeFile,
//  fromUsr, fromContainer]`, `fromKind` "0" for an owner and "1" for a
//  container, absent parts empty; a row's ordinal is its place. Also each
//  target's system-module dependencies, from the units `ModuleEdges`
//  reads, and how many explicit type mentions had no token at their
//  position in SwiftStats' parse (their site class plain).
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

    /// The rows, in order.
    let rows: [Row]
    /// Each target's system modules, by target, then module, in NFC by
    /// bytes, code point order breaking a tie.
    let systemModules: [SystemModule]
    /// How many explicit type mentions had no token at their position.
    let siteNotFound: Int

    /// The rows `graph`'s evidence gives, named through `ownership`, with
    /// `snapshot`'s system modules.
    init(graph: ReferenceGraph, ownership: TypeOwnership, snapshot: IndexSnapshot) {
        rows = Self.ordered(graph.typeEdgeEvidence.map { pair, evidence in
            let from: Referrer = switch pair.referrer {
            case .owner(let usr):
                .owner(usr: usr, identity: ownership.types[usr]?.identity ?? TypeIdentity.unknown)

            case .container(let identity):
                .container(identity.description)
            }
            return Row(
                toUsr: pair.referenced,
                toType: ownership.types[pair.referenced]?.identity ?? TypeIdentity.unknown,
                from: from,
                mask: evidence.mask,
                file: evidence.file,
                line: evidence.line,
                column: evidence.column
            )
        })
        systemModules = Self.systemModules(of: snapshot)
        siteNotFound = graph.siteNotFound
    }

    /// `rows` in code point order of their order keys.
    static func ordered(_ rows: [Row]) -> [Row] {
        rows.sorted { CodePointOrder.precedes($0.orderKey, $1.orderKey) }
    }

    /// The distinct system modules each target's files import: the system
    /// dependencies of the read units `ModuleEdges` reads (the package's
    /// modules, with a main file in the package).
    static func systemModules(of snapshot: IndexSnapshot) -> [SystemModule] {
        var found: Set<SystemModule> = []
        for unit in snapshot.readUnits where unit.isPackageModule && ModuleEdges.isPackagePath(unit.path) {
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
