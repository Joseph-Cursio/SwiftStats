//
//  RelativePath.swift
//  coupling-probe
//
//  A source's path relative to the package root, as describe gives it
//  (the target's `path` joined with the source), with `.` and `..`
//  segments resolved, and in NFC.
//

/// Joins and normalises describe's relative paths.
enum RelativePath {
    /// `source` inside `directory`, normalised.
    static func join(_ directory: String, _ source: String) -> String {
        var segments: [Substring] = []
        let whole = directory.isEmpty ? source : directory + "/" + source
        for segment in whole.split(separator: "/", omittingEmptySubsequences: true) {
            switch segment {
            case ".":
                continue

            case "..":
                if segments.isEmpty == false {
                    segments.removeLast()
                }

            default:
                segments.append(segment)
            }
        }
        return segments.joined(separator: "/")
    }
}
