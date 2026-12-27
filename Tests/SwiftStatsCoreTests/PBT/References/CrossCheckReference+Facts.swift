//
//  CrossCheckReference+Facts.swift
//  SwiftStatsCoreTests
//
//  The reference's inputs, design §6.1's stored facts in plain values: the
//  syntax types, edges, cycles, import pairs and module values; M7's
//  `typeIndex` rows and `moduleEdge`s with M7b's `typeEdge` rows and system
//  modules; and the scan's own targets, type records and function records.
//  A property's adapter fills them from the product's `CrossCheckFacts`.
//  Nothing here is derived. Every rule is in `CrossCheckReferenceRun`.
//

/// The facts the cross-check reads.
extension CrossCheckReference {
    /// A type's key: M7's three-part identity, plus the kind class that
    /// keeps an extension group apart from every nominal type (design
    /// §6.2's endpoint keys). An index type is always nominal.
    struct Key: Hashable, Sendable {
        /// The target name.
        let module: String
        /// The dotted type path.
        let typePath: String
        /// The file when the type is file-scoped, else "".
        let typeFile: String
        /// Whether it is an extension group.
        let isGroup: Bool
        /// The function it is local to, when both sides name it, else "".
        var localTo = ""

        /// Its spelling in an item's key: module, path, file, kind class.
        var parts: [String] {
            [module, typePath, typeFile, isGroup ? "extensionGroup" : "nominal"]
        }

        /// The path's first name: its outermost type's.
        var outermost: String {
            CrossCheckReference.names(of: typePath)[0]
        }
    }

    /// A syntax type's full identity (design §3.6), its key with `localTo`.
    struct Identity: Hashable, Sendable {
        /// Its key.
        let key: Key
        /// The SwiftStats key of the function it is local to, else "".
        let localTo: String
    }

    /// A target of the package.
    struct Target: Hashable, Sendable {
        /// Its name.
        let name: String
        /// Whether it is a test target.
        let isTest: Bool
        /// Whether its type is `plugin`.
        let isPlugin: Bool
    }

    /// A row of `syntaxType`: its identity, test flag and the primary type
    /// record's position (design §2.3).
    struct SyntaxType: Hashable, Sendable {
        /// Its identity.
        let identity: Identity
        /// Whether its target is a test target.
        let isTest: Bool
        /// Its primary record's file (a group's first fact's).
        let file: String
        /// Its primary record's start line.
        let line: Int
    }

    /// A row of `syntaxTypeEdge`, by its endpoints' identities.
    struct SyntaxEdge: Hashable, Sendable {
        /// The source type.
        let source: Identity
        /// The target type.
        let target: Identity
        /// The raw edge kinds.
        let kinds: [String]
        /// What SwiftCodeMetrics takes the target for, nil when it says
        /// nothing.
        let targetClass: String?
        /// Whether every credited reference spells through a typealias.
        let aliasOnly: Bool
        /// Its credited references.
        let references: Int
        /// Those written inside an `#if`, nil when they weren't counted.
        let conditionalReferences: Int?
        /// The first credited reference's file, nil when none has a place.
        let file: String?
        /// The first credited reference's line.
        let line: Int?
    }

    /// A row of `syntaxModuleEdge`.
    struct SyntaxPair: Hashable, Sendable {
        /// The importing target.
        let sourceModule: String
        /// The imported module.
        let targetModule: String
        /// Its import facts.
        let facts: Int
        /// Those under a condition.
        let conditionalFacts: Int
        /// Those that are `@_exported`.
        let exportedFacts: Int
        /// The distinct conditions, as stored.
        let conditions: [String]
        /// The importing files.
        let files: Int
    }

    /// A target's stored module values (its module-scope roll-up).
    struct ModuleValues: Hashable, Sendable {
        /// `ceAll`.
        let ceAll: Int
        /// `cePackage`.
        let cePackage: Int
        /// `caDirect`.
        let caDirect: Int
        /// `caTests`.
        let caTests: Int
        /// `instability`, nil when SwiftCodeMetrics gave none.
        let instability: Double?
    }

