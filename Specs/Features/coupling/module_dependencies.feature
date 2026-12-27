Feature: Which modules a module depends on
  SwiftStats finds the modules each module imports in two ways, as it does the types a type names: every scan reads the
  source, and a scan with --index also reads the compiler's index. The report's "Syntax and index" section compares the
  two, and a difference that is `unclassified` has no known reason.

  In every scenario the files are compiled by the Swift compiler Xcode has selected, for macOS.

  Docs/PRD.md §6.2 and §7.6 give the whole rule.

  Rule: A file that excluded: leaves out adds no dependency, though the build compiles it

    # The index holds every compiled file. Its imports once counted, so Tools seemed to depend on Core in the index
    # alone, for no known reason.
    Scenario Outline: excluded: is <excluded>
      Given the file Sources/Core/Core.swift of module Core:
        """swift
        public struct Release {}
        """
      And the file Sources/Tools/Print.swift of module Tools:
        """swift
        import Core

        func printed(_ release: Release) {}
        """
      And the file Sources/Tools/Plain.swift of module Tools:
        """swift
        func plain() {}
        """
      And the file Sources/App/App.swift of module App:
        """swift
        import Core

        func start(_ release: Release) {}
        """
      And the configuration:
        """yaml
        excluded: ["<excluded>"]
        """
      When SwiftStats compares the type dependencies with the index
      Then the module dependencies are:
        | module | depends on | found in | why |
        | App    | Core       | both     |     |

      Examples: The whole module, and only the file with the import
        | excluded                  |
        | Sources/Tools/**          |
        | Sources/Tools/Print.swift |

    Scenario: No file is left out
      Given the file Sources/Core/Core.swift of module Core:
        """swift
        public struct Release {}
        """
      And the file Sources/Tools/Print.swift of module Tools:
        """swift
        import Core

        func printed(_ release: Release) {}
        """
      When SwiftStats compares the type dependencies with the index
      Then the module dependencies are:
        | module | depends on | found in | why |
        | Tools  | Core       | both     |     |
