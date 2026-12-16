//
//  SyntaxModuleGenTests+Names.swift
//  SwiftStatsCoreTests
//
//  The drafted package generator's meta-test and example on the names
//  table its rendering spells (`SyntaxModuleNames`): rendered through a
//  table renaming every slot and target, every draft's files are today's
//  files under the new target names, each text today's with every slot
//  name and C99 name replaced as a whole word (`Swift.Bool`, the platform
//  type, left alone), worked out here from the table; its description
//  gives the new names and C99 names; its lines are today's, and each
//  line's path is today's with the new target name. An example pins a
//  hand-built draft's text under a table with a name spelled in NFD, and
//  another which tables give each target the C99 name SwiftPM derives.
//

import PropertyBased
@testable import SwiftStatsCore
import Testing

extension SyntaxModuleGenTests {
    /// A table renaming every target, `Uno`, `Dos` and the dashed
    /// `tres-kit` (C99 `tres_kit`), and every slot, `N<place>`, spelled
    /// `Ne\u{301}<place>` at each target's first slot, so a name in NFD is
    /// spelled too.
    static let renamed = SyntaxModuleNames(
        targets: ["Uno", "Dos", "tres-kit"],
        c99Names: ["Uno", "Dos", "tres_kit"],
        slots: Dictionary(uniqueKeysWithValues: (0..<SyntaxModuleGen.poolSize).map { place in
            (place, place.isMultiple(of: SyntaxModuleDraft.slotsPerTarget) ? "Ne\u{301}\(place)" : "N\(place)")
        })
    )

    /// `text` with each whole word that `words` maps replaced by its
    /// image, except a word right after `Swift.`, a platform type's
    /// spelling. A word is a run of letters, digits and underscores.
    static func replacingWords(in text: String, _ words: [String: String]) -> String {
        var result = ""
        var word = ""
        for character in text + "\n" {
            if character.isLetter || character.isNumber || character == "_" {
                word.append(character)
                continue
            }
            result += result.hasSuffix("Swift.") ? word : words[word] ?? word
            result.append(character)
            word = ""
        }
        return String(result.dropLast())
    }

    /// What is wrong with `draft` rendered through `names`, a table naming
    /// every slot, against today's rendering: a target's files not today's
    /// under its new name with each held slot's name and each C99 name
    /// replaced as a whole word, a described target not today's with the
    /// new name, path and C99 name, a line moved, or a line's path not
    /// today's with its target's new name.
    static func nameFindings(_ draft: SyntaxModuleDraft, names: SyntaxModuleNames) -> [String] {
        var words: [String: String] = [:]
        for (place, type) in draft.resolved {
            words[type.name] = names.slots[place]
        }
        for (target, c99Name) in SyntaxModuleDraft.c99Names.enumerated() {
            words[c99Name] = names.c99Names[target]
        }
        var findings: [String] = []
        let today = draft.files
        let renamedFiles = draft.files(names: names)
        for target in 0..<draft.targetCount {
            let expected = (today[SyntaxModuleDraft.targetNames[target]] ?? []).map { file in
                "\(file.name)\n\(replacingWords(in: file.source, words))"
            }
            let rendered = (renamedFiles[names.targets[target]] ?? []).map { "\($0.name)\n\($0.source)" }
            if rendered != expected {
                findings.append("target \(target): files differ")
            }
        }
        if renamedFiles.count != draft.targetCount {
            findings.append("\(renamedFiles.count) targets' files")
        }
        let described = zip(draft.describedTargets, draft.describedTargets(names: names))
        for (target, (old, new)) in described.enumerated() {
            let folder = old.path.prefix { $0 != "/" }
            let same = old.type == new.type && old.moduleType == new.moduleType && old.sources == new.sources
            if same == false || new.name != names.targets[target] || new.path != "\(folder)/\(new.name)"
                || new.c99name != names.c99Names[target] {
                findings.append("target \(target): described \(new.name) \(new.path) \(new.c99name)")
            }
        }
        let lines = draft.lines(names: names)
        if lines != draft.lines {
            findings.append("lines moved")
        }
        for line in Set(lines.values) {
            var parts = draft.path(of: line).split(separator: "/", omittingEmptySubsequences: false).map(String.init)
            parts[1] = names.targets[line.target]
            if draft.path(of: line, names: names) != parts.joined(separator: "/") {
                findings.append("path of \(line): \(draft.path(of: line, names: names))")
            }
        }
        return findings
    }

