//
//  ModuleNamesPBT+Examples.swift
//  SwiftStatsCoreTests
//
//  Named examples of the module names' property, each calling its check: a
//  dash and an underscore that give one C99 name, a leading digit in a
//  name described without a C99 name, and a clash of three given out of
//  order. Then the meta-tests, which feed two planted defects' answers to
//  that check: the first target given kept, and a message that names the
//  target before it and not the keeper.
//

@testable import SwiftStatsCore
import Testing

/// The module names' named examples and planted defects.
extension ModuleNamesPBT {
    /// Three targets of one C99 name, the keeper `a-b` given last.
    static let threeClash = ModuleNameListGen.Drawn(targets: [("a_b", "one"), ("b", "one"), ("a-b", "one")])

    /// What `ModuleNames` answers for `targets`.
    static func reading(of targets: [DescribedTarget]) -> Reading {
        let names = ModuleNames(targets: targets)
        return Reading(
            warnings: names.warnings,
            modules: askedTargets.map { names.c99(of: $0) },
            targets: askedModules.map { names.target(of: $0) }
        )
    }

    /// `target` as a description without its C99 name gives it.
    static func undescribed(_ target: String) -> DescribedTarget {
        DescribedTarget(name: target, type: "library", moduleType: "SwiftTarget", path: "", sources: [])
    }

    /// The warning that `keeper` and `later` share the C99 name `one`.
    static func warning(_ keeper: String, _ later: String, uses kept: String) -> ScanWarning {
        ScanWarning(file: nil, message: "targets \(keeper) and \(later) share the C99 name one; coupling uses \(kept)")
    }

    @Test("a dash and an underscore give one C99 name, which stands for the target with the dash")
    func dashAndUnderscoreClash() {
        let drawn = ModuleNameListGen.Drawn(targets: [("a_b", "a_b"), ("a-b", "a_b")])
        let reading = Self.reading(of: ["a_b", "a-b"].map(Self.undescribed))

        #expect(Self.checkNames(reading, of: drawn))
        #expect(reading.warnings == [
            ScanWarning(file: nil, message: "targets a-b and a_b share the C99 name a_b; coupling uses a-b")
        ])
    }

    @Test("a target described without a C99 name has the one SwiftPM's rule gives, a leading digit replaced")
    func leadingDigit() {
        let drawn = ModuleNameListGen.Drawn(targets: [("9z", "_z"), ("a", "a")])
        let reading = Self.reading(of: ["9z", "a"].map(Self.undescribed))

        #expect(Self.checkNames(reading, of: drawn))
        #expect(ModuleNames(targets: [Self.undescribed("9z")]).target(of: "_z") == "9z")
        #expect(reading.warnings.isEmpty)
    }

    @Test("of three targets with one C99 name given out of order, both later ones are warned about by the keeper")
    func threeOutOfOrder() {
        let reading = Self.reading(of: Self.threeClash.described)

        #expect(Self.checkNames(reading, of: Self.threeClash))
        #expect(reading.warnings == [
            Self.warning("a-b", "a_b", uses: "a-b"),
            Self.warning("a-b", "b", uses: "a-b")
        ])
    }

    @Test("a planted defect's answers fail the clash rule: the first target given kept")
    func firstGivenDefectDetected() {
        var planted = Self.reading(of: Self.threeClash.described)
        planted.warnings = [Self.warning("a_b", "a-b", uses: "a_b"), Self.warning("a_b", "b", uses: "a_b")]
        planted.targets = Self.askedModules.map { $0 == "one" ? "a_b" : $0 }

        PlantedDefect.expectDetected("the first target given kept", sourceLocation: #_sourceLocation) {
            Self.checkNames(planted, of: Self.threeClash)
        }
    }

    @Test("a planted defect's answers fail the clash rule: a message names the target before it")
    func targetBeforeDefectDetected() {
        var planted = Self.reading(of: Self.threeClash.described)
        planted.warnings = [Self.warning("a-b", "a_b", uses: "a-b"), Self.warning("a_b", "b", uses: "a-b")]

        PlantedDefect.expectDetected("a message names the target before it", sourceLocation: #_sourceLocation) {
            Self.checkNames(planted, of: Self.threeClash)
        }
    }
}
