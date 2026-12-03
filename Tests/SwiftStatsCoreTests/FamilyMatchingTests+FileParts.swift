@testable import SwiftStatsCore
import Testing

/// Where a key's file part ends (PRD §6.6 rule 2): ` @ <file>` names the
/// whole file, so a file whose name another file's name starts with is no
/// part of that other file's key (decided 2026-12-01).
extension FamilyMatchingTests {
    @Test("a key's file part names a whole file, so another file whose name starts with it is no part of it")
    func wholeFileNames() {
        for key in ["Lib::func run() @ Fx12", "Lib::func run() @ F.swift:3", "Lib::func run() @ F G / func g()"] {
            #expect(KeyForm.withoutFile(key, file: "F") == key)
            #expect(KeyForm.replacingFileSegments(in: key, file: "F", with: " @ B") == key)
            #expect(KeyForm.hasFileSegment(key, file: "F") == false)
        }
        #expect(KeyForm.withoutFile("Lib::func run() @ Fx12 / func g() @ F:3", file: "F")
            == "Lib::func run() @ Fx12 / func g()")
        #expect(KeyForm.hasFileSegment("Lib::func run() @ F:3", file: "F"))
    }
}
