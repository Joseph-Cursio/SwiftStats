//
//  CrossCheckWorld+Functions.swift
//  SwiftStatsCoreTests
//
//  The function records of a `CrossCheckWorld`, their USRs, and the types
//  local to a function.
//
//  Both sides name a local type's function when "an index type's function is
//  the one with the longest stored USR (a subscript's getter's too) that the
//  type's begins with", it is the syntax type's `localTo`, and "no other USR
//  of the key has that function" (`Docs/m7b-design-v2.md` §3.5). So each USR
//  here begins with its function's own, which the function's record holds in
//  either place, or doesn't hold: Swift code that isn't in the index, and an
//  Objective-C method, whose USR is spelled otherwise. An initial value is no
//  record, so its local types' USRs begin with none.
//
//  Which types share a key is stated where they are declared (`share`), and
//  never found from the USRs.
//

@testable import SwiftStatsCore

extension CrossCheckWorld {
    /// What stands in a label before the function a local type is in.
    static let localMark = " in "

    /// How the next function is named, when its entry doesn't say: by the
    /// world's list in turn, and by its USR in a world without one.
    private var nextNaming: FunctionNaming {
        namings.isEmpty ? .usr : namings[functions.count % namings.count]
    }

    /// `path` of `module` with its function, as `label(of:)` writes it.
    static func label(_ plain: String, in function: String) -> String {
        plain + localMark + function
    }

    /// Adds the function `name`, in the type `owner` or in none. Gives its
    /// record's key.
    mutating func addFunction(named name: String, of owner: String?, in module: String) -> String {
        addFunction(named: name, of: owner, in: module, naming: nextNaming)
    }

    /// Adds the function `name`, in the type `owner` or in none, whose record
    /// has the USRs `naming` says. Only a type's can be a subscript or
    /// an Objective-C method. Gives its record's key.
    mutating func addFunction(
        named name: String,
        of owner: String?,
        in module: String,
        naming: FunctionNaming
    ) -> String {
        let path = owner.map { Self.path(of: $0) }
        let file = owner.map(Self.typeFile(of:)) ?? ""
        let key = "\(module)::" + (path.map { "\($0)." } ?? "") + "func \(name)\(functions.count)()"
        functions[key] = CrossCheckFacts.FunctionType(
            module: module,
            typePath: path,
            typeFile: file.isEmpty ? nil : file
        )
        let plainer: FunctionNaming = naming.isNamed ? .usr : .absent
        setUSRs(of: key, "s:\(key)F", owner == nil ? plainer : naming)
        return key
    }

    /// Adds the function `name` nested in the function `parent`. Its record
    /// has no type path of its own. Gives its key.
    mutating func addFunction(named name: String, inside parent: String, in module: String) -> String {
        addFunction(named: name, inside: parent, in: module, naming: nextNaming)
    }

    /// The same with the USR `naming` says, which begins with the parent's.
    mutating func addFunction(
        named name: String,
        inside parent: String,
        in module: String,
        naming: FunctionNaming
    ) -> String {
        let key = "\(module)::func \(name)\(functions.count)()"
        functions[key] = CrossCheckFacts.FunctionType(
            module: module,
            typePath: nil,
            typeFile: nil,
            parentKey: parent
        )
        setUSRs(of: key, "\(functionStarts[parent] ?? "s:")\(key)F", naming.isNamed ? .usr : .absent)
        return key
    }

    /// Has the record of the function `key` hold what `naming` says, where its
    /// local types' USRs begin with `start`.
    private mutating func setUSRs(of key: String, _ start: String, _ naming: FunctionNaming) {
        functionStarts[key] = start
        functionUSRs.append(naming.entry(of: key, start: start))
    }

    /// States that the types at `plain`, a label with no function, share a
    /// key: that one of them is no local type, or that both sides don't name
    /// the function of one. Their labels then name no function. Said before
    /// the local ones are declared.
    mutating func share(_ plain: String) {
        shared.insert(plain)
    }

    /// The label of `identity`: its own, and the function it is local to,
    /// which an item prints "when exactly one syntax type holds the key"
    /// (§6.6), and types that share a key don't have.
    func label(of identity: SyntaxTypeIdentity) -> String {
        let plain = Self.label(identity)
        let isPlain = identity.localTo.isEmpty || shared.contains(plain)
        return isPlain ? plain : Self.label(plain, in: identity.localTo)
    }

    /// Adds a local type `plain` of the function `localTo`, which both sides
    /// have. Gives its label.
    @discardableResult
    mutating func addLocal(_ plain: String, localTo: String, file: String, range: SourceSpan) -> String {
        addLocalSyntaxType(plain, localTo: localTo, file: file, range: range)
        return addLocalNode(plain, localTo: localTo)
    }

    /// Adds a second local type of `label`'s name to its function `localTo`,
    /// in the lines of `record`. The syntax side has one type for the two.
    mutating func addLocalNamesake(of label: String, in record: CrossCheckFacts.TypeRecord, localTo: String) {
        let plain = "\(record.module)/\(Self.path(of: label))"
        addLocalRecord(plain, file: record.file, range: roomInside(record))
        addLocalNode(plain, localTo: localTo)
    }

    /// Adds the syntax type of a local type `plain` of the function `localTo`
    /// and its record.
    mutating func addLocalSyntaxType(_ plain: String, localTo: String, file: String, range: SourceSpan) {
        addLocalRecord(plain, file: file, range: range)
        addSyntaxType(plain, localTo: localTo, file: file, line: range.start.line)
    }

    /// Adds the record of a local type `plain`.
    private mutating func addLocalRecord(_ plain: String, file: String, range: SourceSpan) {
        records.append(
            CrossCheckFacts.TypeRecord(
                module: Self.module(of: plain),
                name: Self.path(of: plain),
                file: file,
                isExtension: false,
                isLocal: true,
                range: range,
                hasIfConfig: false
            )
        )
    }

    /// Adds a USR of a local type `plain` of the function `localTo`, which
    /// begins with the function's. Gives its label.
    @discardableResult
    private mutating func addLocalNode(_ plain: String, localTo: String) -> String {
        let start = "\(functionStarts[localTo] ?? "s:" + localTo)/\(Self.path(of: plain))"
        let label = label(of: Self.identity(plain, localTo: localTo))
        let count = indexNodes.count { $0.usr.hasPrefix(start + "#") }
        indexNodes.append(
            IndexNode(usr: "\(start)#\(count)", identity: Self.identity(plain, localTo: localTo), label: label)
        )
        return label
    }

    /// Adds a syntax type of `label`'s name that is local to a free function,
    /// and that M7 has no row of: the two share a key.
    mutating func addLocalTwin(of label: String) {
        let module = Self.module(of: label)
        let file = "Sources/\(module)/Twins.swift"
        let twin = addFunction(named: "twin", of: nil, in: module)
        share(label)
        addLocalSyntaxType(label, localTo: twin, file: file, range: nextBlock(in: file))
    }
}
