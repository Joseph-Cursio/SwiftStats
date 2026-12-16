//
//  SyntaxModuleRendering+Lines.swift
//  SwiftStatsCoreTests
//
//  Where a drafted package's rendering puts its declarations and
//  references (M7b, design §2.3's group place, §2.4's first reference;
//  `SyntaxModuleRendering`): every placed piece of text carries marks on
//  its lines, and assembling a file counts them, so the text is unchanged.
//  Reported: each held slot's declaration line, each placed twin's, each
//  placed local type's and its member's, each placed group's extension
//  head, member and nested struct, the `Shadow`'s use, and, for each kept
//  reference, the line its text spells its target on, and for a typealias
//  also the member that names it through the alias; and the head of every
//  other extension block (of a slot's parent, around a conformance, an
//  extension member or a protocol's method), since an extension of a type
//  its file can't see, `private` in another file, joins a group, placed at
//  its first head; each by target, file and line, counted from 1. A
//  `SyntaxModuleNames` table changes no line, only the paths' target names.
//

extension SyntaxModuleRendering {
    /// What a reported line holds, each decision by its place among the
    /// draft's decisions.
    enum Mark: Hashable, Sendable {
        /// A held slot's declaration, by its place in the pool.
        case slot(Int)
        /// A placed twin's declaration, by its place in `twins`.
        case twin(Int)
        /// A placed local type's declaration, by its place in
        /// `placedLocals`.
        case local(Int)
        /// That local type's member, which names its target.
        case localMember(Int)
        /// A placed group's extension head, by its place in `groups`.
        case group(Int)
        /// That group's member, whose parameter names its target.
        case groupMember(Int)
        /// That group's nested struct.
        case groupInner(Int)
        /// A kept reference's text spelling its target, by its place in
        /// `references`: the member, clause entry, extension head,
        /// typealias or body statement (the `let local:` line, below its
        /// method's head) that writes the target's path.
        case reference(Int)
        /// A kept reference of form `alias`: the member naming its target
        /// through the typealias.
        case aliased(Int)
        /// The `Shadow`'s use, spelling `Swift.<Name>`.
        case shadowUse
        /// The head, `extension <Type>`, of the extension block holding
        /// the marked line: a slot declared in its parent's extension, a
        /// conformance, an extension member, or a protocol's method.
        indirect case head(Self)
    }

    /// A line of one of a draft's files.
    struct Line: Hashable, Sendable {
        /// The target's place.
        let target: Int
        /// The file's place among the target's files.
        let file: Int
        /// The line, counted from 1.
        let line: Int
    }

    /// A text placed in a file, and the marks on its lines.
    struct Piece: Sendable {
        /// The text, lines split by `\n`.
        let text: String
        /// Each mark's line, its place among `text`'s lines, from 0.
        let marks: [Mark: Int]

        /// `text` with `marks`.
        init(_ text: String, marks: [Mark: Int]) {
            self.text = text
            self.marks = marks
        }
    }

    /// Lines being assembled, and the marks on them.
    struct Assembled {
        /// The lines so far.
        private(set) var lines: [String] = []
        /// Each mark's line, its place among `lines`, from 0.
        private(set) var marks: [Mark: Int] = [:]

        /// Appends `line`.
        mutating func append(_ line: String) {
            lines.append(line)
        }

        /// Appends `line`, marked with `marked`.
        mutating func append(_ line: String, marked: [Mark]) {
            for mark in marked {
                marks[mark] = lines.count
            }
            lines.append(line)
        }

        /// Appends `piece`'s lines, each prefixed by `levels` indentations.
        mutating func append(_ piece: Piece, levels: Int) {
            for (mark, line) in piece.marks {
                marks[mark] = lines.count + line
            }
            lines += SyntaxModuleRendering.indented(piece.text, levels: levels)
        }

        /// Appends `other`'s lines and marks.
        mutating func append(_ other: Self) {
            for (mark, line) in other.marks {
                marks[mark] = lines.count + line
            }
            lines += other.lines
        }
    }

    /// The place, from 0, of a piece's third line: a group's nested
    /// struct, a local type's member, a protocol's extension method's
    /// spelling line.
    static let thirdLine = 2

    /// Every mark's line, over every file of every target.
    func lines() -> [Mark: Line] {
        var found: [Mark: Line] = [:]
        for target in 0..<draft.targetCount {
            for file in 0..<draft.fileCounts[target] {
                for (mark, line) in assembled(target: target, file: file).marks {
                    found[mark] = Line(target: target, file: file, line: line + 1)
                }
            }
        }
        return found
    }
}

extension SyntaxModuleDraft {
    /// Where the rendering with today's names puts each declaration and
    /// reference (`SyntaxModuleRendering.Mark`), by target, file and line.
    var lines: [SyntaxModuleRendering.Mark: SyntaxModuleRendering.Line] {
        lines(names: .standard)
    }

    /// Where the rendering spelling `names` puts each declaration and
    /// reference, by target, file and line.
    func lines(names: SyntaxModuleNames) -> [SyntaxModuleRendering.Mark: SyntaxModuleRendering.Line] {
        var rendering = SyntaxModuleRendering(self, names: names)
        rendering.place()
        return rendering.lines()
    }

    /// The package-relative path of the file `line` is in, as the scan
    /// reads it, with today's names.
    func path(of line: SyntaxModuleRendering.Line) -> String {
        path(of: line, names: .standard)
    }

    /// The package-relative path of the file `line` is in, as the scan
    /// reads it: its target's folder, then its name in `names`.
    func path(of line: SyntaxModuleRendering.Line, names: SyntaxModuleNames) -> String {
        let folder = isTest(line.target) ? "Tests" : "Sources"
        return "\(folder)/\(names.targets[line.target])/\(fileNames(of: line.target)[line.file])"
    }
}
