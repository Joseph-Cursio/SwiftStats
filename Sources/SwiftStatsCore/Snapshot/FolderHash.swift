//
//  FolderHash.swift
//  SwiftStatsCore
//
//  A hash of a folder's files as they are on disk, for a checkout git can't
//  compare with a commit (PRD §6.2): what git would say of two states of it
//  is unknown, so they are told apart by all a build could read there, the
//  files git would ignore too. Git's own folder and SwiftPM's build folders
//  are left out at any depth, since git and SwiftPM write there without
//  anyone editing a file.
//

import CryptoKit
import Foundation

/// Hashes of folders by what they hold.
enum FolderHash {
    /// The names whose files don't count, wherever they are.
    private static let leftOut: Set<String> = [".git", MutationWorkCopy.buildFolder, StoreLocation.directoryName]

    /// The hash of the folder at `root`, but for the files at `ignored`
    /// (paths relative to `root`): each path below it, with whether the
    /// file there may be run and its bytes, or a link's target. A link is
    /// never followed, and a pipe never opened, which could wait for ever.
    static func sha256(of root: URL, ignoring ignored: Set<String>) -> String {
        var hasher = SHA256()
        add(folder: "", of: root, ignoring: ignored, to: &hasher)
        return ContentHash.hex(hasher.finalize())
    }

    /// Adds what the folder at `folder` (relative to `root`, empty for
    /// `root` itself) holds to `hasher`.
    private static func add(folder: String, of root: URL, ignoring ignored: Set<String>, to hasher: inout SHA256) {
        let files = FileManager.default
        guard let names = try? files.contentsOfDirectory(atPath: root.appendingPathComponent(folder).path) else {
            hasher.update(data: Data("unreadable\0".utf8))
            return
        }
        for name in names.sorted() where leftOut.contains(name) == false {
            let path = folder.isEmpty ? name : folder + "/" + name
            guard ignored.contains(path) == false else {
                continue
            }
            let url = root.appendingPathComponent(path)
            let content: String
            if FileClone.isDirectory(url) {
                content = "folder"
            } else if let target = try? files.destinationOfSymbolicLink(atPath: url.path) {
                content = "link \(target)"
            } else if FileClone.isSpecial(url) {
                content = "special"
            } else {
                let kind = files.isExecutableFile(atPath: url.path) ? "program" : "file"
                content = "\(kind) \(ContentHash.sha256(ofFileAt: url) ?? "unreadable")"
            }
            hasher.update(data: Data("\(path)\0\(content)\0".utf8))
            if content == "folder" {
                add(folder: path, of: root, ignoring: ignored, to: &hasher)
            }
        }
    }
}
