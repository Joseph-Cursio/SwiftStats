//
//  TypePathComponent.swift
//  coupling-probe
//
//  One step of a type declaration's lexical path.
//

/// An enclosing type or extension, or the type itself.
struct TypePathComponent: Encodable {
    /// `struct`, `class`, `enum`, `protocol`, `actor` or `extension`.
    let kind: String
    /// The type's name, or the extension's extended type as written (trimmed).
    let name: String
    /// The access modifier it writes, or nil.
    let access: String?
}
