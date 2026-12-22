//
//  SourceFile.swift
//  coupling-probe
//
//  One file read and parsed: its bytes are read, a UTF-8 byte order mark
//  is taken off and remembered (SwiftStats' columns on line 1 of such a
//  file count its 3 bytes, design §3.1 and §3.9), and the rest is decoded
//  strictly as UTF-8 and parsed with SwiftParser, its `mutate` accessors
//  read as Swift 6.4 reads them. An attribute the parser only supposes, a
//  copy of a misplaced one with no text of its own, is taken out.
//

import Foundation
@_spi(ExperimentalLanguageFeatures)
import SwiftParser
import SwiftSyntax

/// A parsed source file.
struct SourceFile {
    /// A UTF-8 byte order mark.
    static let byteOrderMark = Array("\u{FEFF}".utf8)

    /// The path relative to the package root, in NFC.
    let path: String
    /// Whether the file starts with a byte order mark.
    let hasByteOrderMark: Bool
    /// The parsed tree, without the byte order mark; nil when the file
    /// doesn't read or isn't UTF-8.
    let tree: SourceFileSyntax?

    /// Reads and parses `path` under `root`.
    init(path: String, root: URL) {
        self.path = path
        let bytes = (try? Data(contentsOf: root.appendingPathComponent(path))).map { [UInt8]($0) }
        let marked = bytes.map { $0.starts(with: Self.byteOrderMark) } ?? false
        hasByteOrderMark = marked
        let body = bytes.map { marked ? Array($0.dropFirst(Self.byteOrderMark.count)) : $0 }
        guard let body, let text = String(bytes: body, encoding: .utf8) else {
            tree = nil
            return
        }
        var parser = Parser(text, experimentalFeatures: [.borrowAndMutateAccessors])
        let parsed = SourceFileSyntax.parse(from: &parser)
        tree = AbsentAttributes().rewrite(parsed).as(SourceFileSyntax.self)
    }
}
