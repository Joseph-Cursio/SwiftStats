import Foundation
@testable import SwiftStatsCore
import Testing

/// Locked files (`chflags uchg`, Finder's Locked, or `uappnd`) in the
/// package and the repositories inside it: the copy SwiftMutator runs in
/// holds them unlocked, so it can be changed and removed, a copy an earlier
/// version made with the flags can be too, and the source keeps them.
@Suite("Mutation work copy locked files")
struct MutationWorkCopyLockedTests {
    /// The package's own source file.
    private static let library = "Sources/Lib/A.swift"

    /// Runs `body` with a new repository holding the library file, which is
    /// removed then, locked files and all.
    private static func withRepository(_ body: (HistoryRepository) throws -> Void) throws {
        let repository = try HistoryRepository()
        defer { try? FileClone.remove(repository.root) }
        try repository.write([library: WorkCopyHarness.swift])
        try repository.commit("one", day: 0)
        try body(repository)
    }

    /// The flags of the file at `path` below `folder`.
    private static func flags(_ path: String, in folder: URL) throws -> Int32 {
        var status = stat()
        try #require(lstat(folder.appendingPathComponent(path).path, &status) == 0, "\(path)")
        return Int32(status.st_flags)
    }

    /// Sets the flags of the file at `path` below `folder`.
    private static func set(_ flags: Int32, of path: String, in folder: URL) throws {
        try #require(lchflags(folder.appendingPathComponent(path).path, UInt32(flags)) == 0, "\(path)")
    }

    @Test(
        """
        a locked file of the package, a submodule or a nested repository is in the copy unlocked, which is then \
        removed, and stays locked in the source
        """,
        arguments: [UF_IMMUTABLE, UF_APPEND, UF_IMMUTABLE | UF_APPEND | UF_HIDDEN]
    )
    func copied(flags: Int32) throws {
        try Self.withRepository { repository in
            try NestedCheckouts.addSubmodule(
                at: "Vendor/Core",
                of: repository.root,
                holding: ["Core.swift": WorkCopyHarness.swift],
                in: repository
            )
            try repository.commit("two", day: 1)
            try NestedCheckouts.nest(["Side.swift": WorkCopyHarness.swift], at: "Local/Side", in: repository.root)
            try repository.write([Self.library: WorkCopyHarness.changed, "new.txt": "new\n"])
            let locked = [Self.library, "new.txt", "Vendor/Core/Core.swift", "Local/Side/Side.swift"]
            for path in locked {
                try Self.set(flags, of: path, in: repository.root)
            }

            let (directory, copy) = try WorkCopyHarness.copy(repository.root, scanning: [Self.library], ignoring: [])

            for path in locked {
                #expect(try Self.flags(path, in: copy.project) == flags & UF_HIDDEN, "\(path)")
                #expect(
                    try WorkCopyHarness.text(path, in: copy.project)
                        == WorkCopyHarness.text(path, in: repository.root)
                )
            }
            try copy.finish(in: directory)
            #expect(FileClone.exists(directory.work) == false)
            for path in locked {
                #expect(try Self.flags(path, in: repository.root) == flags, "\(path)")
            }
        }
    }

    @Test("""
        a copy left with locked files, folders and links, or with folders its tests closed, is recovered, and \
        neither the file a link leads to nor one with another name outside it is unlocked
        """)
    func recovered() throws {
        try Self.withRepository { repository in
            let directory = try MutationDirectory(packageRoot: repository.root)
            let git = GitReader.read(packageRoot: repository.root)
            try repository.write(["outside.txt": "outside\n"])
            try NestedCheckouts.write(["Locked/a.txt": "a\n", "Closed/b.txt": "b\n"], in: directory.work)
            let link = directory.work.appendingPathComponent("Locked/link")
            try FileManager.default.createSymbolicLink(
                at: link,
                withDestinationURL: repository.root.appendingPathComponent("outside.txt")
            )
            try Self.set(UF_IMMUTABLE, of: "outside.txt", in: repository.root)
            for path in ["Locked/a.txt", "Locked/link", "Locked"] {
                try Self.set(UF_IMMUTABLE, of: path, in: directory.work)
            }
            chmod(directory.work.appendingPathComponent("Closed").path, 0)

            #expect(try MutationWorkCopy.recoverLeftover(packageRoot: repository.root, git: git, in: directory))

            #expect(FileClone.exists(directory.work) == false)
            #expect(try Self.flags("outside.txt", in: repository.root) == UF_IMMUTABLE)
        }
    }

    @Test("a locked file with a second name isn't unlocked, so its removal fails: the other may be the source's")
    func hardLink() throws {
        try Self.withRepository { repository in
            try repository.write(["mine.txt": "mine\n", "Copy/other.txt": "other\n"])
            let copy = repository.root.appendingPathComponent("Copy")
            try FileManager.default.linkItem(
                at: repository.root.appendingPathComponent("mine.txt"),
                to: copy.appendingPathComponent("mine.txt")
            )
            try Self.set(UF_IMMUTABLE, of: "mine.txt", in: repository.root)

            #expect(throws: (any Error).self) {
                try FileClone.remove(copy)
            }

            #expect(try Self.flags("mine.txt", in: repository.root) == UF_IMMUTABLE)
            try Self.set(0, of: "mine.txt", in: repository.root)
            try FileClone.remove(copy)
            #expect(FileClone.exists(copy) == false)
        }
    }

    @Test("a locked file the file system compresses is copied whole, and still compressed")
    func compressed() throws {
        try Self.withRepository { repository in
            // Its bytes are in an attribute, as the system keeps a small
            // compressed file's: the header (its kind and size), and what
            // says that they are stored as they are.
            let text = "text\n"
            let header: [UInt8] = Array("fpmc".utf8) + [3, 0, 0, 0, UInt8(text.utf8.count), 0, 0, 0, 0, 0, 0, 0, 0xFF]
            let bytes = header + Array(text.utf8)
            try repository.write(["small.txt": ""])
            let source = repository.root.appendingPathComponent("small.txt")
            try #require(setxattr(source.path, "com.apple.decmpfs", bytes, bytes.count, 0, XATTR_SHOWCOMPRESSION) == 0)
            try Self.set(UF_COMPRESSED | UF_IMMUTABLE, of: "small.txt", in: repository.root)

            try FileClone.copy(source, to: repository.root.appendingPathComponent("copy.txt"))

            #expect(try Self.flags("copy.txt", in: repository.root) == UF_COMPRESSED)
            #expect(try WorkCopyHarness.text("copy.txt", in: repository.root) == text)
        }
    }
}
