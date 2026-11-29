//
//  RenameCase.swift
//  SwiftStatsCoreTests
//
//  P4.12's input (design §4.2): a function, as decisions, renamed from
//  `original` to `renamed` between two versions of one file that are
//  otherwise the same: its body's statements, how the body is laid out,
//  where the function is declared, functions beside it that keep their
//  names, and maybe a twin, a declaration with the same body: a function
//  or an initialiser, on the old side only, the new side only, both under
//  one key, or both under two names; and maybe a decoy, another function
//  renamed beside it, whose body of two stripped lines no other
//  declaration holds, so it pairs by body hash whatever the renamed
//  function does, which shows a matcher that ignores the hash's value or
//  confuses which families it paired. A body may hold no statement. Every
//  body with the renamed body's text is laid out alike on both sides, so
//  each body hash has one body lines value, whichever side a matcher
//  reads it from (B19, decision U7, is still open). The expected outcome
//  is read from the body's text and the twin's decisions, not from a
//  record: the body is one stripped line when every token between its
//  braces is on one line, and a body hash pairs only when it is held once
//  on each side among the unmatched, by one kind (PRD §6.6 rule 4).
//

import Testing

/// A function renamed between two versions of a file.
struct RenameCase: Sendable, CustomTestStringConvertible {
    /// How the body is laid out.
    enum Layout: Hashable, Sendable, CaseIterable {
        /// `{ a; b }`, on the declaration's line.
        case inline
        /// Each statement on a line of its own between the braces' lines.
        case perLine
        /// `{`, then `a; b` on one line, then `}`: three lines.
        case threeLines
    }

    /// Where the function is declared.
    enum Place: Hashable, Sendable, CaseIterable {
        /// At file scope.
        case file
        /// Among a struct's members.
        case member
        /// At file scope, `private`, so its key holds the file.
        case privateFile
        /// Among an enum's members, `static`.
        case staticMember
    }

    /// Where a twin, a declaration with the renamed function's body, is.
    enum Twin: Hashable, Sendable, CaseIterable {
        /// There is none.
        case absent
        /// On the old side only: removed.
        case removed
        /// On the new side only: added.
        case added
        /// On both sides, under one key: matched by key.
        case kept
        /// On both sides, under two names: one removed, another added.
        case swapped
    }

    /// What a twin is.
    enum TwinKind: Hashable, Sendable, CaseIterable {
        /// A function at file scope, of the renamed function's kind.
        case function
        /// A struct's initialiser, of another kind.
        case initializer
    }

    /// The statements a body draws from, simplest first: two of one line,
    /// one over two lines, and a string.
    static let statements = ["print(1)", "_ = [2, 3].count", "_ = 4 +\n        5", "print(\"six\")"]
    /// The first literal a bystander's body holds, past every literal of
    /// `statements`, so no bystander shares the function's body hash.
    static let bystanderBase = 100
    /// The name before the rename.
    static let originalName = "original"
    /// The name after it.
    static let renamedName = "renamed"
    /// The decoy's name before the rename.
    static let decoyOldName = "former"
    /// The decoy's name after it.
    static let decoyNewName = "latter"
    /// The decoy's body: two statements on lines of their own, whose
    /// literals are past every bystander's, so no other declaration holds
    /// its body hash.
    static let decoyBody = "{\n    _ = 200\n    _ = 201\n}"
    /// The names a twin function has: on the old side and when kept, then
    /// on the new side when swapped.
    static let twinFunctions = ["copy", "duplicate"]
    /// The names of the structs a twin initialiser is in, likewise.
    static let twinTypes = ["Copy", "Duplicate"]
    /// The twin's name on the old side, by where it is: an index into
    /// `twinFunctions` and `twinTypes`.
    static let oldTwinNames: [Twin: Int] = [.removed: 0, .kept: 0, .swapped: 0]
    /// The twin's name on the new side, likewise.
    static let newTwinNames: [Twin: Int] = [.added: 0, .kept: 0, .swapped: 1]

    /// The indices into `statements` of the body's statements, in order.
    let picks: [Int]
    /// How the body is laid out.
    let layout: Layout
    /// Where the function is declared.
    let place: Place
    /// How many functions beside it keep their names.
    let bystanders: Int
    /// Where its twin is.
    let twin: Twin
    /// What its twin is.
    let twinKind: TwinKind
    /// Whether a decoy is renamed beside it.
    let decoy: Bool

