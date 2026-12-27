Feature: Unused code
  A scan with --index has outskirts list the code nothing uses. outskirts sees only the code that is compiled together:
  this package, its tests, and the packages it reaches by a path. Another package may use what a library offers, so
  the public code of a library counts as used.

  In every scenario the files are compiled by the Swift compiler Xcode has selected, and the package's modules are its
  library.

  Docs/PRD.md §7.6a gives the whole rule.

  Rule: The public code of a local package counts as used too

    # Nothing here calls Hub.start(): its callers are in a package that uses both. When it counted as unused, so did
    # NamingRules.register(), which only start() reaches, and everything that calls. Of one real package's 2,728
    # functions, 2,724 were listed, nearly all of them used.
    Scenario: A package's functions are called through a local package
      Given the local packages it depends on:
        | name     | folder            |
        | Registry | Packages/Registry |
      And the file Packages/Registry/Sources/Registry/Hub.swift of module Registry:
        """swift
        open class Registrar {
            public init() {}
            open func register() {}
        }

        public final class Hub {
            private var registrars: [Registrar] = []
            public init() {}
            public func add(_ registrar: Registrar) { registrars.append(registrar) }
            public func start() { registrars.forEach { $0.register() } }
        }
        """
      And the file Sources/Rules/NamingRules.swift of module Rules:
        """swift
        import Registry

        public func addRules(to hub: Hub) { hub.add(NamingRules()) }

        final class NamingRules: Registrar {
            override func register() {}
        }
        """
      When SwiftStats decides whose public code counts as used
      Then the public code of these modules counts as used:
        | module   |
        | Registry |
        | Rules    |

    # Examples and benchmarks are often packages of their own in the folder of the package they use. The files of such
    # a package were taken for those of the package around it, so its own public code counted as unused.
    Scenario: A package depends on the one whose folder it is in
      Given the local packages it depends on:
        | name  | folder |
        | Rules | ..     |
      And the file ../Sources/Rules/Rules.swift of module Rules:
        """swift
        public func rules() -> [String] { [] }
        """
      And the file Sources/Examples/Examples.swift of module Examples:
        """swift
        import Rules

        public func examples() -> [String] { rules() }
        """
      When SwiftStats decides whose public code counts as used
      Then the public code of these modules counts as used:
        | module   |
        | Examples |
        | Rules    |

    # The package's own manifest doesn't name Base. Its files were taken for ones the package once had, so they were kept
    # from outskirts, and what only Base uses counted as unused.
    Scenario: A package reaches another through a local package
      Given the local packages it depends on:
        | name  | folder         | through |
        | Hub   | Packages/Hub   |         |
        | Base  | Packages/Base  | Hub     |
      And the file Packages/Base/Sources/Base/Base.swift of module Base:
        """swift
        public func base() {}
        """
      And the file Packages/Hub/Sources/Hub/Hub.swift of module Hub:
        """swift
        import Base

        public func hub() { base() }
        """
      And the file Sources/Rules/Rules.swift of module Rules:
        """swift
        import Hub

        public func rules() { hub() }
        """
      When SwiftStats decides whose public code counts as used
      Then the public code of these modules counts as used:
        | module |
        | Base   |
        | Hub    |
        | Rules  |

    # Rules has no file but the link, so it had no code at all while the file was taken for the other package's alone.
    Scenario: A source of the package is a link to a file of a local package
      Given the local packages it depends on:
        | name   | folder    |
        | Shared | ../Shared |
      And the file ../Shared/Sources/Shared/Shared.swift of module Shared:
        """swift
        public func shared() {}
        """
      And the file Sources/Rules/Linked.swift of module Rules is a link to ../Shared/Sources/Shared/Shared.swift
      When SwiftStats decides whose public code counts as used
      Then the public code of these modules counts as used:
        | module |
        | Rules  |
        | Shared |

    Scenario: A package that depends on no other
      Given the file Sources/Rules/NamingRules.swift of module Rules:
        """swift
        public func addRules() {}
        """
      When SwiftStats decides whose public code counts as used
      Then the public code of these modules counts as used:
        | module |
        | Rules  |

  Rule: When more than half of the functions seem unused, the report says the list is probably wrong

    Scenario: Most functions seem unused
      When outskirts finds 11 of the package's 20 functions unused
      Then the report warns "11 of 20 production functions read as unused, so the dead-code results are probably wrong: something that isn't scanned may use them"

    # In a package this small, a few unused functions are already most of it.
    Scenario Outline: <unused> of <functions> functions seem unused
      When outskirts finds <unused> of the package's <functions> functions unused
      Then the report doesn't doubt it

      Examples: Half of them, and a small package
        | unused | functions |
        | 10     | 20        |
        | 19     | 19        |

    # A generator writes more than a package uses.
    Scenario: The unused functions are in a generated file
      When outskirts finds 60 of the package's 80 functions unused, all in a generated file
      Then the report doesn't doubt it
