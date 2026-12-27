/// Failing scenarios about the build's output.
extension StatsStepsTests {
    /// A warning and a line that only starts like one, read.
    private static let read = """
            Given the build's standard error:
              \"\"\"
              /pkg/A.swift:1:2: warning: never used [pbd_never_used]
              warning: 'pkg': a command
              \"\"\"
            When SwiftStats reads the build's output

        """

    /// The failing scenarios.
    static let failingForDiagnostics: [FailingCase] = [
        FailingCase(
            "a time given to another function",
            """
                Given the file Sources/Kit/Kit.swift of module Kit:
                  \"\"\"
                  func one() {}
                  \"\"\"
                And the build's standard error:
                  \"\"\"
                  2.00ms\t/pkg/Sources/Kit/Kit.swift:1:6\tglobal function one
                  \"\"\"
                When SwiftStats reads the build's output
                Then the type-check times go to:
                  | owner           | milliseconds |
                  | Kit::func two() | 2            |

            """,
            failsAt: "the type-check times go to:",
            saying: "+ | Kit::func one() | 2            |"
        ),
        FailingCase(
            "a wrong severity",
            read + """
                Then the diagnostics are:
                  | place            | severity |
                  | /pkg/A.swift:1:2 | error |

            """,
            failsAt: "the diagnostics are:",
            saying: "| warning"
        ),
        FailingCase(
            "a wrong ID",
            read + """
                Then the diagnostics are:
                  | place            | ID |
                  | /pkg/A.swift:1:2 | some_id |

            """,
            failsAt: "the diagnostics are:",
            saying: "| pbd_never_used |"
        ),
        FailingCase(
            "an origin where there is none",
            read + """
                Then the diagnostics are:
                  | place            | origin |
                  | /pkg/A.swift:1:2 | /pkg/A.swift:1:1 |

            """,
            failsAt: "the diagnostics are:",
            saying: "the rows differ"
        ),
        FailingCase(
            "a compiler warning with a wrong rule",
            read + """
                Then the compiler warnings are:
                  | place       | rule |
                  | A.swift:1:2 | unidentified |

            """,
            failsAt: "the compiler warnings are:",
            saying: "| pbd_never_used"
        ),
        FailingCase(
            "a compiler warning with a group it hasn't",
            read + """
                Then the compiler warnings are:
                  | place       | group |
                  | A.swift:1:2 | NoUsage |

            """,
            failsAt: "the compiler warnings are:",
            saying: "the rows differ"
        ),
        FailingCase(
            "a compiler warning with a wrong message",
            read + """
                Then the compiler warnings are:
                  | place       | message |
                  | A.swift:1:2 | unused |

            """,
            failsAt: "the compiler warnings are:",
            saying: "| never used |"
        ),
        FailingCase(
            "a compiler warning left out",
            read + """
                Then the compiler warnings are:
                  | place | rule |

            """,
            failsAt: "the compiler warnings are:",
            saying: "+ | A.swift:1:2 | pbd_never_used |"
        ),
        FailingCase(
            "a warning wrongly called dropped",
            read + """
                Then 1 warnings are dropped and 0 are unmapped

            """,
            failsAt: "1 warnings are dropped",
            saying: "actual:   [\"0\", \"0\"]"
        ),
        FailingCase(
            "a wrong message",
            read + """
                Then the diagnostics are:
                  | place            | message |
                  | /pkg/A.swift:1:2 | unused  |

            """,
            failsAt: "the diagnostics are:",
            saying: "+ | /pkg/A.swift:1:2 | never used |"
        ),
        FailingCase(
            "a group where there is none",
            read + """
                Then the diagnostics are:
                  | place            | group   |
                  | /pkg/A.swift:1:2 | NoUsage |

            """,
            failsAt: "the diagnostics are:",
            saying: "the rows differ"
        ),
        FailingCase(
            "no diagnostics where there is one",
            read + """
                Then there are no diagnostics

            """,
            failsAt: "there are no diagnostics",
            saying: "+ | /pkg/A.swift:1:2 |"
        ),
        FailingCase(
            "a wrong count of other warnings",
            read + """
                Then 0 other warning lines are counted

            """,
            failsAt: "0 other warning lines",
            saying: "actual:   1"
        ),
        FailingCase(
            "diagnostics asked for before anything was read",
            """
                Then there are no diagnostics

            """,
            failsAt: "there are no diagnostics",
            saying: "the When step this needs comes before it"
        )
    ]
}
