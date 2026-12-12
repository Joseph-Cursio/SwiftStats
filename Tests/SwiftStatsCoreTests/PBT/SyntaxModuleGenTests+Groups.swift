//
//  SyntaxModuleGenTests+Groups.swift
//  SwiftStatsCoreTests
//
//  The drafted package generator's meta-tests' checks on extension groups
//  (M7b, design §9.4, `SyntaxModuleDraft.Group`): each placed group's
//  member declared once, one level inside its extension of the type its
//  decisions name, in its target and file, worked out here from the
//  decisions, and each drawn group struct after it in that same extension
//  block; the example pinning the text and the labels of an external
//  type's group and of a group extended in two files; and the example
//  pinning how a sibling group takes the target, type and another file
//  of the group before it.
//

@testable import SwiftStatsCore
import Testing

extension SyntaxModuleGenTests {
    /// The type `group` extends, from its decisions alone: `Double` when
    /// `external`, else `Array` or `String` by `extended`. Not read from
    /// the interpreter's `extendedType`.
    static func extended(_ group: SyntaxModuleDraft.Group) -> String {
        let platform = ["Array", "String"]
        return group.external ? "Double" : platform[group.extended % platform.count]
    }

    /// How many times `source`, the file at `file` (`"<target>/<name>"`),
    /// declares each group struct, keyed
    /// `"<file> <extended type>.group<number>.Inner<number>"`: a
    /// `struct Inner` line one level inside an unindented
    /// `extension <Type> {` block, under the `func group<number>(` declared
    /// before it one level inside that same block. A struct elsewhere
    /// counts under `?` in place of the type, and one in a block holding
    /// no member before it under `?` in place of the member, so a struct
    /// rendered at file scope, deeper, in another file, or in an extension
    /// block of its own never matches a drawn one.
    static func groupStructs(in source: String, file: String) -> [String: Int] {
        var counts: [String: Int] = [:]
        var extended: Substring?
        var member: Substring?
        let indent = SyntaxModuleRendering.indent
        for line in source.split(separator: "\n") {
            if line.hasPrefix("extension "), line.hasSuffix(" {") {
                extended = line.dropFirst("extension ".count).dropLast(" {".count)
                member = nil
            } else if line == "}" {
                extended = nil
                member = nil
            } else if extended != nil, line.hasPrefix(indent + "func group") {
                member = line.dropFirst(indent.count + "func ".count).prefix { $0 != "(" }
            }
            let words = line.split(separator: " ")
            guard words.first == "struct", words.count > 1, words[1].hasPrefix("Inner") else {
                continue
            }
            let inside = line.hasPrefix(indent + "struct") ? extended.map { "\($0).\(member ?? "?")" } : nil
            counts["\(file) \(inside ?? "?").\(words[1])", default: 0] += 1
        }
        return counts
    }

    /// Each nested group placed in a held target, as
    /// `groupStructs(in:file:)` keys its struct, once: in the file its
    /// decision names, wrapped to its target's file count, under the type
    /// its decisions name and its own member.
    static func expectedGroupStructs(_ draft: SyntaxModuleDraft) -> [String: Int] {
        let keys = draft.groups.enumerated().compactMap { index, group -> String? in
            guard group.module < draft.targetCount, group.nested else {
                return nil
            }
            let name = draft.fileNames(of: group.module)[group.file % draft.fileCounts[group.module]]
            let target = SyntaxModuleDraft.targetNames[group.module]
            return "\(target)/\(name) \(Self.extended(group)).group\(index).Inner\(index)"
        }
        return Dictionary(keys.map { ($0, 1) }) { lhs, _ in lhs }
    }

    /// How many times `source`, the file at `file` (`"<target>/<name>"`),
    /// declares each group's member, keyed `"<file> <extended type>.group<number>"`.
    /// A `func group<number>(` line counts under its extended type only when
    /// it sits one level inside an unindented `extension <Type> {` block;
    /// any other counts under `?`.
    static func groupMembers(in source: String, file: String) -> [String: Int] {
        var counts: [String: Int] = [:]
        var extended: Substring?
        let member = SyntaxModuleRendering.indent + "func group"
        for line in source.split(separator: "\n") {
            if line.hasPrefix("extension "), line.hasSuffix(" {") {
                extended = line.dropFirst("extension ".count).dropLast(" {".count)
            } else if line == "}" {
                extended = nil
            }
            let trimmed = line.drop { $0 == " " }
            guard trimmed.hasPrefix("func group") else {
                continue
            }
            let name = trimmed.dropFirst("func ".count).prefix { $0 != "(" }
            let inside = line.hasPrefix(member) ? extended : nil
            counts["\(file) \(inside ?? "?").\(name)", default: 0] += 1
        }
        return counts
    }

