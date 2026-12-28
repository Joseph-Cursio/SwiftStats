//
//  SyntaxAnalysisGen+Base.swift
//  SwiftStatsCoreTests
//
//  The fixed package of the syntax analysis generator (M7b, design §2.4 and
//  §3): one target, `Lib`, of two files. One.swift has a free function,
//  `Aa`, `Bb` around `Bb.Inner`, `Cc`, an extension of `String` and `Book`;
//  Two.swift an extension of `Aa`, `Dd`, another extension of `String` and
//  a second `Book`. So there are ten type records and seven types. Each
//  body declares slots, names where a reference may be said to stand, some
//  of them in an `#if`. The writer counts every offset, line and `#if`
//  from the bytes it writes, and notes them as `BuilderJoinModel` reads
//  them.
//
//  A declaration's reference has an offset and no file, so what the other
//  file has at that offset matters. Some bodies are longer than others, and
//  dots in comments move two of Two.swift's declarations, so that the
//  ranges of `Aa`, `String` and `Book` overlap in the two files, their
//  `#if` blocks don't line up, and some slots are in a range of the other
//  file alone.
//  No slot's offset may be in a name that a drawn spelling uses, in either
//  file: `SyntaxAnalysisGenTests` checks that with swift-syntax.
//

@testable import SwiftStatsCore

extension SyntaxAnalysisGen {
    /// What a slot declares.
    enum Form {
        /// A function in an `#if`.
        case conditional
        /// A function.
        case method
        /// A static property with a type, so its declaration has a type
        /// reference to copy.
        case stored
    }

    /// The package: its files' texts and the notes on them.
    struct Package: Sendable {
        /// The files, by name under `Sources/Lib/`.
        let sources: [(name: String, source: String)]
        /// The notes.
        let notes: BuilderJoinModel.Base
    }

    /// Writes the files one after the other and counts as it goes.
    struct Writer {
        /// The files finished.
        private(set) var files: [BuilderJoinModel.SourceFile] = []
        /// Their texts.
        private(set) var texts: [String] = []
        /// The type records so far.
        private(set) var records: [BuilderJoinModel.Record] = []
        /// The slots so far.
        private(set) var slots: [BuilderJoinModel.Slot] = []
        /// The current file's path.
        private var path = ""
        /// Its text so far.
        private var text = ""
        /// Its `#if` blocks.
        private var conditionals: [Range<Int>] = []
        /// The records open here, from the outermost in.
        private var open: [Int] = []

        /// The offset the next byte is written at.
        private var offset: Int {
            text.utf8.count
        }

        /// The offsets the current file's lines start at.
        private var lineStarts: [Int] {
            [0] + text.utf8.enumerated().filter { $0.element == UInt8(ascii: "\n") }.map { $0.offset + 1 }
        }

        /// Writes the file `path` with `content`.
        mutating func file(_ path: String, content: (inout Self) -> Void) {
            self.path = path
            text = ""
            conditionals = []
            content(&self)
            files.append(BuilderJoinModel.SourceFile(name: path, lineStarts: lineStarts, conditionals: conditionals))
            texts.append(text)
        }

        /// Writes the declaration that starts with `head`, of the type at
        /// `type`, around `content`.
        mutating func declare(_ head: String, of type: String, content: (inout Self) -> Void) {
            let (start, line, place) = (offset, lineStarts.count, records.count)
            let record = { [path] (end: Int) in
                BuilderJoinModel.Record(
                    type: type,
                    isExtension: head.hasPrefix("extension"),
                    file: path,
                    range: start..<end,
                    line: line
                )
            }
            records.append(record(start))
            open.append(place)
            text += head + " {\n"
            content(&self)
            text += "}"
            records[place] = record(offset)
            text += "\n"
            open.removeLast()
        }

        /// Writes a slot of each of `forms`.
        mutating func body(_ forms: [Form]) {
            forms.forEach { slot($0) }
        }

        /// Writes a slot: a declaration whose name is the place.
        mutating func slot(_ form: Form) {
            let block = offset
            text += form == .conditional ? "#if DEBUG\n" : ""
            text += form == .stored ? "static let " : "func "
            let name = "slot\(slots.count)"
            slots.append(BuilderJoinModel.Slot(
                name: name,
                file: path,
                offset: offset,
                line: lineStarts.count,
                isConditional: form == .conditional,
                enclosing: open.reversed()
            ))
            text += name + (form == .stored ? ": Int = 0\n" : "() { if true {} }\n")
            if form == .conditional {
                text += "#endif"
                conditionals.append(block..<offset)
                text += "\n"
            }
        }

        /// Writes a comment of dots that ends its line `count` bytes on.
        mutating func pad(_ count: Int) {
            text += "//" + String(repeating: ".", count: count - "//\n".utf8.count) + "\n"
        }
    }

    /// The target.
    static let module = "Lib"
    /// The first file's name.
    static let oneName = "One.swift"
    /// The second's.
    static let twoName = "Two.swift"
    /// The type declared in both files, which a draw may split.
    static let splitPath = "Book"
    /// The slots of One.swift's bodies, but for its last.
    static let shortBody: [Form] = [.stored, .method, .conditional]
    /// The slots of the bodies whose ranges reach past the other file's.
    static let longBody: [Form] = [.conditional, .stored, .method, .conditional, .stored]
    /// The bytes of the comment before Two.swift's extension of `String`,
    /// which starts it inside One.swift's.
    static let groupPadding = 260
    /// The bytes of the comment before Two.swift's `Book`, which puts slots
    /// of each `Book` in an `#if` of the other.
    static let bookPadding = 70

    /// The package.
    static let package: Package = {
        var writer = Writer()
        writer.file(path(oneName)) { page in
            page.slot(.method)
            page.declare("struct Aa", of: "Aa") { $0.body(shortBody) }
            page.declare("struct Bb", of: "Bb") { outer in
                outer.body(shortBody)
                outer.declare("struct Inner", of: "Bb.Inner") { $0.body(shortBody) }
            }
            page.declare("class Cc", of: "Cc") { $0.body(shortBody) }
            page.declare("extension String", of: "String") { $0.body(shortBody) }
            page.declare("struct Book", of: splitPath) { $0.body(longBody + shortBody) }
        }
        writer.file(path(twoName)) { page in
            page.declare("extension Aa", of: "Aa") { $0.body(longBody) }
            page.declare("enum Dd", of: "Dd") { $0.body(shortBody) }
            page.pad(groupPadding)
            page.declare("extension String", of: "String") { $0.body(longBody) }
            page.pad(bookPadding)
            page.declare("struct Book", of: splitPath) { $0.body(shortBody) }
        }
        return Package(
            sources: zip([oneName, twoName], writer.texts).map { (name: $0, source: $1) },
            notes: BuilderJoinModel.Base(
                module: module,
                files: writer.files,
                records: writer.records,
                slots: writer.slots,
                splitPath: splitPath
            )
        )
    }()

    /// The notes on the package.
    static var base: BuilderJoinModel.Base {
        package.notes
    }

    /// The path of the file `name`.
    static func path(_ name: String) -> String {
        "Sources/\(module)/\(name)"
    }

    /// The package's inputs, unedited.
    static func harness() throws -> SyntaxCouplingHarness {
        try SyntaxCouplingHarness.files(package.sources)
    }
}
