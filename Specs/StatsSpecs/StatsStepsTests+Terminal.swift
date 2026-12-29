import Foundation
import Gherkin
import Testing

/// Failing scenarios about what `swiftstats` prints in a terminal.
extension StatsStepsTests {
    /// A package with two hotspots, scanned.
    private static let scanned = """
            Given the file Sources/Kit/Kit.swift of module Kit:
              \"""swift
              func parse(_ isOpen: Bool, _ isLast: Bool) {
                  if isOpen {
                      if isLast { print("last") }
                  }
              }
              func format(_ isOpen: Bool) {
                  if isOpen { print("open") }
              }
              \"""
            And "swiftstats scan" is run in a terminal

        """

    /// The same, and its hotspots printed.
    private static let printed = scanned + """
            When "swiftstats top hotspot" is run in a terminal

        """

    /// The failing scenarios.
    static let failingForTerminal: [FailingCase] = failingCommands + failingTables + failingValues

    /// Those about commands and errors.
    private static let failingCommands: [FailingCase] = [
        FailingCase(
            "another program",
            """
                When "rm -r Sources" is run in a terminal

            """,
            failsAt: "\"rm -r Sources\"",
            saying: "doesn't start with swiftstats"
        ),
        FailingCase(
            "a package elsewhere",
            """
                When "swiftstats scan ../other" is run in a terminal

            """,
            failsAt: "\"swiftstats scan ../other\"",
            saying: "\"../other\" may lead out of the package's folder"
        ),
        FailingCase(
            "a path elsewhere in an option",
            """
                When "swiftstats report --output=/tmp/report.md" is run in a terminal

            """,
            failsAt: "\"swiftstats report --output",
            saying: "may lead out of the package's folder"
        ),
        FailingCase(
            "nothing was run",
            """
                Then the exit code is 0

            """,
            failsAt: "the exit code",
            saying: "yet"
        ),
        FailingCase(
            "the wrong exit code",
            totalFile + """
                When "swiftstats report" is run in a terminal
                Then the exit code is 0

            """,
            failsAt: "the exit code",
            saying: "The exit code is 1, not 0"
        ),
        FailingCase(
            "an error where there is none",
            printed + """
                Then the error is "no such list"

            """,
            failsAt: "the error is",
            saying: "no such list"
        ),
        FailingCase(
            "a list without all its lists",
            totalFile + """
                When "swiftstats top hotspots" is run in a terminal
                Then the error lists:
                  | hotspot |

            """,
            failsAt: "the error lists",
            saying: "bug-prone"
        ),
        FailingCase(
            "part of a line",
            totalFile + """
                When "swiftstats backfill --every 1" is run in a terminal
                Then it says "Backfill of 1 commit"

            """,
            failsAt: "it says",
            saying: "1 scanned"
        ),
        FailingCase(
            "a warning that isn't given",
            printed + """
                Then it warns of "swiftlint"

            """,
            failsAt: "it warns of",
            saying: "No warning mentions \"swiftlint\""
        )
    ]

