//
//  SyntaxTypeJoin+Locals.swift
//  SwiftStatsCore
//
//  The enclosing functions of local types (M7b, design §3.4): a local
//  type's key names its function by SwiftCodeMetrics' member key, so the
//  function is found among its module's SwiftCodeMetrics records by that
//  key, and the SwiftStats record the function join gave it names the
//  type's `localTo` and bounds the records it joins. When the function
//  joins no record, SwiftCodeMetrics' key stands in, its module named by
//  target, and its own record's bytes bound the records; when no
//  SwiftCodeMetrics record has the key, the type's records are those in
//  no SwiftStats function record.
//

import SwiftCodeMetrics

extension SyntaxTypeJoin {
    /// What a local type's function resolves to.
    struct Enclosing: Hashable, Sendable {
        /// The type's `localTo`.
        let key: String
        /// Whether the function joined no SwiftStats record, so `key`
        /// is SwiftCodeMetrics'.
        let isFallback: Bool
        /// The file of the function's record; nil when no record has
        /// the key.
        let file: String?
        /// The tree bytes of the function's record; nil when no record
        /// has the key.
        let range: Range<Int>?
    }

    /// The SwiftCodeMetrics function records local types name, and the
    /// SwiftStats records they joined.
    struct LocalFunctions {
        /// The walk.
        private let syntax: PackageSyntax
        /// The function join.
        private let functions: SyntaxRecordJoin.Joined
        /// The trees' offsets.
        private let offsets: TreeOffsets
        /// The place of the first SwiftCodeMetrics record of each key, by
        /// key, by module place.
        private let byKey: [[MemberKey: Int]]
        /// The SwiftStats record each SwiftCodeMetrics record joined, by
        /// its place.
        private let recordOfMatch: [SyntaxRecordJoin.Match: Int]
        /// The tree bytes of each file's SwiftStats function records.
        private let functionRanges: [String: [Range<Int>]]

        /// The local functions of `syntax`, joined by `functions`, placed
        /// by `offsets`.
        init(syntax: PackageSyntax, functions: SyntaxRecordJoin.Joined, offsets: TreeOffsets) {
            self.syntax = syntax
            self.functions = functions
            self.offsets = offsets
            byKey = syntax.modules.map { module in
                var first: [MemberKey: Int] = [:]
                for (index, function) in module.analysis.functions.enumerated() where first[function.key] == nil {
                    first[function.key] = index
                }
                return first
            }
            var joinedRecords: [SyntaxRecordJoin.Match: Int] = [:]
            for (index, match) in functions.matches.enumerated() {
                if let match {
                    joinedRecords[match] = index
                }
            }
            recordOfMatch = joinedRecords
            var ranges: [String: [Range<Int>]] = [:]
            for record in functions.records {
                if let range = offsets.range(of: record.range, in: record.file) {
                    ranges[record.file, default: []].append(range)
                }
            }
            functionRanges = ranges
        }

        /// What `localTo`, a local type's function key in the module at
        /// `module`, resolves to, its module named by `names`.
        func resolve(_ localTo: MemberKey, module: Int, names: ModuleNames) -> Enclosing {
            let found = byKey[module][localTo]
            if let found, let record = recordOfMatch[SyntaxRecordJoin.Match(module: module, record: found)] {
                let joined = functions.records[record]
                return Enclosing(
                    key: joined.key,
                    isFallback: false,
                    file: joined.file,
                    range: offsets.range(of: joined.range, in: joined.file)
                )
            }
            let key = "\(names.target(of: localTo.module))::\(localTo.text)" + (localTo.file.map { " @ \($0)" } ?? "")
            guard let found else {
                return Enclosing(key: key, isFallback: true, file: nil, range: nil)
            }
            let walked = syntax.modules[module]
            let file = walked.files.first { $0.records.contains(found) }?.path
            let bytes = walked.analysis.functions[found].range
            return Enclosing(key: key, isFallback: true, file: file, range: bytes.start ..< max(bytes.start, bytes.end))
        }

        /// Whether the type record at `record` lies in no SwiftStats
        /// function record of its file.
        func liesInNoFunction(_ record: Int, placed: PlacedRecords) -> Bool {
            guard let range = placed.ranges[record] else {
                return false
            }
            return (functionRanges[placed.types[record].file] ?? []).allSatisfy { function in
                range.lowerBound < function.lowerBound || function.upperBound < range.upperBound
            }
        }
    }
}
