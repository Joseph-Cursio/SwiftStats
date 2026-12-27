//
//  CrossCheckWorld+Building.swift
//  SwiftStatsCoreTests
//
//  Builds a `CrossCheckWorld`: its targets, types, agreed edges and agreed
//  imports. Nothing here makes the two sides differ.
//
//  Places are made up but never contradict each other. Each type that isn't
//  nested has a block of lines of its own in its file, and a nested type a
//  part of its parent's block, so a record's range holds what is declared in
//  the type.
//

@testable import SwiftStatsCore

extension CrossCheckWorld {
    /// The lines of a type that isn't nested.
    static let block = 100
    /// The lines of a nested type.
    static let innerBlock = 10
    /// The column a record ends at.
    static let lastColumn = 80
    /// The references an agreed edge or a plain one-sided one has.
    static let referenceCount = 2

    /// A span over whole lines.
    static func lines(from first: Int, count: Int) -> SourceSpan {
        SourceSpan(
            start: SourcePosition(line: first, column: 1),
            end: SourcePosition(line: first + count - 1, column: lastColumn)
        )
    }

    /// The identity `label` names, local to `localTo` (empty for none).
    static func identity(_ label: String, localTo: String) -> SyntaxTypeIdentity {
        SyntaxTypeIdentity(
            module: module(of: label),
            typePath: path(of: label),
            typeFile: typeFile(of: label),
            kindClass: label.hasSuffix("+") ? .group : .nominal,
            localTo: localTo
        )
    }

    /// The file `label`'s type is declared in: its own when it is
    /// file-scoped, else one named after its family.
    static func file(of label: String) -> String {
        let own = typeFile(of: label)
        return own.isEmpty ? "Sources/\(module(of: label))/\(family(of: label)).swift" : own
    }

    /// Adds a production target.
    mutating func addTarget(_ name: String) {
        targets.append(CrossCheckFacts.Target(name: name, isTest: false, isPlugin: false))
    }

    /// Adds a test target.
    mutating func addTestTarget(_ name: String) {
        targets.append(CrossCheckFacts.Target(name: name, isTest: true, isPlugin: false))
    }

    /// Adds a plugin target, whose types M7 doesn't read.
    mutating func addPluginTarget(_ name: String) {
        targets.append(CrossCheckFacts.Target(name: name, isTest: false, isPlugin: true))
    }

    /// Declares the type `label`, held by both sides, or by the syntax side
    /// alone in a test or plugin target.
    mutating func declare(_ label: String) {
        let file = Self.file(of: label)
        addRecord(label, file: file, range: nextRange(for: label, in: file))
        hold(label)
    }

    /// Declares the type `label` over `range` of `file`.
    mutating func declare(_ label: String, file: String, range: SourceSpan) {
        addRecord(label, file: file, range: range)
        hold(label)
    }

    /// Gives `label` a USR, unless its target is a test or plugin target.
    private mutating func hold(_ label: String) {
        let module = Self.module(of: label)
        if targets.contains(where: { $0.name == module && ($0.isTest || $0.isPlugin) }) == false {
            addNode(label)
        }
    }

    /// Adds the type record and the syntax type of the nominal `label`.
    private mutating func addRecord(_ label: String, file: String, range: SourceSpan) {
        records.append(
            CrossCheckFacts.TypeRecord(
                module: Self.module(of: label),
                name: Self.path(of: label),
                file: file,
                isExtension: false,
                isLocal: false,
                range: range,
                hasIfConfig: false
            )
        )
        addSyntaxType(label, localTo: "", file: file, line: range.start.line)
    }

    /// Adds a syntax type of `label`.
    mutating func addSyntaxType(_ label: String, localTo: String, file: String, line: Int) {
        let module = Self.module(of: label)
        syntaxTypes.append(
            CrossCheckFacts.SyntaxType(
                identity: Self.identity(label, localTo: localTo),
                isTest: targets.contains { $0.name == module && $0.isTest },
                file: file,
                line: line
            )
        )
    }

    /// Adds a USR of `label`, distinct from any it has.
    mutating func addNode(_ label: String) {
        let count = indexNodes.count { $0.label == label }
        indexNodes.append(
            IndexNode(usr: "s:\(label)#\(count)", identity: Self.identity(label, localTo: ""), label: label)
        )
    }

    /// Lines for `label` in `file` that no other type has: part of its
    /// parent's when it is nested in a type of the file, else a new block.
    func nextRange(for label: String, in file: String) -> SourceSpan {
        let module = Self.module(of: label)
        let path = Self.path(of: label)
        let here = records.filter { $0.module == module && $0.file == file }
        let parents = here.filter { path.hasPrefix($0.name + ".") && $0.isLocal == false }
        guard let parent = parents.max(by: { $0.name.count < $1.name.count }) else {
            return nextBlock(in: file)
        }
        let siblings = here.count { $0.range != parent.range && parent.range.contains($0.range) }
        return Self.lines(from: parent.range.start.line + 1 + siblings * Self.innerBlock, count: Self.innerBlock - 1)
    }

    /// A block of lines after every record of `file`.
    func nextBlock(in file: String) -> SourceSpan {
        let last = records.filter { $0.file == file }.map(\.range.end.line).max() ?? 0
        return Self.lines(from: last + 1, count: Self.block)
    }

    /// `name` in `module`, with a number after it when a type has the name.
    func fresh(_ name: String, in module: String) -> String {
        let taken = Set(records.filter { $0.module == module }.map(\.name))
        let names = (1...records.count + 1).lazy.map { "\(name)\($0)" }
        let isFree = taken.contains(name) == false
        return "\(module)/" + (isFree ? name : names.first { taken.contains($0) == false } ?? name)
    }

    /// Adds the edge from `source` to `target` to both sides.
    mutating func agree(_ source: String, _ target: String) {
        addSyntaxEdge(source, target)
        refer(source, target, from: Self.module(of: source), by: Self.plain)
    }

    /// Adds the import of `imported` by `importer` to both sides.
    mutating func agreeImport(_ importer: String, _ imported: String) {
        addImport(importer, imported)
        addModuleEdge(importer, imported, files: 1)
    }

    /// Adds the syntax side's import of `imported`, unless it has it.
    mutating func addImport(_ importer: String, _ imported: String) {
        guard imports.contains(where: { $0.fromModule == importer && $0.toModule == imported }) == false else {
            return
        }
        imports.append(
            SyntaxModuleEdge(
                fromModule: importer,
                toModule: imported,
                facts: Self.referenceCount,
                conditionalFacts: 0,
                exportedFacts: 0,
                conditions: [],
                files: 1
            )
        )
    }

    /// Adds M7's edge from `importer` to `imported`: to a target of the
    /// scan or a target with no Swift source (named as one) a package edge.
    mutating func addModuleEdge(_ importer: String, _ imported: String, files: Int) {
        let isPackage = targets.contains { $0.name == imported } || imported == Self.targetWithoutSwift
        moduleEdges.append(
            IndexModuleEdge(
                fromModule: importer,
                toModule: imported,
                kind: isPackage ? .package : .dependency,
                references: isPackage ? 1 : nil,
                files: files
            )
        )
    }
}
