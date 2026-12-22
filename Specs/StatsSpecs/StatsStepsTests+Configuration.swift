/// Failing scenarios about the configuration.
extension StatsStepsTests {
    /// A configuration that sets one limit, read.
    private static let read = """
            Given the configuration:
              \"\"\"
              signals:
                hotspot:
                  threshold: 5
              \"\"\"
            When SwiftStats reads the configuration

        """

    /// The failing scenarios.
    static let failingForConfiguration: [FailingCase] = [
        FailingCase(
            "a table with no values",
            read + """
                Then the limits include:
                  | key                       |
                  | signals.hotspot.threshold |

            """,
            failsAt: "the limits include:",
            saying: "no column that says anything about its rows"
        ),
        FailingCase(
            "a table with no limits",
            read + """
                Then the limits include:
                  | key | value |

            """,
            failsAt: "the limits include:",
            saying: "The table has no rows"
        ),
        FailingCase(
            "one wrong value in the whole list",
            read + """
                Then the limits are exactly:
                  | key                                     | value |
                  | signals.hotspot.threshold               | 10    |
                  | signals.bug-prone.threshold             | 10    |
                  | signals.clone-hotspot.threshold         | 10    |
                  | signals.weak-tests.coverage             | 80    |
                  | signals.weak-tests.score                | 50    |
                  | signals.weak-tests.mutants              | 3     |
                  | signals.genuinely-under-tested.coverage | 20    |
                  | signals.genuinely-under-tested.score    | 20    |
                  | signals.genuinely-under-tested.mutants  | 3     |
                  | signals.genuinely-under-tested.ratio    | unset |
                  | signals.uneven-clone-mutation.high      | 80    |
                  | signals.uneven-clone-mutation.low       | 20    |
                  | signals.uneven-clone-mutation.mutants   | 2     |
                  | signals.hidden-coupling.support         | 3     |
                  | signals.hidden-coupling.confidence      | 50    |

            """,
            failsAt: "the limits are exactly:",
            saying: "+ | signals.hotspot.threshold               | 5     |"
        ),
        FailingCase(
            "a wrong limit",
            read + """
                Then the limits include:
                  | key                       | value |
                  | signals.hotspot.threshold | 10    |

            """,
            failsAt: "the limits include:",
            saying: "+ | signals.hotspot.threshold | 5     |"
        ),
        FailingCase(
            "a limit no signal takes",
            read + """
                Then the limits include:
                  | key                   | value |
                  | signals.hotspot.score | 5     |

            """,
            failsAt: "the limits include:",
            saying: "No signal takes the limit \"signals.hotspot.score\"."
        ),
        FailingCase(
            "limits left out of the whole list",
            read + """
                Then the limits are exactly:
                  | key                       | value |
                  | signals.hotspot.threshold | 5     |

            """,
            failsAt: "the limits are exactly:",
            saying: "+ | signals.bug-prone.threshold"
        ),
        FailingCase(
            "a configuration that is read, called refused",
            read + """
                Then the configuration is refused with "no"

            """,
            failsAt: "the configuration is refused",
            saying: "The configuration is read, not refused."
        ),
        FailingCase(
            "a refusal with the wrong reason",
            """
                Given the configuration:
                  \"\"\"
                  signals: 5
                  \"\"\"
                When SwiftStats reads the configuration
                Then the configuration is refused with "no"

            """,
            failsAt: "the configuration is refused",
            saying: "`signals` must be a mapping"
        ),
        FailingCase(
            "the limits of a configuration that is refused",
            """
                Given the configuration:
                  \"\"\"
                  signals: 5
                  \"\"\"
                When SwiftStats reads the configuration
                Then the limits include:
                  | key                       | value |
                  | signals.hotspot.threshold | 10    |

            """,
            failsAt: "the limits include:",
            saying: "The configuration is refused"
        )
    ]
}
