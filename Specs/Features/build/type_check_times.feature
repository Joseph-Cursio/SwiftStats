Feature: Type-check times, read from a build's output
  scan --index has the compiler print how long it took to check each function and each long expression, with the line
  and column it starts at. SwiftStats gives each time to the function there, else to the type, else to the file.

  The samples follow what Swift 6.4 prints with -debug-time-function-bodies and -debug-time-expression-type-checking.
  The package is in /pkg.

  Docs/PRD.md §7.7 gives the whole rule.

  Rule: A time goes to the function, else the type, else the file at its place

    Scenario: A function, a stored property and a global
      Given the file Sources/Shop/Till.swift of module Shop:
        """swift
        struct Till {
            var coins = 0
            func count() -> Int { coins }
        }
        let rates = [1, 2].map { $0 + 1 }
        """
      And the build's standard error:
        """
        2.00ms	/pkg/Sources/Shop/Till.swift:2:9	getter Shop.(file).Till.coins@/pkg/Sources/Shop/Till.swift:2:9
        3.00ms	/pkg/Sources/Shop/Till.swift:3:10	instance method Shop.(file).Till.count()@/pkg/Sources/Shop/Till.swift:3:10
        4.00ms	/pkg/Sources/Shop/Till.swift:5:13
        """
      When SwiftStats reads the build's output
      Then the type-check times go to:
        | owner                             | milliseconds |
        | Shop::Till::func count() -> Int   | 3            |
        | Sources/Shop/Till.swift           |              |
        | Shop::Till                        | 2            |

  Rule: A time at a line number that a #sourceLocation gives goes to the file

    # The compiler prints the directive's line number, but the file's real path. So the time of parse() names line 1,
    # where first() is, and it used to go to first(). A time that is really first()'s can't be told from it, so both go
    # to the file.
    Scenario: Code whose line numbers a #sourceLocation makes up
      Given the file Sources/Shop/Grammar.swift of module Shop:
        """swift
        func first() -> Int { 1 }
        func second() -> Int { 2 }
        #sourceLocation(file: "Grammar.yy", line: 1)
        func parse() -> Int { 3 }
        #sourceLocation()
        func last() -> Int { 4 }
        """
      And the build's standard error:
        """
        1.00ms	/pkg/Sources/Shop/Grammar.swift:1:6	global function Shop.(file).first()@/pkg/Sources/Shop/Grammar.swift:1:6
        2.00ms	/pkg/Sources/Shop/Grammar.swift:2:6	global function Shop.(file).second()@/pkg/Sources/Shop/Grammar.swift:2:6
        5.00ms	/pkg/Sources/Shop/Grammar.swift:1:6	global function Shop.(file).parse()@/pkg/Sources/Shop/Grammar.swift:1:6
        3.00ms	/pkg/Sources/Shop/Grammar.swift:6:6	global function Shop.(file).last()@/pkg/Sources/Shop/Grammar.swift:6:6
        """
      When SwiftStats reads the build's output
      Then the type-check times go to:
        | owner                       | milliseconds |
        | Shop::func last() -> Int    | 3            |
        | Shop::func second() -> Int  | 2            |
        | Sources/Shop/Grammar.swift  | 6            |

    # Generated code can end a piece from another file so, instead of with #sourceLocation().
    Scenario: A #sourceLocation that gives the file's real line numbers again
      Given the file Sources/Shop/Rules.swift of module Shop:
        """swift
        func first() -> Int { 1 }
        #sourceLocation(file: "Grammar.yy", line: 1001)
        func rule() -> Int { 2 }
        #sourceLocation(file: "Rules.swift", line: 5)
        func last() -> Int { 3 }
        """
      And the build's standard error:
        """
        1.00ms	/pkg/Sources/Shop/Rules.swift:1:6	global function Shop.(file).first()@/pkg/Sources/Shop/Rules.swift:1:6
        2.00ms	/pkg/Sources/Shop/Rules.swift:1001:6	global function Shop.(file).rule()@/pkg/Sources/Shop/Rules.swift:1001:6
        3.00ms	/pkg/Sources/Shop/Rules.swift:5:6	global function Shop.(file).last()@/pkg/Sources/Shop/Rules.swift:5:6
        """
      When SwiftStats reads the build's output
      Then the type-check times go to:
        | owner                     | milliseconds |
        | Shop::func first() -> Int | 1            |
        | Shop::func last() -> Int  | 3            |
        | Sources/Shop/Rules.swift  | 2            |
