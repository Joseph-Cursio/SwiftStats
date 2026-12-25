//
//  PackageScopes+Modules.swift
//  SwiftStatsCore
//
//  What a name means outside every type of a file: what only the file can
//  use, then what its module declares, then what the modules it imports, and
//  those they re-export, let it use.
//

/// Names outside every type.
extension PackageScopes {
    /// What the first name of `path` that isn't a module's means outside
    /// every type in `file`, and the names after it.
    func topLevel(path: [String], from file: ScopedFile) -> (found: [Declared], rest: [String]) {
        guard let first = path.first else {
            return ([], [])
        }
        let found = topLevel(first, from: file)
        let modules = modules(seenFrom: file)
        guard found.isEmpty, path.count > 1, first == file.module || modules.contains(first) else {
            return (found, Array(path.dropFirst()))
        }
        let own = first == file.module ? declared[DeclarationScope(file: file)]?[path[1]] ?? [] : []
        let qualified = own.isEmpty ? topLevel(path[1], in: reexported(from: [first]), from: file) : own
        return (qualified, Array(path.dropFirst().dropFirst()))
    }

    /// What `name` means outside every type in `file`.
    private func topLevel(_ name: String, from file: ScopedFile) -> [Declared] {
        if let own = declared[DeclarationScope(file: file)]?[name] {
            return own
        }
        let places = [[file.module], file.single[name] ?? [], reexported(from: file.whole), modules(seenFrom: file)]
        return places.lazy.map { topLevel(name, in: $0, from: file) }.first { $0.isEmpty == false } ?? []
    }

    /// What `name` is outside every type of `modules`, to `file`.
    private func topLevel(_ name: String, in modules: Set<String>, from file: ScopedFile) -> [Declared] {
        modules.sorted().flatMap { module in
            let own = declared[DeclarationScope(module: module, path: [])]?[name] ?? []
            return own.filter { $0.visibility.isVisible(from: file) }
        }
    }

    /// Whether `file` can use a member with the visibility `declared`: a
    /// file of its module must import the one that declares it, whatever
    /// type it is a member of.
    func canUse(_ declared: DeclarationVisibility, from file: ScopedFile) -> Bool {
        let module = declared.file.module
        return declared.isVisible(from: file)
            && (module == file.module || reexported(from: imports[file.module] ?? []).contains(module))
    }

    /// The modules `file` imports, with those they re-export.
    private func modules(seenFrom file: ScopedFile) -> Set<String> {
        reexported(from: file.imports)
    }

    /// `modules`, with those they re-export.
    private func reexported(from modules: Set<String>) -> Set<String> {
        var seen = modules
        var next = modules
        while next.isEmpty == false {
            next = Set(next.flatMap { exports[$0] ?? [] }).subtracting(seen)
            seen.formUnion(next)
        }
        return seen
    }
}
