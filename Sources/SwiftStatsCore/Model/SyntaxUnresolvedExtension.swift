//
//  SyntaxUnresolvedExtension.swift
//  SwiftStatsCore
//
//  An extension SwiftCodeMetrics couldn't place (M7b, design §2.5; table
//  `syntaxUnresolvedExtension`): `extension A.B` where `A` is a type of
//  the module with no nested `B`, so it joins neither the module's type
//  nor an extension group.
//

/// One unresolved extension.
public struct SyntaxUnresolvedExtension: Codable, Hashable, Sendable {
    /// The extension's target.
    public let module: String
    /// The extended type, as written.
    public let extendedType: String
    /// The extension's file.
    public let file: String
    /// The line it starts on.
    public let line: Int
}
