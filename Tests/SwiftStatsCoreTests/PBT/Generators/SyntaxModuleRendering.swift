//
//  SyntaxModuleRendering.swift
//  SwiftStatsCoreTests
//
//  Renders a `SyntaxModuleDraft` (M7b, design §9.4): each kept reference,
//  placed local type (its member a stored property or a method's
//  parameter, naming `Int` when its target is a test target's slot its
//  own target may not name), group (likewise; an extension of `Array`,
//  `String` or the external `Double`) and twin is placed as a member, an
//  inheritance clause entry or a file-scope block (a group's struct,
//  `Inner<number>`, nested in its extension beside its member), as
//  `SyntaxModuleDraft.Form` says for the source's kind (an enum takes a
//  stored reference as a case payload, a protocol takes requirements, and
//  its bodies and typealiases go to file scope), and a `Shadow`'s use of
//  the platform type, spelled `Swift.Bool`, as a member `plat` of its
//  slot; then each file's text is assembled. Indentation is four spaces a
//  level. Each placed text carries marks on its lines, so the rendering
//  also reports where each declaration and reference went (`+Lines`).
//  Slots' names and the C99 names imports spell come from a
//  `SyntaxModuleNames` table, today's unless a rename gives another. An
//  addition's `import` line follows a file's other imports; its fresh
//  file, and an import in a file of its own, are rendered apart
//  (`SyntaxModuleDraft+Text`).
//

/// The placed members and blocks of one draft, and its files' texts.
struct SyntaxModuleRendering {
    /// One level of indentation.
    static let indent = "    "

    /// The draft.
    let draft: SyntaxModuleDraft
    /// The slot, target and C99 names it spells.
    let names: SyntaxModuleNames
    /// Its held slots, named from `names`.
    let held: [Int: SyntaxModuleDraft.Resolved]
    /// Each slot's members, by place, in placing order.
    private(set) var members: [Int: [Piece]] = [:]
    /// Each slot's inheritance clause entries, by place.
    private(set) var inherited: [Int: [String]] = [:]
    /// The marks on each slot's declaration line beside its own: its
    /// inheritance clause's references, by place.
    private(set) var clauseMarks: [Int: [Mark]] = [:]
    /// Each file's file-scope blocks, by target, then file.
    private(set) var blocks: [Int: [Int: [Piece]]] = [:]
    /// The other targets each target names, by target.
    private(set) var named: [Int: Set<Int>] = [:]

    /// A rendering of `draft` with today's names, nothing placed yet.
    init(_ draft: SyntaxModuleDraft) {
        self.init(draft, names: .standard)
    }

    /// A rendering of `draft` spelling `names`, nothing placed yet.
    init(_ draft: SyntaxModuleDraft, names: SyntaxModuleNames) {
        self.draft = draft
        self.names = names
        held = draft.resolved(names: names)
    }

    /// `text`'s lines, each prefixed by `levels` indentations.
    static func indented(_ text: String, levels: Int) -> [String] {
        let pad = String(repeating: indent, count: levels)
        return text.split(separator: "\n", omittingEmptySubsequences: false).map { pad + $0 }
    }

    /// A twin's kind: `drawn`, or the next kind when that is `type`'s own,
    /// so the merged type's kind always follows the walk's order.
    static func twinKind(
        _ drawn: SyntaxModuleDraft.Kind,
        of type: SyntaxModuleDraft.Resolved
    ) -> SyntaxModuleDraft.Kind {
        let kinds = SyntaxModuleDraft.Kind.allCases
        guard drawn == type.kind, let place = kinds.firstIndex(of: drawn) else {
            return drawn
        }
        return kinds[(place + 1) % kinds.count]
    }

    /// A twin's file: one of its target's `files` other than `type`'s
    /// when there are two or more, picked by `drawn`, so a walk that
    /// follows the input's file order shows.
    static func twinFile(_ drawn: Int, of type: SyntaxModuleDraft.Resolved, files: Int) -> Int {
        files > 1 ? (type.file + 1 + drawn % (files - 1)) % files : 0
    }

    /// A member named `member` of type `type` in a type of `kind`: a case
    /// payload in an enum, a requirement in a protocol, else a stored
    /// property.
    static func stored(_ member: String, _ type: String, in kind: SyntaxModuleDraft.Kind) -> String {
        switch kind {
        case .enumType:
            "case \(member)(\(type))"
        case .protocolType:
            "var \(member): \(type) { get }"
        case .actorType, .classType, .structType:
            "let \(member): \(type)"
        }
    }

