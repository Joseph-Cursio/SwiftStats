//
//  PropertyTestPiece.swift
//  SwiftStatsCore
//
//  One piece of what a property test runs (PRD §7.11): the test itself, a
//  test helper it calls, or a property it reads. Each keeps its own file
//  and types, since `self`, a bare name or a `private` typealias means
//  something else in another (`PropertyTestPieces` gathers them).
//

/// A piece of a property test, as the link rule reads it.
struct PropertyTestPiece {
    /// Where it is written, and the types it can write `self` for.
    let caller: HelperCaller
    /// What it writes.
    let references: TestReferences
    /// The calls of each name.
    private let callsByName: [String: [CallReference]]
    /// The qualifiers each simple name is written with
    /// (`TestReferences.paths`).
    private let qualifiersByName: [String: [[String]]]
    /// Those of them that are neither nothing nor `Self`.
    private let outsideByName: [String: [[String]]]
    /// The qualifiers each simple name is written with where it isn't
    /// called (`TestReferences.values`); `.name`'s aren't here.
    private let valuesByName: [String: [[String]]]
    /// The names alone that are its test target's properties.
    private var owned: Set<String> = []

    /// The piece writing `references` where `caller` says.
    init(caller: HelperCaller, references: TestReferences) {
        self.caller = caller
        self.references = references
        callsByName = Dictionary(grouping: references.calls, by: \.name)
        qualifiersByName = Self.qualifiers(in: references.paths)
        outsideByName = qualifiersByName.compactMapValues { written in
            let outside = written.filter { $0.isEmpty == false && $0 != [CallReference.enclosingType] }
            return outside.isEmpty ? nil : outside
        }
        valuesByName = Self.qualifiers(in: references.values.filter { $0.hasPrefix(".") == false })
    }

    /// The qualifiers the last name of each of `paths` is written with.
    private static func qualifiers(in paths: Set<String>) -> [String: [[String]]] {
        var qualifiers: [String: [[String]]] = [:]
        for path in paths {
            let components = path.split(separator: ".").map(String.init)
            if let last = components.last {
                qualifiers[last, default: []].append(Array(components.dropLast()))
            }
        }
        return qualifiers
    }

    /// The calls it writes of `name`.
    func calls(of name: String) -> [CallReference] {
        callsByName[name] ?? []
    }

    /// The qualifiers it writes `name` with.
    func qualifiers(of name: String) -> [[String]] {
        qualifiersByName[name] ?? []
    }

    /// The qualifiers it writes `name` with where it doesn't call it.
    func valueQualifiers(of name: String) -> [[String]] {
        valuesByName[name] ?? []
    }

    /// This piece, where each of `names`, written alone, is a property of
    /// its test target.
    func owning(_ names: Set<String>) -> Self {
        var piece = self
        piece.owned = names
        return piece
    }

    /// Whether `name` alone means what a production target declares: the
    /// piece declares nothing of that name, and reads no property of its
    /// test target by it.
    func isFree(_ name: String) -> Bool {
        references.locals.contains(name) == false && owned.contains(name) == false
    }

    /// Whether it reads `property`: a global by its name; a type's own by
    /// `self`, `Self` or its name alone in that type, by `.name` there, and
    /// on the type anywhere its file sees it.
    func reads(_ property: TestProperty) -> Bool {
        if property.isFileScoped, property.file != caller.file {
            return false
        }
        guard let type = property.typePath.last else {
            return isNamedAlone(property.name)
        }
        if caller.types.contains(type),
           isNamedAlone(property.name) || references.values.contains("." + property.name)
               || qualifiers(of: property.name).contains([CallReference.enclosingType]) {
            return true
        }
        guard let written = outsideByName[property.name] else {
            return false
        }
        // Its module's name may stand before the types' (`KitTests.Tables.all`).
        return written.contains { qualifier in
            TypePathMatch.isSuffix(qualifier, of: property.typePath)
                || (qualifier.count == property.typePath.count + 1
                    && qualifier == [C99Identifier.moduleName(of: caller.module)] + property.typePath)
        }
    }

    /// Whether a local of its own hides `property`, which its file or type
    /// declares: `check(input: money) { money in … }` reads both, and the
    /// scopes aren't told apart.
    func hides(_ property: TestProperty) -> Bool {
        guard references.locals.contains(property.name), qualifiers(of: property.name).contains([]) else {
            return false
        }
        let isOwnFiles = property.file == caller.file
        return property.typePath.last.map { type in
            caller.types.contains(type) && (isOwnFiles || property.isFileScoped == false)
        } ?? isOwnFiles
    }

    /// Whether it writes `name` alone, meaning no local of its own.
    private func isNamedAlone(_ name: String) -> Bool {
        qualifiers(of: name).contains([]) && references.locals.contains(name) == false
    }
}
