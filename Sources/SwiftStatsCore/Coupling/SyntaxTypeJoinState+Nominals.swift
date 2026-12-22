//
//  SyntaxTypeJoinState+Nominals.swift
//  SwiftStatsCore
//
//  The nominal and local type joins (M7b, design §3.2, §3.4, §3.7). A
//  non-local type joins the non-local records of its target whose
//  expected path is its path, names compared without backticks (erratum
//  E12), in its file when SwiftCodeMetrics keys it by file. A local
//  type's key names its enclosing function by SwiftCodeMetrics' key,
//  whose text drifts from SwiftStats', so the join finds that
//  SwiftCodeMetrics record in the module, takes the SwiftStats record the
//  function join gave it, and joins the local records of its path inside
//  that record; the record's key becomes the type's `localTo`. When the
//  function joins no record, `localTo` is SwiftCodeMetrics' key, its
//  module named by target, the scan warns, and the type joins the local
//  records of its path inside SwiftCodeMetrics' function record, or, when
//  no SwiftCodeMetrics record has the key (a property initialiser's
//  `<context>` key), those inside no function record at all. A record
//  claimed by several types goes to the one keyed by its file, or, for a
//  local record, to the one whose function is smallest; otherwise to the
//  first. Paths compare as `String` does, so a non-local record whose name
//  differs from another's in Unicode form alone can be claimed by both
//  their types; it goes to the ones spelled as it is, when there are any.
//

import SwiftCodeMetrics

extension SyntaxTypeJoinState {
    /// Where a local type lies: a file and its tree bytes.
    private struct Area {
        /// The file.
        let file: String
        /// The tree bytes.
        let range: Range<Int>
    }

    /// What a warning names when it knows no file.
    private static let unknownFile = "an unknown file"

    /// Joins every nominal type to its records, in walk order, warns
    /// about types and records that join nothing and kinds that disagree,
    /// and gives every type its stored path.
    mutating func joinNominals(functions: SyntaxRecordJoin.Joined, offsets: TreeOffsets) {
        var byPath: [PathKey: [Int]] = [:]
        var localByPath: [PathKey: [Int]] = [:]
        for (index, record) in placed.types.enumerated() where record.kind != .extensionDeclaration {
            if record.isLocal {
                let path = EscapedPath.bareComponents(of: record.name)
                localByPath[PathKey(module: record.module, path: path), default: []].append(index)
            } else {
                extendedAround[index] = extended(around: index)
                byPath[PathKey(module: record.module, path: expectedPath(of: index)), default: []].append(index)
            }
        }
        let locals = SyntaxTypeJoin.LocalFunctions(syntax: syntax, functions: functions, offsets: offsets)
        var areas: [Int: Area] = [:]
        var fallbacks: Set<Int> = []
        var claims: [Int: [Int]] = [:]
        for (entryIndex, entry) in entries.enumerated() where entry.isGroup == false {
            let result = syntax.modules[entry.module].analysis.types[entry.result]
            let key = PathKey(module: names.target(of: result.key.module), path: result.key.path)
            let placed = placed
            let keyFile = result.key.file
            let inFile = { (record: Int) in keyFile.map { placed.types[record].file == $0 } ?? true }
            guard let localTo = result.key.localTo else {
                for record in byPath[key] ?? [] where inFile(record) {
                    claims[record, default: []].append(entryIndex)
                }
                continue
            }
            let resolved = locals.resolve(localTo, module: entry.module, names: names)
            entries[entryIndex].localTo = resolved.key
            if resolved.isFallback {
                fallbacks.insert(entryIndex)
            }
            let area = resolved.file.flatMap { file in resolved.range.map { Area(file: file, range: $0) } }
            areas[entryIndex] = area
            for record in localByPath[key] ?? [] where inFile(record) {
                let lies = area.map { lies(record, in: $0) } ?? locals.liesInNoFunction(record, placed: placed)
                if lies {
                    claims[record, default: []].append(entryIndex)
                }
            }
        }
        for (record, claimants) in claims {
            entries[choose(record, among: spelled(record, among: claimants), areas: areas)].records.append(record)
        }
        warnAfterJoining(areas: areas, fallbacks: fallbacks)
        for index in entries.indices {
            entries[index].typePath = storedPath(ofEntry: index).joined(separator: ".")
        }
    }

