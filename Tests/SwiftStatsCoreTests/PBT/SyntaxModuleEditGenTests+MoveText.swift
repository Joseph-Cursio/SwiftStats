//
//  SyntaxModuleEditGenTests+MoveText.swift
//  SwiftStatsCoreTests
//
//  What the move's meta-test reads from a drafted package's text and
//  decisions, written apart from `SyntaxModuleEditGen+Move`: the types a
//  target's files declare and where, the blocks a file opens at column 0,
//  the slot a move changed, and the findings against the move's vetting
//  (a moved slot declared `private` or again under `#if TWIN`, or a family
//  naming, or named by, a `private` family) and against its classes, each
//  read from the rendering before and after the move.
//

@testable import SwiftStatsCore

extension SyntaxModuleEditGenTests {
    /// The name `line` declares a type by, other than a local type: the
    /// word after a kind's keyword, up to any `:`, on a line ending `{`.
    static func declaredName(_ line: String) -> String? {
        let words = line.split(separator: " ")
        guard words.last == "{" else {
            return nil
        }
        for kind in SyntaxModuleDraft.Kind.allCases {
            if let place = words.firstIndex(of: Substring(kind.rawValue)), place + 1 < words.count {
                let name = String(words[place + 1].prefix { $0 != ":" })
                return name.hasPrefix("Local") ? nil : name
            }
        }
        return nil
    }

    /// Each type `texts`, one target's files, declare outside twins, by
    /// simple name, with the index of each file declaring it.
    static func declaredFiles(_ texts: [(name: String, source: String)]) -> [String: [Int]] {
        var declared: [String: [Int]] = [:]
        for (file, text) in texts.enumerated() {
            var inTwin = false
            for line in text.source.split(separator: "\n").map(String.init) {
                inTwin = line == "#if TWIN" ? true : (line == "#endif" ? false : inTwin)
                if inTwin == false, let name = declaredName(line) {
                    declared[name, default: []].append(file)
                }
            }
        }
        return declared
    }