    /// Those about sections and tables.
    private static let failingTables: [FailingCase] = [
        FailingCase(
            "a section that isn't there",
            printed + """
                Then the table under "Cold spots" has 0 rows

            """,
            failsAt: "the table under",
            saying: "0 sections called \"Cold spots\""
        ),
        FailingCase(
            "a section without a table",
            scanned + """
                When "swiftstats report" is run in a terminal
                Then the table under "Weak tests" has 0 rows

            """,
            failsAt: "the table under",
            saying: "0 tables under \"Weak tests\""
        ),
        FailingCase(
            "a column that isn't there",
            printed + """
                Then the table under "Hotspots" is:
                  | Function | Points |
                  | parse    | 3      |

            """,
            failsAt: "the table under",
            saying: "has no column \"Points\". It has #, Function, Score"
        ),
        FailingCase(
            "a row too few",
            printed + """
                Then the table under "Hotspots" is:
                  | Function | Score |
                  | parse    | 3     |

            """,
            failsAt: "the table under",
            saying: "format"
        ),
        FailingCase(
            "rows in the wrong order",
            printed + """
                Then the table under "Hotspots" is:
                  | Function | Score |
                  | format   | 1     |
                  | parse    | 3     |

            """,
            failsAt: "the table under",
            saying: "the rows differ"
        ),
        FailingCase(
            "an included row that isn't there",
            printed + """
                Then the table under "Hotspots" includes:
                  | Function | Score |
                  | render   | 3     |

            """,
            failsAt: "the table under",
            saying: "render"
        ),
        FailingCase(
            "the wrong number of rows",
            printed + """
                Then the table under "Hotspots" has 3 rows

            """,
            failsAt: "the table under",
            saying: "2"
        ),
        FailingCase(
            "another row about a function",
            totalFile + """
                And the package's commits:
                  | day | subject     | adds a line to |
                  | 0   | Add a total |                |
                  | 1   | Print more  | total          |
                When "swiftstats diff HEAD~1" is run in a terminal
                Then the rows about functions under "Worse" are:
                  | Where | Metric    |
                  | total | cognitive |

            """,
            failsAt: "the rows about functions",
            saying: "strippedLines"
        ),
        FailingCase(
            "another row about an initialiser",
            """
                Given the file Sources/Kit/Kit.swift of module Kit:
                  \"""swift
                  func total() {
                      print("total")
                  }
                  struct Box {
                      init(_ isOpen: Bool) {}
                  }
                  \"""
                And the package's commits:
                  | day | subject     | adds a line to |
                  | 0   | Add a total |                |
                Given the file Sources/Kit/Kit.swift is changed to:
                  \"""swift
                  func total() {
                      print("total")
                  }
                  struct Box {
                      init(_ isOpen: Bool) { if isOpen { print("open") } }
                  }
                  \"""
                And the files are committed on day 1 as "Print more"
                When "swiftstats diff HEAD~1" is run in a terminal
                Then the rows about functions under "Worse" are:
                  | Where |
                  | total |

            """,
            failsAt: "the rows about functions",
            saying: "init"
        ),
        FailingCase(
            "two functions of one name",
            """
                Given the file Sources/Kit/Kit.swift of module Kit:
                  \"""swift
                  func parse(_ isOpen: Bool) { if isOpen {} }
                  func parse(_ isOpen: Bool, _ isLast: Bool) { if isOpen {} }
                  \"""
                And "swiftstats scan" is run in a terminal
                When "swiftstats top hotspot" is run in a terminal
                Then the table under "Hotspots" has 2 rows

            """,
            failsAt: "the table under",
            saying: "are called parse"
        )
    ]

    /// Those about lines and JSON.
    private static let failingValues: [FailingCase] = [
        FailingCase(
            "another first section",
            scanned + """
                When "swiftstats report" is run in a terminal
                Then the first section is "Hotspots"

            """,
            failsAt: "the first section",
            saying: "Signals"
        ),
        FailingCase(
            "part of what a section says",
            printed + """
                Then under "Hotspots" it says "2 members"

            """,
            failsAt: "under \"Hotspots\"",
            saying: "1 members of 2 ranked"
        ),
        FailingCase(
            "Markdown where JSON should be",
            printed + """
                Then the JSON it prints holds:
                  | path        | value   |
                  | signal.name | hotspot |

            """,
            failsAt: "the JSON",
            saying: "isn't JSON"
        ),
        FailingCase(
            "a value that isn't there",
            scanned + """
                When "swiftstats top hotspot --format json" is run in a terminal
                Then the JSON it prints holds:
                  | path                 | value |
                  | signal.items.2.score | 0     |

            """,
            failsAt: "the JSON",
            saying: "there is no \"2\""
        ),
        FailingCase(
            "another value",
            scanned + """
                When "swiftstats top hotspot --format json" is run in a terminal
                Then the JSON it prints holds:
                  | path                 | value |
                  | signal.items.0.score | 4     |

            """,
            failsAt: "the JSON",
            saying: "| signal.items.0.score | 3"
        ),
        FailingCase(
            "an object as a value",
            scanned + """
                When "swiftstats top hotspot --format json" is run in a terminal
                Then the JSON it prints holds:
                  | path   | value |
                  | signal | 1     |

            """,
            failsAt: "the JSON",
            saying: "holds other values"
        )
    ]

    @Test("a tool that crashes fails, and one that isn't built says where it was looked for")
    func aToolThatCrashesOrIsMissingFails() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("StatsSpecs-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let tool = folder.appendingPathComponent("tool")
        try Data("#!/bin/sh\necho \"Fatal error\" >&2\nkill -KILL $$\n".utf8).write(to: tool)

        // It can't be run yet.
        let missing = #expect(throws: StepFailure.self) { try BuiltTool.existing(tool) }
        #expect(missing?.message.contains("no program at \(tool.path)") == true)

        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool.path)
        let crash = #expect(throws: StepFailure.self) {
            try BuiltTool.run(BuiltTool.existing(tool), [], in: folder, environment: [:], logs: folder)
        }
        #expect(crash?.message.contains("crashed, with signal 9. It said:\nFatal error") == true)
    }
}