    /// Whether the record at `record` lies inside `area`.
    private func lies(_ record: Int, in area: Area) -> Bool {
        guard placed.types[record].file == area.file, let range = placed.ranges[record] else {
            return false
        }
        return area.range.lowerBound <= range.lowerBound && range.upperBound <= area.range.upperBound
    }

    /// Those of `claimants` whose paths are spelled as the record at
    /// `record` is, byte for byte, when it isn't local and there are any;
    /// otherwise all.
    private func spelled(_ record: Int, among claimants: [Int]) -> [Int] {
        guard claimants.count > 1, placed.types[record].isLocal == false else {
            return claimants
        }
        let path = expectedPath(of: record).joined(separator: ".")
        let same = claimants.filter { claimant in
            let entry = entries[claimant]
            let key = syntax.modules[entry.module].analysis.types[entry.result].key
            return key.path.joined(separator: ".").utf8.elementsEqual(path.utf8)
        }
        return same.isEmpty ? claimants : same
    }

    /// The entry, among `claimants`, the record at `record` goes to: for a
    /// non-local record, the one keyed by the record's file when exactly
    /// one is; for a local one, the one whose area is strictly smallest;
    /// otherwise the first.
    private func choose(_ record: Int, among claimants: [Int], areas: [Int: Area]) -> Int {
        guard claimants.count > 1 else {
            return claimants[0]
        }
        let type = placed.types[record]
        if type.isLocal == false {
            let keyed = claimants.filter { claimant in
                let entry = entries[claimant]
                return syntax.modules[entry.module].analysis.types[entry.result].key.file == type.file
            }
            return keyed.count == 1 ? keyed[0] : claimants[0]
        }
        let sized = claimants.compactMap { claimant in areas[claimant].map { (claimant, $0.range.count) } }
        let sorted = sized.sorted { $0.1 < $1.1 }
        if sized.count == claimants.count, sorted[0].1 < sorted[1].1 {
            return sorted[0].0
        }
        return claimants[0]
    }

    /// Orders each entry's records, primary first, and warns about the
    /// types and records that joined nothing, the kinds that disagree and
    /// the local types whose function joined no record.
    private mutating func warnAfterJoining(areas: [Int: Area], fallbacks: Set<Int>) {
        var joined: Set<Int> = []
        for index in entries.indices where entries[index].isGroup == false {
            entries[index].records.sort(by: placed.primaryPrecedes)
            joined.formUnion(entries[index].records)
            let entry = entries[index]
            let result = syntax.modules[entry.module].analysis.types[entry.result]
            let name = "\(names.target(of: result.key.module)).\(result.key.path.joined(separator: "."))"
            let primary = entry.records.first.map { placed.types[$0] }
            let file = primary?.file ?? result.key.file ?? areas[index]?.file
            if fallbacks.contains(index) {
                let message = "local type \(result.key.path.joined(separator: ".")) in \(file ?? Self.unknownFile): "
                    + "its enclosing function joins no record, so its identity uses SwiftCodeMetrics' key"
                problem(file: file, line: primary?.range.start.line, message: message)
            }
            guard let primary else {
                let local = result.key.localTo == nil ? "" : " local to \(entry.localTo)"
                let message = "SwiftCodeMetrics type \(name)\(local) in \(file ?? Self.unknownFile) "
                    + "joins no type record (inside a macro's arguments?)"
                problem(file: file, line: nil, message: message)
                continue
            }
            if result.kind.rawValue != primary.kind.rawValue {
                let message = "SwiftCodeMetrics reads \(name) as \(result.kind.rawValue) "
                    + "and SwiftStats as \(primary.kind.rawValue)"
                problem(file: primary.file, line: primary.range.start.line, message: message)
            }
        }
        for (index, record) in placed.types.enumerated()
        where record.kind != .extensionDeclaration && joined.contains(index) == false {
            let message = "type \(record.module).\(record.name) in \(record.file) has no SwiftCodeMetrics type"
            problem(file: record.file, line: record.range.start.line, message: message)
        }
    }
}