    /// The blocks of `source` whose first line `opens`: each from that line
    /// to the next `}` at column 0.
    static func blocks(in source: String, opening opens: (String) -> Bool) -> [[String]] {
        var found: [[String]] = []
        var current: [String] = []
        var open = false
        for line in source.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
            if open == false, opens(line) {
                open = true
                current = []
            }
            if open {
                current.append(line)
            }
            if open, line == "}" {
                found.append(current)
                open = false
            }
        }
        return found
    }

    /// The place of the slot `edit` moves: the one slot whose file differs
    /// from the draft's, nothing else in any slot differing.
    static func movedPlace(_ edit: SyntaxModuleEdit) -> Int? {
        let pairs = Array(zip(edit.draft.slots, edit.edited.slots))
        let same = pairs.allSatisfy { old, new in
            old.present == new.present && old.kind == new.kind && old.parent == new.parent
                && old.inExtension == new.inExtension && old.fileScoped == new.fileScoped
        }
        let moved = pairs.indices.filter { pairs[$0].0.file != pairs[$0].1.file }
        return same && moved.count == 1 ? moved.first : nil
    }

    /// What is wrong with the slot `edit` moves as the vetting promises
    /// it: declared `private`, declared again under `#if TWIN`, or its
    /// family (it and every held slot whose parents lead to it) naming a
    /// `private` family's slot, or named by one, by a kept reference or by
    /// a local type in a function of a held slot other than a protocol.
    static func moveVettingFindings(_ edit: SyntaxModuleEdit) -> [String] {
        guard let place = movedPlace(edit), let type = edit.draft.resolved[place] else {
            return []
        }
        var findings: [String] = []
        for text in edit.draft.files[SyntaxModuleDraft.targetNames[type.target]] ?? [] {
            let lines = text.source.split(separator: "\n").map(String.init)
            if lines.contains(where: { $0.hasPrefix("private ") && declaredName($0) == type.name }) {
                findings.append("\(type.name) is private")
            }
            for (index, line) in lines.enumerated().dropLast() where line == "#if TWIN" {
                if declaredName(lines[index + 1]) == type.name {
                    findings.append("\(type.name) has a twin")
                }
            }
        }
        let held = edit.draft.resolved
        let outermost = { (slot: Int) -> Int in
            var current = slot
            while let parent = held[current]?.parent {
                current = parent
            }
            return current
        }
        let isPrivate = { (slot: Int) in held[outermost(slot)]?.fileScoped == true }
        var links = edit.draft.keptReferences.map { ($0.reference.source, $0.reference.target) }
        for local in edit.draft.placedLocals {
            if let host = held[local.host], host.kind != .protocolType, let named = held[local.target],
               edit.draft.isTest(named.target) == false || edit.draft.isTest(host.target) {
                links.append((host.place, named.place))
            }
        }
        for (source, target) in links where outermost(source) != outermost(target) {
            if outermost(source) == place && isPrivate(target) || outermost(target) == place && isPrivate(source) {
                findings.append("\(source) names \(target) across a private family")
            }
        }
        return findings
    }

    /// What is wrong with `edit`'s move classes against its rendering before
    /// and after: "a move of a nesting parent" counted, or not, as the moved
    /// block or an extension of the moved type declares a type; "a move with
    /// an in-file conformance" as a moving type's conformance extension sits
    /// in the old file before and in the new file after; "a move leaves an
    /// extension member's extension in its old file" as the old file holds
    /// one of a moving type after; "a move brings a type to its extension
    /// member's extension" as the new file holds one before; "a move parts a
    /// type from, or brings it to, an extension member's extension" as either
    /// does. There an extension is an extension member's: a block opening
    /// `extension <path> {` that holds a `var ext` line, not one declaring a
    /// type. A moving type is one whose declaration's file, read from the
    /// text, changed.
    static func moveLabelFindings(_ edit: SyntaxModuleEdit) -> [String] {
        guard let place = movedPlace(edit), let type = edit.draft.resolved[place],
              let into = edit.edited.resolved[place]?.file else {
            return []
        }
        let from = type.file
        let target = SyntaxModuleDraft.targetNames[type.target]
        let old = edit.draft.files[target] ?? []
        let new = edit.edited.files[target] ?? []
        let (was, now) = (declaredFiles(old), declaredFiles(new))
        let paths = Dictionary(edit.draft.resolved.values.map { ($0.name, $0.path) }) { first, _ in first }
        let moving = was.keys.filter { was[$0] != now[$0] }.compactMap { paths[$0] }
        let opens = { (path: String, suffix: String) in
            { (line: String) in line.hasPrefix("extension \(path)\(suffix)") }
        }
        let ownBlock = old.flatMap { file in
            blocks(in: file.source) { $0.hasPrefix(" ") == false && declaredName($0) == type.name }
        }
        let extensionBlocks = old.flatMap { blocks(in: $0.source, opening: opens(type.path, " {")) }
        let nests = (ownBlock + extensionBlocks).contains { $0.dropFirst().contains { declaredName($0) != nil } }
        let has = { (texts: [(name: String, source: String)], file: Int, suffix: String) in
            let lines = texts[file].source.split(separator: "\n").map(String.init)
            return moving.contains { path in lines.contains(where: opens(path, suffix)) }
        }
        let hasMember = { (texts: [(name: String, source: String)], file: Int) in
            moving.contains { path in
                blocks(in: texts[file].source, opening: opens(path, " {")).contains { block in
                    block.contains { $0.hasPrefix("    var ext") }
                }
            }
        }
        let left = hasMember(new, from)
        let joined = hasMember(old, into)
        let expected: [(Bool, String)] = [
            (nests, SyntaxModuleEditGen.nestingParent),
            (has(old, from, ": ") && has(new, into, ": "), SyntaxModuleEditGen.inFileConformance),
            (left, SyntaxModuleEditGen.extensionLeft),
            (joined, SyntaxModuleEditGen.extensionJoined),
            (left || joined, SyntaxModuleEditGen.extensionCrossed)
        ]
        return expected.filter { $0.0 != edit.labels.contains($0.1) }.map { "\($0.1): \($0.0)" }
    }
}
