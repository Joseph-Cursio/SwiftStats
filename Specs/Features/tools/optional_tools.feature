Feature: The six tools a scan can use, and doing without them
  SwiftStats runs SwiftLint, SwiftProjectLint, SwiftCloneDetector, SwiftInferProperties, SwiftMutator and outskirts
  when it finds them. All six are optional. It looks for each on the PATH, unless `collectors.<name>.path` in
  `.swiftstats.yml` says where it is, and `collectors.<name>.enabled: false` turns it off.

  The first four run in every `swiftstats scan` and `diff`, and in a `backfill` with `--with-tools`. SwiftMutator runs
  with `scan --mutation`, and outskirts with `scan --index`. The README lists what each adds. Docs/PRD.md §6.5, §7.16 and §10.1 give the whole rules.

  A stand-in for SwiftLint is used here. It says it is of the version named, and finds each `as!`.

  Rule: A scan works without the tools, and the report names each missing one and what to set

    # `--index` also builds the package. That is turned off, since it takes a while and outskirts is looked for
    # anyway.
    Scenario: With none of the six installed, the scan succeeds and the report says what to set for each
      Given the configuration:
        """yaml
        collectors:
          build:
            enabled: false
        """
      And the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func total() {}
        """
      When "swiftstats scan --index --mutation" is run in a terminal
      Then the exit code is 0
      When "swiftstats report" is run in a terminal
      Then the table under "Collectors" includes:
        | Collector            | Status  | Note                                                                              |
        | periphery            | skipped | `outskirts` not found on PATH; set collectors.periphery.path                      |
        | swiftclonedetector   | skipped | `swift-clone-detector` not found on PATH; set collectors.swiftclonedetector.path  |
        | swiftinferproperties | skipped | `swift-infer` not found on PATH; set collectors.swiftinferproperties.path         |
        | swiftlint            | skipped | `swiftlint` not found on PATH; set collectors.swiftlint.path                      |
        | swiftmutator         | skipped | `swift-mutator` not found on PATH; set collectors.swiftmutator.path               |
        | swiftprojectlint     | skipped | `swiftprojectlint` not found on PATH; set collectors.swiftprojectlint.path        |

    Scenario: The scan itself warns when a tool that an option asks for is missing
      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func total() {}
        """
      When "swiftstats scan --mutation" is run in a terminal
      Then the exit code is 0
      And it warns of "`swift-mutator` not found on PATH; set collectors.swiftmutator.path"

    Scenario: A list that needs a missing tool says so instead of being empty
      Given the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func total() {}
        """
      And "swiftstats scan" is run in a terminal
      When "swiftstats report" is run in a terminal
      Then under "Clone hotspots" it says "Left out: needs swiftclonedetector: skipped, `swift-clone-detector` not found on PATH; set collectors.swiftclonedetector.path."

  Rule: A tool is used from the PATH, or from the path that is set

    Scenario: SwiftLint on the PATH is run, and the report has its findings
      Given SwiftLint 1.0.0 is on the PATH
      And the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func total(_ price: Any) -> Int { price as! Int }
        """
      And "swiftstats scan" is run in a terminal
      When "swiftstats report" is run in a terminal
      Then the table under "Collectors" includes:
        | Collector | Status | Version | Note |
        | swiftlint | ran    | 1.0.0   |      |
      And the table under "Findings by rule" is:
        | Part       | Tool      | Rule       | Count |
        | production | swiftlint | force_cast | 1     |

    Scenario: The path that is set wins over the PATH
      Given SwiftLint 1.0.0 is on the PATH
      And SwiftLint 2.0.0 is at Tools/swiftlint in the package
      And the configuration:
        """yaml
        collectors:
          swiftlint:
            path: Tools/swiftlint
        """
      And the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func total(_ price: Any) -> Int { price as! Int }
        """
      And "swiftstats scan" is run in a terminal
      When "swiftstats report" is run in a terminal
      Then the table under "Collectors" includes:
        | Collector | Status | Version |
        | swiftlint | ran    | 2.0.0   |

  Rule: A tool that is turned off isn't run, though it is installed

    Scenario: SwiftLint that is turned off finds nothing
      Given SwiftLint 1.0.0 is on the PATH
      And the configuration:
        """yaml
        collectors:
          swiftlint:
            enabled: false
        """
      And the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func total(_ price: Any) -> Int { price as! Int }
        """
      And "swiftstats scan" is run in a terminal
      When "swiftstats report" is run in a terminal
      Then the table under "Collectors" includes:
        | Collector | Status  | Note                                     |
        | swiftlint | skipped | disabled by collectors.swiftlint.enabled |
      And under "Findings by rule" it says "No findings."

    # outskirts continues a tool called Periphery, and has kept its name here.
    Scenario: outskirts is turned off by the name periphery
      Given the configuration:
        """yaml
        collectors:
          build:
            enabled: false
          periphery:
            enabled: false
        """
      And the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func total() {}
        """
      And "swiftstats scan --index" is run in a terminal
      When "swiftstats report" is run in a terminal
      Then the table under "Collectors" includes:
        | Collector | Status  | Note                                     |
        | periphery | skipped | disabled by collectors.periphery.enabled |

  Rule: A name that isn't a collector's is accepted with a warning

    # The collector is called swiftlint, so this turns nothing off. Docs/PRD.md §10.1 promises a warning. Today only
    # the JSON has it, so neither the scan nor the report that people read says that the setting does nothing.
    # https://github.com/Joseph-Cursio/SwiftStats/issues/206
    @wip
    Scenario: The scan warns of a misspelt name
      Given the configuration:
        """yaml
        collectors:
          swift-lint:
            enabled: false
        """
      And the file Sources/Kit/Kit.swift of module Kit:
        """swift
        func total() {}
        """
      When "swiftstats scan" is run in a terminal
      Then the exit code is 0
      And it warns of "collectors.swift-lint"
