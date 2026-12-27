Feature: Compiler warnings, read from a build's output
  scan --index builds the package and reads what the compiler prints. SwiftStats turns each diagnostic into its place,
  its severity, its message, the stable ID the compiler ends it with (such as pbd_never_used) and its group (such as
  NoUsage), so that warnings can be counted by ID and placed on functions. Everything else the compiler prints, mostly
  pictures of the source and the time each function took to check, has to be told apart from it. Three of the
  last four rules say which of the diagnostics the report then lists as compiler warnings, and the last says how every
  scan gets all of them.

  The samples follow what Swift 6.4 prints with -debug-diagnostic-names, which SwiftStats' build passes, with paths and
  long lines shortened. Lines with the ID some_id are made up.

  Docs/PRD.md §7.7 says what becomes of the diagnostics.

  Rule: A diagnostic's first line holds its place, severity, message, ID and group

    Scenario: Warnings, each with a picture of its source
      The pictures repeat the warning, and add notes of their own. Neither is a diagnostic.

      Given the build's standard error:
        """
        /pkg/Sources/Shop/Till.swift:6:9: warning: initialization of immutable value 'unused' was never used; consider replacing with assignment to '_' or removing it [pbd_never_used] [#NoUsage]
         4 | public func total(_ prices: [Int]) -> Int {
         5 |     var sum = 0
         6 |     let unused = 3
           |         `- warning: initialization of immutable value 'unused' was never used; consider replacing with assignment to '_' or removing it [pbd_never_used] [#NoUsage]
         7 |     for price in prices { sum += price }
         8 |     return sum + guess()

        /pkg/Sources/Shop/Till.swift:12:48: warning: string interpolation produces a debug description for an optional value; did you mean to make this explicit? [debug_description_in_string_interpolation_segment]
        11 | public protocol Priced { var price: Int { get } }
        12 | public func cheapest(_ a: Int?) -> String { "\(a)" }
           |                                                |- warning: string interpolation produces a debug description for an optional value; did you mean to make this explicit? [debug_description_in_string_interpolation_segment]
           |                                                |- note: use a default value parameter to avoid this warning [default_optional_parameter]
           |                                                |- note: provide a default value to avoid this warning [default_optional_to_any]
           |                                                `- note: use 'String(describing:)' to silence this warning [silence_debug_description_in_interpolation_segment_call]
        13 |

        [#NoUsage]: <https://docs.swift.org/compiler/documentation/diagnostics/no-usage>
        """
      When SwiftStats reads the build's output
      Then the diagnostics are:
        | place                              | severity | message                                                                                                                      | ID                                                | group   |
        | /pkg/Sources/Shop/Till.swift:6:9   | warning  | initialization of immutable value 'unused' was never used; consider replacing with assignment to '_' or removing it          | pbd_never_used                                    | NoUsage |
        | /pkg/Sources/Shop/Till.swift:12:48 | warning  | string interpolation produces a debug description for an optional value; did you mean to make this explicit?                 | debug_description_in_string_interpolation_segment |         |

    Scenario Outline: The severity can be <severity>
      Given the build's standard error:
        """
        /pkg/Sources/Shop/Till.swift:1:8: <severity>: said by the compiler [some_id]
        """
      When SwiftStats reads the build's output
      Then the diagnostics are:
        | place                             | severity   | message              | ID      |
        | /pkg/Sources/Shop/Till.swift:1:8  | <severity> | said by the compiler | some_id |

      Examples:
        | severity |
        | error    |
        | warning  |
        | note     |
        | remark   |

    # Swift 6.3 writes the group NoUsage as no-usage. Each is kept as printed.
    Scenario Outline: The ID and the group are the brackets that end the message: <ending>
      Given the build's standard error:
        """
        /pkg/Sources/Shop/Till.swift:1:8: warning: check <ending>
        """
      When SwiftStats reads the build's output
      Then the diagnostics are:
        | place                            | message   | ID   | group   |
        | /pkg/Sources/Shop/Till.swift:1:8 | <message> | <ID> | <group> |

      Examples:
        | ending                              | message                    | ID        | group    |
        | the total                           | check the total            |           |          |
        | the total [some_id]                 | check the total            | some_id   |          |
        | the total [some_id] [#NoUsage]      | check the total            | some_id   | NoUsage  |
        | the total [#NoUsage]                | check the total            |           | NoUsage  |
        | the total [some_id] [#no-usage]     | check the total            | some_id   | no-usage |
        | the total [#no-usage]               | check the total            |           | no-usage |
        | [some_id] the total                 | check [some_id] the total  |           |          |
        | the type [Int]                      | check the type [Int]       |           |          |

    # A group can be in another. The suffix names both, though the compiler's footnotes name each on its own.
    Scenario: A data race's group is inside another
      Given the build's standard error:
        """
        /pkg/Sources/Shop/Till.swift:3:55: warning: sending 'x' risks causing data races; this is an error in the Swift 6 language mode [regionbasedisolation_named_send_yields_race] [#RegionIsolation::SendingRisksDataRace]
        3 | func send(_ k: Keeper) async { let x = Box(); await k.keep(x); x.n = 1 }
          |                                                       |            `- note: access can happen concurrently [regionbasedisolation_maybe_race]
          |                                                       `- warning: sending 'x' risks causing data races; this is an error in the Swift 6 language mode [regionbasedisolation_named_send_yields_race] [#RegionIsolation::SendingRisksDataRace]

        [#RegionIsolation]: <https://docs.swift.org/compiler/documentation/diagnostics/region-isolation>
        [#SendingRisksDataRace]: <https://docs.swift.org/compiler/documentation/diagnostics/sending-risks-data-race>
        """
      When SwiftStats reads the build's output
      Then the compiler warnings are:
        | place                        | rule                                       | group                                 | message                                                                             |
        | Sources/Shop/Till.swift:3:55 | regionbasedisolation_named_send_yields_race | RegionIsolation::SendingRisksDataRace | sending 'x' risks causing data races; this is an error in the Swift 6 language mode |

    Scenario Outline: A path can hold spaces and colons: <path>
      Given the build's standard error:
        """
        <path>:1:8: warning: check the total [some_id]
        """
      When SwiftStats reads the build's output
      Then the diagnostics are:
        | place      | message         |
        | <path>:1:8 | check the total |

      Examples:
        | path                       |
        | /my pkg/Sources/Till.swift |
        | /pkg/a:b/Till.swift        |
        | /pkg/3:4/Till.swift        |

    Scenario: A diagnostic the compiler has no place for
      Given the build's standard error:
        """
        <unknown>:0: warning: using sysroot for 'iOS 27.3' but targeting 'arm64-apple-macosx14.0.0' [warning_from_clang]
        """
      When SwiftStats reads the build's output
      Then the diagnostics are:
        | place       | severity | message                                                                   | ID                 |
        | <unknown>:0 | warning  | using sysroot for 'iOS 27.3' but targeting 'arm64-apple-macosx14.0.0'     | warning_from_clang |

    # SwiftStats' build also has the compiler print how long each function took to check, on lines among the diagnostics.
    Scenario: The time a function took to check is no part of a message
      Given the build's standard error:
        """
        /pkg/Sources/Shop/Till.swift:1:8: warning: check the total
        0.12ms	/pkg/Sources/Shop/Till.swift:4:13	global function Shop.(file).total@/pkg/Sources/Shop/Till.swift:4:13
        /pkg/Sources/Shop/Till.swift:9:8: warning: check the change
        """
      When SwiftStats reads the build's output
      Then the diagnostics are:
        | place                            | message          |
        | /pkg/Sources/Shop/Till.swift:1:8 | check the total  |
        | /pkg/Sources/Shop/Till.swift:9:8 | check the change |

  Rule: A message can run over several lines

    # The picture the compiler prints after a diagnostic repeats its whole message, so that says where the message ends.
    Scenario Outline: A message is read whole, whatever source it quotes: <second>
      Given the build's standard error:
        """
        /pkg/Tests/ShopTests/TillTests.swift:4:22: warning: '#require(_:_:)' is redundant because 'open {
        <second>
        <third>
        }' never equals 'nil' (from macro 'require') [bridged_warning]
        3 | @Test func opens() throws {
        4 |     _ = try #require(open {
          |                      `- warning: '#require(_:_:)' is redundant because 'open {
        <second>
        <third>
        }' never equals 'nil' (from macro 'require') [bridged_warning]
        5 |
        """
      When SwiftStats reads the build's output
      Then the diagnostics are:
        | place                                     | message                                                                                                         | ID              |
        | /pkg/Tests/ShopTests/TillTests.swift:4:22 | '#require(_:_:)' is redundant because 'open {\n<second>\n<third>\n}' never equals 'nil' (from macro 'require') | bridged_warning |

      Examples:
        | second                | third                                 |
        | let ready = one       | \|\| two                              |
        | \| a table \|         | \| of text \|                         |
        | let coins = [penny]   |                                       |
        | 7 \| let coins = [a]  | 8 \| return coins                     |
        | in a string of a test | /a/b.swift:1:2: warning: no [some_id] |

    # The package's own plugins are compiled without the option that prints IDs.
    Scenario: A message with no ID is read whole too
      Given the build's standard error:
        """
        /pkg/Plugins/Tool/Tool.swift:4:9: warning: 'old()' is deprecated: first

        last
        4 |         old()
          |         `- warning: 'old()' is deprecated: first

        last
        """
      When SwiftStats reads the build's output
      Then the diagnostics are:
        | place                             | message                               | ID |
        | /pkg/Plugins/Tool/Tool.swift:4:9 | 'old()' is deprecated: first\n\nlast |    |

    Scenario: A message that quotes source text ends with its ID, lines later
      Given the build's standard error:
        """
        /pkg/Tests/ShopTests/TillTests.swift:9:34: warning: '#require(_:_:)' is redundant because 'Till(
                    name: "front"
                )' never equals 'nil' (from macro 'require') [bridged_warning]
         9 |         let till = try? #require(Till(
           |                                  `- warning: '#require(_:_:)' is redundant because 'Till(
                    name: "front"
                )' never equals 'nil' (from macro 'require') [bridged_warning]
        """
      When SwiftStats reads the build's output
      Then the diagnostics are:
        | place                                     | message                                                                                                                | ID              |
        | /pkg/Tests/ShopTests/TillTests.swift:9:34 | '#require(_:_:)' is redundant because 'Till(\n            name: "front"\n        )' never equals 'nil' (from macro 'require') | bridged_warning |

    Scenario: A message with no ID ends at the next line that is something else
      Given the build's standard error:
        """
        /pkg/Sources/Shop/Till.swift:1:8: warning: the first message
        goes on
        /pkg/Sources/Shop/Till.swift:2:8: note: the second one

        not part of any message
        """
      When SwiftStats reads the build's output
      Then the diagnostics are:
        | place                            | severity | message                    |
        | /pkg/Sources/Shop/Till.swift:1:8 | warning  | the first message\ngoes on |
        | /pkg/Sources/Shop/Till.swift:2:8 | note     | the second one             |

    Scenario: A message that quotes a blank line is read on to its ID
      Given the build's standard error:
        """
        /pkg/Tests/ShopTests/TillTests.swift:4:29: warning: '#require(_:_:)' is redundant because 'Till(

                "front", 2)' never equals 'nil' (from macro 'require') [bridged_warning]
         4 |     let till = try #require(Till(
           |                             `- warning: '#require(_:_:)' is redundant because 'Till(

                "front", 2)' never equals 'nil' (from macro 'require') [bridged_warning]
        """
      When SwiftStats reads the build's output
      Then the diagnostics are:
        | place                                     | message                                                                                                        | ID              |
        | /pkg/Tests/ShopTests/TillTests.swift:4:29 | '#require(_:_:)' is redundant because 'Till(\n\n        "front", 2)' never equals 'nil' (from macro 'require') | bridged_warning |

    Scenario: A quoted line that ends with a word in brackets doesn't end the message at the blank line after it
      Given the build's standard error:
        """
        /pkg/Tests/ShopTests/TillTests.swift:4:22: warning: '#require(_:_:)' is redundant because 'open {

                let coins = [penny]

                return coins
            }' never equals 'nil' (from macro 'require') [bridged_warning]
         4 |     _ = try #require(open {
           |                      `- warning: '#require(_:_:)' is redundant because 'open {

                let coins = [penny]

                return coins
            }' never equals 'nil' (from macro 'require') [bridged_warning]
         5 |
        """
      When SwiftStats reads the build's output
      Then the diagnostics are:
        | place                                     | message                                                                                                                                                | ID              |
        | /pkg/Tests/ShopTests/TillTests.swift:4:22 | '#require(_:_:)' is redundant because 'open {\n\n        let coins = [penny]\n\n        return coins\n    }' never equals 'nil' (from macro 'require') | bridged_warning |

    # Where no picture repeats the message, a blank line, and the 21st after the first, end it unless a later line ends
    # it with an ID or a group directly before a picture.
    Scenario: Another tool's output after a warning is no part of it
      Given the build's standard error:
        """
        /pkg/Sources/Shop/Till.swift:3:1: warning: Line Length Violation: too long (line_length)

        Checked 1 file in Sources [ok]
        """
      When SwiftStats reads the build's output
      Then the diagnostics are:
        | place                            | message                                       | ID |
        | /pkg/Sources/Shop/Till.swift:3:1 | Line Length Violation: too long (line_length) |    |

    Scenario: A message is never read on into another diagnostic
      Given the build's standard error:
        """
        /pkg/Sources/Shop/Till.swift:1:8: warning: the first message

        /pkg/Sources/Shop/Till.swift:2:8: warning: the second one [some_id]
        """
      When SwiftStats reads the build's output
      Then the diagnostics are:
        | place                            | message           | ID      |
        | /pkg/Sources/Shop/Till.swift:1:8 | the first message |         |
        | /pkg/Sources/Shop/Till.swift:2:8 | the second one    | some_id |

  Rule: A diagnostic in a macro's expansion is placed there, with where the macro was written

    Scenario: A warning in an expansion, and the same one in the macro's argument
      Given the build's standard error:
        """
        macro expansion #expect:1:32: warning: 'guess()' is deprecated: count the coins [availability_deprecated] [#DeprecatedDeclaration]
        `- /pkg/Tests/ShopTests/TillTests.swift:4:26: note: expanded code originates here
        2 | import Testing
        3 | @Test func totals() {
        4 |     #expect(guess() == 1)
          |     `- note: in expansion of macro 'expect' here [in_macro_expansion]
          +--- macro expansion #expect -----------------------------------------
          |1 | Testing.__checkBinaryOperation(guess(),{ $0 == $1() },1)
          |  |                                `- warning: 'guess()' is deprecated: count the coins [availability_deprecated] [#DeprecatedDeclaration]
          +---------------------------------------------------------------------
        5 |     #expect(true)

        /pkg/Tests/ShopTests/TillTests.swift:4:13: warning: 'guess()' is deprecated: count the coins [availability_deprecated] [#DeprecatedDeclaration]
        """
      When SwiftStats reads the build's output
      Then the diagnostics are:
        | place                                     | severity | ID                      | group                 | origin                                    |
        | macro expansion #expect:1:32              | warning  | availability_deprecated | DeprecatedDeclaration | /pkg/Tests/ShopTests/TillTests.swift:4:26 |
        | /pkg/Tests/ShopTests/TillTests.swift:4:13 | warning  | availability_deprecated | DeprecatedDeclaration |                                           |

    Scenario: An expansion with no note of its origin
      Given the build's standard error:
        """
        macro expansion @Test:2:5: warning: check the total [some_id]
        """
      When SwiftStats reads the build's output
      Then the diagnostics are:
        | place                     | message         | origin |
        | macro expansion @Test:2:5 | check the total |        |

  Rule: A diagnostic printed twice is read once

    Scenario: Two jobs, and the build's task log, print the same warning
      Given the build's standard error:
        """
        /pkg/Sources/Shop/Till.swift:6:9: warning: never used [pbd_never_used]
        /pkg/Sources/Shop/Till.swift:7:9: warning: never used [pbd_never_used]
        /pkg/Sources/Shop/Till.swift:6:9: warning: never used [pbd_never_used]
        """
      And the build's task log:
        """
        /pkg/Sources/Shop/Till.swift:6:9: warning: never used [pbd_never_used]
        /pkg/Sources/Shop/Bag.swift:1:5: warning: never used [pbd_never_used]
        """
      When SwiftStats reads the build's output
      Then the diagnostics are:
        | place                            | message    |
        | /pkg/Sources/Shop/Till.swift:6:9 | never used |
        | /pkg/Sources/Shop/Till.swift:7:9 | never used |
        | /pkg/Sources/Shop/Bag.swift:1:5  | never used |

  Rule: A line that only starts with warning: isn't a diagnostic

    Scenario: The command that compiles the package's manifest, which Swift Build prints as a warning
      Given the build's standard error:
        """
        warning: 'shop': /Toolchain/usr/bin/swift-frontend -frontend -c -primary-file /pkg/Package.swift
        /Toolchain/usr/bin/clang /tmp/Package-1.o -o /tmp/shop-manifest
        Apple Swift version 6.4.4 (swiftlang-6.4.4.3.6 clang-2100.5.3.3)
        info: Building targets in dependency order
        """
      When SwiftStats reads the build's output
      Then there are no diagnostics
      And 1 other warning lines are counted

  Rule: The report's compiler warnings are the warnings placed in the package

    Scenario: Errors, notes and remarks aren't warnings, and dependencies' warnings aren't the package's
      A warning with no place, or in a macro's expansion with no note of its origin, is counted as unmapped. The package
      is in /pkg, and SwiftStats builds it in /pkg/.swiftstats/index-build.

      Given the build's standard error:
        """
        /pkg/Sources/Shop/Till.swift:6:9: warning: never used [pbd_never_used] [#NoUsage]
        /pkg/Sources/Shop/Till.swift:7:9: warning: check the total
        /pkg/Sources/Shop/Till.swift:8:9: error: no such till [some_id]
        /pkg/Sources/Shop/Till.swift:9:9: note: declared here [some_id]
        /pkg/Sources/Shop/Till.swift:9:9: remark: read from a cache [some_id]
        /pkg/.swiftstats/index-build/checkouts/Coins/Coin.swift:3:1: warning: never used [pbd_never_used] [#NoUsage]
        /Toolchain/usr/include/coin.h:3:1: warning: never used [some_id]
        <unknown>:0: warning: check the sysroot [some_id]
        macro expansion @Test:2:5: warning: check the total [some_id]
        """
      When SwiftStats reads the build's output
      Then the compiler warnings are:
        | place                       | rule           | group   | message         |
        | Sources/Shop/Till.swift:6:9 | pbd_never_used | NoUsage | never used      |
        | Sources/Shop/Till.swift:7:9 | unidentified   |         | check the total |
      And 2 warnings are dropped and 2 are unmapped

  Rule: A warning in a macro's expansion is reported where the macro was written

    Scenario: A deprecated call inside #expect is reported once, at the call
      The compiler prints this one warning twice, at the call and in the expansion, whose note names the end of #expect.

      Given the file Tests/ShopTests/TillTests.swift of module ShopTests:
        """swift
        import Shop
        import Testing
        @Test func counting() {
            #expect(guess() == 1)
        }
        """
      And the build's standard error:
        """
        macro expansion #expect:1:32: warning: 'guess()' is deprecated: count the coins [availability_deprecated] [#DeprecatedDeclaration]
        `- /pkg/Tests/ShopTests/TillTests.swift:4:26: note: expanded code originates here

        /pkg/Tests/ShopTests/TillTests.swift:4:13: warning: 'guess()' is deprecated: count the coins [availability_deprecated] [#DeprecatedDeclaration]
        """
      When SwiftStats reads the build's output
      Then the compiler warnings are:
        | place                                | rule                    | message                                  |
        | Tests/ShopTests/TillTests.swift:4:13 | availability_deprecated | 'guess()' is deprecated: count the coins |
      And 0 warnings are dropped and 0 are unmapped

    Scenario: A warning only the expansion has is reported at the end of the macro's use
      Given the file Tests/ShopTests/TillTests.swift of module ShopTests:
        """swift
        import Shop
        import Testing
        @Test func counting() {
            #expect(try count() == 1)
        }
        """
      And the build's standard error:
        """
        macro expansion #expect:1:9: warning: no calls to throwing functions occur within 'try' expression [no_throw_in_try]
        `- /pkg/Tests/ShopTests/TillTests.swift:4:30: note: expanded code originates here
        """
      When SwiftStats reads the build's output
      Then the compiler warnings are:
        | place                                | rule            | message                                                      |
        | Tests/ShopTests/TillTests.swift:4:30 | no_throw_in_try | no calls to throwing functions occur within 'try' expression |

    Scenario: A warning a macro repeats in an accessor it adds is reported once, where it was written
      The expansion's note names the place just after the property's opening brace, before the code it repeats.

      Given the file Sources/Shop/Till.swift of module Shop:
        """swift
        struct Till {
            @Logged var coins: Int {
                get { guess() }
            }
        }
        """
      And the build's standard error:
        """
        macro expansion @Logged:2:9: warning: 'guess()' is deprecated: count the coins [availability_deprecated] [#DeprecatedDeclaration]
        `- /pkg/Sources/Shop/Till.swift:2:29: note: expanded code originates here

        /pkg/Sources/Shop/Till.swift:3:15: warning: 'guess()' is deprecated: count the coins [availability_deprecated] [#DeprecatedDeclaration]
        """
      When SwiftStats reads the build's output
      Then the compiler warnings are:
        | place                        | rule                    | message                                  |
        | Sources/Shop/Till.swift:3:15 | availability_deprecated | 'guess()' is deprecated: count the coins |

    Scenario: A warning a macro's own code has is reported beside the same one in another member
      Given the file Sources/Shop/Till.swift of module Shop:
        """swift
        struct Till {
            var coins = guess()
            @Counted var notes = 1}
        """
      And the build's standard error:
        """
        /pkg/Sources/Shop/Till.swift:2:17: warning: 'guess()' is deprecated: count the coins [availability_deprecated] [#DeprecatedDeclaration]
        macro expansion @Counted:2:9: warning: 'guess()' is deprecated: count the coins [availability_deprecated] [#DeprecatedDeclaration]
        `- /pkg/Sources/Shop/Till.swift:3:27: note: expanded code originates here
        """
      When SwiftStats reads the build's output
      Then the compiler warnings are:
        | place                        | rule                    | message                                  |
        | Sources/Shop/Till.swift:2:17 | availability_deprecated | 'guess()' is deprecated: count the coins |
        | Sources/Shop/Till.swift:3:27 | availability_deprecated | 'guess()' is deprecated: count the coins |

    # @Observable moves the bodies of didSet and willSet into its expansion, under a #sourceLocation. The compiler then
    # names the file <module>/<file>, and the place is the expansion's: here one line down, since each statement got its
    # own. The code pictured shows where it was written.
    Scenario: A warning in a didSet of an @Observable class is reported where the code was written
      Given the file Sources/Shop/Till.swift of module Shop:
        """swift
        import Observation
        @Observable final class Till {
            var coins = 0 { didSet { count(); sort() } }
        }
        """
      And the build's standard error:
        """
        Shop/Till.swift:4:9: warning: result of call to 'sort()' is unused [expression_unused_result_call] [#NoUsage]
        `- /pkg/Sources/Shop/Till.swift:3:49: note: expanded code originates here
        1 | import Observation
        2 | @Observable final class Till {
        3 |     var coins = 0 { didSet { count(); sort() } }
          +--- macro expansion @ObservationTracked ----------------------------
          |3 |     didSet {
          |4 |         #sourceLocation(file: "Shop/Till.swift", line: 3)
          |5 |         count();
          |6 |         sort()
          |  |         `- warning: result of call to 'sort()' is unused [expression_unused_result_call] [#NoUsage]
          |7 |         #sourceLocation()
          |8 |     }
          +--------------------------------------------------------------------
        4 | }
        """
      When SwiftStats reads the build's output
      Then the compiler warnings are:
        | place                        | rule                          | message                              |
        | Sources/Shop/Till.swift:3:39 | expression_unused_result_call | result of call to 'sort()' is unused |
      And 0 warnings are dropped and 0 are unmapped

  Rule: Warnings with one place, one ID and one message are reported as one

    Scenario: A type and its initialiser, both deprecated, used at one place are two warnings
      Given the build's standard error:
        """
        /pkg/Sources/Shop/Till.swift:6:26: warning: 'OldTill' is deprecated: use Till [availability_deprecated] [#DeprecatedDeclaration]
        /pkg/Sources/Shop/Till.swift:6:26: warning: 'init()' is deprecated: use Till() [availability_deprecated] [#DeprecatedDeclaration]
        """
      When SwiftStats reads the build's output
      Then the compiler warnings are:
        | place                        | rule                    | message                            |
        | Sources/Shop/Till.swift:6:26 | availability_deprecated | 'OldTill' is deprecated: use Till  |
        | Sources/Shop/Till.swift:6:26 | availability_deprecated | 'init()' is deprecated: use Till() |
      And 0 warnings are dropped and 0 are unmapped

    Scenario: A macro's expansion has one warning twice, and another once
      The warnings in the expansion of a #macro call are placed at the end of the call, whatever their places in it.

      Given the build's standard error:
        """
        macro expansion #receipt:2:9: warning: 'guess()' is deprecated: count the coins [availability_deprecated] [#DeprecatedDeclaration]
        `- /pkg/Sources/Shop/Till.swift:4:21: note: expanded code originates here

        macro expansion #receipt:3:9: warning: 'guess()' is deprecated: count the coins [availability_deprecated] [#DeprecatedDeclaration]
        `- /pkg/Sources/Shop/Till.swift:4:21: note: expanded code originates here

        macro expansion #receipt:4:9: warning: 'peek()' is deprecated: open the till [availability_deprecated] [#DeprecatedDeclaration]
        `- /pkg/Sources/Shop/Till.swift:4:21: note: expanded code originates here
        """
      When SwiftStats reads the build's output
      Then the compiler warnings are:
        | place                        | rule                    | message                                  |
        | Sources/Shop/Till.swift:4:21 | availability_deprecated | 'guess()' is deprecated: count the coins |
        | Sources/Shop/Till.swift:4:21 | availability_deprecated | 'peek()' is deprecated: open the till    |

  Rule: Every scan compiles the whole package again, so none of its warnings goes missing

    # The compiler prints a warning only when it compiles the code, and the build directory is kept from scan to scan.
    # So before each build, SwiftStats deletes what the last one compiled of the package itself, and of the local
    # packages in its folder, whose warnings are in the report too. Package.swift is compiled every time by an option of
    # the build.
    Scenario: The package's own code goes, its plugins included, and its dependencies' stays built
      SwiftPM keeps compiled plugins in a folder of their own, by name with - as _.

      Given the package Shop with the targets:
        | name     | type    |
        | Till     | library |
        | make-tax | plugin  |
      And the last scan's build directory holds:
        | file                                         |
        | out/Intermediates.noindex/Shop.build/Till.o  |
        | out/Intermediates.noindex/Coins.build/Coin.o |
        | plugins/cache/make_tax                       |
        | plugins/cache/make_tax-state.json            |
        | plugins/cache/CoinPlugin                     |
        | plugins/cache/CoinPlugin-state.json          |
      When SwiftStats clears the build directory for the next build
      Then the build directory holds:
        | file                                         |
        | out/Intermediates.noindex/Coins.build/Coin.o |
        | plugins/cache/CoinPlugin                     |
        | plugins/cache/CoinPlugin-state.json          |

    Scenario: A local package in the package's folder is compiled again too, and one elsewhere isn't
      SwiftStats measures none of its functions, but a warning in it is in the package's folder, so it is in the report.
      The plugins of all packages go with it, since SwiftPM keeps them in one folder and names none's package.

      Given the package Shop with the targets:
        | name | type    |
        | Till | library |
      And the local packages it depends on:
        | name  | folder         |
        | Coins | Packages/Coins |
        | Tax   | ../Tax         |
      And the last scan's build directory holds:
        | file                                         |
        | out/Intermediates.noindex/Shop.build/Till.o  |
        | out/Intermediates.noindex/Coins.build/Coin.o |
        | out/Intermediates.noindex/Tax.build/Rate.o   |
        | plugins/cache/CoinPlugin                     |
      When SwiftStats clears the build directory for the next build
      Then the build directory holds:
        | file                                       |
        | out/Intermediates.noindex/Tax.build/Rate.o |
