//
//  PropertyTestMatcher.swift
//  SwiftStatsCore
//
//  Whether a property test checks a function (PRD §7.11), by what its
//  pieces write (`PropertyTestPieces`). A heuristic, since types are never
//  read. How a piece must write the function depends on it:
//  - A free function: a call with fitting labels (`CallSignature`), or its
//    name without a call (`[fold]`), bare or qualified by its module, where
//    neither the piece nor the test's own code declares that name.
//  - A static method: such a call on its type (`T.f(…)`, or a typealias of
//    it) or on an implicit one (`.f(…)`).
//  - An instance method: such a call on a value, that is on anything but an
//    implicit member or a name with a capital, which is taken for a type.
//  - Either method, on its type without a call (`T.f`, `T.f(by:)`), as a
//    function passed or kept in a table is written, and called on `self` or
//    `Self` in an extension of its type.
//  - An initialiser: a call of its type, or of a typealias of it, with
//    fitting labels (`T(…)`, `T.init(…)`).
//  - An operator: its use. A getter or setter: a read of its property, a
//    static one's not on another type, and none only on `self` or `Self`
//    outside an extension of its type.
//  - `encode(to:)` and `init(from:)`: a call of any `encode` or `decode`,
//    as a coder makes the call.
//  An unlabelled trailing closure doesn't fit a parameter whose type is
//  known to be no function. A member needs one of the pieces to name its
//  type too, or the test to sit in a file named for the member's file or
//  type (`TestNameMatcher`). So `tally.report()` doesn't check
//  `BuildRows.report()` unless the test also names `BuildRows`. The type
//  isn't needed for a protocol extension's member, which is called on types
//  of any name, nor for one of a type the package doesn't declare
//  (`extension String`), whose values tests write as literals; an operator
//  or a coder's member of such a type still needs it. A `private` or
//  `fileprivate` function, or one nested in another, is checked by none: no
//  test can call it.
//

/// Tells which property tests check a function.
struct PropertyTestMatcher {
    /// A free function or global, as the rule reads it.
    private struct Free {
        /// Its record.
        let record: FunctionRecord
        /// Its name, without backticks.
        let name: String
        /// Its module's name.
        let module: [String]
        /// Its parameters; nil for a global.
        let signature: CallSignature?
    }

    /// A type's member, as the rule reads it.
    private struct Member {
        /// Its record.
        let record: FunctionRecord
        /// Its name, without backticks.
        let name: String
        /// Its parameters; nil for an accessor.
        let signature: CallSignature?
        /// Its type's simple name, without backticks.
        let typeName: String
        /// The qualifiers its type may be written with (`TypePathMatch`).
        let allowed: [String]
        /// Its selector (`MemberSelector`); empty when it has none.
        let selector: String
        /// Whether it is a protocol extension's.
        let isExtension: Bool

        /// Whether it is a static or class member.
        var isStatic: Bool {
            selector.hasPrefix("static ")
        }
    }

    /// The selectors of `Codable`'s members (`MemberSelector`), which only
    /// a coder calls, by the coder's own method.
    private static let coders = ["encode(to: Encoder)": "encode", "init(from: Decoder)": "decode"]
    /// Common types outside the package that are no functions.
    private static let plainTypes: Set<String> = [
        "Array", "Bool", "Character", "Data", "Date", "Dictionary", "Double", "Float", "Int", "Set", "String",
        "Substring", "UInt", "URL", "UUID"
    ]

    /// Each file's function and initialiser records' parameters, by start.
    private let signatures: [String: [SourcePosition: CallSignature]]
    /// Each file's member records' selectors, by start.
    private let selectors: [String: [SourcePosition: String]]
    /// The typealiases a test can name a type by.
    private let aliases: TypeAliasIndex
    /// The simple names of the types production targets declare.
    private let declared: Set<String>
    /// The names a test file named for a production file or type has.
    private let subjects: Set<String>
    /// Tells protocols from concrete types.
    private let witnesses: CoverageWitnesses

    /// A matcher over `measured`'s records and tests.
    init(measured: ScanMeasurements) {
        let testModules = Set(measured.tests.map(\.module))
        let production = measured.types.filter { type in
            type.kind != .extensionDeclaration && testModules.contains(type.module) == false
        }
        declared = Set(production.compactMap { TypePathMatch.components(of: $0.name).last })
        subjects = declared.union(
            measured.parsed.filter { testModules.contains($0.module) == false }
                .map { TestNameMatcher.baseName($0.file.path) }
        )
        aliases = TypeAliasIndex(measured: measured)
        // An alias's name may be a function type's (`typealias Predicate = (Int) -> Bool`).
        let plain = declared.union(Self.plainTypes).subtracting(aliases.productionNames)
        signatures = measured.signatures.mapValues { file in
            file.mapValues { $0.refusingClosures(for: plain) }
        }
        selectors = measured.selectors
        witnesses = CoverageWitnesses(measured: measured)
    }

    /// Whether `record` is an operator function.
    private static func isOperator(_ record: FunctionRecord) -> Bool {
        guard record.kind == .function, let first = record.name.first else {
            return false
        }
        return first != "`" && first != "_" && first.isLetter == false
    }

    /// Whether `piece` writes the free function or global `free`.
    private static func writes(_ free: Free, in piece: PropertyTestPiece) -> Bool {
        if isOperator(free.record) {
            return piece.references.operators.contains(free.name)
        }
        let isNamed = { (written: [String]) in
            written.isEmpty ? piece.isFree(free.name) : written == free.module
        }
        if free.record.kind == .accessor {
            return piece.qualifiers(of: free.name).contains(where: isNamed)
        }
        guard let signature = free.signature else {
            return false
        }
        let isCalled = piece.calls(of: free.name).contains { call in
            guard call.isInitializer == false, call.fits(signature) else {
                return false
            }
            return call.receiver == .bare ? piece.isFree(free.name) : call.isQualified(within: free.module)
        }
        return isCalled || piece.valueQualifiers(of: free.name).contains(where: isNamed)
    }

