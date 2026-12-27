//
//  CrossCheckKey.swift
//  SwiftStatsCore
//
//  The key the cross-check compares a type by (M7b, design §6.2): M7's
//  three-part identity (target, type path, file when file-scoped) and the
//  kind class. A nominal syntax type maps to the index through it; an
//  extension group's key is its own, which no index key equals; an index
//  type's is always nominal. Several syntax types, or several USRs, may
//  share one key (design §3.5): their facts merge under it, unless both
//  sides name the function each is local to (`CrossCheckFacts+LocalTypes`).
//  Two keys whose texts are canonically equal are equal, as `String`s are,
//  and the block writes them in one spelling (erratum E14,
//  `CrossCheck+Spelling`).
//

/// A type's key in the cross-check.
struct CrossCheckKey: Hashable, Sendable {
    /// Its target.
    let module: String
    /// Its type path.
    let typePath: String
    /// Its file when file-scoped; empty otherwise.
    let typeFile: String
    /// Nominal type or extension group.
    let kindClass: SyntaxTypeIdentity.KindClass
    /// The key of the function it is local to, when both sides name it;
    /// empty otherwise.
    var localTo = ""

    /// Whether it is an extension group's.
    var isGroup: Bool {
        kindClass == .group
    }

    /// Its type path's first component, without backticks.
    var outermost: String {
        Self.outermost(of: typePath)
    }

    /// Its type path's last component, as written.
    var innermost: String {
        Self.innermost(of: typePath)
    }

    /// The first component of the type path `path`, without backticks
    /// (erratum E12).
    static func outermost(of path: String) -> String {
        EscapedPath.bareComponents(of: path).first ?? path
    }

    /// The last component of the type path `path`, as written.
    static func innermost(of path: String) -> String {
        EscapedPath.components(of: path).last ?? path
    }

    /// Whether `self`, spelled otherwise than its equal `other`, comes
    /// first: target, type path and file in turn, in code point order.
    func isSpelled(before other: Self) -> Bool {
        CodePointOrder.precedes([module, typePath, typeFile], [other.module, other.typePath, other.typeFile])
    }
}
