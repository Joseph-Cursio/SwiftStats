Feature: The limits under signals:
  Each of SwiftStats' lists has a rule for what gets on it. Seven of the lists have limits that can be set under
  signals: in .swiftstats.yml; the other lists' rules are fixed. The limits are read when a report is made, so changing
  one needs no new scan. The exception is a hidden-coupling support below history.coupling.min_support (3 by default):
  a scan doesn't store pairs of functions under that, so it finds no more of them until that key is lowered too and the
  package is scanned again.

  Three lists are ranked (hotspot, bug-prone, clone-hotspot): each keeps the top share of its candidates, its threshold.
  The other four (weak-tests, genuinely-under-tested, uneven-clone-mutation, hidden-coupling) take limits of their own:
  a percent, the fewest of something, or a ratio. A value out of range is refused, naming its key, rather than read as
  something else.

  Docs/PRD.md §8 says what each list is and §10.1 what each limit means.

  Rule: A limit the configuration doesn't set has its default

    Scenario: Every limit there is, and its default
      When SwiftStats reads the configuration
      Then the limits are exactly:
        | key                                      | value |
        | signals.hotspot.threshold                | 10    |
        | signals.bug-prone.threshold              | 10    |
        | signals.clone-hotspot.threshold          | 10    |
        | signals.weak-tests.coverage              | 80    |
        | signals.weak-tests.score                 | 50    |
        | signals.weak-tests.mutants               | 3     |
        | signals.genuinely-under-tested.coverage  | 20    |
        | signals.genuinely-under-tested.score     | 20    |
        | signals.genuinely-under-tested.mutants   | 3     |
        | signals.genuinely-under-tested.ratio     | unset |
        | signals.uneven-clone-mutation.high       | 80    |
        | signals.uneven-clone-mutation.low        | 20    |
        | signals.uneven-clone-mutation.mutants    | 2     |
        | signals.hidden-coupling.support          | 3     |
        | signals.hidden-coupling.confidence       | 50    |

    Scenario: Setting some limits leaves the others alone
      Given the configuration:
        """yaml
        signals:
          hotspot:
            threshold: 5
          weak-tests:
            score: 62.5
          genuinely-under-tested:
            ratio: 0.25
        """
      When SwiftStats reads the configuration
      Then the limits include:
        | key                                      | value |
        | signals.hotspot.threshold                | 5     |
        | signals.bug-prone.threshold              | 10    |
        | signals.weak-tests.score                 | 62.5  |
        | signals.weak-tests.coverage              | 80    |
        | signals.genuinely-under-tested.ratio     | 0.25  |
        | signals.genuinely-under-tested.score     | 20    |

    Scenario: A limit left empty is as good as not there
      Given the configuration:
        """yaml
        signals:
          hotspot:
            threshold:
          weak-tests:
        """
      When SwiftStats reads the configuration
      Then the limits include:
        | key                         | value |
        | signals.hotspot.threshold   | 10    |
        | signals.weak-tests.coverage | 80    |

  Rule: Each kind of limit has its range

    Scenario Outline: signals.<signal>.<limit> can be <value>
      Given the configuration:
        """yaml
        signals:
          <signal>:
            <limit>: <value>
        """
      When SwiftStats reads the configuration
      Then the limits include:
        | key                      | value   |
        | signals.<signal>.<limit> | <value> |

      Examples: A share of candidates, above 0 and at most 100
        | signal        | limit     | value |
        | hotspot       | threshold | 0.5   |
        | bug-prone     | threshold | 25    |
        | clone-hotspot | threshold | 100   |

      Examples: A percent, 0 to 100
        | signal                 | limit      | value |
        | weak-tests             | coverage   | 0     |
        | weak-tests             | score      | 100   |
        | genuinely-under-tested | coverage   | 12.5  |
        | hidden-coupling        | confidence | 100   |

      Examples: A count, 1 to a million
        | signal                | limit   | value   |
        | weak-tests            | mutants | 1       |
        | uneven-clone-mutation | mutants | 1000000 |
        | hidden-coupling       | support | 4       |

      Examples: A ratio, above 0
        | signal                 | limit | value |
        | genuinely-under-tested | ratio | 0.01  |
        | genuinely-under-tested | ratio | 3     |

    Scenario Outline: A number can be written as <written>
      Given the configuration:
        """yaml
        signals:
          weak-tests:
            score: <written>
        """
      When SwiftStats reads the configuration
      Then the limits include:
        | key                      | value   |
        | signals.weak-tests.score | <value> |

      Examples:
        | written | value |
        | "62.5"  | 62.5  |
        | 3e1     | 30    |

    Scenario Outline: signals.<signal>.<limit> can't be <value>
      Given the configuration:
        """yaml
        signals:
          <signal>:
            <limit>: <value>
        """
      When SwiftStats reads the configuration
      Then the configuration is refused with "`signals.<signal>.<limit>` must be <range>"

      Examples: A share of candidates
        | signal        | limit     | value | range                   |
        | hotspot       | threshold | 0     | a percent in (0, 100]   |
        | bug-prone     | threshold | 100.5 | a percent in (0, 100]   |
        | clone-hotspot | threshold | 10%   | a percent in (0, 100]   |

      Examples: A percent
        | signal                 | limit      | value | range                   |
        | weak-tests             | coverage   | -1    | a percent from 0 to 100 |
        | weak-tests             | score      | 100.1 | a percent from 0 to 100 |
        | genuinely-under-tested | coverage   | half  | a percent from 0 to 100 |
        | uneven-clone-mutation  | high       | 80%   | a percent from 0 to 100 |
        | hidden-coupling        | confidence | [50]  | a percent from 0 to 100 |

      Examples: A count
        | signal                | limit   | value   | range                               |
        | weak-tests            | mutants | 0       | a whole number from 1 to 1000000    |
        | uneven-clone-mutation | mutants | 1000001 | a whole number from 1 to 1000000    |
        | hidden-coupling       | support | 2.5     | a whole number from 1 to 1000000    |
        | hidden-coupling       | support | 3e1     | a whole number from 1 to 1000000    |

      Examples: A ratio
        | signal                 | limit | value | range            |
        | genuinely-under-tested | ratio | 0     | a number above 0 |
        | genuinely-under-tested | ratio | -0.5  | a number above 0 |

    Scenario Outline: With <first> and <second> both out of range, the error names <named>
      Only one key is named, the same one every time: the ranked lists' first, then the others', each by name. The order
      in the file doesn't matter.

      Given the configuration:
        """yaml
        signals:
          <first>:
            <limit>: 0
          <second>:
            <other limit>: 0
        """
      When SwiftStats reads the configuration
      Then the configuration is refused with "`signals.<named>` must be <range>"

      Examples:
        | first           | limit     | second          | other limit | named                   | range                            |
        | hotspot         | threshold | bug-prone       | threshold   | bug-prone.threshold     | a percent in (0, 100]            |
        | clone-hotspot   | threshold | bug-prone       | threshold   | bug-prone.threshold     | a percent in (0, 100]            |
        | hotspot         | threshold | clone-hotspot   | threshold   | clone-hotspot.threshold | a percent in (0, 100]            |
        | hidden-coupling | support   | hotspot         | threshold   | hotspot.threshold       | a percent in (0, 100]            |
        | weak-tests      | mutants   | hidden-coupling | support     | hidden-coupling.support | a whole number from 1 to 1000000 |

  Rule: Uneven clone mutation's high limit is above its low one

    One copy's score must be at least high and another's at most low, so the two can't meet.

    Scenario Outline: high <high> and low <low> are refused
      Given the configuration:
        """yaml
        signals:
          uneven-clone-mutation:
            high: <high>
            low: <low>
        """
      When SwiftStats reads the configuration
      Then the configuration is refused with "`signals.uneven-clone-mutation.high` must be above `signals.uneven-clone-mutation.low`"

      Examples:
        | high | low |
        | 40   | 60  |
        | 50   | 50  |

    Scenario: A high limit below the default low one
      Given the configuration:
        """yaml
        signals:
          uneven-clone-mutation:
            high: 15
        """
      When SwiftStats reads the configuration
      Then the configuration is refused with "`signals.uneven-clone-mutation.high` must be above `signals.uneven-clone-mutation.low`"

  Rule: A key SwiftStats doesn't know is refused

    Scenario Outline: <name>, <which>
      Given the configuration:
        """yaml
        signals:
          <name>:
            threshold: 5
        """
      When SwiftStats reads the configuration
      Then the configuration is refused with "unknown key(s) under `signals`: <name>"

      Examples:
        | name           | which                     |
        | hotspots       | which is no list          |
        | unstable-fixes | a list that takes no limit |

    Scenario: A limit another list takes
      Given the configuration:
        """yaml
        signals:
          weak-tests:
            threshold: 5
        """
      When SwiftStats reads the configuration
      Then the configuration is refused with "unknown key(s) under `signals.weak-tests`: threshold"