    /// Tells whether a test made of the pieces given, in the test file whose
    /// test name is given, checks `record`; nil when no test can.
    func check(of record: FunctionRecord) -> (([PropertyTestPiece], String) -> Bool)? {
        guard [.fileprivate, .local, .private].contains(record.access) == false else {
            return nil
        }
        let name = TestReferences.unescaped(record.name)
        let signature = signatures[record.file]?[record.range.start]
        guard let typePath = record.typePath else {
            let module = [C99Identifier.moduleName(of: record.module)]
            let free = Free(record: record, name: name, module: module, signature: signature)
            return { pieces, _ in pieces.contains { Self.writes(free, in: $0) } }
        }
        let member = Member(
            record: record,
            name: name,
            signature: signature,
            typeName: TypePathMatch.components(of: typePath).last ?? "",
            allowed: TypePathMatch.allowedQualifiers(module: record.module, path: typePath),
            selector: selectors[record.file]?[record.range.start] ?? "",
            isExtension: witnesses.isProtocol(typePath, in: record.module)
        )
        let needsNoType = isWrittenOnAnyType(member)
        return { pieces, testName in
            guard pieces.contains(where: { writes(member, in: $0) }) else {
                return false
            }
            return needsNoType || pieces.contains { names(member, in: $0) }
                || TestNameMatcher.isNamed(testName, forFile: record.file, typeName: member.typeName, among: subjects)
        }
    }

    /// Whether `member`'s type needn't be named.
    private func isWrittenOnAnyType(_ member: Member) -> Bool {
        if member.isExtension {
            return true
        }
        return declared.contains(member.typeName) == false && Self.isOperator(member.record) == false
            && Self.coders[member.selector] == nil
    }

    /// Whether `piece` names `member`'s type, itself or by a typealias.
    private func names(_ member: Member, in piece: PropertyTestPiece) -> Bool {
        let isNamed = piece.qualifiers(of: member.typeName).contains { written in
            TypePathMatch.isSuffix(written, of: member.allowed)
        }
        return isNamed
            || aliases.aliases(of: member.typeName, in: piece.caller.file, of: piece.caller.module)
            .contains { piece.qualifiers(of: $0).isEmpty == false }
    }

    /// Whether `piece` writes `member`, its type aside.
    private func writes(_ member: Member, in piece: PropertyTestPiece) -> Bool {
        if Self.isOperator(member.record) {
            return piece.references.operators.contains(member.name)
        }
        if let coder = Self.coders[member.selector] {
            return piece.calls(of: coder).contains(where: \.isMember)
        }
        if member.record.kind == .accessor {
            return reads(member, in: piece)
        }
        guard let signature = member.signature else {
            return false
        }
        if member.record.kind == .initializer {
            let names = aliases.aliases(of: member.typeName, in: piece.caller.file, of: piece.caller.module)
            return names.union([member.typeName]).contains { name in
                piece.calls(of: name).contains { $0.isQualified(within: member.allowed) && $0.fits(signature) }
            }
        }
        return piece.calls(of: member.name).contains { call in
            call.isInitializer == false && call.fits(signature) && isPlaced(call, for: member, in: piece)
        } || piece.valueQualifiers(of: member.name).contains { isType($0, of: member, in: piece) }
    }

    /// Whether `piece` reads the property whose accessor `member` is. A
    /// static one isn't read by a name written only on other types, nor any
    /// by one written only on `self` or `Self` outside its type, which is
    /// the test's own.
    private func reads(_ member: Member, in piece: PropertyTestPiece) -> Bool {
        guard piece.references.members.contains(member.name) else {
            return false
        }
        let written = piece.qualifiers(of: member.name).filter { $0.isEmpty == false }
        guard member.isExtension == false, written.isEmpty == false else {
            return true
        }
        if member.isStatic {
            return piece.references.values.contains("." + member.name)
                || written.contains { isType($0, of: member, in: piece) }
        }
        return piece.caller.types.contains(member.typeName)
            || written.contains { $0 != [CallReference.enclosingType] }
    }

    /// Whether `call`, in `piece`, is written where a call of `member` is:
    /// on its type for a static method, on a value for an instance one.
    private func isPlaced(_ call: CallReference, for member: Member, in piece: PropertyTestPiece) -> Bool {
        switch call.receiver {
        case .bare:
            return false

        case .implicit:
            return member.isStatic

        case .expression:
            return member.isStatic == false

        case .selfReference:
            return member.isExtension || piece.caller.types.contains(member.typeName)

        case .path(let written):
            if isType(written, of: member, in: piece) {
                // `T.f(by:)` names an instance method too, and calls none.
                if case .labelled = call.shape {
                    return true
                }
                return member.isStatic
            }
            let isCapitalised = written.last?.first?.isUppercase == true
            return member.isStatic ? member.isExtension : isCapitalised == false
        }
    }

    /// Whether the chain of names `written`, in `piece`, is `member`'s type,
    /// qualified by a suffix of its path, a typealias of it, or `Self` in an
    /// extension of it.
    private func isType(_ written: [String], of member: Member, in piece: PropertyTestPiece) -> Bool {
        guard let last = written.last else {
            return false
        }
        if last == member.typeName {
            return TypePathMatch.isSuffix(Array(written.dropLast()), of: member.allowed)
        }
        if written == [CallReference.enclosingType] {
            return piece.caller.types.contains(member.typeName)
        }
        return aliases.names(member.typeName, as: last, in: piece.caller.file, of: piece.caller.module)
    }
}
