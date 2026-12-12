//
//  SyntaxDraftPBT+Defects.swift
//  SwiftStatsCoreTests
//
//  Meta-tests feeding planted defects' output to the shared check of
//  `storedTypesAreTheDraftsTypes` (M7b PBT round 2, R2.1; design D15,
//  design-v2 §9): its card's two, a twin's kind and place taken from its
//  last declaration in the walk's order and the dashed target stored
//  under its C99 name, and two more of its hand-planted defects, `localTo`
//  taken from the host type and a group placed at its last file. R2.2's
//  and R2.3's are in `+EdgeValueDefects`. Each defect is a function of
//  what a scan of a hand-built draft stores, giving the planted product's
//  output on its meta-test's draft (checked against it in scratch), and
//  each check must fail on it. The drafts are the named examples'
//  (`twinDraft`, `testTargetDraft`, `siblingLocalsDraft`), but for the
//  group's, which no example uses.
//

@testable import SwiftStatsCore
import Testing

extension SyntaxDraftPBT {
    /// A one-target draft (`Alpha`, two files) holding `struct A0` in
    /// `Main.swift`, and `extension Array` in both `Main.swift` and
    /// `extra.swift`, each with a method whose parameter names `A0`: one
    /// group, extended in two files, `Main.swift` first in code point
    /// order.
    static func twoFileGroupDraft() -> SyntaxModuleDraft {
        let groups = [0, 1].map { file in
            SyntaxModuleDraft.Group(module: 0, extended: 0, external: false, file: file, target: 0, nested: false)
        }
        let held = [Self.topStruct(at: 0, file: 0, fileScoped: false)]
        return Self.alphaDraft(files: (Self.twoFiles, false), held: held, locals: [], groups: groups, twins: [])
    }

    /// Whether type record `lhs` comes before `rhs` in the walk's order:
    /// file by `NFC.precedes`, code points breaking a tie (design §1.3),
    /// then start line and column (§3.2).
    static func walkPrecedes(_ lhs: TypeRecord, _ rhs: TypeRecord) -> Bool {
        if lhs.file.unicodeScalars.elementsEqual(rhs.file.unicodeScalars) == false {
            return SyntaxPathsPBT.filePrecedes(lhs.file, rhs.file)
        }
        return (lhs.range.start.line, lhs.range.start.column) < (rhs.range.start.line, rhs.range.start.column)
    }

    /// `measured`'s types and warnings with each nominal type declared
    /// more than once stored at its last declaration's file and line, in
    /// the walk's order, and a warning, appended, when that declaration's
    /// kind isn't SwiftCodeMetrics', which reads the first: on
    /// `twinDraft()` (and only shown there), the output of a join taking
    /// each type's primary record from its last declaration (R2.1's
    /// planted defect, the twin's kind from the last declaration). It is
    /// no general copy of that product, which orders its warnings
    /// (`FunctionCouplingMapper.Problem.precedes`) rather than appending
    /// the kind warning.
    static func lastDeclarationPrimary(
        _ measured: ScanMeasurements
    ) throws -> (types: [SyntaxTypeValues], warnings: [ScanWarning]) {
        var warnings = measured.warnings
        let types = try measured.coupling.report.types.map { type in
            let declarations = measured.types
                .filter { record in
                    record.module == type.module && record.name == type.typePath
                        && record.kind != .extensionDeclaration && record.isLocal == false
                }
                .sorted(by: walkPrecedes)
            guard type.kindClass == .nominal, type.localTo.isEmpty, declarations.count > 1,
                  let last = declarations.last else {
                return type
            }
            if last.kind.rawValue != type.kind.rawValue {
                let message = "SwiftCodeMetrics reads \(type.module).\(type.typePath) as \(type.kind.rawValue) "
                    + "and SwiftStats as \(last.kind.rawValue)"
                warnings.append(ScanWarning(file: last.file, message: message))
            }
            return try SyntaxCouplingPBT.edited(type) { object in
                object["file"] = last.file
                object["line"] = last.range.start.line
            }
        }
        return (types, warnings)
    }

    /// `types` as a scan storing a dashed target's types under its C99
    /// name would give them (R2.1's planted defect): each type of a target
    /// whose C99 name differs from its name (`gamma-kit`) stored with the
    /// C99 name (`gamma_kit`) as its module.
    static func underC99Names(_ types: [SyntaxTypeValues]) throws -> [SyntaxTypeValues] {
        try types.map { type in
            guard let place = SyntaxModuleDraft.targetNames.firstIndex(of: type.module),
                  SyntaxModuleDraft.c99Names[place] != type.module else {
                return type
            }
            return try SyntaxCouplingPBT.edited(type) { $0["module"] = SyntaxModuleDraft.c99Names[place] }
        }
    }

