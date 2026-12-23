//
//  TypeAliasIndex.swift
//  SwiftStatsCore
//
//  The typealiases a property test can name a type by (PRD §7.11): those of
//  the production targets, and its own test target's, a `private` or
//  `fileprivate` one only in its file. Aliases and types are by simple
//  name, without backticks and generic arguments.
//

import SwiftSyntax

/// A package's typealiases.
struct TypeAliasIndex {
    /// Collects the typealiases declared outside function bodies.
    private final class Finder: SyntaxVisitor {
        /// The declarations found.
        var found: [TypeAliasDeclSyntax] = []

        override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
            found.append(node)
            return .skipChildren
        }

        override func visit(_: CodeBlockSyntax) -> SyntaxVisitorContinueKind {
            .skipChildren
        }

        override func visit(_: AccessorBlockSyntax) -> SyntaxVisitorContinueKind {
            .skipChildren
        }

        override func visit(_: InitializerClauseSyntax) -> SyntaxVisitorContinueKind {
            .skipChildren
        }

        deinit {
            // Nothing to release.
        }
    }

    /// One declaration.
    private struct Entry {
        /// The type it names.
        let type: String
        /// The test target that declares it; nil for a production target.
        let testModule: String?
        /// Its file, when it is visible only there.
        let scopedFile: String?
    }

    /// The names of the production targets' aliases, those of function types
    /// among them.
    private(set) var productionNames: Set<String> = []
    /// The declarations of each alias.
    private var entries: [String: [Entry]] = [:]
    /// The aliases of each type.
    private var byType: [String: Set<String>] = [:]

    /// The typealiases of the parsed files of `measured`.
    init(measured: ScanMeasurements) {
        let testModules = Set(measured.tests.map(\.module))
        for (module, file) in measured.parsed {
            let finder = Finder(viewMode: .sourceAccurate)
            finder.walk(file.tree)
            for alias in finder.found {
                if testModules.contains(module) == false {
                    productionNames.insert(CallSignature.name(of: alias.name))
                }
                guard let type = CallReferenceBuilder.path(of: alias.initializer.value).last else {
                    continue
                }
                let isFileScoped = alias.modifiers.contains { modifier in
                    [.keyword(.private), .keyword(.fileprivate)].contains(modifier.name.tokenKind)
                }
                byType[type, default: []].insert(CallSignature.name(of: alias.name))
                entries[CallSignature.name(of: alias.name), default: []].append(Entry(
                    type: type,
                    testModule: testModules.contains(module) ? module : nil,
                    scopedFile: isFileScoped ? file.path : nil
                ))
            }
        }
    }

    /// Whether `alias`, written in the file at `path` of the test target
    /// `module`, names the type called `type`.
    func names(_ type: String, as alias: String, in path: String, of module: String) -> Bool {
        (entries[alias] ?? []).contains { entry in
            entry.type == type
                && (entry.testModule == nil || entry.testModule == module)
                && (entry.scopedFile == nil || entry.scopedFile == path)
        }
    }

    /// The aliases of the type called `type` in the file at `path` of the
    /// test target `module`.
    func aliases(of type: String, in path: String, of module: String) -> Set<String> {
        (byType[type] ?? []).filter { names(type, as: $0, in: path, of: module) }
    }
}
