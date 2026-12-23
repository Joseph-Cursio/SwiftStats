//
//  CoverageIndex.swift
//  SwiftStatsCore
//
//  The index the coverage build wrote as it compiled the tests: Swift
//  Build's `<build>/out`, written by every debug build, so the run asks for
//  nothing more. It tells which function each test calls
//  (`CoverageIndexLinks`), which names can't: overloads with the same
//  labels are different symbols. It is read as the T1 build's is
//  (`IndexWalk`, units classed by `UnitFilter` with the toolchain's own
//  description of the package), within the run, before another scan can
//  build there again; nothing is moved out of the store, since only
//  SwiftStats reads it. One that doesn't read doesn't fail the run, whose
//  coverage is good without it: the reason is kept, and tests are then
//  linked by names (`CoverageTestLinks`).
//

import Foundation

/// The coverage build's index, or why it wasn't read.
enum CoverageIndex: Sendable {
    /// What the store holds.
    case read(IndexSnapshot)
    /// Why it wasn't read, free of absolute paths.
    case unread(String)

    /// What opens a store (`PackageScanner.indexSource`).
    typealias Opening = @Sendable (_ store: URL, _ library: URL) throws -> any IndexStoreSource

    /// How the option saying why it wasn't read starts.
    static let unreadLead = "index: "

    /// What the store holds; nil when it wasn't read.
    var snapshot: IndexSnapshot? {
        if case .read(let snapshot) = self {
            return snapshot
        }
        return nil
    }

    /// The options that record how the tests are linked: the rule, after
    /// why the index wasn't read when it wasn't.
    var options: [String] {
        switch self {
        case .read:
            [CoverageTestLinks.optionLead + CoverageIndexLinks.rule]

        case .unread(let reason):
            [Self.unreadLead + reason, CoverageTestLinks.optionLead + CoverageTestLinks.rule]
        }
    }

    /// The index of the build `command` ran for `package`, as its toolchain
    /// describes it, the store opened by `opening` with `library`, the
    /// toolchain's `libIndexStore.dylib`.
    static func read(
        command: CoverageCommand,
        library: URL,
        package: DescribedPackage,
        opening: Opening
    ) -> Self {
        do {
            let location = try IndexStoreLocator.locate(
                store: command.build.appendingPathComponent(BuildSession.storeDirectory),
                library: library,
                redacting: command.replacements
            )
            let filter = try UnitFilter(
                root: IndexStoreReader.realPath(command.root.path),
                scratch: IndexStoreReader.realPath(command.build.path),
                package: package
            )
            let walked = try IndexWalk.walk(try opening(location.store, location.library), filter: filter)
            return walked.readUnits.isEmpty ? .unread(IndexAdapter.noUnitsReason) : .read(walked)
        } catch {
            return .unread(SwiftInferTargetRun.reason(for: error, replacing: command.replacements))
        }
    }
}
