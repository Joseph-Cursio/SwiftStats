//
//  SyntaxDraftModuleModelTests+Implicit.swift
//  SwiftStatsCoreTests
//
//  The module reference's self-test for the implicit import, the case
//  added to `SyntaxDraftModel+Modules` with the generator's `implicit`
//  import: a hand-worked draft whose `_Concurrency` import is a pair and
//  no `ceAll` (Spec §10.1, §10.2). `pairsReadTheText` reads its pairs
//  from its text too.
//

import Testing

extension SyntaxDraftModuleModelTests {
    /// The implicit draft: an import of `_Concurrency` is a pair, listed
    /// after `Foundation` by its bytes (`F` before `_`), and left out of
    /// `ceAll`, which `Foundation` alone makes 1; neither is in
    /// `cePackage`, so Alpha's instability is 0.
    @Test
    func implicitDraftModules() {
        let model = SyntaxDraftModel.modules(of: Self.implicit())
        // Each pair one plain declaration in one file.
        let named = [("Alpha", "Foundation"), ("Alpha", "_Concurrency"), ("Beta", "Alpha")]
        let expected = named.map { importer, imported in
            SyntaxDraftModel.ImportPair(
                importer: importer,
                imported: imported,
                facts: 1,
                conditionalFacts: 0,
                exportedFacts: 0,
                conditions: [],
                files: 1
            )
        }
        #expect(model.pairs == expected, "\(model.pairs)")
        Self.expectValues(model, [
            Self.values([1, 0, 1, 0], bits: 0, pairs: 2),
            Self.values([1, 1, 0, 0], bits: Self.one, pairs: 1),
            Self.values([0, 0, 0, 0], bits: nil, pairs: 0)
        ])
    }
}
