//
//  PropertyTestPieces.swift
//  SwiftStatsCore
//
//  What each property test runs (PRD §7.11): itself, the properties of its
//  test target it reads (`TestProperty`), and the test helpers it calls
//  that are declared in its own file or type (`TestHelperExpansion`), then
//  what those read and call, each found from where it is written. Other
//  helpers, which many tests share, build inputs more often than they check
//  anything. Each piece is taken once, so cycles end.
//

/// Gathers the pieces of property tests.
struct PropertyTestPieces {
    /// Finds the helpers a piece calls.
    private let expansion: TestHelperExpansion
    /// The test targets' types, by target.
    private let targets: [String: HelperTarget]
    /// Each helper's piece, then each property's.
    private let pieces: [PropertyTestPiece]
    /// The helpers each piece calls.
    private let callees: [[Int]]
    /// The pieces' properties, by index in `pieces`, by name, by target.
    private let properties: [String: [String: [(index: Int, property: TestProperty)]]]

    /// The pieces of `measured`'s test targets.
    init(measured: ScanMeasurements) {
        let helpers = TestHelperExpansion(measured: measured)
        targets = HelperTarget.targets(in: measured)
        var gathered = helpers.helpers.map { helper in
            PropertyTestPiece(
                caller: helper.caller,
                references: helpers.withoutOwnNames(helper.references, from: helper.caller)
            )
        }
        var called = helpers.callees
        var byName: [String: [String: [(index: Int, property: TestProperty)]]] = [:]
        for (module, declared) in measured.testProperties {
            for property in declared {
                let caller = HelperCaller(
                    module: module,
                    file: property.file,
                    typePath: property.typePath,
                    target: targets[module] ?? .empty
                )
                let written = property.references.resolvingSelf(as: property.typePath)
                byName[module, default: [:]][property.name, default: []].append((gathered.count, property))
                gathered.append(PropertyTestPiece(
                    caller: caller,
                    references: helpers.withoutOwnNames(written, from: caller)
                ))
                called.append(helpers.called(by: written, from: caller))
            }
        }
        expansion = helpers
        callees = called
        properties = byName
        pieces = gathered.map { Self.withOwnProperties($0, among: byName[$0.caller.module] ?? [:]) }
    }

    /// `piece`, whose names alone that are properties of its test target,
    /// among `declared`, mean those.
    private static func withOwnProperties(
        _ piece: PropertyTestPiece,
        among declared: [String: [(index: Int, property: TestProperty)]]
    ) -> PropertyTestPiece {
        let owned = piece.references.paths.filter { path in
            path.contains(".") == false && (declared[path] ?? []).contains { piece.reads($0.property) }
        }
        return piece.owning(owned)
    }

    /// The pieces of the test `record` declares, which writes `references`,
    /// itself first.
    func pieces(of record: FunctionRecord, writing references: TestReferences) -> [PropertyTestPiece] {
        let typePath = record.typePath.map(TypePathMatch.components(of:)) ?? []
        let caller = HelperCaller(record, target: targets[record.module] ?? .empty)
        let written = references.resolvingSelf(as: typePath)
        let test = PropertyTestPiece(caller: caller, references: expansion.withoutOwnNames(written, from: caller))
        var found = [Self.withOwnProperties(test, among: properties[record.module] ?? [:])] + hidden(by: test)
        var seen = Set<Int>()
        var pending = next(from: test, calling: expansion.called(by: written, from: caller))
        while let index = pending.popLast() {
            guard seen.insert(index).inserted else {
                continue
            }
            let piece = pieces[index]
            let around = piece.caller.typePath
            let isOwnTypes = typePath.isEmpty == false && around == typePath
            // Another type of the same simple name (`Beta.Laws`) isn't the test's.
            let isNamesakes = isOwnTypes == false && around.isEmpty == false && around.last == typePath.last
            let isHelper = index < expansion.helpers.count
            guard isNamesakes == false, isHelper == false || isOwnTypes || piece.caller.file == record.file else {
                continue
            }
            found.append(piece)
            found += hidden(by: piece)
            pending += next(from: piece, calling: callees[index])
        }
        return found
    }

    /// The names the properties hidden by locals of `piece` write, which
    /// tell the types of the values it takes from them; what those hold is
    /// left out, since the local may be what it reads.
    private func hidden(by piece: PropertyTestPiece) -> [PropertyTestPiece] {
        let declared = properties[piece.caller.module] ?? [:]
        return piece.references.locals.flatMap { declared[$0] ?? [] }.filter { piece.hides($0.property) }.map { entry in
            PropertyTestPiece(
                caller: pieces[entry.index].caller,
                references: .naming(pieces[entry.index].references.paths)
            )
        }
    }

    /// The pieces `piece` leads to: the helpers `called` and the properties
    /// it reads.
    private func next(from piece: PropertyTestPiece, calling called: [Int]) -> [Int] {
        let declared = properties[piece.caller.module] ?? [:]
        var names = Set(piece.references.calls.map(\.name))
        for path in piece.references.paths.union(piece.references.values) {
            path.split(separator: ".").last.map { _ = names.insert(String($0)) }
        }
        return called + names.flatMap { name in
            (declared[name] ?? []).filter { piece.reads($0.property) }.map(\.index)
        }
    }
}
