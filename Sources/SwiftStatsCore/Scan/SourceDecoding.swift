//
//  SourceDecoding.swift
//  SwiftStatsCore
//
//  The steps a scan takes from a Swift file's bytes to what its collectors
//  walk: decode the bytes as UTF-8 (Foundation drops one leading byte order
//  mark, as Sitrep's reading does), parse the text, remember whether the
//  bytes started with the mark and hash them as read; then give each file of
//  a target a context whose line-1 columns count the mark's 3 bytes, as the
//  compiler does, and which shares one type access index over the target's
//  files. `PackageScanner` takes these steps and nothing else, so a test that
//  takes them decodes a file exactly as a scan does.
//

import Foundation
@_spi(ExperimentalLanguageFeatures)
import SwiftParser
import SwiftSyntax

/// Decodes a scanned file's bytes and builds the context its collectors walk it in.
enum SourceDecoding {
    /// The UTF-8 byte order mark.
    private static let byteOrderMark = Array("\u{FEFF}".utf8)
    /// The parser features a scan reads a file with. Swift 6.4 compiles
    /// `mutate` accessors without a flag, and takes `mutate` at the start of
    /// an accessor block as one even where a function has that name, but
    /// swift-syntax 603 reads them only with this feature on: without it a
    /// `mutate` body goes to a getter or to no record, and can end the type
    /// it is in early (issue 100). `coroutineAccessors` stays off, as in
    /// the compiler: with it, a getter calling `read { … }` would parse as
    /// a `read` accessor.
    private static let parserFeatures: Parser.ExperimentalFeatures = [.borrowAndMutateAccessors]

    /// `source` parsed as the Swift the compiler takes, for a scan and for
    /// the history, whose keys must be the scan's.
    static func parse(_ source: String) -> SourceFileSyntax {
        var parser = Parser(source, experimentalFeatures: parserFeatures)
        return MissingAttributes.removed(from: SourceFileSyntax.parse(from: &parser))
    }

    /// `data`, the bytes of the file at `path` (relative to the package
    /// root), decoded and parsed; nil when the bytes aren't UTF-8, which a
    /// scan skips with a warning.
    static func parsedFile(_ data: Data, path: String) -> ParsedFile? {
        // Decoding drops a UTF-8 byte order mark, as Sitrep's reading
        // does; the compiler still counts its 3 bytes on line 1.
        guard let source = String(data: data, encoding: .utf8) else {
            return nil
        }
        return ParsedFile(
            path: path,
            source: source,
            tree: parse(source),
            hasByteOrderMark: data.starts(with: byteOrderMark),
            sha256: ContentHash.sha256(data)
        )
    }

    /// The member caps of the types declared in `files`, the parsed files
    /// of target `module`, which every context of that target shares.
    static func typeAccess(of files: [ParsedFile], module: String) -> TypeAccessIndex {
        TypeAccessIndex(files: files.map { ($0.path, $0.tree) }, module: C99Identifier.moduleName(of: module))
    }

    /// The context `file` is walked in as a file of target `module`, whose
    /// type access index over all its files is `typeAccess`: line-1 columns
    /// move by the byte order mark's length when the file started with one.
    static func context(
        of file: ParsedFile,
        module: String,
        isTestTarget: Bool,
        testCaseClasses: Set<String>,
        typeAccess: TypeAccessIndex
    ) -> FileContext {
        FileContext(
            module: module,
            file: file.path,
            isTestTarget: isTestTarget,
            testCaseClasses: testCaseClasses,
            converter: SourceLocationConverter(fileName: file.path, tree: file.tree),
            firstLineColumnOffset: file.hasByteOrderMark ? byteOrderMark.count : 0,
            typeAccess: typeAccess
        )
    }
}
