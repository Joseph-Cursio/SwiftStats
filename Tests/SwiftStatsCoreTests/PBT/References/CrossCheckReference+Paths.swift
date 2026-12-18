//
//  CrossCheckReference+Paths.swift
//  SwiftStatsCoreTests
//
//  A type path's components (M7b, design §3.2 and §6.3, erratum E12): the
//  dots between a pair of backticks belong to the name they escape, and
//  rules 12 and 25 compare names without the pair. Written from the
//  erratum's words by the pieces between the backticks, where the product
//  reads the path once, scalar by scalar. The pieces are cut by scalar too:
//  a combining mark after a backtick isn't part of it.
//

/// Type paths with escaped names.
extension CrossCheckReference {
    /// The backticks around an escaped name.
    private static let pair = 2

    /// `path`'s components as written. Of the pieces between backticks,
    /// every second one is inside a pair; with no backtick every dot splits.
    static func components(of path: String) -> [String] {
        guard path.unicodeScalars.contains("`") else {
            return path.unicodeScalars.split(separator: ".", omittingEmptySubsequences: false).map { String($0) }
        }
        var found = [""]
        for (place, piece) in pieces(of: path).enumerated() {
            guard place.isMultiple(of: pair) else {
                found[found.count - 1] += "`\(piece)`"
                continue
            }
            let scalars = piece.unicodeScalars
            let parts = scalars.split(separator: ".", omittingEmptySubsequences: false).map { String($0) }
            found[found.count - 1] += parts[0]
            found += parts.dropFirst()
        }
        return found
    }

    /// `path`'s names: its components, an escaped one without its pair of
    /// backticks.
    static func names(of path: String) -> [String] {
        components(of: path).map { component in
            let pieces = pieces(of: component)
            let isEscaped = pieces.count == pair + 1 && pieces[0].isEmpty && pieces[pair].isEmpty
            return isEscaped && pieces[1].isEmpty == false ? pieces[1] : component
        }
    }

    /// `text` cut at its backticks, empty pieces kept.
    private static func pieces(of text: String) -> [String] {
        text.unicodeScalars.split(separator: "`", omittingEmptySubsequences: false).map { String($0) }
    }
}
