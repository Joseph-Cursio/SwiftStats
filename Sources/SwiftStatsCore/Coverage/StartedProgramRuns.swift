//
//  StartedProgramRuns.swift
//  SwiftStatsCore
//
//  Which records a program the tests started, or a dynamic library they
//  loaded, ran (M5, issue 182). Its profiles are left out of every figure,
//  since they name neither the test nor the build they are from, but they
//  do name the functions it ran. A record is known by its export entries'
//  names, as the test targets that ran it are; one no test bundle has code
//  for, such as an executable's that no test links, has no entry, and is
//  known by its USRs in the coverage build's index, whose text after `s:`
//  is that of the symbol's name after `$s`. An executable's top-level code
//  has no USR: its entry is named for the module, or is a `main` or
//  `async_Main` told apart by its source path.
//

/// The functions the programs a run's tests started ran.
struct StartedProgramRuns {
    /// What a Swift symbol's USR starts with.
    private static let usrPrefix = "s:"
    /// What its name in a profile starts with.
    private static let symbolPrefix = "$s"
    /// The ends of the USRs of an initialiser and a deinitialiser, each
    /// with the end of the other symbol the compiler makes for it, which
    /// allocates or frees the instance.
    private static let twins = ["fc": "fC", "fd": "fD"]

    /// How often each function was entered, by the name `ProfileShow`
    /// gives it.
    private let counts: [String: Int64]
    /// The package's files whose top-level code ran.
    private let topLevelFiles: Set<String>

    /// The runs `profiles` holds, `classifier` telling the package's files.
    init(_ profiles: CoverageProfiles, classifier: CoverageFileClassifier) {
        counts = profiles.programCounts.filter { $0.value > 0 }
        var files: Set<String> = []
        for name in counts.keys {
            for entry in TopLevelEntry.shared {
                for separator in CoverageProfiles.pathSeparators where name.hasSuffix(separator + entry) {
                    let path = String(name.dropLast(separator.count + entry.count))
                    if case .kept(let file, _) = classifier.classify(path) {
                        files.insert(file)
                    }
                }
            }
        }
        topLevelFiles = files
    }

    /// The names in a profile of the function whose USR is `usr`; none for
    /// one that isn't a Swift symbol's.
    static func names(of usr: SpelledName) -> [String] {
        guard usr.text.hasPrefix(usrPrefix) else {
            return []
        }
        let name = symbolPrefix + usr.text.dropFirst(usrPrefix.count)
        return [name] + twins.compactMap { end, twin in
            name.hasSuffix(end) ? name.dropLast(end.count) + twin : nil
        }
    }

    /// That one of them ran `record`, whose export entries are
    /// `functions` and whose USRs are `symbols`; nil when none is known to
    /// have.
    func run(
        of record: FunctionRecord,
        functions: [CoverageExportFunction],
        symbols: [SpelledName]
    ) -> CoverageProgramRun? {
        guard counts.isEmpty == false else {
            return nil
        }
        if functions.contains(where: { CoverageProfiles.count(of: $0, in: counts) > 0 })
            || symbols.contains(where: { usr in Self.names(of: usr).contains { counts[$0] != nil } }) {
            return .ran
        }
        guard record.kind == .topLevelCode else {
            return nil
        }
        return counts[TopLevelEntry.own(of: record.module)] != nil || topLevelFiles.contains(record.file) ? .ran : nil
    }
}
