//
//  SyntaxModuleGenTests+Lines.swift
//  SwiftStatsCoreTests
//
//  The drafted package generator's meta-tests' checks on the lines the
//  rendering reports (M7b, design §2.3's group place, §2.4's first
//  reference; `SyntaxModuleRendering+Lines`): every draft reports exactly
//  the marks its decisions place, worked out here, and each reported line
//  holds what its mark says, its text written out here from the
//  decisions: a held slot's declaration at its nesting depth, a twin's
//  under its `#if TWIN`, a local type inside its function and its member
//  below it, a group's extension head with its member and struct below it,
//  each reference form's spelling of its target's path (a body's after its
//  method's head, an extension member's after its extension's head, an
//  inheritance entry on its source's declaration line), the
//  `Shadow`'s `Swift.Bool`, and each other extension block's head, the
//  set number of lines above what it holds (an example pinning a
//  hand-built draft's lines is in `+LineExample`).
//

@testable import SwiftStatsCore
import Testing

extension SyntaxModuleGenTests {
    /// How an expected text must match a reported line, trimmed of its
    /// indentation.
    enum LineMatch {
        /// Exactly.
        case exact
        /// As a declaration's head: the text, then `:` or ` {`.
        case head
    }

    /// What a reported line must read.
    struct ExpectedLine {
        /// The text.
        let text: String
        /// How it must match.
        let match: LineMatch
        /// The text the line before must end with, when pinned.
        let before: String?
        /// The line's indentation, in levels, when pinned.
        let indent: Int?

        /// Whether `line`, with `previous` before it, reads so.
        func holds(_ line: Substring, after previous: Substring) -> Bool {
            let trimmed = line.drop { $0 == " " }
            let reads = switch match {
            case .exact:
                trimmed == text
            case .head:
                trimmed.hasPrefix(text + ":") || trimmed.hasPrefix(text + " {")
            }
            let indented = indent.map { line.count - trimmed.count == $0 * SyntaxModuleRendering.indent.count }
            return reads && before.map { previous.hasSuffix($0) } != false && indented != false
        }
    }

    /// The marks `draft`'s decisions place: each held slot; each twin of
    /// a held top-level slot that isn't `private`; each local type and its
    /// member; each group of a held target, its member, and its struct
    /// when nested; each kept reference, and the member through its alias
    /// when of form `alias`; the `Shadow`'s use when its slot is held; and
    /// the head of each extension block holding one of those (`heads`).
    static func expectedMarks(_ draft: SyntaxModuleDraft) -> Set<SyntaxModuleRendering.Mark> {
        let held = draft.resolved
        var marks = Set(held.keys.map(SyntaxModuleRendering.Mark.slot))
        marks.formUnion(heads(draft).keys.map(SyntaxModuleRendering.Mark.head))
        for (index, twin) in draft.twins.enumerated() {
            if let type = held[twin.place], type.parent == nil, type.fileScoped == false {
                marks.insert(.twin(index))
            }
        }
        for index in draft.locals.indices {
            marks.formUnion([.local(index), .localMember(index)])
        }
        for (index, group) in draft.groups.enumerated() where group.module < draft.targetCount {
            marks.formUnion(group.nested ? [.group(index), .groupMember(index), .groupInner(index)] : [
                .group(index), .groupMember(index)
            ])
        }
        for (index, reference) in draft.keptReferences {
            marks.formUnion(reference.form == .alias ? [.reference(index), .aliased(index)] : [.reference(index)])
        }
        if draft.shadowUser.flatMap({ held[$0] }) != nil {
            marks.insert(.shadowUse)
        }
        return marks
    }

