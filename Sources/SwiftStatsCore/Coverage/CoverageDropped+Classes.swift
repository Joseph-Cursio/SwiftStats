//
//  CoverageDropped+Classes.swift
//  SwiftStatsCore
//
//  Counts the export's files a coverage run drops, by class (M5, PRD §7.8).
//

extension CoverageDropped {
    /// How many of the files of `classes` were dropped, by why.
    init(classes: [PackageFileClass]) {
        self.init(
            build: classes.count { $0 == .build },
            outsideRoot: classes.count { $0 == .outsideRoot },
            testFiles: classes.count { $0 == .testFile },
            otherPackage: classes.count { $0 == .otherPackage },
            otherLanguage: classes.count { $0 == .otherLanguage }
        )
    }
}