    /// Places every kept reference, local type and group.
    mutating func place() {
        for (index, reference) in draft.keptReferences {
            guard let source = held[reference.source], let target = held[reference.target] else {
                continue
            }
            name(target.target, from: source.target)
            place(reference.form, index: index, from: source, naming: target.path)
        }
        for (index, local) in draft.placedLocals.enumerated() {
            placeLocal(local, index: index)
        }
        for (index, group) in draft.groups.enumerated() where group.module < draft.targetCount {
            let target = draft.named(group.target, from: group.module, held: held)
            if let target {
                name(target.target, from: group.module)
            }
            let member = "func group\(index)(_ value: \(target?.path ?? "Int")) {}"
            let inner = group.nested ? "\n\(Self.indent)struct Inner\(index) {}" : ""
            let block = "extension \(group.extendedType) {\n\(Self.indent)\(member)\(inner)\n}"
            var marks: [Mark: Int] = [.group(index): 0, .groupMember(index): 1]
            marks[.groupInner(index)] = group.nested ? Self.thirdLine : nil
            add(Piece(block, marks: marks), target: group.module, file: group.file % draft.fileCounts[group.module])
        }
        for (index, twin) in draft.twins.enumerated() {
            guard let type = held[twin.place], type.parent == nil, type.fileScoped == false else {
                continue
            }
            let declared = draft.twinDeclaration(twin, of: type)
            let block = "#if TWIN\n\(declared.kind.rawValue) \(type.name) {\n}\n#endif"
            add(Piece(block, marks: [.twin(index): 1]), target: type.target, file: declared.file)
        }
        if let user = draft.shadowUser, let source = held[user] {
            placeShadowUse(from: source)
        }
    }

    /// Places the `Shadow`'s use of the platform type, spelled
    /// `Swift.<Name>`, in `source` as its form says: a stored property (a
    /// case payload, a requirement), a method's parameter, or a local
    /// variable's type in a method's body (in an extension of a protocol).
    private mutating func placeShadowUse(from source: SyntaxModuleDraft.Resolved) {
        let spelled = "Swift." + SyntaxModuleDraft.platformName
        let isProtocol = source.kind == .protocolType
        let pad = Self.indent
        switch draft.shadow.form {
        case .signature:
            let member = "func plat(_ value: \(spelled))" + (isProtocol ? "" : " {}")
            members[source.place, default: []].append(Piece(member, marks: [.shadowUse: 0]))

        case .body:
            let body = "func plat() {\n\(pad)let local: \(spelled)? = nil\n\(pad)_ = local\n}"
            placeBody(body, mark: .shadowUse, in: source)

        case .alias, .conformance, .extensionMember, .inherit, .stored:
            let member = Self.stored("plat", spelled, in: source.kind)
            members[source.place, default: []].append(Piece(member, marks: [.shadowUse: 0]))
        }
    }

    /// Notes that target `source` names target `target`.
    private mutating func name(_ target: Int, from source: Int) {
        if target != source {
            named[source, default: []].insert(target)
        }
    }

    /// Adds `block` at file scope of `file` of `target`.
    private mutating func add(_ block: Piece, target: Int, file: Int) {
        blocks[target, default: [:]][file, default: []].append(block)
    }

    /// Places `body`, a method whose second line spells a type, marked
    /// `mark` there: as a member of `source`, or, in a protocol, in an
    /// extension of it in its file.
    private mutating func placeBody(_ body: String, mark: Mark, in source: SyntaxModuleDraft.Resolved) {
        guard source.kind == .protocolType else {
            members[source.place, default: []].append(Piece(body, marks: [mark: 1]))
            return
        }
        let lines = Self.indented(body, levels: 1).joined(separator: "\n")
        let block = Piece("extension \(source.path) {\n\(lines)\n}", marks: [mark: Self.thirdLine, .head(mark): 0])
        add(block, target: source.target, file: source.file)
    }

    /// Places the reference numbered `index`, of `form`, from `source` to
    /// the type at `path`.
    private mutating func place(
        _ form: SyntaxModuleDraft.Form,
        index: Int,
        from source: SyntaxModuleDraft.Resolved,
        naming path: String
    ) {
        let isProtocol = source.kind == .protocolType
        let pad = Self.indent
        let mark = Mark.reference(index)
        switch form {
        case .stored:
            let member = Self.stored("ref\(index)", path, in: source.kind)
            members[source.place, default: []].append(Piece(member, marks: [mark: 0]))

        case .signature:
            let member = "func sig\(index)(_ value: \(path))" + (isProtocol ? "" : " {}")
            members[source.place, default: []].append(Piece(member, marks: [mark: 0]))

        case .body:
            let body = "func body\(index)() {\n\(pad)let local: \(path)? = nil\n\(pad)_ = local\n}"
            placeBody(body, mark: mark, in: source)

        case .alias:
            let alias = Piece("typealias Alias\(index) = \(path)", marks: [mark: 0])
            if isProtocol {
                add(alias, target: source.target, file: source.file)
            } else {
                members[source.place, default: []].append(alias)
            }
            let via = Self.stored("via\(index)", "Alias\(index)", in: source.kind)
            members[source.place, default: []].append(Piece(via, marks: [.aliased(index): 0]))

        case .inherit:
            inherited[source.place, default: []].append(path)
            clauseMarks[source.place, default: []].append(mark)

        case .conformance:
            let block = Piece("extension \(source.path): \(path) {}", marks: [mark: 0, .head(mark): 0])
            add(block, target: source.target, file: source.file)

        case .extensionMember:
            let text = "extension \(source.path) {\n\(pad)var ext\(index): \(path)? { nil }\n}"
            let block = Piece(text, marks: [mark: 1, .head(mark): 0])
            add(block, target: source.target, file: index % draft.fileCounts[source.target])
        }
    }

