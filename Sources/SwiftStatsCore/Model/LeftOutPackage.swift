//
//  LeftOutPackage.swift
//  SwiftStatsCore
//
//  A local package in the scanned package's folder whose code the scan
//  doesn't cover (PRD §7.14, issue 178).
//

/// A package in the scanned package's folder that it depends on by a path,
/// directly or through another package, and that the scan left out.
public struct LeftOutPackage: Codable, Hashable, Sendable {
    /// Its name, or its folder's when it couldn't be described.
    public let name: String
    /// Its folder, relative to the scanned package's.
    public let path: String
    /// The Swift files of its targets, test targets aside, without those
    /// `excluded:` names; nil when it couldn't be described.
    public let files: Int?
    /// The physical lines of `files`; nil when they are.
    public let lines: Int?
    /// The Swift files of its test targets; nil when `files` is.
    public let testFiles: Int?

    /// Creates a record. Fields are documented on their properties.
    public init(name: String, path: String, files: Int?, lines: Int?, testFiles: Int?) {
        self.name = name
        self.path = path
        self.files = files
        self.lines = lines
        self.testFiles = testFiles
    }
}
