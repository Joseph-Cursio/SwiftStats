//
//  CrossCheckEndpoint.swift
//  SwiftStatsCore
//
//  One end of a cross-check edge or referrer, or a cycle's member (M7b,
//  design §6.6): a type by M7's three-part key (target, type path, file
//  when file-scoped) and its kind class, nominal or extension group. Index
//  endpoints are always nominal. It names the local function the type is
//  in when exactly one syntax type holds the key and that one is local,
//  and how many hold the key when several syntax types or several USRs do
//  (the larger count): such a key is `identityShared`.
//

/// A type at one end of a cross-check item.
public struct CrossCheckEndpoint: Codable, Hashable, Sendable {
    /// Its target.
    public let module: String
    /// Its type path.
    public let typePath: String
    /// Its file when file-scoped; empty otherwise.
    public let typeFile: String
    /// Nominal type or extension group.
    public let kindClass: SyntaxTypeIdentity.KindClass
    /// The key of the SwiftStats record of its enclosing function, when
    /// exactly one syntax type holds the key and it is local; nil
    /// otherwise.
    public let localTo: String?
    /// How many syntax types or USRs hold the key, the larger count, when
    /// above 1; nil otherwise.
    public let sharedBy: Int?

    /// The texts it is ordered by: module, type path, file, kind class and
    /// local function (empty when nil).
    var parts: [String] {
        [module, typePath, typeFile, kindClass.rawValue, localTo ?? ""]
    }
}
