//
//  WrapCase.swift
//  SwiftStatsCoreTests
//
//  P4.9's input: a corpus file, one declaration of it that the wrap rules
//  allow (`WrapGen.sites(in:)`), and the file's bytes with that
//  declaration wrapped in `#if PBT_WRAPPED … #endif`; built once, when
//  drawn. A failure report names the file, the declaration's kind and
//  where it starts and ends.
//

import Testing

/// A corpus file with one declaration wrapped in an `#if` clause.
struct WrapCase: Sendable, CustomTestStringConvertible {
    /// The file's index in its corpus.
    let fileIndex: Int
    /// The file's path, relative to its corpus folder.
    let path: String
    /// The declaration wrapped.
    let site: WrapSite
    /// The file's bytes with the declaration wrapped.
    let edited: [UInt8]

    /// The file, the declaration's kind and where it is.
    var testDescription: String {
        let span = site.span
        let place = "\(span.start.line):\(span.start.column)-\(span.end.line):\(span.end.column)"
        return "\(path): the \(site.kind) at \(place) wrapped in #if \(WrapGen.flag)"
    }

    /// The case of `source`, at `fileIndex` in its corpus, wrapping its
    /// declaration `pick` (taken modulo their count) among those the wrap
    /// rules allow; nil when it has none, or when the wrapped file would
    /// parse to more than the original's tokens and the three the clause
    /// adds.
    init?(source: CorpusSource, fileIndex: Int, pick: Int) {
        let sites = WrapGen.sites(in: source)
        guard sites.isEmpty == false else {
            return nil
        }
        let chosen = sites[pick % sites.count]
        let bytes = WrapGen.edited(source, at: chosen)
        guard WrapGen.addsOnlyTheClause(bytes, at: chosen, in: source) else {
            return nil
        }
        self.fileIndex = fileIndex
        path = source.path
        site = chosen
        edited = bytes
    }
}
