//
//  SyntaxAnalysisGen+Posts.swift
//  SwiftStatsCoreTests
//
//  The places of the fixed package where a declaration's reference is held
//  by a range of the other file: by one in each file, of which one is in an
//  `#if` there, and by one in the other file alone. Read from the
//  package's own notes, with no record left out.
//

@testable import SwiftStatsCore

extension SyntaxAnalysisGen {
    /// A type and a slot whose offset the type's ranges hold in some way.
    struct Post: Sendable, Hashable {
        /// The type's path.
        let path: String
        /// The slot, by its place in the package's list.
        let slot: Int
    }

    /// The types and slots where a range of each file holds the offset, in
    /// an `#if` of one file alone.
    static let halfConditionalPosts = posts { _, _, conditional in
        conditional.count == base.files.count && Set(conditional).count > 1
    }

    /// The types and slots where one range holds the offset, in the file
    /// that isn't the slot's.
    static let elsewherePosts = posts { slot, files, _ in
        files.count == 1 && files.contains(slot.file) == false
    }

    /// The types and slots that `isPost` takes, given the slot, the files
    /// of the type's ranges that hold its offset, and whether it is in an
    /// `#if` of each.
    private static func posts(_ isPost: (BuilderJoinModel.Slot, [String], [Bool]) -> Bool) -> [Post] {
        var paths: [String] = []
        for record in base.records where paths.contains(record.type) == false {
            paths.append(record.type)
        }
        return paths.flatMap { path in
            base.slots.indices.filter { place in
                let slot = base.slots[place]
                let files = base.records
                    .filter { $0.type == path && $0.range.contains(slot.offset) }
                    .compactMap { record in base.files.first { $0.name == record.file } }
                let conditional = files.map { file in file.conditionals.contains { $0.contains(slot.offset) } }
                return isPost(slot, files.map(\.name), conditional)
            }
            .map { Post(path: path, slot: $0) }
        }
    }
}
