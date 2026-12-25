//
//  TokenSyntax+PlainName.swift
//  coupling-probe
//
//  A name as the checker compares it.
//

import SwiftSyntax

extension TokenSyntax {
    /// The name without its backticks.
    var plainName: String {
        identifier?.name ?? text
    }
}