    /// Places the local type numbered `index`: in a function of its host,
    /// or in a free function of its host's target's first file. Its member
    /// is a method taking its target when its form is `signature`, else a
    /// stored property of it; `Int` when its placed target may not name
    /// its target.
    private mutating func placeLocal(_ local: SyntaxModuleDraft.Local, index: Int) {
        let module = draft.placedTarget(of: local, held: held)
        let target = draft.named(local.target, from: module, held: held)
        let pad = Self.indent
        let path = target?.path ?? "Int"
        let member = local.form == .signature ? "func sig(_ value: \(path)) {}" : "let ref: \(path)"
        let text = "func local\(index)() {\n\(pad)struct Local\(local.name) {\n\(pad)\(pad)\(member)\n"
            + "\(pad)}\n}"
        let function = Piece(text, marks: [.local(index): 1, .localMember(index): Self.thirdLine])
        target.map { name($0.target, from: module) }
        if let host = held[local.host], host.kind != .protocolType {
            members[host.place, default: []].append(function)
        } else {
            add(function, target: module, file: 0)
        }
    }

    /// The declaration of the slot at `place`, `levels` deep, with its
    /// members and the nested slots declared inside it, and their marks.
    func declaration(_ place: Int, levels: Int) -> Assembled {
        var assembled = Assembled()
        guard let type = held[place] else {
            return assembled
        }
        let pad = String(repeating: Self.indent, count: levels)
        let access = type.fileScoped ? "private " : ""
        let clause = inherited[place].map { ": " + $0.joined(separator: ", ") } ?? ""
        let head = "\(pad)\(access)\(type.kind.rawValue) \(type.name)\(clause) {"
        assembled.append(head, marked: [.slot(place)] + (clauseMarks[place] ?? []))
        for member in members[place] ?? [] {
            assembled.append(member, levels: levels + 1)
        }
        let children = held.values.filter { $0.parent == place && $0.inExtension == false }.map(\.place).sorted()
        for child in children {
            assembled.append(declaration(child, levels: levels + 1))
        }
        assembled.append(pad + "}")
        return assembled
    }

    /// The lines of file `file` of target `target`, and their marks.
    func assembled(target: Int, file: Int) -> Assembled {
        var assembled = Assembled()
        for imported in (named[target] ?? []).sorted() {
            assembled.append("import \(names.c99Names[imported])")
        }
        if let added = draft.addedImport, added.ownFile == false, added.module == target, added.file == file {
            assembled.append("import \(names.c99Names[added.named])")
        }
        switch draft.imports[target * SyntaxModuleDraft.fileNames.count + file] {
        case .conditional:
            ["#if canImport(Darwin)", "import Darwin", "#endif"].forEach { assembled.append($0) }
        case .foundation:
            assembled.append("import Foundation")
        case .implicit:
            assembled.append("import _Concurrency")
        case .bare:
            break
        }
        let types = held.values.filter { $0.target == target && $0.file == file }.sorted { $0.place < $1.place }
        for type in types where type.parent == nil {
            assembled.append("")
            assembled.append(declaration(type.place, levels: 0))
        }
        for type in types where type.inExtension {
            let parent = type.parent.flatMap { held[$0]?.path } ?? ""
            assembled.append("")
            assembled.append("extension \(parent) {", marked: [.head(.slot(type.place))])
            assembled.append(declaration(type.place, levels: 1))
            assembled.append("}")
        }
        for block in blocks[target]?[file] ?? [] {
            assembled.append("")
            assembled.append(block, levels: 0)
        }
        return assembled
    }

    /// The text of file `file` of target `target`.
    func text(target: Int, file: Int) -> String {
        assembled(target: target, file: file).lines.joined(separator: "\n") + "\n"
    }
}
