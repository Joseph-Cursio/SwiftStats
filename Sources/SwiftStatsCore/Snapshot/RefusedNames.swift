//
//  RefusedNames.swift
//  SwiftStatsCore
//
//  The files an export leaves out because their paths aren't UTF-8. Git
//  keeps a path as bytes, so a commit made on another system can hold one
//  that macOS's file systems refuse. The words that say so go to
//  `backfill`'s line for the commit, to a warning stored with the snapshot,
//  since a Swift file's functions are missing from it, and from there to
//  `diff`'s warnings. When the scan fails they go with the reason, since a
//  target whose only source was left out is one SwiftPM can't describe.
//

import Foundation

/// The files left out of an export, by path.
struct RefusedNames {
    /// How the warning stored with a snapshot starts.
    static let warningLead = "export: left out "
    /// What the warning's message puts before the note.
    private static let collector = "export: "
    /// How many of the files the note names.
    private static let namedFiles = 5
    /// The first byte that isn't a control character.
    private static let firstPrintable: UInt32 = 0x20
    /// The control character after ASCII's printable ones.
    private static let delete: UInt32 = 0x7F

    /// Their paths, as git holds them.
    let paths: [Data]

    /// What the reader is told; nil when none was left out.
    var note: String? {
        guard paths.isEmpty == false else {
            return nil
        }
        let what = paths.count == 1 ? "1 file whose path isn't UTF-8" : "\(paths.count) files whose paths aren't UTF-8"
        let named = paths.prefix(Self.namedFiles).map { MarkdownCode.span(Self.escaped($0)) }
        let more = paths.count - named.count
        return "left out \(what), which macOS can't hold: " + named.joined(separator: ", ")
            + (more > 0 ? " and \(more) more" : "")
    }

    /// The warning stored with the snapshot; nil when none was left out.
    var warning: ScanWarning? {
        note.map { ScanWarning(file: nil, message: Self.collector + $0) }
    }

    /// The note `warning` holds; nil when it is another one.
    static func note(in warning: ScanWarning) -> String? {
        guard warning.file == nil, warning.message.hasPrefix(warningLead) else {
            return nil
        }
        return String(warning.message.dropFirst(collector.count))
    }

    /// `path` as text: each byte that isn't UTF-8, and each control
    /// character, as `\xE9`, and a backslash as two.
    static func escaped(_ path: Data) -> String {
        var text = ""
        var parser = Unicode.UTF8.ForwardParser()
        var bytes = path.makeIterator()
        var offset = path.startIndex
        while true {
            switch parser.parseScalar(from: &bytes) {
            case .valid(let units):
                let scalar = Unicode.UTF8.decode(units)
                if scalar == "\\" {
                    text += #"\\"#
                } else if scalar.value < firstPrintable || scalar.value == delete {
                    text += hexadecimal(UInt8(scalar.value))
                } else {
                    text.unicodeScalars.append(scalar)
                }
                offset += units.count

            case .error(let length):
                text += path[offset..<offset + length].map(hexadecimal).joined()
                offset += length

            case .emptyInput:
                return text
            }
        }
    }

    /// `byte` as `\x` and two digits.
    private static func hexadecimal(_ byte: UInt8) -> String {
        String(format: #"\x%02X"#, byte)
    }

    /// `error`, which stopped the export's scan, with the note when a file
    /// was left out.
    func explaining(_ error: any Error) -> any Error {
        note.map { ScanError.exportIncomplete(String(describing: error), $0) } ?? error
    }
}