    /// `measured`'s types with each local type's `localTo` cut to its
    /// host's key, the function's last `::` part dropped, and a local whose
    /// cut identity an earlier type's already is left out with a warning,
    /// on no file, naming both: on `siblingLocalsDraft()` (and only shown
    /// there), the output of a join taking `localTo` from the host type
    /// (R2.1's planted defect), whose two `Local1`s then map to one
    /// identity. It is no general copy of that product: it names a type as
    /// `<target>.<path> in <localTo>`, never with SwiftCodeMetrics' file,
    /// and appends the warning rather than ordering it.
    static func localToHost(
        _ measured: ScanMeasurements
    ) throws -> (types: [SyntaxTypeValues], warnings: [ScanWarning]) {
        var (types, warnings) = ([SyntaxTypeValues](), measured.warnings)
        var taken: Set<String> = []
        for type in measured.coupling.report.types {
            guard type.localTo.isEmpty == false else {
                types.append(type)
                continue
            }
            let host = type.localTo.components(separatedBy: "::").dropLast().joined(separator: "::")
            let name = "\(type.module).\(type.typePath) in \(host)"
            guard taken.insert("\(type.kindClass) \(type.typeFile) \(name)").inserted else {
                let message = "SwiftCodeMetrics types \(name) and \(name) map to one identity; the second isn't stored"
                warnings.append(ScanWarning(file: nil, message: message))
                continue
            }
            types.append(try SyntaxCouplingPBT.edited(type) { $0["localTo"] = host })
        }
        return (types, warnings)
    }

    /// `measured`'s types with each group stored at its last extension's
    /// file and start line, by file in code point order, then line and
    /// column: on `twoFileGroupDraft()`, the output of a builder placing
    /// a group at its last fact (R2.1's planted defect, a group placed at
    /// its last file).
    static func groupAtLastFile(_ measured: ScanMeasurements) throws -> [SyntaxTypeValues] {
        try measured.coupling.report.types.map { type in
            let extensions = measured.types.filter { record in
                record.module == type.module && record.name == type.typePath
                    && record.kind == .extensionDeclaration
            }
            let last = extensions.max { lhs, rhs in
                if lhs.file.unicodeScalars.elementsEqual(rhs.file.unicodeScalars) == false {
                    return CodePointOrder.precedes(lhs.file, rhs.file)
                }
                return (lhs.range.start.line, lhs.range.start.column) < (rhs.range.start.line, rhs.range.start.column)
            }
            guard type.kindClass == .group, let last else {
                return type
            }
            return try SyntaxCouplingPBT.edited(type) { object in
                object["file"] = last.file
                object["line"] = last.range.start.line
            }
        }
    }

    @Test("a planted defect's types fail storedTypesAreTheDraftsTypes' law: a twin's kind from its last declaration")
    func twinDefectDetected() throws {
        let draft = Self.twinDraft()
        let measured = try Self.measured(draft)
        let planted = try Self.lastDeclarationPrimary(measured)

        #expect(Self.checkTypes(of: draft, stored: measured.coupling.report.types, warnings: measured.warnings))
        #expect(planted.warnings.count == measured.warnings.count + 1)
        PlantedDefect.expectDetected("the twin's kind from the last declaration", sourceLocation: #_sourceLocation) {
            Self.checkTypes(of: draft, stored: planted.types, warnings: planted.warnings)
        }
    }

    @Test("a planted defect's types fail storedTypesAreTheDraftsTypes' law: the dashed target under its C99 name")
    func dashedTargetDefectDetected() throws {
        let draft = Self.testTargetDraft()
        let measured = try Self.measured(draft)
        let types = measured.coupling.report.types
        let planted = try Self.underC99Names(types)

        #expect(Self.checkTypes(of: draft, stored: types, warnings: measured.warnings))
        #expect(planted.contains { $0.module == "gamma_kit" })
        PlantedDefect.expectDetected("the dashed target under its C99 name", sourceLocation: #_sourceLocation) {
            Self.checkTypes(of: draft, stored: planted, warnings: measured.warnings)
        }
    }

    @Test("a planted defect's types fail storedTypesAreTheDraftsTypes' law: localTo taken from the host type")
    func localToHostDefectDetected() throws {
        let draft = Self.siblingLocalsDraft()
        let measured = try Self.measured(draft)
        let planted = try Self.localToHost(measured)

        #expect(Self.checkTypes(of: draft, stored: measured.coupling.report.types, warnings: measured.warnings))
        #expect(planted.types.count == measured.coupling.report.types.count - 1)
        #expect(planted.warnings.count == measured.warnings.count + 1)
        PlantedDefect.expectDetected("localTo taken from the host type", sourceLocation: #_sourceLocation) {
            Self.checkTypes(of: draft, stored: planted.types, warnings: planted.warnings)
        }
    }

    @Test("a planted defect's types fail storedTypesAreTheDraftsTypes' law: a group placed at its last file")
    func groupAtLastFileDefectDetected() throws {
        let draft = Self.twoFileGroupDraft()
        let measured = try Self.measured(draft)
        let types = measured.coupling.report.types
        let planted = try Self.groupAtLastFile(measured)

        #expect(Self.checkTypes(of: draft, stored: types, warnings: measured.warnings))
        #expect(planted.contains { $0.kindClass == .group && Self.spelledAlike($0.file, "Sources/Alpha/extra.swift") })
        PlantedDefect.expectDetected("a group placed at its last file", sourceLocation: #_sourceLocation) {
            Self.checkTypes(of: draft, stored: planted, warnings: measured.warnings)
        }
    }
}