    /// The marks the rendering puts in an extension block, each with how
    /// many lines below the block's head it is: a slot declared in its
    /// parent's extension (one); a kept conformance (none, on the head);
    /// a kept extension member (one); and a kept body reference, or the
    /// `Shadow`'s use of form body, from a protocol (two, in its method).
    static func heads(_ draft: SyntaxModuleDraft) -> [SyntaxModuleRendering.Mark: Int] {
        let held = draft.resolved
        var heads: [SyntaxModuleRendering.Mark: Int] = [:]
        for type in held.values where type.inExtension {
            heads[.slot(type.place)] = 1
        }
        for (index, reference) in draft.keptReferences {
            let fromProtocol = held[reference.source]?.kind == .protocolType
            switch reference.form {
            case .conformance:
                heads[.reference(index)] = 0
            case .extensionMember:
                heads[.reference(index)] = 1
            case .body where fromProtocol:
                heads[.reference(index)] = 1 + 1
            case .alias, .body, .inherit, .signature, .stored:
                break
            }
        }
        if let user = draft.shadowUser.flatMap({ held[$0] }), user.kind == .protocolType, draft.shadow.form == .body {
            heads[.shadowUse] = 1 + 1
        }
        return heads
    }

    /// The text of the head of the extension block holding `inner`.
    static func headText(_ inner: SyntaxModuleRendering.Mark, in draft: SyntaxModuleDraft) -> String? {
        let held = draft.resolved
        switch inner {
        case .slot(let place):
            return held[place]?.parent.flatMap { held[$0] }.map { "extension \($0.path) {" }
        case .reference(let index):
            let reference = draft.references[index]
            guard let source = held[reference.source], let target = held[reference.target] else {
                return nil
            }
            let conformance = "extension \(source.path): \(target.path) {}"
            return reference.form == .conformance ? conformance : "extension \(source.path) {"
        case .shadowUse:
            return draft.shadowUser.flatMap { held[$0] }.map { "extension \($0.path) {" }
        default:
            return nil
        }
    }

    /// A member named `member` of type `type` in a type of `kind`, as the
    /// rendering writes a stored reference.
    static func storedText(_ member: String, _ type: String, kind: SyntaxModuleDraft.Kind) -> String {
        switch kind {
        case .enumType:
            "case \(member)(\(type))"
        case .protocolType:
            "var \(member): \(type) { get }"
        case .actorType, .classType, .structType:
            "let \(member): \(type)"
        }
    }

    /// How many levels deep the held `type`'s declaration is indented:
    /// none at top level, one inside its parent's extension, else one
    /// below its parent.
    static func depth(_ type: SyntaxModuleDraft.Resolved, held: [Int: SyntaxModuleDraft.Resolved]) -> Int {
        guard let parent = type.parent.flatMap({ held[$0] }) else {
            return 0
        }
        return type.inExtension ? 1 : depth(parent, held: held) + 1
    }

    /// The path a local's or group's member of target `module` names the
    /// slot at `place` by: `Int` when it isn't held, or is a test third
    /// target's slot and `module` isn't that target. Worked out here, not
    /// read from the interpreter's `named(_:from:held:)`.
    static func memberPath(_ place: Int, from module: Int, in draft: SyntaxModuleDraft) -> String {
        let third = SyntaxModuleDraft.dashedPlace
        let dropped = draft.thirdIsTest && place / SyntaxModuleDraft.slotsPerTarget == third && module != third
        return dropped ? "Int" : draft.resolved[place]?.path ?? "Int"
    }

    /// What the line marked `mark` must read in `draft`. An inheritance
    /// entry's line is checked apart (`clauseHolds`).
    static func expectedLine(_ mark: SyntaxModuleRendering.Mark, in draft: SyntaxModuleDraft) -> ExpectedLine? {
        let held = draft.resolved
        switch mark {
        case .slot(let place):
            return held[place].map { type in
                let head = "\(type.fileScoped ? "private " : "")\(type.kind.rawValue) \(type.name)"
                return ExpectedLine(text: head, match: .head, before: nil, indent: depth(type, held: held))
            }
        case .twin(let index):
            let twin = draft.twins[index]
            return held[twin.place].map { type in
                let head = "\(draft.twinDeclaration(twin, of: type).kind.rawValue) \(type.name) {"
                return ExpectedLine(text: head, match: .exact, before: "#if TWIN", indent: 0)
            }
        case .local(let index):
            let head = "struct Local\(draft.placedLocals[index].name) {"
            return ExpectedLine(text: head, match: .exact, before: "func local\(index)() {", indent: nil)
        case .group(let index):
            let head = "extension \(extended(draft.groups[index])) {"
            return ExpectedLine(text: head, match: .exact, before: nil, indent: 0)
        case .head(let inner):
            return headText(inner, in: draft).map { ExpectedLine(text: $0, match: .exact, before: nil, indent: 0) }
        case .localMember, .groupMember, .groupInner, .aliased, .shadowUse, .reference:
            return memberLine(mark, in: draft, held: held)
        }
    }

