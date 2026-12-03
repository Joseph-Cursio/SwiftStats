//
//  KeyForm.swift
//  SwiftStatsCore
//
//  Forms of a function key for matching (PRD §6.6). A file-scoped
//  declaration's key, and every key nested under one, carries ` @ <file>`,
//  and a collision adds `:line` and `:column` (PRD §6.1): right after that
//  part when the colliding key is the file-scoped declaration's own, and at
//  the end of the colliding key when it is nested under one, since
//  `KeyCollisions` appends the location to a key that already names its
//  file. So in a key nested under a file part, a collision's location ends
//  a segment (the key's own, or a parent's before ` / `); the matching
//  forms drop it in both places, and stored keys keep it where it is (B11).
//  A file part names the whole file: ` @ <file>` counts only when the end
//  of the key, a `:` or ` / ` follows it, so `F` is no part of ` @ Fx12`
//  (decided 2026-12-01). Nested local functions of the same name are
//  numbered ` #2`, ` #3`, ….
//

/// Rewrites keys for matching.
enum KeyForm {
    /// The marker before a file-scoped key's file.
    private static let fileMarker = " @ "
    /// The marker before a sibling's number.
    private static let ordinalMarker = " #"
    /// The separator before a nested record's own segment of its key.
    private static let segmentSeparator = " / "
    /// How many `:number` groups a collision can add.
    private static let maximumLocationGroups = 2

    /// Whether `key` carries ` @ <file>`, naming the whole file.
    static func hasFileSegment(_ key: String, file: String) -> Bool {
        fileRange(of: fileMarker + file, in: Substring(key)) != nil
    }

    /// `key` with each ` @ <file>` and the location after it replaced by
    /// `replacement`, and, after the first such part, the location ending
    /// each segment dropped: the one a collision appends to a key nested
    /// under a file-scoped one (B11).
    static func replacingFileSegments(in key: String, file: String, with replacement: String) -> String {
        let marker = fileMarker + file
        var result = ""
        var rest = Substring(key)
        var isPastFile = false
        while true {
            let markerRange = fileRange(of: marker, in: rest)
            if isPastFile, let separator = rest.range(of: segmentSeparator),
               markerRange.map({ separator.lowerBound < $0.lowerBound }) ?? true {
                result += droppingEndLocation(rest[..<separator.lowerBound]) + segmentSeparator
                rest = rest[separator.upperBound...]
            } else if let markerRange {
                result += rest[..<markerRange.lowerBound] + replacement
                rest = droppingLocation(rest[markerRange.upperBound...])
                isPastFile = true
            } else {
                break
            }
        }
        return result + (isPastFile ? droppingEndLocation(rest) : rest)
    }

    /// `key` without its file-scoped parts and location suffixes; a part
    /// naming another file that starts with `file`'s name stays.
    static func withoutFile(_ key: String, file: String) -> String {
        replacingFileSegments(in: key, file: file, with: "")
    }

    /// `key` without sibling numbers (` #2`) at the end of any segment.
    static func withoutOrdinals(_ key: String) -> String {
        var result = ""
        var rest = Substring(key)
        while let range = rest.range(of: ordinalMarker) {
            let afterMarker = rest[range.upperBound...]
            let digits = afterMarker.prefix(while: \.isNumber)
            let after = afterMarker.dropFirst(digits.count)
            if digits.isEmpty == false, after.isEmpty || after.hasPrefix(" ") {
                result += rest[..<range.lowerBound]
                rest = after
            } else {
                result += rest[..<range.upperBound]
                rest = afterMarker
            }
        }
        return result + rest
    }

    /// The first `marker`, ` @ <file>`, in `text` that names the whole
    /// file: the end of `text`, a `:` (a location) or ` / ` (a nested
    /// segment) follows it (decided 2026-12-01).
    private static func fileRange(of marker: String, in text: Substring) -> Range<Substring.Index>? {
        var searched = text
        while let range = searched.range(of: marker) {
            let after = text[range.upperBound...]
            if after.isEmpty || after.hasPrefix(":") || after.hasPrefix(segmentSeparator) {
                return range
            }
            searched = text[text.index(after: range.lowerBound)...]
        }
        return nil
    }

    /// `text` without up to two `:number` groups at its end, each number
    /// ASCII digits, as `KeyCollisions` writes a location.
    private static func droppingEndLocation(_ text: Substring) -> Substring {
        var rest = text
        for _ in 0..<maximumLocationGroups {
            let digits = rest.unicodeScalars.reversed().prefix { ("0"..."9").contains($0) }
            let beforeDigits = rest.unicodeScalars.dropLast(digits.count)
            guard digits.isEmpty == false, beforeDigits.last == ":" else {
                break
            }
            rest = Substring(beforeDigits.dropLast())
        }
        return rest
    }

    /// `text` without up to two leading `:number` groups.
    private static func droppingLocation(_ text: Substring) -> Substring {
        var rest = text
        for _ in 0..<maximumLocationGroups {
            guard rest.first == ":" else {
                break
            }
            let digits = rest.dropFirst().prefix(while: \.isNumber)
            guard digits.isEmpty == false else {
                break
            }
            rest = rest.dropFirst(1 + digits.count)
        }
        return rest
    }
}
