//
//  ScanReport+Attach.swift
//  SwiftStatsCore
//
//  How a scan attaches what comes after its own measurements, or what it
//  carries from an earlier scan of the same tree (M3, M5–M7): history,
//  the T1 build, index and dead-code results, coverage, the SwiftMutator
//  results, findings and warnings, each with its collector's status
//  replaced and its roll-up figures rebuilt, so a fresh scan and a carried
//  one roll them up alike.
//

extension ScanReport {
    /// The report with `history` attached and the history collector's
    /// status replaced by `status`.
    func with(history: HistoryReport?, status: CollectorStatus) -> Self {
        var report = replacing(status, rollups: rollups, coverage: coverage, mutation: mutation, warnings: warnings)
        report.history = history
        return report
    }

    /// The report with `build` attached, the `build` collector's status
    /// replaced by `status` and the roll-ups' type-check figures rebuilt
    /// from it with `totals` as each scope's total (M7, design §6.4): how
    /// the scan attaches its T1 build's mapped timings, whose warnings are
    /// already among the findings and counted in the roll-ups, so a fresh
    /// scan and a carried one roll them up alike. A nil `build` leaves
    /// every roll-up without type-check figures.
    func with(build: BuildReport?, totals: TypeCheckTotals, status: CollectorStatus) -> Self {
        let plain = rollups.map { $0.with(typecheck: nil) }
        let built = build.map { held in
            TypeCheckRollupBuilder(targets: targets, records: records, report: held, totals: totals).rollups(plain)
        }
        var report = replacing(
            status,
            rollups: built ?? plain,
            coverage: coverage,
            mutation: mutation,
            warnings: warnings
        )
        report.build = build
        report.history = history
        return report
    }

    /// The report with the T1 `group`'s build, index and dead-code results
    /// attached and their collectors' statuses replaced.
    func with(_ group: PackageScanner.IndexGroup) -> Self {
        with(build: group.report, totals: group.typeCheckTotals, status: group.build.result.status)
            .with(index: group.indexReport, status: group.indexStatus)
            .with(deadCode: group.deadCodeReport, status: group.peripheryStatus)
    }

    /// The report with `deadCode` attached, the `periphery` collector's
    /// status replaced by `status`, and the roll-ups' dead-code counts and
    /// line ratios' dead lines rebuilt from it (M7, design §7): how a scan
    /// attaches its dead-code results, so a fresh scan and a carried one
    /// roll them up alike. A nil `deadCode` leaves every roll-up without
    /// dead-code counts and every line ratio without dead lines, dead code
    /// not excluded.
    func with(deadCode: DeadCodeReport?, status: CollectorStatus) -> Self {
        let plain = rollups.map { $0.with(deadCode: nil).with(deadLines: nil) }
        let built = deadCode.map { report in
            DeadCodeRollupBuilder(targets: targets, records: records, report: report).rollups(plain)
        }
        var report = replacing(
            status,
            rollups: built ?? plain,
            coverage: coverage,
            mutation: mutation,
            warnings: warnings
        )
        report.deadCode = deadCode
        report.history = history
        return report
    }

    /// The report with `index` attached, the `index` collector's status
    /// replaced by `status`, the roll-ups' USR counts rebuilt from it (M7)
    /// and the syntax coupling's cross-check recomputed from the report's
    /// facts (M7b, design §6.1): how a scan attaches its index results, so
    /// a fresh scan and a carried one roll them up and compare them alike.
    /// A nil `index` leaves every roll-up without USR counts.
    func with(index: IndexReport?, status: CollectorStatus) -> Self {
        let plain = rollups.map { $0.with(index: nil) }
        let built = index.map { IndexRollupBuilder(targets: targets, records: records, report: $0).rollups(plain) }
        var report = replacing(
            status,
            rollups: built ?? plain,
            coverage: coverage,
            mutation: mutation,
            warnings: warnings
        )
        report.index = index
        report.history = history
        report.syntaxCoupling = syntaxCoupling?.with(crossCheck: CrossCheck.make(CrossCheckFacts(report: report)))
        return report
    }