    /// A row of `typeIndex`.
    struct IndexType: Hashable, Sendable {
        /// Its key.
        let key: Key
        /// Its USR.
        let usr: String
        /// Its cycle number, nil when in none.
        let cycle: Int?
    }

    /// A row of `typeEdge` (design §5.4): the referenced type's key, the
    /// owner's key or the container's description, the mask and the first
    /// reference's place.
    struct TypeEdgeRow: Hashable, Sendable {
        /// The referenced type's key.
        let target: Key
        /// The owner type's key, for an owner row.
        let source: Key?
        /// The container's description, for a container row.
        let container: String?
        /// The OR-ed bits (`Mask`).
        let mask: Int
        /// The first reference's file, nil when the row has no place.
        let file: String?
        /// The first reference's line.
        let line: Int?
        /// The first reference's column.
        let column: Int?
    }

    /// A row of `moduleEdge`.
    struct ModuleEdge: Hashable, Sendable {
        /// The importing target.
        let sourceModule: String
        /// The imported module.
        let targetModule: String
        /// Whether its kind is `package` (else `dependency`).
        let isPackage: Bool
        /// The references to the module's definitions, nil for a
        /// dependency, whose references aren't read.
        let references: Int?
        /// The importing files.
        let files: Int
    }

    /// A row of `indexSystemModule`.
    struct SystemModule: Hashable, Sendable {
        /// The target.
        let module: String
        /// The system module it depends on.
        let systemModule: String
    }

    /// A line and column.
    struct Position: Hashable, Comparable, Sendable {
        /// The line.
        let line: Int
        /// The column.
        let column: Int

        static func < (lhs: Self, rhs: Self) -> Bool {
            (lhs.line, lhs.column) < (rhs.line, rhs.column)
        }
    }

    /// A type record of the scan (`types[]`).
    struct TypeRecord: Hashable, Sendable {
        /// Its target.
        let module: String
        /// Its rendered name.
        let name: String
        /// Its file.
        let file: String
        /// Whether its kind is `extension`.
        let isExtension: Bool
        /// Its `isLocal`.
        let isLocal: Bool
        /// Its range's start.
        let start: Position
        /// Its range's end.
        let end: Position
        /// Whether it has an `ifConfig`.
        let hasIfConfig: Bool
    }

    /// The type a function record belongs to, for a local type's `localTo`.
    struct FunctionType: Hashable, Sendable {
        /// The record's target.
        let module: String
        /// The record's type path, nil for a free function.
        let typePath: String?
        /// The record's type file, "" when not file-scoped.
        let typeFile: String
        /// The key of the record this one is nested in, if any.
        let parentKey: String?
    }

    /// Design §6.1's inputs.
    struct Facts: Sendable {
        /// The targets.
        var targets: [Target] = []
        /// `syntaxType`.
        var syntaxTypes: [SyntaxType] = []
        /// `syntaxTypeEdge`.
        var syntaxEdges: [SyntaxEdge] = []
        /// The syntax cycles, each by its members' identities.
        var syntaxCycles: [[Identity]] = []
        /// `syntaxModuleEdge`.
        var syntaxPairs: [SyntaxPair] = []
        /// The stored module values by target name.
        var syntaxValues: [String: ModuleValues] = [:]
        /// `typeIndex`.
        var indexTypes: [IndexType] = []
        /// `typeEdge`.
        var typeEdges: [TypeEdgeRow] = []
        /// `indexSystemModule`.
        var systemModules: [SystemModule] = []
        /// `moduleEdge`.
        var moduleEdges: [ModuleEdge] = []
        /// The scan's type records.
        var typeRecords: [TypeRecord] = []
        /// Each function record's type, by its key.
        var functionTypes: [String: FunctionType] = [:]
    }
}