    @Test("every draft rendered through a renaming table is today's text with each slot and C99 name replaced")
    func namesRenderThrough() throws {
        var random = Self.seeded
        for _ in 0..<Self.draws {
            let draft = try SyntaxModuleGen.drafted.run(using: &random, limit: Self.attempts)

            let findings = Self.nameFindings(draft, names: Self.renamed)

            #expect(findings.isEmpty, "\(findings)\n\(draft.testDescription)")
        }
    }

    @Test("a hand-built draft rendered through a table spells its slot, target and C99 names")
    func renamedDraftText() {
        // Two targets of one file each: a struct `A0` in the first with a
        // stored reference to the struct `B0` of the second, so the first
        // imports the second. The table renames `A0` to `Ze\u{301}ta` (NFD),
        // `B0` to `Eta`, and the targets to `Uno` and `dos-kit` (C99
        // `dos_kit`).
        let width = SyntaxModuleDraft.slotsPerTarget
        let slots = (0..<SyntaxModuleGen.poolSize).map { place in
            SyntaxModuleDraft.Slot(
                present: place == 0 || place == width,
                kind: .structType,
                file: 0,
                parent: 0,
                inExtension: false,
                fileScoped: false
            )
        }
        let draft = SyntaxModuleDraft(
            targetCount: 2,
            thirdIsTest: false,
            fileCounts: [1, 1, 1],
            nfdFiles: false,
            slots: slots,
            references: [SyntaxModuleDraft.Reference(source: 0, target: width, form: .stored)],
            locals: [],
            groups: [],
            imports: Array(repeating: .bare, count: SyntaxModuleGen.fileSlots),
            twins: [],
            shadow: .absent
        )
        let names = SyntaxModuleNames(
            targets: ["Uno", "dos-kit", "gamma-kit"],
            c99Names: ["Uno", "dos_kit", "gamma_kit"],
            slots: [0: "Ze\u{301}ta", width: "Eta"]
        )

        let files = draft.files(names: names)
        let described = draft.describedTargets(names: names)

        #expect(names.c99NamesFollowTargets)

        let first = "import dos_kit\n\nstruct Ze\u{301}ta {\n    let ref0: Eta\n}\n"
        #expect(files["Uno"]?.map(\.source) == [first])
        #expect(files["dos-kit"]?.map(\.source) == ["\nstruct Eta {\n}\n"])
        #expect(files["Uno"]?.first.map { Array($0.source.utf8) }?.contains(0xCC) == true)
        #expect(described.map(\.name) == ["Uno", "dos-kit"])
        #expect(described.map(\.path) == ["Sources/Uno", "Sources/dos-kit"])
        #expect(described.map(\.c99name) == ["Uno", "dos_kit"])
        #expect(draft.path(of: SyntaxModuleRendering.Line(target: 1, file: 0, line: 2), names: names)
            == "Sources/dos-kit/Main.swift")
        #expect(draft.files["Alpha"]?.map(\.source) == ["import Beta\n\nstruct A0 {\n    let ref0: B0\n}\n"])
    }

    @Test("a table gives each target the C99 name SwiftPM derives from its name, or it is flagged")
    func c99NamesFollowTargets() {
        let targets = ["Uno", "Dos", "tres-kit"]
        let unlike = SyntaxModuleNames(targets: targets, c99Names: ["Uno", "Dos", "tresKit"], slots: [:])
        let short = SyntaxModuleNames(targets: targets, c99Names: ["Uno", "Dos"], slots: [:])

        #expect(SyntaxModuleNames.standard.c99NamesFollowTargets)
        #expect(Self.renamed.c99NamesFollowTargets)
        #expect(unlike.c99NamesFollowTargets == false)
        #expect(short.c99NamesFollowTargets == false)
    }
}