    /// The report with `added` as tool `tool`'s findings, replacing any it
    /// held, and every roll-up's counts of them rebuilt as a scan counts
    /// the findings of a tool that ran (M7, design §9.4): how a scan
    /// carrying T1 results keeps the build's warnings, `swiftc` findings
    /// already attached to the same records and places.
    func with(findings added: [Finding], of tool: String) -> Self {
        var report = self
        report.findings = (findings.filter { $0.tool != tool } + added).sorted(by: PackageScanner.findingOrder)
        let tally = FindingTally(findings: added, tools: [tool])
        report.rollups = rollups.map { rollup in
            let modules = RollupBuilder.modules(of: rollup, targets: targets)
            let paths = Set(files.filter { modules.contains($0.module) }.map(\.path))
            return rollup.with(
                findings: tally.byRule(in: paths)[tool] ?? [:],
                kinds: tally.byKind(in: paths)[tool] ?? [:],
                of: tool
            )
        }
        return report
    }

    /// The report with `added` among its warnings, once each, sorted as a
    /// scan sorts them.
    func with(warnings added: [ScanWarning]) -> Self {
        var report = self
        report.warnings = (warnings + added.filter { warnings.contains($0) == false })
            .sorted(by: PackageScanner.warningOrder)
        return report
    }

    /// The report with `coverage` attached, the coverage collector's status
    /// replaced by `status`, the roll-ups' coverage rebuilt from it and
    /// `added` among its warnings, once each (M5): how a scan that didn't
    /// run the coverage collector carries coverage an earlier scan of the
    /// same tree collected, with the warnings mapping it gave.
    func with(coverage: CoverageReport, status: CollectorStatus, warnings added: [ScanWarning]) -> Self {
        let plain = rollups.map { $0.with(coverage: nil) }
        let built = CoverageRollupBuilder(targets: targets, records: records, coverage: coverage).rollups(plain)
        let merged = (warnings + added.filter { warnings.contains($0) == false })
            .sorted(by: PackageScanner.warningOrder)
        var report = replacing(status, rollups: built, coverage: coverage, mutation: mutation, warnings: merged)
        report.history = history
        return report
    }

    /// The report with `mutation` attached, the SwiftMutator collector's
    /// status replaced by `status`, the roll-ups' mutation results rebuilt
    /// from it and `added` among its warnings, once each (M6, design §6.4):
    /// how a scan that didn't run the SwiftMutator collector carries the
    /// results an earlier scan of the same tree collected, with the
    /// warnings mapping them gave.
    func with(mutation: MutationReport, status: CollectorStatus, warnings added: [ScanWarning]) -> Self {
        let plain = rollups.map { $0.with(mutation: nil) }
        let built = MutationRollupBuilder(targets: targets, records: records, files: files, report: mutation)
            .rollups(plain)
        let merged = (warnings + added.filter { warnings.contains($0) == false })
            .sorted(by: PackageScanner.warningOrder)
        var report = replacing(status, rollups: built, coverage: coverage, mutation: mutation, warnings: merged)
        report.history = history
        return report
    }

    /// The report with `status` replacing its collector's status, and
    /// `rollups`, `coverage`, `mutation` and `warnings` replacing its own,
    /// its build, index and dead-code results, its syntax coupling and the
    /// packages it left out kept, and no history.
    private func replacing(
        _ status: CollectorStatus,
        rollups: [Rollup],
        coverage: CoverageReport?,
        mutation: MutationReport?,
        warnings: [ScanWarning]
    ) -> Self {
        var report = Self(
            schemaVersion: schemaVersion,
            tool: tool,
            metrics: metrics,
            package: package,
            configuration: configuration,
            targets: targets,
            records: records,
            types: types,
            files: files,
            rollups: rollups,
            sitrep: sitrep,
            collectors: (collectors.filter { $0.name != status.name } + [status]).sorted { $0.name < $1.name },
            findings: findings,
            tests: tests,
            dependencies: dependencies,
            warnings: warnings,
            effects: effects,
            properties: properties,
            clones: clones,
            laws: laws,
            coverage: coverage,
            mutation: mutation
        )
        report.build = build
        report.index = index
        report.deadCode = deadCode
        report.syntaxCoupling = syntaxCoupling
        report.leftOutPackages = leftOutPackages
        return report
    }

    /// The report with `packages` as the local packages it left out.
    func leavingOut(_ packages: [LeftOutPackage]) -> Self {
        var report = self
        report.leftOutPackages = packages
        return report
    }
}
