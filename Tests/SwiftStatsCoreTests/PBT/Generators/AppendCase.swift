//
//  AppendCase.swift
//  SwiftStatsCoreTests
//
//  P4.11's input: a corpus file, one place to append a function
//  (`AppendGen.sites(in:)`: a type's members, or the file's end), the function's name, which nothing in the
//  file holds, and the file's bytes with the function appended there;
//  built once, when drawn. A failure report names the file, the function
//  and where it went.
//

import Testing

/// A corpus file with a uniquely named function appended.
struct AppendCase: Sendable, CustomTestStringConvertible {
    /// The file's index in its corpus.
    let fileIndex: Int
    /// The file's path, relative to its corpus folder.
    let path: String
    /// Where the function went.
    let site: AppendSite
    /// The function's name.
    let name: String
    /// The function's text, as inserted.
    let text: String
    /// The file's bytes with the function appended.
    let edited: [UInt8]

    /// The file, the function and where it went.
    var testDescription: String {
        let place = site.place == .fileEnd ? "at the file's end" : "at the end of a type's members"
        return "\(path): func \(name)() appended \(place), \(site.position.line):\(site.position.column)"
    }

    /// The case of `source`, at `fileIndex` in its corpus, appending a
    /// function at the end of its type members `pick` (taken modulo their
    /// count) when `inMembers` is set, else at its end; nil when
    /// `inMembers` is set and it declares no type or extension, or when
    /// the file would parse to more than its tokens and the function's.
    init?(source: CorpusSource, fileIndex: Int, inMembers: Bool, pick: Int) {
        let sites = AppendGen.sites(in: source)
        let members = sites.filter { $0.place == .members }
        guard let end = sites.last, inMembers == false || members.isEmpty == false else {
            return nil
        }
        let chosen = inMembers ? members[pick % members.count] : end
        let unique = AppendGen.name(in: source)
        let inserted = AppendGen.text(named: unique)
        let bytes = Array(source.bytes[..<chosen.offset]) + Array(inserted.utf8) + Array(source.bytes[chosen.offset...])
        guard AppendGen.addsOnlyTheFunction(bytes, named: unique, at: chosen, in: source) else {
            return nil
        }
        self.fileIndex = fileIndex
        path = source.path
        site = chosen
        name = unique
        text = inserted
        edited = bytes
    }
}
