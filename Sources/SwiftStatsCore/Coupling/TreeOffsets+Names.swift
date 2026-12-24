//
//  TreeOffsets+Names.swift
//  SwiftStatsCore
//
//  The last name of a dotted type name, read where it is written (issue
//  70). SwiftCodeMetrics spells a type reference without its backticks, so
//  the text `t.Foo` is a type `Foo` in `t` and a raw identifier `` `t.Foo` ``
//  alike; the tokens at the reference's offset tell them apart. They also
//  tell which of several files a reference may be in is the one that spells
//  it (issue 147).
//

import SwiftSyntax

extension TreeOffsets {
    /// The last name of the type name `spelling`, written at tree offset
    /// `offset` in `file`, without its backticks; nil when the file's
    /// tokens there don't spell the name.
    func lastName(of spelling: String, at offset: Int, in file: String) -> String? {
        var rest = Array(spelling.utf8)[...]
        var depth = 0
        var next = trees[file]?.token(at: AbsolutePosition(utf8Offset: offset))
        while let token = next {
            next = token.nextToken(viewMode: .sourceAccurate)
            switch token.tokenKind {
            case .leftAngle:
                depth += 1

            case .rightAngle:
                depth -= 1

            case .period, .colonColon:
                continue

            default:
                // Generic arguments and a module selector aren't spelled.
                guard depth == 0, next?.tokenKind != .colonColon else {
                    continue
                }
                let name = EscapedPath.bare(token.text)
                guard rest.starts(with: name.utf8) else {
                    return nil
                }
                rest = rest.dropFirst(name.utf8.count)
                guard let separator = rest.popFirst() else {
                    return name
                }
                guard separator == UInt8(ascii: ".") else {
                    return nil
                }
            }
        }
        return nil
    }
}
