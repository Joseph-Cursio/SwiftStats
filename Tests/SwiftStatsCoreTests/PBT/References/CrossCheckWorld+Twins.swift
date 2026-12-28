//
//  CrossCheckWorld+Twins.swift
//  SwiftStatsCoreTests
//
//  Declarations that crowd a type of a `CrossCheckWorld`: an extension and
//  another type on its line, an extension of its own under an `#if`, and a
//  type nested in such an extension.
//

@testable import SwiftStatsCore

extension CrossCheckWorld {
    /// How far apart the declarations on a full line start.
    private static let crowdedStep = 30

    /// Puts an extension of `label`'s type and a type of another name on
    /// the type's first line, both under an `#if`.
    mutating func crowdLine(of label: String) {
        guard let record = record(of: label) else {
            return
        }
        let names = [Self.path(of: label), Self.path(of: fresh("Mate", in: record.module))]
        for (place, name) in names.enumerated() {
            let column = (place + 1) * Self.crowdedStep
            let start = SourcePosition(line: record.range.start.line, column: column)
            records.append(
                CrossCheckFacts.TypeRecord(
                    module: record.module,
                    name: name,
                    file: record.file,
                    isExtension: name == record.name,
                    isLocal: false,
                    range: SourceSpan(start: start, end: SourcePosition(line: start.line, column: column + 1)),
                    hasIfConfig: true
                )
            )
        }
    }

    /// Adds an extension of `label`'s type under an `#if`, in a file of its
    /// own.
    mutating func addConditionalExtension(of label: String) {
        let module = Self.module(of: label)
        let path = Self.path(of: label)
        let file = "Sources/\(module)/\(path)+Debug.swift"
        addExtension(of: path, in: module, file: file, range: nextBlock(in: file))
        if let added = records.popLast() {
            records.append(Self.conditional(added))
        }
    }

    /// Adds the type `name`, nested in an extension of `label`'s type that is
    /// under an `#if` and spells the type with its module's name, as its
    /// record and the nested type's say. A type under no `#if` is before it
    /// on the one line. Only the syntax side has the nested type. Gives its
    /// label.
    mutating func addConditionalNested(_ name: String, in label: String) -> String {
        let module = Self.module(of: label)
        let spelled = "\(module).\(Self.path(of: label))"
        let file = "Sources/\(module)/\(Self.path(of: label))+Debug.swift"
        let line = nextBlock(in: file).start.line
        declare(fresh("Mate", in: module), file: file, range: Self.columns(1, count: Self.block - 1, on: line))
        let range = Self.columns(1 + Self.block, count: Self.block - 1, on: line)
        addExtension(of: spelled, in: module, file: file, range: range)
        if let around = records.popLast() {
            let own = CrossCheckFacts.TypeRecord(
                module: module,
                name: "\(spelled).\(name)",
                file: file,
                isExtension: false,
                isLocal: false,
                range: Self.columns(range.start.column + Self.innerBlock, count: Self.innerBlock, on: line),
                hasIfConfig: true
            )
            records += [Self.conditional(around), own]
        }
        let nested = "\(label).\(name)"
        addSyntaxType(nested, localTo: "", file: file, line: line)
        return nested
    }

    /// The record of the declaration `label`'s first syntax type has.
    func record(of label: String) -> CrossCheckFacts.TypeRecord? {
        let file = syntaxTypes.first { self.label(of: $0.identity) == label }?.file
        return records.first { record in
            record.module == Self.module(of: label) && record.name == Self.path(of: label)
                && record.file == file && record.isExtension == false
        }
    }
}
