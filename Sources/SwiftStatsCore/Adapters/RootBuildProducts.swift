//
//  RootBuildProducts.swift
//  SwiftStatsCore
//
//  What a T1 build must compile again, so that it prints the whole root
//  package's timings and warnings each time while dependencies stay built
//  (M7, design §1.3): a build prints none for code it doesn't compile. The
//  local packages in its folder (`NestedPackages`) are compiled again too,
//  since a warning in one is a finding. (A plugin has warnings but no
//  timings, since SwiftPM compiles it without the flags for them.)
//  `Package.swift` isn't here: an option of the build
//  has it compiled every time (`BuildSession.arguments`). Two places in the
//  build directory hold the root package's compiled code: Swift Build's
//  intermediates,
//  `out/Intermediates.noindex/<manifest name>.build`, and SwiftPM's own
//  cache of compiled plugins, `plugins/cache`, which holds dependencies'
//  plugins too. There a plugin target has an executable named by its C99
//  name (`my-gen` → `my_gen`), and beside it `<name>-state.json`, the
//  command that compiled it, `<name>.dia` and `<name>.dSYM`. SwiftPM
//  compiles the plugin again when the executable or the state is missing
//  (6.4.4, measured); all four go, so none outlives the others. When there
//  are local packages in the folder the whole cache goes, since a file's name
//  doesn't say which package its plugin is from: a dependency's plugin is
//  then compiled again too, which costs time but gives no finding.
//

import Foundation

/// The root package's compiled code in a T1 build directory.
struct RootBuildProducts {
    /// Where Swift Build keeps each package's intermediates, in the store's
    /// directory.
    private static let intermediatesDirectory = "Intermediates.noindex"
    /// The extension Swift Build gives a package's intermediates folder.
    private static let intermediatesExtension = "build"
    /// Where SwiftPM keeps every compiled plugin, in the build directory.
    private static let pluginCache = "plugins/cache"
    /// What follows a plugin's C99 name in the names of its cached files.
    private static let pluginSuffixes = ["-state.json", "", ".dia", ".dSYM"]

    /// The build directory.
    let build: URL
    /// The root package.
    let package: DescribedPackage
    /// The names of the local packages in its folder, as the last build
    /// had them.
    let nested: [String]
    /// The directories a failure's reason names by placeholder.
    let replacements: [(URL, String)]

    /// What to remove of the plugin cache, present or not: the root
    /// package's plugins' files, or all of it when there are local packages
    /// in the package's folder.
    private var pluginFiles: [URL] {
        let cache = build.appendingPathComponent(Self.pluginCache)
        guard nested.isEmpty else {
            return [cache]
        }
        return package.targets
            .filter { $0.type == WarningReader.pluginType }
            .flatMap { plugin in Self.pluginSuffixes.map { cache.appendingPathComponent(plugin.c99name + $0) } }
    }

    /// Removes the root package's intermediates and compiled plugins, and
    /// those of the local packages in its folder, and returns what the run
    /// notes: that the store's directory exists without root intermediates,
    /// since a later Swift Build layout would otherwise leave timings
    /// silently partial. A plugin with nothing
    /// cached isn't noted: it may be new, or never have been built.
    func remove() throws -> [String] {
        let out = build.appendingPathComponent(BuildSession.storeDirectory)
        let folder = intermediates(of: package.name)
        // Looked for first: a local package's folder is the same one when
        // the two names differ only in case.
        let isIncomplete = FileClone.exists(out) && FileClone.exists(folder) == false
        for file in pluginFiles {
            try remove(file, called: "the package's compiled plugins")
        }
        for name in nested {
            try remove(intermediates(of: name), called: "the intermediates of the local package \(name)")
        }
        try remove(folder, called: "the root package's intermediates")
        return isIncomplete
            ? ["\(BuildSession.incompleteLead): no root intermediates named \(folder.lastPathComponent) to remove"]
            : []
    }

    /// The folder of the intermediates of the package named `name`.
    private func intermediates(of name: String) -> URL {
        build.appendingPathComponent(BuildSession.storeDirectory)
            .appendingPathComponent(Self.intermediatesDirectory)
            .appendingPathComponent("\(name).\(Self.intermediatesExtension)")
    }

    /// Removes what is at `url`, if anything; a failure says that `name`
    /// couldn't be removed.
    private func remove(_ url: URL, called name: String) throws {
        do {
            try FileClone.remove(url)
        } catch {
            throw CoverageFailure(
                description: "could not remove \(name): "
                    + SwiftInferTargetRun.reason(for: error, replacing: replacements)
            )
        }
    }
}
