//
//  EndingCase.swift
//  SwiftStatsCoreTests
//
//  P4.8's input (design §4.2, B5, B6, decision U9): a corpus file's bytes
//  as stored (every fixture's lines end in LF); its lines as git counts
//  them; the same bytes with every LF made CR LF; and a zero-context diff
//  of the file whose hunks remove its own lines (`EndingRun`), followed by
//  another file's hunk, so a changed line ends just before a hunk header
//  or a file header. The diff is rendered with the file's changed lines
//  ending in LF or, as git writes a CRLF file's, in CR LF
//  (`DiffDraft+Text`); either way the headers end in LF. Built once, when
//  drawn. A failure report names the file and the hunks.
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
    /// The file's bytes, as stored.
    let lineFeed: [UInt8]
    /// The file's lines as git counts them, each without its line break
    /// (or a byte order mark), in order: an LF ends each, and a file
    /// ending in LF has no empty line after it.
    let lines: [[UInt8]]
    /// The file's bytes with every LF that has no CR before it made CR LF.
    let crlf: [UInt8]
    /// The diff's hunks of the file, in order, each on its own lines.
    let hunks: [DiffHunkDraft]

    /// The file and its hunks' old sides, in ASCII.
    var testDescription: String {
        let shown = hunks.map { "(\($0.start),\($0.count))+\($0.newCount)" }
        return PBTTrace.ascii(path + ": hunks " + shown.joined(separator: " "))
    }

    /// The case of `source`, at `fileIndex` in its corpus, its diff's
    /// hunks placed by `runs` on its lines (`EndingGen.hunks(of:runs:)`).
    init(source: CorpusSource, fileIndex: Int, runs: [EndingRun]) {
        self.fileIndex = fileIndex
        path = source.path
        lineFeed = source.bytes
        lines = (1...max(1, EndingGen.lineCount(of: source))).map { EndingGen.line($0, of: source) }
        crlf = EndingGen.crlf(source.bytes)
        hunks = EndingGen.hunks(of: lines, runs: runs)
    }

    /// The diff, in the package `Pkg`: the file, changed, then another
    /// changed file of one hunk, each file's changed lines ending as
    /// `ending` says.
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
                endsWithoutNewline: false
            )
        }
        return DiffDraft(package: Self.package, written: Self.package, files: files)
    }
}
