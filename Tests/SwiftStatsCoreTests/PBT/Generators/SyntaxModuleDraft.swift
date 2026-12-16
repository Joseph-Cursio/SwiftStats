//
//  SyntaxModuleDraft.swift
//  SwiftStatsCoreTests
//
//  The decisions behind one small drafted package (M7b, design §9.4,
//  `SyntaxModuleGen`): up to three targets (`Alpha`, `Beta` and the dashed
//  `gamma-kit`, C99 `gamma_kit`, sometimes a test target that no other
//  target's file names), each of one to three files (sometimes
//  `Ze\u{301}ro.swift`, spelled in NFD, then `Zf.swift`, so NFC order and
//  raw-byte order disagree), over a fixed pool of five type slots per
//  target. A slot is a struct, class, enum, protocol or actor, top level or
//  nested in an earlier slot of its target (textually, or through an
//  extension of its parent, in its own file), top-level ones sometimes
//  `private`. References run from one slot to another in one of seven forms
//  (a stored property or case payload, a signature, a body, a typealias, an
//  inheritance clause, a conformance through an extension, a member of an
//  extension), local types sit in a function of a slot (or a free function)
//  and name a slot, mostly of their own target, by a stored property or a
//  method's parameter, some taking the host, name and named slot of the
//  local before them, extension groups extend `Array` or `String`, or
//  `Double`, a type the fixture platform table leaves out (some declaring a
//  struct nested in the extended type, some extending the type of the group
//  before them in another file of its target), and each file may import
//  `_Concurrency`, `Foundation`, or `Darwin` under `#if canImport(Darwin)`;
//  a top-level slot may be declared again under `#if TWIN`; and a slot may
//  be named like a platform type, `Bool`, while another slot of its target
//  names the platform type, spelled `Swift.Bool`. Decisions that name a
//  slot the package doesn't hold are dropped by the interpreter
//  (`SyntaxModuleDraft+Text`), never by the engine, so a shrunk draft stays
//  a valid package. An addition edit may add fresh types or one more
//  `import` line (`+Additions`); a drawn draft has neither. The text never
//  has to compile: SwiftStats and SwiftCodeMetrics read syntax only.
//

import Testing

/// One drafted package of a few targets, files and types.
struct SyntaxModuleDraft: Sendable, CustomTestStringConvertible {
    /// A slot's declaration kind.
    enum Kind: String, CaseIterable, Sendable {
        /// An `actor`.
        case actorType = "actor"
        /// A `class`.
        case classType = "class"
        /// An `enum`.
        case enumType = "enum"
        /// A `protocol`.
        case protocolType = "protocol"
        /// A `struct`.
        case structType = "struct"
    }

    /// How a reference names its target.
    enum Form: String, CaseIterable, Sendable {
        /// A member typed through a typealias the source declares (a
        /// protocol's typealias at file scope).
        case alias
        /// A local variable's type in a member's body (a protocol's in an
        /// extension).
        case body
        /// A conformance added by an extension in the source's file.
        case conformance
        /// A computed property of an extension in some file of the target.
        case extensionMember
        /// The source's inheritance clause.
        case inherit
        /// A function parameter's type.
        case signature
        /// A stored property's type, an enum case's payload, or a
        /// protocol's property requirement.
        case stored
    }

    /// What a file imports beside the targets it names.
    enum Imports: String, CaseIterable, Sendable {
        /// `Darwin` under `#if canImport(Darwin)`.
        case conditional
        /// `Foundation`.
        case foundation
        /// `_Concurrency`, a module Spec §10.2 leaves out of `ceAll` (as it
        /// does `Swift` and `_StringProcessing`).
        case implicit
        /// Nothing more.
        case bare
    }

    /// One type slot's decisions.
    struct Slot: Sendable {
        /// Whether the package declares it.
        let present: Bool
        /// Its kind.
        let kind: Kind
        /// The file it is declared in when top level or in an extension.
        let file: Int
        /// Its parent, a slot of its target: honoured when earlier, held
        /// and no protocol.
        let parent: Int
        /// Whether a nested slot is declared in an extension of its parent.
        let inExtension: Bool
        /// Whether a top-level slot is `private`.
        let fileScoped: Bool
    }

    /// One reference between two slots, by their places in the pool.
    struct Reference: Sendable {
        /// The slot that names.
        let source: Int
        /// The slot it names.
        let target: Int
        /// How it names it.
        let form: Form
    }

