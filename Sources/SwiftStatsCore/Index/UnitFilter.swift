//
//  UnitFilter.swift
//  SwiftStatsCore
//
//  Which units of the T1 build's index store are the package's current
//  compiles (M7, design §2.3). The store is append-only: a rebuilt file's
//  unit is rewritten in place, but a deleted or renamed file's unit stays,
//  and so does a file's unit for a target it has left. Each unit gets the
//  first class that applies: `system` (an SDK interface), `otherPackage`
//  (no main file, or one outside the package root's real path that is no
//  source's real path, under the
//  scratch folder, `.swiftstats`, `.build` or a local path dependency's
//  folder: dependency checkouts, local packages nested in the root and
//  Swift Build's generated test entry points. The local path dependencies
//  are those the describe lists and, since it lists only the root's own,
//  the other packages the last build compiled (`NestedPackages.listed`),
//  which another package may be alone to depend on. A dependency's folder
//  claims no unit of a module of the package's own, since SwiftPM gives no
//  two targets of a build one name: its file is a source that is a link
//  into that folder, or was the target's before the folder became a
//  package. When the folder holds the root, as `.package(path: "..")`
//  gives, it claims none under the root), `otherModule` (its module
//  is no target's C99 name in the T1 describe), `stale` (its main file is
//  gone, or isn't a source of the target its module maps to), `duplicate`
//  (another unit of the same module, main file and triple is newer: the
//  later modification date, then the larger unit name in code point order,
//  `CodePointOrder`, since it decides which is kept), `variant` (kept
//  and read, but another kept unit has the same module and main file with
//  another triple: every unit of such a group is a variant), and `kept`.
//  Paths are compared as real paths in NFC, as the reader gives them: the
//  describe's target paths and sources are joined as `TargetResolver` joins
//  them, so a target at `.` matches, and each is resolved once
//  (`SourcePaths`), so a source reached through a symbolic link, or spelled
//  in another case than the disk on a case-insensitive volume, matches its
//  unit's main file; a source's main file and records then read as the
//  describe spells it, the scan's spelling too. The classed units are
//  listed by name in NFC by its bytes (decided 2026-12-08), the order the
//  scan lists in.
//
//  The quarantine then moves the `stale` and `otherModule` units under the
//  root out of `<scratch>/out/v5/units` into
//  `<scratch>/swiftstats-quarantined-units` (emptied first), since
//  outskirts reads the store itself and would keep a moved file's
//  old-module unit. The folder is SwiftStats' own and Swift Build never
//  reads unit files back; a later compile of the file writes a new unit.
//

import Foundation

/// Classes the units of the T1 build's index store.
struct UnitFilter: Sendable {
    /// A unit's class, the first that applies in the order of the cases'
    /// documentation in this file's header.
    typealias UnitClass = IndexUnitClass

    /// A unit and its class.
    struct ClassedUnit: Hashable, Sendable {
        /// The unit.
        let unit: IndexUnitFact
        /// Its class.
        let unitClass: UnitClass
    }

    /// Why moving units out of the store failed.
    struct QuarantineFailure: Error, CustomStringConvertible {
        /// The failure, for the `index` collector's reason.
        let description: String
    }

    /// The folder under the scratch folder that quarantined units are
    /// moved to.
    static let quarantineDirectory = "swiftstats-quarantined-units"
    /// The rule, as the `index` collector's `units:` option states it.
    static let rule = "kept: non-system units whose main file exists, isn't in the package's .swiftstats or .build "
        + "and is, as real paths, a source of the target whose C99 name is the unit's module (T1 describe); newest "
        + "per module, file and triple; other triples read as variants; stale and other-module units moved out "
        + "before outskirts runs, but for other-module ones in the folder of a local path dependency or of another "
        + "package the build compiled (one that holds the root doesn't count for files under the root)"
    /// The first path components under the root whose files are never the
    /// package's sources.
    private static let buildFolders: Set<String> = [".build", ".swiftstats"]

    /// The package root's real path, in NFC.
    let root: String
    /// The scratch folder's real path, in NFC.
    let scratch: String
    /// Each target's C99 module name, to its target name.
    let modules: [String: String]
    /// The targets' sources, by real path.
    private let sources: SourcePaths
    /// The real paths, in NFC, of the describe's local path dependencies
    /// and of the other packages the last build compiled from outside the
    /// scratch folder, when its list can be read. Their files are another
    /// package's even when under the root, but when one holds the root,
    /// those under the root are the package's. Not private, for tests: they
    /// are only compared as `String`s, which read any spelling alike, so no
    /// class shows their bytes.
    let dependencyRoots: [String]

