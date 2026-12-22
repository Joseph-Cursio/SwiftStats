//
//  DeadCodeDropped.swift
//  SwiftStatsCore
//
//  The entries of one outskirts run that aren't production code, by class
//  (M7, design §5.3): counted, never mapped to records or counted in a
//  metric. A report stored before `borrow` and `mutate` accessors were left
//  out has no `accessor` count, and reads as none.
//

/// One run's entries left out of the mapping, by class.
public struct DeadCodeDropped: Codable, Hashable, Sendable {
    /// `borrow` and `mutate` accessors, listed as methods.
    public let accessor: Int
    /// Under the build directory.
    public let build: Int
    /// In a file that changed during the scan.
    public let fileChanged: Int
    /// Local variables.
    public let local: Int
    /// Outside the package root.
    public let outsideRoot: Int
    /// In a test target.
    public let test: Int
    /// In the root, in a file the scan didn't parse.
    public let unscanned: Int

    /// Creates the counts. Fields are documented on their properties.
    public init(
        accessor: Int,
        build: Int,
        fileChanged: Int,
        local: Int,
        outsideRoot: Int,
        test: Int,
        unscanned: Int
    ) {
        self.accessor = accessor
        self.build = build
        self.fileChanged = fileChanged
        self.local = local
        self.outsideRoot = outsideRoot
        self.test = test
        self.unscanned = unscanned
    }

    /// Reads the counts; `accessor` is 0 when it is missing.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            accessor: try container.decodeIfPresent(Int.self, forKey: .accessor) ?? 0,
            build: try container.decode(Int.self, forKey: .build),
            fileChanged: try container.decode(Int.self, forKey: .fileChanged),
            local: try container.decode(Int.self, forKey: .local),
            outsideRoot: try container.decode(Int.self, forKey: .outsideRoot),
            test: try container.decode(Int.self, forKey: .test),
            unscanned: try container.decode(Int.self, forKey: .unscanned)
        )
    }

    /// The counts of `classes`, one per entry.
    init(_ classes: [PeripheryEntryClass]) {
        self.init(
            accessor: classes.count { $0 == .accessor },
            build: classes.count { $0 == .build },
            fileChanged: classes.count { $0 == .fileChanged },
            local: classes.count { $0 == .local },
            outsideRoot: classes.count { $0 == .outsideRoot },
            test: classes.count { $0 == .test },
            unscanned: classes.count { $0 == .unscanned }
        )
    }
}
