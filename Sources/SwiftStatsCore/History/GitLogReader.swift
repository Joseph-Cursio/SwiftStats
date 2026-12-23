//
//  GitLogReader.swift
//  SwiftStatsCore
//
//  Reads the output of the history's `git log` (PRD §7.13), field by field.
//  Git ends each field with a NUL, which neither a message nor a path can
//  hold, so a field is known by its place alone: whatever a message or a
//  path holds, it can't be taken for the start of another commit.
//

import Foundation

/// Reads the output of `git log --raw -z` with this reader's format.
struct GitLogReader {
    /// The `--format` of the output: a marker with the hash, the committer
    /// time, the subject and the body.
    static let format = "%x01%H%x00%ct%x00%s%x00%b%x00"
    /// Starts each commit in the output. A message can hold it too, so it
    /// only confirms that a commit starts where one should.
    private static let commitMarker = UInt8(ascii: "\u{01}")
    /// Starts each changed file's entry.
    private static let changeMarker = UInt8(ascii: ":")
    /// Comes before a commit's first changed file.
    private static let lineBreak = UInt8(ascii: "\n")
    /// Git's all-zero blob name, for a side with no file.
    private static let missingBlob = String(repeating: "0", count: blobNameLength)
    /// The length of a full git blob name.
    private static let blobNameLength = 40
    /// The parts of a raw diff line: modes, blobs and status.
    private static let rawPartCount = 5
    /// The position of the blob before among a raw diff line's parts.
    private static let oldBlobPart = 2
    /// The position of the blob after among a raw diff line's parts.
    private static let newBlobPart = 3
    /// The position of the status among a raw diff line's parts.
    private static let statusPart = 4

    /// The output's fields, without the empty one after its last NUL.
    private let fields: [Data]
    /// The package's directory from the repository's top level, ending in a
    /// slash, or empty at the top level.
    private let prefix: String
    /// The position of the next field to read.
    private var position = 0

    /// A reader of `output`, for the package at `packagePath`.
    private init(_ output: Data, packagePath: String) throws {
        fields = output.split(separator: 0, omittingEmptySubsequences: false).dropLast()
        prefix = packagePath.isEmpty ? "" : packagePath + "/"
        guard output.isEmpty || output.last == 0 else {
            throw unexpected()
        }
    }

    /// The commits in `output`, in its order, with what each changed in the
    /// package at `packagePath` (from the repository's top level). Output
    /// that isn't laid out as asked is an error, so no commit is ever left
    /// out in silence.
    static func commits(in output: Data, packagePath: String) throws -> [HistoryCommit] {
        var reader = try Self(output, packagePath: packagePath)
        var commits: [HistoryCommit] = []
        while reader.position < reader.fields.count {
            commits.append(try reader.commit())
        }
        return commits
    }

    /// The text of `field`, as Latin-1 when it isn't UTF-8. Each field is
    /// decoded on its own, so a message in another encoding spoils neither
    /// other commits nor its own commit's paths.
    private static func text(_ field: Data) -> String {
        GitReader.text(of: field) ?? String(bytes: field, encoding: .isoLatin1) ?? ""
    }

    /// Reads one commit: its four fields, the empty one ending the format,
    /// and its changed files.
    private mutating func commit() throws -> HistoryCommit {
        let start = try next()
        let time = Self.text(try next())
        // Git gives no time, or one too large for an Int, when it can't read
        // the commit's date. That is the commit's fault, not the layout's.
        guard start.first == Self.commitMarker, Int(time) != nil || time.allSatisfy(\.isNumber) else {
            throw unexpected()
        }
        let subject = Self.text(try next())
        let body = Self.text(try next())
        guard try next().isEmpty else {
            throw unexpected()
        }
        var changes: [FileChange] = []
        while let entry = changeEntry() {
            position += 1
            changes.append(try change(entry))
        }
        return HistoryCommit(
            hash: Self.text(start.dropFirst()),
            time: Int(time),
            subject: subject,
            body: body,
            changes: changes
        )
    }

    /// The next field without the line break before a commit's first changed
    /// file, or nil when it isn't a changed file's entry.
    private func changeEntry() -> Data? {
        guard position < fields.count else {
            return nil
        }
        let field = fields[position]
        let entry = field.first == Self.lineBreak ? field.dropFirst() : field
        return entry.first == Self.changeMarker ? entry : nil
    }

    /// The change `entry` starts, reading its path, or its two paths for a
    /// rename or a copy.
    private mutating func change(_ entry: Data) throws -> FileChange {
        let parts = Self.text(entry).split(separator: " ")
        guard parts.count == Self.rawPartCount, let status = parts[Self.statusPart].first else {
            throw unexpected()
        }
        let before = Self.text(try next())
        let after = status == "R" || status == "C" ? Self.text(try next()) : before
        let oldBlob = parts[Self.oldBlobPart] == Self.missingBlob ? nil : String(parts[Self.oldBlobPart])
        let newBlob = parts[Self.newBlobPart] == Self.missingBlob ? nil : String(parts[Self.newBlobPart])
        return FileChange(
            status: status,
            oldPath: oldBlob == nil || status == "C" ? nil : relative(before),
            newPath: newBlob == nil ? nil : relative(after),
            oldBlob: status == "C" ? nil : oldBlob,
            newBlob: newBlob
        )
    }

    /// The next field, moving past it.
    private mutating func next() throws -> Data {
        guard position < fields.count else {
            throw unexpected()
        }
        defer { position += 1 }
        return fields[position]
    }

    /// The error for output that isn't laid out as asked.
    private func unexpected() -> ScanError {
        .commandFailed("git log", -1, "unexpected output at field \(position) of \(fields.count)")
    }

    /// `path` relative to the package, or nil when it is outside it.
    private func relative(_ path: String) -> String? {
        path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : nil
    }
}
