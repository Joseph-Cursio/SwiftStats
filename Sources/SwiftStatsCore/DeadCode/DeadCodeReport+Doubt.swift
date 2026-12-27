//
//  DeadCodeReport+Doubt.swift
//  SwiftStatsCore
//
//  When dead-code results are probably wrong as a whole: the `roots` run
//  calls more than half of the package's production functions unused, in a
//  package of twenty or more, generated files left out, since a generator
//  writes more than a package uses. A share that high says that outskirts
//  didn't see what calls the code, not that nothing does. The results are
//  kept and shown. It is read from the stored facts, so a report on a
//  snapshot from before the collector warned of it says it too.
//

extension DeadCodeReport {
    /// How few production functions a package may have without the doubt:
    /// in a smaller one, a few unused functions are already most of it.
    static let fewestFunctions = 20
    /// What every doubt says, whatever it counted: the first
    /// wording counted generated files too, and a status stored with it
    /// already says so.
    static let doubtClaim = "the dead-code results are probably wrong"

    /// Why the results are probably wrong, judged among the scan's
    /// `records` in those of its `files` that aren't generated: how many
    /// production functions the `roots` run calls unused, when that is more
    /// than half of them; nil when it is fewer, or there are fewer than
    /// `fewestFunctions`.
    func doubt(records: [FunctionRecord], files: [FileRecord]) -> String? {
        let generated = Set(files.filter(\.generated).map(\.path))
        let production = records.filter { $0.role == .production }
        let written = Set(production.filter { generated.contains($0.file) == false }.map(\.key))
        let unused = Set(self.records.filter { $0.run == .roots }.map(\.key)).intersection(written)
        guard written.count >= Self.fewestFunctions, unused.count > written.count - unused.count else {
            return nil
        }
        let place = written.count < Set(production.map(\.key)).count ? " outside generated files" : ""
        return "\(unused.count) of \(written.count) production functions\(place) read as unused, so "
            + "\(Self.doubtClaim): something that isn't scanned may use them"
    }
}
