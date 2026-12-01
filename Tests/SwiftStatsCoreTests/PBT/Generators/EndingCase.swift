//
//  EndingCase.swift
//  SwiftStatsCoreTests
//
//  P4.8's input (design §4.2, B5, B6, decision U9): a corpus file's bytes
//  as stored (every fixture's lines end in LF), or cut after one of its
//  lines, with no line break after it; its lines as git counts them; the
//  same bytes with every LF made CR LF, and with every LF made a lone CR;
//  and a zero-context diff of the file whose hunks remove its own lines
//  (`EndingRun`), followed by another file's hunk, so a changed line ends
//  just before a hunk header or a file header. The diff is rendered with
//  the file's changed lines ending in LF or, as git writes a CRLF file's,
//  in CR LF (`DiffDraft+Text`); either way the headers end in LF, and when
//  a cut file's last line is removed, git's no-newline note follows the
//  file's changed lines. Built once, when drawn. A failure report names
//  the file, the cut and the hunks.
//

import Testing

/// A corpus file, the file in CR LF, and a diff of its lines.
struct EndingCase: Sendable, CustomTestStringConvertible {
    /// The package the diff is read for.
    static let package = "Pkg"
    /// The number of the file after the corpus file in the diff.
    static let followerNumber = 2

    /// The file's index in its corpus.
    let fileIndex: Int
    /// The file's path, relative to its corpus folder.
    let path: String
    /// The index, from 0, of the corpus file's line the file is cut after,
    /// or nil when it is whole.
    let cut: Int?
    /// The file's bytes, as stored, or up to the end of the line it is cut
    /// after.
    let lineFeed: [UInt8]
    /// The file's lines as git counts them, each without its line break
    /// (or a byte order mark), in order: an LF ends each, and a file
    /// ending in LF has no empty line after it.
    let lines: [[UInt8]]
    /// The file's bytes with every LF that has no CR before it made CR LF.
    let crlf: [UInt8]
    /// The file's bytes with every line break a lone CR.
    let carriageReturns: [UInt8]
    /// The diff's hunks of the file, in order, each on its own lines.
    let hunks: [DiffHunkDraft]

    /// The file, its cut and its hunks' old sides, in ASCII.
    var testDescription: String {
        let shown = hunks.map { "(\($0.start),\($0.count))+\($0.newCount)" }
        let cutShown = cut.map { " cut after line \($0 + 1)" } ?? ""
        return PBTTrace.ascii(path + cutShown + ": hunks " + shown.joined(separator: " "))
    }

    /// Whether git notes, after the file's changed lines, that its last
    /// line has no line break: it is cut, and a hunk removes that line.
    var endsWithoutNewline: Bool {
        cut != nil && hunks.contains { $0.count >= 1 && $0.start + $0.count - 1 == lines.count }
    }

    /// The case of `source`, at `fileIndex` in its corpus, cut after the
    /// line at index `cut` when it is set, its diff's hunks placed by
    /// `runs` on the lines kept (`EndingGen.hunks(of:runs:)`).
    init(source: CorpusSource, fileIndex: Int, cut: Int?, runs: [EndingRun]) {
        self.fileIndex = fileIndex
        self.cut = cut
        path = source.path
        lineFeed = cut.map { Array(source.bytes[..<source.lineEnds[$0]]) } ?? source.bytes
        let count = cut.map { $0 + 1 } ?? EndingGen.lineCount(of: source)
        lines = (1...max(1, count)).map { EndingGen.line($0, of: source) }
        crlf = EndingGen.crlf(lineFeed)
        carriageReturns = EndingGen.carriageReturns(lineFeed)
        hunks = EndingGen.hunks(of: lines, runs: runs)
    }

    /// The diff, in the package `Pkg`: the file, changed, then another
    /// changed file of one hunk, each file's changed lines ending as
    /// `ending` says, and git's no-newline note after the file's when it
    /// asks for one.
    func diff(_ ending: DiffFileDraft.Ending) -> DiffDraft {
        let follower = DiffHunkDraft(
            start: 1,
            count: 1,
            writesOne: false,
            newStart: 1,
            newCount: 1,
            context: nil,
            removed: [Array("let a = 1".utf8)],
            added: [Array("let a = 2".utf8)]
        )
        let files = [(1, hunks), (Self.followerNumber, [follower])].map { number, list in
            DiffFileDraft(
                kind: .changed,
                place: .inPackage,
                folders: [],
                mark: nil,
                number: number,
                octalHigh: false,
                ending: ending,
                hunks: list,
                endsWithoutNewline: number == 1 && endsWithoutNewline
            )
        }
        return DiffDraft(package: Self.package, written: Self.package, files: files)
    }
}