    /// `expectedLine` for the marks on members and references.
    static func memberLine(
        _ mark: SyntaxModuleRendering.Mark,
        in draft: SyntaxModuleDraft,
        held: [Int: SyntaxModuleDraft.Resolved]
    ) -> ExpectedLine? {
        switch mark {
        case .localMember(let index):
            let local = draft.placedLocals[index]
            let path = memberPath(local.target, from: draft.placedTarget(of: local, held: held), in: draft)
            let member = local.form == .signature ? "func sig(_ value: \(path)) {}" : "let ref: \(path)"
            return ExpectedLine(text: member, match: .exact, before: "struct Local\(local.name) {", indent: nil)
        case .groupMember(let index):
            let group = draft.groups[index]
            let member = "func group\(index)(_ value: \(memberPath(group.target, from: group.module, in: draft))) {}"
            return ExpectedLine(text: member, match: .exact, before: "extension \(extended(group)) {", indent: 1)
        case .groupInner(let index):
            return ExpectedLine(text: "struct Inner\(index) {}", match: .exact, before: nil, indent: 1)
        case .aliased(let index):
            return held[draft.references[index].source].map { source in
                let via = storedText("via\(index)", "Alias\(index)", kind: source.kind)
                return ExpectedLine(text: via, match: .exact, before: nil, indent: nil)
            }
        case .shadowUse:
            return draft.shadowUser.flatMap { held[$0] }.map { shadowLine(draft.shadow.form, from: $0) }
        case .reference(let index):
            return referenceLine(draft.references[index], index: index, held: held)
        case .slot, .twin, .local, .group, .head:
            return nil
        }
    }

    /// `expectedLine` for the `Shadow`'s use of form `form` in `source`:
    /// a stored property (a case payload, a requirement) for any form but
    /// a signature's or a body's.
    static func shadowLine(_ form: SyntaxModuleDraft.Form, from source: SyntaxModuleDraft.Resolved) -> ExpectedLine {
        let spelled = "Swift.Bool"
        switch form {
        case .signature:
            let member = "func plat(_ value: \(spelled))" + (source.kind == .protocolType ? "" : " {}")
            return ExpectedLine(text: member, match: .exact, before: nil, indent: nil)
        case .body:
            let line = "let local: \(spelled)? = nil"
            return ExpectedLine(text: line, match: .exact, before: "func plat() {", indent: nil)
        case .alias, .conformance, .extensionMember, .inherit, .stored:
            let member = storedText("plat", spelled, kind: source.kind)
            return ExpectedLine(text: member, match: .exact, before: nil, indent: nil)
        }
    }

    /// `expectedLine` for the reference numbered `index`.
    static func referenceLine(
        _ reference: SyntaxModuleDraft.Reference,
        index: Int,
        held: [Int: SyntaxModuleDraft.Resolved]
    ) -> ExpectedLine? {
        guard let source = held[reference.source], let path = held[reference.target]?.path else {
            return nil
        }
        let isProtocol = source.kind == .protocolType
        let text: String
        var before: String?
        var indent: Int?
        switch reference.form {
        case .stored:
            text = storedText("ref\(index)", path, kind: source.kind)
        case .signature:
            text = "func sig\(index)(_ value: \(path))" + (isProtocol ? "" : " {}")
        case .body:
            (text, before) = ("let local: \(path)? = nil", "func body\(index)() {")
        case .alias:
            (text, indent) = ("typealias Alias\(index) = \(path)", isProtocol ? 0 : nil)
        case .conformance:
            (text, indent) = ("extension \(source.path): \(path) {}", 0)
        case .extensionMember:
            (text, before, indent) = ("var ext\(index): \(path)? { nil }", "extension \(source.path) {", 1)
        case .inherit:
            return nil
        }
        return ExpectedLine(text: text, match: .exact, before: before, indent: indent)
    }

