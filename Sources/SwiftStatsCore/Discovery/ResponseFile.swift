//
//  ResponseFile.swift
//  SwiftStatsCore
//
//  The arguments a compiler or linker was given in a file, for
//  `LeftoverWork`. A command line too long for the system is written to a
//  file, whose path after an `@` then stands for it. The compiler drivers
//  put theirs in the temporary folder, so for a module with about a
//  megabyte of source paths only the file says where the job works.
//
//  Arguments stand between white space, quoted as in a shell: Swift's
//  driver writes `'a b'`, Clang's `"a b"`, each with a backslash before what
//  the quotes don't cover.
//

import Foundation

/// The arguments in a response file.
struct ResponseFile {
    /// What stands between arguments: the tab, the line feed, the carriage
    /// return and the space.
    private static let space: Set<UInt8> = Set("\t\n\r ".utf8)
    /// The quote between which a backslash is itself.
    private static let single = UInt8(ascii: "'")
    /// The quote between which a backslash still makes the next byte itself.
    private static let double = UInt8(ascii: "\"")
    /// The backslash.
    private static let escape = UInt8(ascii: "\\")

    /// The arguments; one that isn't UTF-8 is empty.
    private(set) var arguments: [String] = []
    /// The argument being read, without its quotes.
    private var current: [UInt8] = []
    /// Whether one is being read: an empty one, `''`, is one too.
    private var isReading = false
    /// The quote that is open.
    private var quote: UInt8?

    /// Those in the file at `path`; nil when it can't be read, as when the
    /// driver that wrote it has ended and removed it. Only a regular file
    /// is opened: a pipe would have to be waited for.
    init?(at path: String) {
        var status = stat()
        guard stat(path, &status) == 0, status.st_mode & S_IFMT == S_IFREG,
              let bytes = FileManager.default.contents(atPath: path) else {
            return nil
        }
        self.init([UInt8](bytes))
    }

    /// Those that `bytes`, a response file's, hold.
    init(_ bytes: [UInt8]) {
        var isEscaped = false
        for byte in bytes {
            if isEscaped {
                current.append(byte)
                isEscaped = false
            } else if byte == Self.escape, quote != Self.single {
                isEscaped = true
                isReading = true
            } else {
                read(byte)
            }
        }
        endArgument()
    }

    /// Reads `byte`, which no backslash escapes and which isn't one that
    /// does.
    private mutating func read(_ byte: UInt8) {
        if let open = quote {
            if byte == open {
                quote = nil
            } else {
                current.append(byte)
            }
        } else if Self.space.contains(byte) {
            endArgument()
        } else {
            isReading = true
            if byte == Self.single || byte == Self.double {
                quote = byte
            } else {
                current.append(byte)
            }
        }
    }

    /// Adds the argument being read, if one is, to the others.
    private mutating func endArgument() {
        guard isReading else {
            return
        }
        arguments.append(String(bytes: current, encoding: .utf8) ?? "")
        current.removeAll(keepingCapacity: true)
        isReading = false
    }
}
