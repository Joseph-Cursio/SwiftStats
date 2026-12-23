//
//  HistoryCollector+Scope.swift
//  SwiftStatsCore
//
//  Which files are the package's code and tests to the history (PRD §7.13).
//  The history is the commit's, but a file that uncommitted changes moved
//  or deleted is no longer among the ones the scan's targets compile, so it
//  is placed as a past one (issue 132).
//

extension HistoryCollector {
    /// How the warning starts when git can't list the files uncommitted
    /// changes removed.
    static let removedFilesUnknown = "git couldn't say which files uncommitted changes moved or deleted, "
        + "so the functions they held have no history: "

    /// Where the files of `input`'s package belong, now and in the past,
    /// for a commit holding `tree`. A file that uncommitted changes removed
    /// is a past one, as it is once they are committed; when git can't say
    /// which those are, none is, and there is a warning.
    static func moduleMap(of input: HistoryInput, tree: [String: String]) -> (map: ModuleMap, warnings: [String]) {
        var removed: Set<String> = []
        var warnings: [String] = []
        if let root = input.changedTree {
            do {
                removed = try GitHistoryWalk.removedFiles(from: root, since: input.commit)
            } catch {
                warnings.append(removedFilesUnknown + String(describing: error))
            }
        }
        let map = ModuleMap(
            targets: input.targets,
            anchorTree: Set(tree.keys).subtracting(removed),
            excluded: input.excluded
        )
        return (map, warnings)
    }

    /// Finds tests by name among the analysed commit's files, at `paths`,
    /// and the test files of the scan's `targets`.
    static func tests(
        among paths: some Sequence<String>,
        modules: ModuleMap,
        targets: [TargetSummary]
    ) -> TestNameMatcher {
        TestNameMatcher(
            committed: paths.filter { modules.place($0)?.isTest == true },
            scanned: targets.filter(\.isTest).flatMap(\.files)
        )
    }
}
