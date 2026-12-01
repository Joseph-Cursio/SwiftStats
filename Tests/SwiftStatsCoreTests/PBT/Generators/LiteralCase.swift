//
//  LiteralCase.swift
//  SwiftStatsCoreTests
//
//  P4.5's input: a corpus file, one literal of it that the choice rules
//  allow (`LiteralEditGen.sites(in:)`), drawn by its index or given, and
//  the file's bytes with that literal changed; built once, when drawn. A failure report names the
//  file, the literal, where it is, and what it became.
//

import Testing

/// A corpus file and one literal of it, changed.
struct LiteralCase: Sendable, CustomTestStringConvertible {
    /// The file's index in its corpus.
    let fileIndex: Int
    /// The file's path, relative to its corpus folder.
    let path: String
    /// The literal changed.
    let site: LiteralSite
    /// The file's bytes with the literal changed.
    let edited: [UInt8]

    /// The file, the literal and where it is, and what it became.
    var testDescription: String {
        let place = "\(site.position.line):\(site.position.column)"
        let change = "\(site.text.debugDescription) became \(site.replacement.debugDescription)"
        return "\(path): \(site.kind) at \(place), \(change)"
    }

    /// The case of `source`, at `fileIndex` in its corpus, changing its
    /// literal `pick` (taken modulo their count) among those the choice
    /// rules allow; nil when it has none, or when the change would alter
    /// more of the parse than that literal's text (which no rule expects).
    init?(source: CorpusSource, fileIndex: Int, pick: Int) {
        let sites = LiteralEditGen.sites(in: source)
        guard sites.isEmpty == false else {
            return nil
        }
        self.init(source: source, fileIndex: fileIndex, site: sites[pick % sites.count])
    }

    /// The case of `source`, at `fileIndex` in its corpus, changing the
    /// literal at `chosen`, one of its sites the choice rules allow
    /// (`LiteralEditGen.sites(in:)`); nil when the change would alter more
    /// of the parse than that literal's text (which no rule expects).
    init?(source: CorpusSource, fileIndex: Int, site chosen: LiteralSite) {
        let bytes = LiteralEditGen.edited(source, at: chosen)
        guard LiteralEditGen.changesOnlyItsText(bytes, at: chosen, in: source) else {
            return nil
        }
        self.fileIndex = fileIndex
        path = source.path
        site = chosen
        edited = bytes
    }
}