    /// One local type: `Local<name>` in a function of `host`.
    struct Local: Sendable {
        /// The slot whose function holds it; a free function of its
        /// target's first file when the slot isn't held or is a protocol.
        /// A sibling's is the local's before it (`placedLocals`).
        let host: Int
        /// Its name's number; a sibling's is the local's before it.
        let name: Int
        /// The slot its member names: as drawn, or, when `sameTarget`, the
        /// slot of that offset in the local's placed target; a sibling's is
        /// the local's before it (`placedLocals`).
        let target: Int
        /// How its member names `target`: `stored`, a stored property, or
        /// `signature`, a method's parameter (the only two drawn; any other
        /// renders as `stored`).
        let form: Form
        /// Whether it takes the host, name and named slot of the local
        /// before it, so two locals of one name sit in two functions of one
        /// host, or two free functions of its target when the host isn't
        /// held or is a protocol, and name one type: one three-part key,
        /// two `localTo`s, two in-edge sources of that type (design §3.4,
        /// §3.5). Ignored on the first local.
        let sibling: Bool
        /// Whether its member names a slot of its own placed target, so
        /// it can give an edge (SwiftCodeMetrics' edges never cross a
        /// module, Spec §9.4). A drawn sibling's is ignored: placed, it
        /// carries the local's before it, whose slot it takes
        /// (`placedLocals`).
        let sameTarget: Bool
    }

    /// One extension of a type its module doesn't declare: an extension
    /// group (Spec §2.2). A drawn sibling's target, extended type and file
    /// are already taken from the group before it
    /// (`SyntaxModuleGen.siblingGroups(_:fileCounts:)`).
    struct Group: Sendable {
        /// The target declaring it.
        let module: Int
        /// The extended type, an index into `groupTypes`, when not
        /// `external`.
        let extended: Int
        /// Whether it extends `externalName`, a type neither its module
        /// nor the platform table declares, instead.
        let external: Bool
        /// The file holding it.
        let file: Int
        /// The slot its member's parameter names.
        let target: Int
        /// Whether it also declares a struct, `Inner<number>`, nested in
        /// the extended type: a module type whose path is the group's, then
        /// its own name, `Array.Inner0` (design §3.2's expected path).
        let nested: Bool

        /// The type it extends, as written: SwiftCodeMetrics keys its
        /// group by that name, external and platform alike.
        var extendedType: String {
            let platform = SyntaxModuleDraft.groupTypes
            return external ? SyntaxModuleDraft.externalName : platform[extended % platform.count]
        }
    }

    /// A second declaration of a top-level slot, under `#if TWIN`, in
    /// another file of its target when it has two or more, and of another
    /// kind (`twinDeclaration`): SwiftCodeMetrics merges the two as
    /// variants of one type whose kind is its first declaration's in walk
    /// order, and SwiftStats' primary record is that declaration (M7b
    /// design §3.2).
    struct Twin: Sendable {
        /// The slot declared again.
        let place: Int
        /// The file holding the second declaration.
        let file: Int
        /// Its kind.
        let kind: Kind
    }

    /// A slot named like a platform type, `platformName`, and a use of
    /// the platform type spelled `Swift.<Name>` by another slot of its
    /// target (`shadowedPlace`, `shadowUser`): SwiftCodeMetrics resolves a
    /// name qualified by a platform module from the platform table, so the
    /// use names the module's type in no edge, though its plain name would
    /// (Spec §7.3, "Module qualification" and "Outcome buckets").
    struct Shadow: Sendable {
        /// No such slot or use, as a hand-built draft takes.
        static let absent = Self(present: false, module: 0, place: 0, source: 0, form: .stored)

        /// Whether the package has one.
        let present: Bool
        /// The target of both slots.
        let module: Int
        /// The offset in its target of the slot named `platformName`.
        let place: Int
        /// Picks the use's slot, another offset of the same target:
        /// `place + 1 + source % (slotsPerTarget - 1)`, wrapped.
        let source: Int
        /// How the use names the platform type: `stored`, `signature` or
        /// `body` (any other renders as `stored`).
        let form: Form
    }

