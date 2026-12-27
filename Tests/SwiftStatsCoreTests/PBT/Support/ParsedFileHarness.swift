//
//  ParsedFileHarness.swift
//  SwiftStatsCoreTests
//
//  The production decode path for a file's bytes (design §2), for the
//  identity properties. A scan reads each file's bytes, decodes them as
//  UTF-8 (dropping one leading byte order mark), parses the text, and walks
//  every file of a target in a context whose line-1 columns count the
//  mark's 3 bytes and which shares one type access index over the target's
//  files (`SourceDecoding`). This harness takes exactly those steps.
//  `CollectorHarness` parses a `String` with no offset and no shared index,
//  so a mark prepended to its text tests a path production never takes:
//  properties about byte order marks, line ends or several files of one
//  target decode through here instead. The harness only decodes; each test
//  still calls the collector it checks in its own body (design D3).
//

import Foundation
@testable import SwiftStatsCore

/// Decodes files' bytes as a scan does and builds the contexts a scan walks them in.
enum ParsedFileHarness {
    /// The module, a library, every harness file belongs to.
    static let module = "Lib"
    /// The path of a file when a test names none.
    static let defaultPath = "Sources/Lib/File.swift"

    /// The UTF-8 byte order mark's 3 bytes, spelled here so the scanner's
    /// own constant stays private.
    static let byteOrderMarkBytes = Array("\u{FEFF}".utf8)

    /// `source`'s UTF-8 bytes, after a byte order mark when `byteOrderMark` is set.
    static func bytes(of source: String, byteOrderMark: Bool) -> Data {
        Data((byteOrderMark ? byteOrderMarkBytes : []) + Array(source.utf8))
    }

    /// `data` decoded as a scan decodes the file at the default path.
    static func decoded(_ data: Data) -> ParsedFile? {
        decoded(data, path: defaultPath)
    }

    /// `data` decoded as a scan decodes the file at `path`: nil when the
    /// bytes aren't UTF-8, where a scan skips the file with a warning.
    static func decoded(_ data: Data, path: String) -> ParsedFile? {
        SourceDecoding.parsedFile(data, path: path)
    }

    /// The contexts a scan walks `files` in, as the files of one library
    /// target of module `Lib`.
    static func contexts(of files: [ParsedFile]) -> [FileContext] {
        contexts(of: files, isTestTarget: false, testCaseClasses: [])
    }

    /// The contexts a scan walks `files` in, in their order, as the files of
    /// one target of module `Lib`, a test target when `isTestTarget` is set
    /// (whose `XCTestCase` subclasses are `testCaseClasses`): each shares the
    /// type access index of all of them and moves its line-1 columns when it
    /// started with a byte order mark.
    static func contexts(
        of files: [ParsedFile],
        isTestTarget: Bool,
        testCaseClasses: Set<String>
    ) -> [FileContext] {
        let typeAccess = SourceDecoding.typeAccess(of: files, module: module)
        return files.map { file in
            SourceDecoding.context(
                of: file,
                module: module,
                isTestTarget: isTestTarget,
                testCaseClasses: testCaseClasses,
                typeAccess: typeAccess
            )
        }
    }
}