    /// The body's text, braces included.
    var body: String {
        let lines = picks.map { Self.statements[$0] }
        switch layout {
        case .inline:
            return "{ " + lines.joined(separator: "; ") + " }"

        case .perLine:
            return "{\n" + lines.map { "    " + $0 }.joined(separator: "\n") + "\n}"

        case .threeLines:
            return "{\n    " + lines.joined(separator: "; ") + "\n}"
        }
    }

    /// Whether the body, braces aside, is more than one stripped line: some
    /// line between the braces other than the first holds a token.
    var isMultiLine: Bool {
        let inner = body.dropFirst().dropLast()
        return inner.split(separator: "\n").filter { $0.contains { $0.isWhitespace == false } }.count > 1
    }

    /// Whether the twin holds the body hash among the unmatched families of
    /// the renamed function's kind on one side or both, so the renamed
    /// function's hash isn't held once on each side.
    var twinBlocksPair: Bool {
        twinKind == .function && [.removed, .added, .swapped].contains(twin)
    }

    /// Whether the renamed function pairs by body hash: its body is
    /// several stripped lines and no twin of its kind blocks it.
    var pairsRenamed: Bool {
        isMultiLine && twinBlocksPair == false
    }

    /// Whether the twins pair with each other by body hash: initialisers
    /// under two names, each the only one of its kind with that hash on
    /// its side, with a body of several stripped lines.
    var pairsTwins: Bool {
        isMultiLine && twinKind == .initializer && twin == .swapped
    }

    /// The file before the rename.
    var oldSource: String {
        source(named: Self.originalName, twin: Self.oldTwinNames[twin], decoy: Self.decoyOldName)
    }

    /// The file after it.
    var newSource: String {
        source(named: Self.renamedName, twin: Self.newTwinNames[twin], decoy: Self.decoyNewName)
    }

    /// The layout, the place, the statements, the bystanders and the twin.
    var testDescription: String {
        let drawn = picks.map { Self.statements[$0].debugDescription }.joined(separator: ", ")
        let twinText = twin == .absent ? "" : ", its twin \(twinKind) \(twin)"
        let decoyText = decoy ? ", a decoy renamed beside it" : ""
        return "\(layout) body of [\(drawn)], declared \(place), beside \(bystanders) others\(twinText)\(decoyText)"
    }

    /// The case of these decisions.
    init(
        picks: [Int],
        layout: Layout,
        place: Place,
        bystanders: Int,
        twin: Twin,
        twinKind: TwinKind,
        decoy: Bool
    ) {
        self.picks = picks
        self.layout = layout
        self.place = place
        self.bystanders = bystanders
        self.twin = twin
        self.twinKind = twinKind
        self.decoy = decoy
    }

    /// The case of these decisions with no decoy beside the function, as
    /// the examples build it.
    init(picks: [Int], layout: Layout, place: Place, bystanders: Int, twin: Twin, twinKind: TwinKind) {
        self.init(
            picks: picks,
            layout: layout,
            place: place,
            bystanders: bystanders,
            twin: twin,
            twinKind: twinKind,
            decoy: false
        )
    }

    /// The file with the function named `name`, after its bystanders, and
    /// before its twin when `twin` names one (an index into
    /// `twinFunctions` and `twinTypes`), and the decoy, named `decoyName`,
    /// when there is one.
    func source(named name: String, twin: Int?, decoy decoyName: String) -> String {
        let others = (0..<bystanders).map { "func keep\($0)() { _ = \(Self.bystanderBase + $0) }\n" }.joined()
        let decoyText = decoy ? "func \(decoyName)() \(Self.decoyBody)\n" : ""
        return others + declaration(named: name) + (twin.map(twinDeclaration(named:)) ?? "") + decoyText
    }

    /// The function's declaration, named `name`, where it is placed.
    func declaration(named name: String) -> String {
        switch place {
        case .file:
            return "func \(name)() \(body)\n"

        case .member:
            return "struct Holder {\nfunc \(name)() \(body)\n}\n"

        case .privateFile:
            return "private func \(name)() \(body)\n"

        case .staticMember:
            return "enum Holder {\nstatic func \(name)() \(body)\n}\n"
        }
    }

    /// The twin's declaration, its name the one at `index` in
    /// `twinFunctions` or `twinTypes`.
    func twinDeclaration(named index: Int) -> String {
        switch twinKind {
        case .function:
            return "func \(Self.twinFunctions[index])() \(body)\n"

        case .initializer:
            return "struct \(Self.twinTypes[index]) {\ninit() \(body)\n}\n"
        }
    }
}
