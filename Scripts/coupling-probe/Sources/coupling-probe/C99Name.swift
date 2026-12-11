//
//  C99Name.swift
//  coupling-probe
//
//  A target's module name when describe gives none: every character that
//  can't appear in a C99 identifier becomes `_`, and a leading digit gets a
//  `_` before it. Describe gives `c99name` for every target SwiftPM 6.4
//  writes, so this is a fallback the checker reports when it is used.
//

/// The C99 module-name fallback.
enum C99Name {
    /// The C99 identifier for `name`.
    static func of(_ name: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in name.unicodeScalars {
            let allowed = scalar == "_" || (scalar.isASCII && scalar.properties.isAlphabetic)
                || (scalar.isASCII && scalar.properties.numericType != nil)
            scalars.append(allowed ? scalar : "_")
        }
        let identifier = String(scalars)
        if let first = identifier.unicodeScalars.first, first.isASCII, first.properties.numericType != nil {
            return "_" + identifier
        }
        return identifier
    }
}