    /// The targets' names, the third dashed so its C99 name differs.
    static let targetNames = ["Alpha", "Beta", "gamma-kit"]
    /// Each target's type name prefix.
    static let prefixes = ["A", "B", "G"]
    /// Type slots per target. Assumed: five give nesting three deep,
    /// cycles of three and slots left out, in a module small enough to
    /// measure in a few milliseconds.
    static let slotsPerTarget = 5
    /// Each target's file names, in no sorted order, so the walk's own
    /// order shows.
    static let fileNames = ["Main.swift", "extra.swift", "Zed.swift"]
    /// Each target's file names when `nfdFiles`: the first spelled in NFD,
    /// `e` then U+0301, and the second its sibling, so their raw bytes
    /// order them `Ze\u{301}ro`, `Zf` (`e` < `f`) and their NFC orders them
    /// `Zf`, `Z\u{E9}ro` (`f` < `\u{E9}`); `Zed.swift` comes first either
    /// way.
    static let nfdFileNames = ["Ze\u{301}ro.swift", "Zf.swift", "Zed.swift"]
    /// The platform types an extension group extends.
    static let groupTypes = ["Array", "String"]
    /// The type an `external` group extends: a standard library type, so
    /// the text compiles, that the fixture platform table every drafted
    /// property measures with leaves out, so SwiftCodeMetrics reads it as
    /// an external name of unknown module (Spec §7.3, "Outcome buckets").
    /// Not generic, and named by no other text of a draft or as a nested
    /// type (a nested name makes it unresolved, not external).
    static let externalName = "Double"
    /// The platform type a `Shadow`'s slot is named like: in the fixture
    /// platform table, not generic, so `Swift.Bool` compiles bare, and
    /// named by no other text of a draft (`Int` and `String` are).
    static let platformName = "Bool"

    /// How many targets the package has.
    let targetCount: Int
    /// Whether the third target, `gamma-kit`, is a test target, under
    /// `Tests/`: SwiftPM lets no other target depend on one, so the
    /// interpreter drops another target's references to its slots, and a
    /// local's or group's member that names one takes `Int` instead
    /// (`named(_:from:held:)`).
    let thirdIsTest: Bool
    /// Each target's file count.
    let fileCounts: [Int]
    /// Whether every target's files are named from `nfdFileNames`, not
    /// `fileNames`.
    let nfdFiles: Bool
    /// Every slot, target by target.
    let slots: [Slot]
    /// The references.
    let references: [Reference]
    /// The local types.
    let locals: [Local]
    /// The extension groups' extensions.
    let groups: [Group]
    /// Each file's extra imports, target by target, `fileNames.count` per
    /// target.
    let imports: [Imports]
    /// The second declarations.
    let twins: [Twin]
    /// The slot named like a platform type, and the platform type's use.
    let shadow: Shadow
    /// One to three fresh types an addition declares, naming only each
    /// other, in a fresh file or a fresh target: none as drawn (round 2's
    /// `SyntaxModuleEditGen+Additions`).
    var fresh: Fresh?
    /// An import an addition adds to one file: none as drawn.
    var addedImport: AddedImport?

    /// The package's files, readable, each under its target's folder.
    var testDescription: String {
        listing(names: .standard)
    }

    /// The target of the slot at `place`.
    static func target(of place: Int) -> Int {
        place / slotsPerTarget
    }

    /// The names of the files of the target at `target`, in file order.
    func fileNames(of target: Int) -> [String] {
        Array((nfdFiles ? Self.nfdFileNames : Self.fileNames).prefix(fileCounts[target]))
    }

    /// Whether the target at `target` is a test target.
    func isTest(_ target: Int) -> Bool {
        thirdIsTest && target == Self.dashedPlace
    }

    /// The draft with `slots` instead of its own, its additions kept.
    func with(slots replaced: [Slot]) -> Self {
        Self(
            targetCount: targetCount,
            thirdIsTest: thirdIsTest,
            fileCounts: fileCounts,
            nfdFiles: nfdFiles,
            slots: replaced,
            references: references,
            locals: locals,
            groups: groups,
            imports: imports,
            twins: twins,
            shadow: shadow,
            fresh: fresh,
            addedImport: addedImport
        )
    }

    /// The draft with `added` after its references, its additions kept.
    func adding(_ added: [Reference]) -> Self {
        Self(
            targetCount: targetCount,
            thirdIsTest: thirdIsTest,
            fileCounts: fileCounts,
            nfdFiles: nfdFiles,
            slots: slots,
            references: references + added,
            locals: locals,
            groups: groups,
            imports: imports,
            twins: twins,
            shadow: shadow,
            fresh: fresh,
            addedImport: addedImport
        )
    }
}
