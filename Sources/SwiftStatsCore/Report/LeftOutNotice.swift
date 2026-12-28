//
//  LeftOutNotice.swift
//  SwiftStatsCore
//
//  What `scan` prints, and what a Markdown report says at its top, about
//  the local packages in the package's folder that the scan left out (PRD
//  §7.14, issue 178): without it, the numbers of a package that keeps most
//  of its code in them look like the whole project's.
//

/// Says which local packages a scan left out.
public enum LeftOutNotice {
    /// How many packages the report's table names.
    static let limit = 10

    /// The line `scan` prints about `report`, which it stored for `report`
    /// to print unless `isStored` is false; none when it left none out.
    public static func lines(for report: ScanReport, isStored: Bool) -> [String] {
        guard report.leftOutPackages.isEmpty == false else {
            return []
        }
        let list = isStored ? "The report lists what it leaves out." : "The JSON lists them in leftOutPackages."
        return ["Not scanned: \(packages(of: report)). This scan covers \(covered(by: report)). \(list)"]
    }

    /// The report's paragraph and table about `report`, after an empty
    /// line; none when it left no package out.
    static func markdown(for report: ScanReport) -> [String] {
        guard report.leftOutPackages.isEmpty == false else {
            return []
        }
        let largestFirst = report.leftOutPackages.sorted { left, right in
            let (leftLines, rightLines) = (left.lines ?? -1, right.lines ?? -1)
            return leftLines == rightLines ? NFC.precedes(left.path, right.path) : leftLines > rightLines
        }
        let table = MarkdownList.lines(
            largestFirst,
            limit: limit,
            header: ["Package", "Folder", "Source files", "Lines", "Test files"],
            empty: ""
        ) { package in
            [
                package.name, package.path, MarkdownNumber.optional(package.files),
                MarkdownNumber.optional(package.lines), MarkdownNumber.optional(package.testFiles)
            ]
        }
        return [
            "",
            "**Not in this report:** \(packages(of: report)). The report covers \(covered(by: report)). Lines include "
                + "blank lines and comments. \(advice(on: report.leftOutPackages))",
            ""
        ] + table
    }

    /// How `packages` can be scanned, and why one of unknown size can't.
    private static func advice(on packages: [LeftOutPackage]) -> String {
        let known = packages.filter { $0.files != nil }
        let unread = "SwiftPM couldn't read a package of unknown size: its folder may be missing or empty, as when a "
            + "submodule isn't checked out."
        guard known.isEmpty == false else {
            return unread
        }
        let which = known.count == packages.count ? "Each package" : "Each package of known size"
        let scan = "\(which) can be scanned by itself, but then without coverage from this package's tests."
        return known.count == packages.count ? scan : scan + " " + unread
    }

    /// The packages `report` left out, in words, with their size.
    private static func packages(of report: ScanReport) -> String {
        let all = report.leftOutPackages
        let known = all.filter { $0.files != nil }
        let unknown = all.count - known.count
        var sizes: [String] = []
        if known.isEmpty == false {
            sizes.append(size(
                files: known.compactMap(\.files).reduce(0, +),
                lines: known.compactMap(\.lines).reduce(0, +)
            ))
        }
        if unknown > 0 {
            sizes.append(known.isEmpty ? "size unknown" : "and \(unknown) of unknown size")
        }
        return "\(counted(all.count, "local package")) in this folder that \(report.package) depends on "
            + "(\(sizes.joined(separator: ", ")))"
    }

    /// What `report` covers, in words: the files outside test targets.
    private static func covered(by report: ScanReport) -> String {
        let tests = Set(report.targets.filter(\.isTest).map(\.name))
        let sources = report.files.filter { tests.contains($0.module) == false }
        return size(files: sources.count, lines: sources.map(\.lines).reduce(0, +))
    }

    /// A number of source files with their lines, in words.
    private static func size(files: Int, lines: Int) -> String {
        "\(counted(files, "source file")), \(counted(lines, "line"))"
    }

    /// `count` of `noun`, in the plural unless it is one.
    private static func counted(_ count: Int, _ noun: String) -> String {
        "\(count) \(noun)\(count == 1 ? "" : "s")"
    }
}