    /// A filter for the package at `root` (its real path), built into
    /// `scratch` (the scratch folder's real path), as the T1 describe
    /// `package` describes it; fails when two targets share a C99 name.
    init(root: String, scratch: String, package: DescribedPackage) throws {
        self.root = NFC.normalized(root)
        self.scratch = NFC.normalized(scratch)
        modules = try BuildSession.moduleMap(of: package)
        sources = SourcePaths(root: self.root, package: package)
        let base = self.root
        let build = self.scratch
        let described = package.dependencies.filter { $0.type == DescribedDependency.localType }.map(\.location)
        let compiled = (try? NestedPackages.listed(in: URL(fileURLWithPath: scratch)).map(\.path)) ?? []
        let folders = (described + compiled).map { NFC.normalized(Self.realPath(of: $0, from: base)) }
        dependencyRoots = Set(folders).filter { $0 != base && Self.isUnder($0, build) == false }.sorted()
    }

    /// `location` (absolute, or relative to `root`) as a real path
    /// (realpath(3)); its joined path when it can't be resolved.
    private static func realPath(of location: String, from root: String) -> String {
        let path = location.hasPrefix("/") ? location : root + "/" + location
        guard let resolved = realpath(path, nil) else {
            return path
        }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    /// Whether `lhs` is newer than `rhs`: modified later, then, on a tie,
    /// the larger unit name in code point order.
    private static func newer(_ lhs: IndexUnitFact, _ rhs: IndexUnitFact) -> Bool {
        if lhs.modified != rhs.modified {
            return lhs.modified > rhs.modified
        }
        return CodePointOrder.precedes(rhs.name, lhs.name)
    }

    /// Whether `path` is `folder` or under it (both absolute, in NFC).
    private static func isUnder(_ path: String, _ folder: String) -> Bool {
        path == folder || path.hasPrefix(folder.hasSuffix("/") ? folder : folder + "/")
    }

    /// Whether `path` (absolute, in NFC) lies in a local path dependency's
    /// part of the disk: it is in the folder of one, and not under the root when
    /// that folder holds the root too, as `.package(path: "..")` gives.
    private func isInDependency(_ path: String) -> Bool {
        dependencyRoots.contains { folder in
            Self.isUnder(path, folder) && (Self.isUnder(root, folder) && Self.isUnder(path, root)) == false
        }
    }

    /// The target name of module `module` (a C99 name), or nil when it is
    /// no target's.
    func target(of module: String) -> String? {
        modules[module]
    }

    /// `path` (absolute) as a path in the package: the describe's spelling
    /// of the source whose real path it is (in the target whose C99 name
    /// is `module` when that target has one), else relative to the root;
    /// nil when it is neither.
    func packagePath(of path: String, module: String?) -> String? {
        sources.packagePath(of: path, in: module.flatMap(target(of:)))
    }

    /// Every unit of `units` with its class, sorted by unit name in NFC by
    /// its bytes.
    func classify(_ units: [IndexUnitFact]) -> [ClassedUnit] {
        var classes: [String: UnitClass] = [:]
        var candidates: [IndexUnitFact] = []
        for unit in units {
            if let unitClass = headerClass(of: unit) {
                classes[unit.name] = unitClass
            } else {
                candidates.append(unit)
            }
        }
        let byTriple = Dictionary(grouping: candidates) { [$0.module, $0.mainFile, $0.target] }
        var newest: [IndexUnitFact] = []
        for group in byTriple.values {
            let sorted = group.sorted(by: Self.newer)
            newest.append(sorted[0])
            for older in sorted.dropFirst() {
                classes[older.name] = .duplicate
            }
        }
        for group in Dictionary(grouping: newest, by: { [$0.module, $0.mainFile] }).values {
            let triples = Set(group.map(\.target))
            for unit in group {
                classes[unit.name] = triples.count > 1 ? .variant : .kept
            }
        }
        return units
            .sorted { NFC.precedes($0.name, $1.name) }
            .compactMap { unit in classes[unit.name].map { ClassedUnit(unit: unit, unitClass: $0) } }
    }

    /// The modules of the other packages outskirts scans with this one, by
    /// C99 name, in code point order: those of `snapshot`'s units, as
    /// `dependencyModules(_:)` tells them. A unit there names a module of
    /// the package by its target, which needn't be its C99 name.
    func dependencyModules(_ snapshot: IndexSnapshot) -> [String] {
        let units = snapshot.units.filter { $0.unitClass == .otherPackage && $0.isPackageModule == false }
        return dependencyModules(units.map { unit in
            let isWhole = unit.path.isEmpty || unit.path.hasPrefix("/")
            return (module: unit.module, file: isWhole ? unit.path : root + "/" + unit.path)
        })
    }

    /// The same of classed units, for a run without the `index` collector.
    func dependencyModules(_ classed: [ClassedUnit]) -> [String] {
        dependencyModules(classed.filter { $0.unitClass == .otherPackage }.map { entry in
            (module: entry.unit.module, file: NFC.normalized(entry.unit.mainFile))
        })
    }

    /// The modules of `units`, other packages' units with their main files
    /// (absolute, "" for none), that outskirts scans: it reads every unit
    /// whose main file exists outside the build directory, so those of the
    /// packages reached by a path, and never a checkout's. A target's own
    /// module is none of them.
    private func dependencyModules(_ units: [(module: String, file: String)]) -> [String] {
        let scanned = units.filter { unit in
            unit.module.isEmpty == false && modules[unit.module] == nil && unit.file.isEmpty == false
                && unit.file.hasPrefix(scratch + "/") == false
                && FileManager.default.fileExists(atPath: unit.file)
        }
        return Set(scanned.map(\.module)).sorted(by: CodePointOrder.precedes)
    }

    /// Moves the units of `classed` that the quarantine takes (`stale` and
    /// `otherModule` units whose main file is under the root) from the
    /// store's `v5/units` into the quarantine folder, emptied first, and
    /// returns their names, sorted.
    func quarantine(_ classed: [ClassedUnit]) throws -> [String] {
        try move(
            classed
                .filter { entry in
                    entry.unitClass.isQuarantined
                        && packagePath(of: entry.unit.mainFile, module: entry.unit.module) != nil
                }
                .map(\.unit.name)
        )
    }

    /// Moves the units of `snapshot` that the quarantine takes, as
    /// `quarantine(_:)` does for classed units: a snapshot unit's main file
    /// is under the root when its path is a path in the package.
    func quarantine(_ snapshot: IndexSnapshot) throws -> [String] {
        try move(
            snapshot.units
                .filter { $0.unitClass.isQuarantined && $0.path.isEmpty == false && $0.path.hasPrefix("/") == false }
                .map(\.name)
        )
    }

    /// Moves the units named `names` from the store's `v5/units` into the
    /// quarantine folder, emptied first, and returns the names, sorted.
    private func move(_ names: [String]) throws -> [String] {
        let manager = FileManager.default
        let scratchURL = URL(fileURLWithPath: scratch)
        let units = scratchURL
            .appendingPathComponent(BuildSession.storeDirectory)
            .appendingPathComponent(BuildSession.unitsPath)
        let destination = scratchURL.appendingPathComponent(Self.quarantineDirectory)
        let moved = names.sorted()
        do {
            if manager.fileExists(atPath: destination.path) {
                try manager.removeItem(at: destination)
            }
            try manager.createDirectory(at: destination, withIntermediateDirectories: true)
            for name in moved {
                try manager.moveItem(
                    at: units.appendingPathComponent(name),
                    to: destination.appendingPathComponent(name)
                )
            }
        } catch {
            throw QuarantineFailure(
                description: "units couldn't be moved out of the store: \(error.localizedDescription)"
            )
        }
        return moved
    }

    /// The class `unit` gets from its own header (`system`, `otherPackage`,
    /// `otherModule` or `stale`), or nil when it is a candidate for
    /// `duplicate`, `variant` or `kept`.
    private func headerClass(of unit: IndexUnitFact) -> UnitClass? {
        if unit.isSystem {
            return .system
        }
        let mainFile = NFC.normalized(unit.mainFile)
        guard
            mainFile.isEmpty == false,
            let path = packagePath(of: mainFile, module: unit.module),
            mainFile != scratch,
            mainFile.hasPrefix(scratch + "/") == false,
            let first = path.split(separator: "/").first,
            Self.buildFolders.contains(String(first)) == false
        else {
            return .otherPackage
        }
        let target = target(of: unit.module)
        guard let target else {
            return isInDependency(mainFile) ? .otherPackage : .otherModule
        }
        guard FileManager.default.fileExists(atPath: mainFile), sources.isSource(mainFile, of: target) else {
            return .stale
        }
        return nil
    }
}