    /// Each group placed in a held target, as `groupMembers(in:file:)` keys
    /// its member, once: in the file its decision names, wrapped to its
    /// target's file count, under the type its decisions name.
    static func expectedGroupMembers(_ draft: SyntaxModuleDraft) -> [String: Int] {
        let keys = draft.groups.enumerated().compactMap { index, group -> String? in
            guard group.module < draft.targetCount else {
                return nil
            }
            let name = draft.fileNames(of: group.module)[group.file % draft.fileCounts[group.module]]
            return "\(SyntaxModuleDraft.targetNames[group.module])/\(name) \(Self.extended(group)).group\(index)"
        }
        return Dictionary(keys.map { ($0, 1) }) { lhs, _ in lhs }
    }

    /// A draft of `targets` targets of `files` files each, holding one
    /// struct, `A0`, in the first target's first file, and `groups`:
    /// nothing else.
    static func groupDraft(targets: Int, files: Int, groups: [SyntaxModuleDraft.Group]) -> SyntaxModuleDraft {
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
            targetCount: targets,
            thirdIsTest: false,
            fileCounts: [files, files, 1],
            nfdFiles: false,
            slots: slots,
            references: [],
            locals: [],
            groups: groups,
            imports: Array(repeating: .bare, count: SyntaxModuleGen.fileSlots),
            twins: [],
            shadow: .absent
        )
    }

    /// A group of target `module` in file `file`, naming `A0`, extending
    /// `Double` when `external`, else `String`, declaring a struct when
    /// `nested`.
    static func group(_ module: Int, file: Int, external: Bool, nested: Bool) -> SyntaxModuleDraft.Group {
        SyntaxModuleDraft.Group(module: module, extended: 1, external: external, file: file, target: 0, nested: nested)
    }

    @Test("an external type's group, and one target extending one type in two files, are labelled from the groups")
    func groupsAreLabelled() {
        let external = SyntaxModuleDraft.groupExternal
        let twoFiles = SyntaxModuleDraft.groupTwoFiles
        let string = { (module: Int, file: Int) in Self.group(module, file: file, external: false, nested: false) }
        let double = { (module: Int, file: Int) in Self.group(module, file: file, external: true, nested: false) }
        let nested = Self.group(0, file: 0, external: true, nested: true)
        let alone = Self.groupDraft(targets: 1, files: 1, groups: [nested])
        let expected = "\nstruct A0 {\n}\n\nextension Double {\n"
            + "    func group0(_ value: A0) {}\n    struct Inner0 {}\n}\n"
        #expect(alone.files["Alpha"]?.first?.source == expected)
        #expect(alone.labels.contains(external))
        #expect(alone.labels.contains(twoFiles) == false)
        let plain = Self.groupDraft(targets: 1, files: 1, groups: [string(0, 0)])
        let plainText = "extension String {\n    func group0(_ value: A0) {}\n}"
        #expect(plain.files["Alpha"]?.first?.source.contains(plainText) == true)
        #expect(plain.labels.contains(external) == false)
        let unheld = Self.groupDraft(targets: 1, files: 1, groups: [double(1, 0)])
        #expect(unheld.labels.contains(external) == false)
        #expect(unheld.files["Alpha"]?.first?.source.contains("Double") == false)
        let cases: [([SyntaxModuleDraft.Group], Bool)] = [
            ([string(0, 0), string(0, 1)], true),
            ([double(0, 1), double(0, 0)], true),
            ([string(0, 0), string(0, 0)], false),
            ([double(0, 0), double(0, 2)], false),
            ([string(0, 0), double(0, 1)], false),
            ([string(0, 0), string(1, 1)], false)
        ]
        for (groups, labelled) in cases {
            let draft = Self.groupDraft(targets: 2, files: 2, groups: groups)
            #expect(draft.labels.contains(twoFiles) == labelled, "\(draft.testDescription)")
        }
    }

    @Test("a sibling group takes the target and type of the group before it, and another of that target's files")
    func siblingGroupsShareAType() {
        // Each row: module, extended, external, file, target, nested, sibling (1 for true).
        let drawn = [
            [1, 0, 0, 1, 3, 0, 1],
            [0, 1, 1, 0, 7, 1, 1],
            [2, 1, 1, 2, 4, 0, 0],
            [0, 0, 0, 1, 5, 0, 1],
            [0, 1, 0, 2, 6, 0, 0],
            [1, 0, 1, 1, 8, 1, 1],
            [2, 0, 1, 0, 9, 0, 1]
        ]
        let draws = drawn.map { row in
            SyntaxModuleGen.GroupDraw(
                group: SyntaxModuleDraft.Group(
                    module: row[0],
                    extended: row[1],
                    external: row[2] == 1,
                    file: row[3],
                    target: row[4],
                    nested: row[5] == 1
                ),
                sibling: row[6] == 1
            )
        }
        let groups = SyntaxModuleGen.siblingGroups(draws, fileCounts: [3, 2, 1])
        let taken = groups.map { "\($0.module) \($0.extended) \($0.external) \($0.file) \($0.target) \($0.nested)" }
        #expect(taken == [
            "1 0 false 1 3 false",
            "1 0 false 0 7 true",
            "2 1 true 2 4 false",
            "2 1 true 1 5 false",
            "0 1 false 2 6 false",
            "0 1 false 1 8 true",
            "0 1 false 2 9 false"
        ])
    }
}
