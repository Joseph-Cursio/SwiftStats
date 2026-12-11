//
//  IndexStoreSamples+Edges.swift
//  SwiftStatsCoreTests
//
//  The hand-made index block's M7b lists (M7b design §5.4): three type
//  edges, `Hidden` referring to `Finder` at a plain site, `Finder` to
//  `Hidden` implicitly too, through a qualifier and a member, and a
//  function's container to the file-scoped `Hidden` from another target
//  through an enum case; and three system modules, two of the library's
//  and the tests' one.
//

extension IndexStoreSamples {
    /// The `typeEdges` and `systemModules` members of the hand-made index
    /// block, as `indexJSON` holds them.
    static let edgesJSON = """
        "typeEdges": [
           {"ordinal": 0, "to": {"usr": "s:3Lib6FinderL_V", "module": "Lib", "typePath": "Finder"},
            "from": {"usr": "s:3Lib6Hidden", "module": "Lib", "typePath": "Hidden",
                     "typeFile": "Sources/Lib/Lib.swift"},
            "mask": ["edge", "sameTarget", "ownerTarget", "typeMention", "sitePlain"],
            "file": "Sources/Lib/Lib.swift", "line": 9, "column": 5},
           {"ordinal": 1,
            "to": {"usr": "s:3Lib6Hidden", "module": "Lib", "typePath": "Hidden", "typeFile": "Sources/Lib/Lib.swift"},
            "from": {"usr": "s:3Lib6FinderL_V", "module": "Lib", "typePath": "Finder"},
            "mask": ["edge", "sameTarget", "ownerTarget", "implicit", "typeMention", "siteQualifier", "member"],
            "file": "Sources/Lib/Lib.swift", "line": 12, "column": 17},
           {"ordinal": 2,
            "to": {"usr": "s:3Lib6Hidden", "module": "Lib", "typePath": "Hidden", "typeFile": "Sources/Lib/Lib.swift"},
            "fromContainer": "record:Lib::func one() -> Int", "mask": ["otherTarget", "memberCase"],
            "file": "Sources/Lib/Lib.swift", "line": 2, "column": 3}],
        "systemModules": [
           {"module": "Lib", "systemModule": "Foundation"}, {"module": "Lib", "systemModule": "Swift"},
           {"module": "LibTests", "systemModule": "XCTest"}]
        """
}
