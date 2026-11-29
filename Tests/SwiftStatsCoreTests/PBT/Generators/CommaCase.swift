//
//  CommaCase.swift
//  SwiftStatsCoreTests
//
//  P4.4's input: a corpus file, one place where a trailing comma is added
//  or removed (`CommaEditGen.sites(in:)`), and the file's bytes with that
//  edit made; built once, when drawn. A failure report names the file,
//  the edit, the closer and where it is.
//

import Testing

/// A corpus file with one trailing comma added or removed.
struct CommaCase: Sendable, CustomTestStringConvertible {
    /// The file's index in its corpus.
    let fileIndex: Int
    /// The file's path, relative to its corpus folder.
    let path: String
    /// The place edited.
    let site: CommaSite
    /// The file's bytes with the edit made.
    let edited: [UInt8]

    /// The file, the edit, the closer and where it is.
    var testDescription: String {
        let verb = site.change == .addition ? "added" : "removed"
        return "\(path): a comma \(verb) before \(site.closer) at \(site.position.line):\(site.position.column)"
    }

    /// The case of `source`, at `fileIndex` in its corpus, editing its
    /// place `pick` (taken modulo their count); nil when it has none, or
    /// when the edit would alter more of the parse than that comma.
    init?(source: CorpusSource, fileIndex: Int, pick: Int) {
        let sites = CommaEditGen.sites(in: source)
        guard sites.isEmpty == false else {
            return nil
        }
        let chosen = sites[pick % sites.count]
        let bytes = CommaEditGen.edited(source, at: chosen)
        guard CommaEditGen.changesOnlyTheComma(bytes, at: chosen, in: source) else {
            return nil
        }
        self.fileIndex = fileIndex
        path = source.path
        site = chosen
        edited = bytes
    }
}