    /// Whether `line`, a held slot's declaration line, lists `path` in its
    /// inheritance clause.
    static func clauseHolds(_ line: Substring, path: String) -> Bool {
        guard let colon = line.range(of: ": "), line.hasSuffix(" {") else {
            return false
        }
        return line[colon.upperBound...].dropLast(" {".count).components(separatedBy: ", ").contains(path)
    }

    /// What is wrong with the lines `draft` reports: a mark missing or
    /// extra, or a line that doesn't read as its mark says.
    static func lineFindings(_ draft: SyntaxModuleDraft) -> [String] {
        let reported = draft.lines
        let expected = expectedMarks(draft)
        let heads = heads(draft)
        var findings = Set(reported.keys).symmetricDifference(expected).map { "mark \($0)" }
        let files = draft.files
        for (mark, place) in reported where expected.contains(mark) {
            let texts = files[SyntaxModuleDraft.targetNames[place.target]] ?? []
            let source = place.file < texts.count ? texts[place.file].source : ""
            let lines = source.split(separator: "\n", omittingEmptySubsequences: false)
            let index = place.line - 1
            guard lines.indices.contains(index) else {
                findings.append("\(mark) at \(place): no such line")
                continue
            }
            let line = lines[index]
            let previous = index > 0 ? lines[index - 1] : ""
            if case .reference(let number) = mark, draft.references[number].form == .inherit {
                let reference = draft.references[number]
                let path = draft.resolved[reference.target]?.path ?? ""
                let onClause = clauseHolds(line.drop { $0 == " " }, path: path)
                if reported[.slot(reference.source)] != place || onClause == false {
                    findings.append("\(mark) at \(place): \(line)")
                }
                continue
            }
            if expectedLine(mark, in: draft)?.holds(line, after: previous) != true {
                findings.append("\(mark) at \(place): \(line)")
            }
            for (inner, below) in blockMarks(of: mark, heads: heads, expected: expected) {
                let shifted = SyntaxModuleRendering.Line(
                    target: place.target, file: place.file, line: place.line + below
                )
                if reported[inner] != shifted {
                    findings.append("\(mark) at \(place): not \(below) above \(inner)")
                }
            }
        }
        return findings.sorted()
    }

    /// The marks the block headed by the line marked `mark` holds, each
    /// with how many lines below that head it is: an extension block's
    /// (`heads`), and a group's member (one) and nested struct (two), so a
    /// group's head is pinned to its own block, not another extension of
    /// its type.
    static func blockMarks(
        of mark: SyntaxModuleRendering.Mark,
        heads: [SyntaxModuleRendering.Mark: Int],
        expected: Set<SyntaxModuleRendering.Mark>
    ) -> [SyntaxModuleRendering.Mark: Int] {
        switch mark {
        case .head(let inner):
            return heads[inner].map { [inner: $0] } ?? [:]
        case .group(let index):
            let block: [SyntaxModuleRendering.Mark: Int] = [
                .groupMember(index): 1, .groupInner(index): SyntaxModuleRendering.thirdLine
            ]
            return block.filter { expected.contains($0.key) }
        default:
            return [:]
        }
    }

    @Test("every draft reports exactly the marks its decisions place, each on a line that reads as the mark says")
    func linesAreReported() throws {
        var random = Self.seeded
        for _ in 0..<Self.draws {
            let draft = try SyntaxModuleGen.drafted.run(using: &random, limit: Self.attempts)

            let findings = Self.lineFindings(draft)

            #expect(findings.isEmpty, "\(findings)\n\(draft.testDescription)")
        }
    }
}
