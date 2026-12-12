//
//  SyntaxModuleGenTests+Drafts.swift
//  SwiftStatsCoreTests
//
//  The drafted package generator's meta-tests' check on a draft's file
//  names (M7b, design §9.4): each target's files named, byte for byte,
//  from the table drawn; the hand-built draft the NFD examples take; and
//  an example that a twin across the NFD pair of files takes another kind
//  and is labelled, like any other twin.
//

@testable import SwiftStatsCore
import Testing

extension SyntaxModuleGenTests {
    /// Whether `draft`'s files, and the sources it describes, are named
    /// as drawn, byte for byte: the first `fileCounts[target]` of
    /// `Ze\u{301}ro.swift` (NFD), `Zf.swift` and `Zed.swift` when
    /// `nfdFiles`, else of `Main.swift`, `extra.swift` and `Zed.swift`.
    /// Names are compared by their UTF-8 bytes, since `String`'s `==`
    /// takes an NFC spelling as equal.
    static func namesHold(_ draft: SyntaxModuleDraft, files: [String: [(name: String, source: String)]]) -> Bool {
        let table = draft.nfdFiles
            ? ["Ze\u{301}ro.swift", "Zf.swift", "Zed.swift"]
            : ["Main.swift", "extra.swift", "Zed.swift"]
        let expected = (0..<draft.targetCount).map { target in
            table.prefix(draft.fileCounts[target]).map { Array($0.utf8) }
        }
        let written = (0..<draft.targetCount).map { target in
            (files[SyntaxModuleDraft.targetNames[target]] ?? []).map { Array($0.name.utf8) }
        }
        let described = draft.describedTargets.map { Set($0.sources.map { Array($0.utf8) }) }
        return written == expected && described == expected.map(Set.init)
    }

    /// A draft of one target holding one struct, its `files` files named
    /// from the NFD table when `nfd`, and `twins`: nothing else.
    static func namedDraft(nfd: Bool, files: Int, twins: [SyntaxModuleDraft.Twin]) -> SyntaxModuleDraft {
        let slots = (0..<SyntaxModuleGen.poolSize).map { place in
            SyntaxModuleDraft.Slot(
                present: place == 0,
                kind: .structType,
                file: 0,
                parent: 0,
                inExtension: false,
                fileScoped: false
            )
        }
        return SyntaxModuleDraft(
            targetCount: 1,
            thirdIsTest: false,
            fileCounts: [files, 1, 1],
            nfdFiles: nfd,
            slots: slots,
            references: [],
            locals: [],
            groups: [],
            imports: Array(repeating: .bare, count: SyntaxModuleGen.fileSlots),
            twins: twins,
            shadow: .absent
        )
    }

    @Test("a twin across the NFD pair of files takes another kind and is labelled, like any other twin")
    func nfdTwinTakesAnotherKind() {
        let twin = SyntaxModuleDraft.Twin(place: 0, file: 0, kind: .structType)
        let spanning = Self.namedDraft(nfd: true, files: 2, twins: [twin])
        let plain = Self.namedDraft(nfd: false, files: 2, twins: [twin])

        #expect(spanning.files["Alpha"]?.last?.source.contains("#if TWIN\nactor A0 {") == true)
        #expect(spanning.labels.contains(SyntaxModuleDraft.twinType))
        #expect(plain.files["Alpha"]?.last?.source.contains("#if TWIN\nactor A0 {") == true)
        #expect(plain.labels.contains(SyntaxModuleDraft.twinType))
    }
}
