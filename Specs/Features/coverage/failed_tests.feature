Feature: Which tests failed while coverage was measured
  scan --coverage runs the package's tests. When some fail, what the tests ran is still measured, and the report says
  that they failed and names them, so that nobody has to run the tests again to learn which.

  Swift Testing's failures come from the events it writes to a file, one JSON object per line, and XCTest's from the
  lines it prints. The samples are cut down from what Swift 6.4.4 gives. Swift Testing records the end of each test
  target's run, also when the target has no Swift Testing test.

  Docs/PRD.md §7.8 gives the whole rule and its limits.

  Rule: Each failed test is named with its test target and its class or suite

    Scenario: An XCTest test and a Swift Testing test fail
      Given the package's test targets:
        | target   |
        | KitTests |
      And XCTest printed:
        """
        Test Case '-[KitTests.TotalsTests testEmpty]' started.
        Test Case '-[KitTests.TotalsTests testEmpty]' passed (0.001 seconds).
        Test Case '-[KitTests.TotalsTests testSum]' started.
        /pkg/Tests/KitTests/TotalsTests.swift:9: error: -[KitTests.TotalsTests testSum] : XCTAssertEqual failed: ("1") is not equal to ("2")
        Test Case '-[KitTests.TotalsTests testSum]' failed (0.001 seconds).
        """
      And Swift Testing recorded these events:
        """
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.Parsing/readsNumbers()/ParsingTests.swift:5:6"}}
        {"kind":"event","payload":{"kind":"runEnded","messages":[{"symbol":"pass"}]}}
        """
      When swift test exits with status 1
      Then the report says of the coverage run:
        """
        tests failing (swift test exited 1): `KitTests.Parsing/readsNumbers()`, `KitTests.TotalsTests/testSum`;
        coverage merged from the test processes' profiles
        """

    Scenario: Two tests of one name, in different suites
      Given the package's test targets:
        | target   |
        | KitTests |
      And Swift Testing recorded these events:
        """
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.Parsing/fails()/ParsingTests.swift:5:6"}}
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.Printing/fails()/PrintingTests.swift:8:6"}}
        {"kind":"event","payload":{"kind":"runEnded","messages":[{"symbol":"pass"}]}}
        """
      When swift test exits with status 1
      Then the report says of the coverage run:
        """
        tests failing (swift test exited 1): `KitTests.Parsing/fails()`, `KitTests.Printing/fails()`;
        coverage merged from the test processes' profiles
        """

    # Only their files tell them apart, so here the file, the line and the column stay.
    Scenario: Two private tests of one name, in different files
      Given the package's test targets:
        | target   |
        | KitTests |
      And Swift Testing recorded these events:
        """
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.fails()/ParsingTests.swift:5:2"}}
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.fails()/PrintingTests.swift:8:2"}}
        {"kind":"event","payload":{"kind":"runEnded","messages":[{"symbol":"pass"}]}}
        """
      When swift test exits with status 1
      Then the report says of the coverage run:
        """
        tests failing (swift test exited 1): `KitTests.fails()/ParsingTests.swift:5:2`,
        `KitTests.fails()/PrintingTests.swift:8:2`;
        coverage merged from the test processes' profiles
        """

    Scenario: A parameterised test that fails for two of its arguments
      Given the package's test targets:
        | target   |
        | KitTests |
      And Swift Testing recorded these events:
        """
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.doubles(_:)/TotalsTests.swift:7:2"}}
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.doubles(_:)/TotalsTests.swift:7:2"}}
        {"kind":"event","payload":{"kind":"runEnded","messages":[{"symbol":"pass"}]}}
        """
      When swift test exits with status 1
      Then the report says of the coverage run:
        """
        tests failing (swift test exited 1): `KitTests.doubles(_:)`;
        coverage merged from the test processes' profiles
        """

  Rule: What isn't a failure of the package's own tests isn't named

    Scenario: A known issue
      Given the package's test targets:
        | target   |
        | KitTests |
      And Swift Testing recorded these events:
        """
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"passWithKnownIssue"}],"testID":"KitTests.roundsUp()/TotalsTests.swift:9:2"}}
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.doubles(_:)/TotalsTests.swift:7:2"}}
        {"kind":"event","payload":{"kind":"runEnded","messages":[{"symbol":"pass"}]}}
        """
      When swift test exits with status 1
      Then the report says of the coverage run:
        """
        tests failing (swift test exited 1): `KitTests.doubles(_:)`;
        coverage merged from the test processes' profiles
        """

    # The class of the printed test is in no test target of the package. It could be one that a helper module gives the
    # tests, so the report leaves open that others failed.
    Scenario: A test that prints another test run's output
      Given the package's test targets:
        | target   |
        | KitTests |
      And XCTest printed:
        """
        Test Case '-[KitTests.RunnerTests testReport]' started.
        Test Case '-[Sample.SampleTests testBad]' started.
        Test Case '-[Sample.SampleTests testBad]' failed (0.001 seconds).
        Test Case '-[KitTests.RunnerTests testReport]' failed (0.001 seconds).
        """
      And Swift Testing recorded these events:
        """
        {"kind":"event","payload":{"kind":"runEnded","messages":[{"symbol":"pass"}]}}
        """
      When swift test exits with status 1
      Then the report says of the coverage run:
        """
        tests failing (swift test exited 1), among them `KitTests.RunnerTests/testReport`;
        coverage merged from the test processes' profiles
        """

  Rule: The report says when it may not name them all

    # testExit calls exit(0), so nobody knows how the tests after it would have gone.
    Scenario: A test that ends the whole process
      Given the package's test targets:
        | target   |
        | KitTests |
      And XCTest printed:
        """
        Test Case '-[KitTests.ToolTests testArguments]' started.
        Test Case '-[KitTests.ToolTests testArguments]' failed (0.001 seconds).
        Test Case '-[KitTests.ToolTests testExit]' started.
        """
      And Swift Testing recorded these events:
        """
        {"kind":"event","payload":{"kind":"runEnded","messages":[{"symbol":"pass"}]}}
        """
      When swift test exits with status 1
      Then the report says of the coverage run:
        """
        tests failing (swift test exited 1), among them `KitTests.ToolTests/testArguments`;
        coverage merged from the test processes' profiles
        """

    # A class's tearDown calls exit(1) after its last test, so the tests of the classes after it never ran.
    Scenario: A process that ends between two tests
      Given the package's test targets:
        | target   |
        | KitTests |
      And XCTest printed:
        """
        Test Suite 'All tests' started at 2026-12-27 20:00:00.000.
        Test Case '-[KitTests.ToolTests testArguments]' started.
        Test Case '-[KitTests.ToolTests testArguments]' failed (0.001 seconds).
        """
      And Swift Testing recorded these events:
        """
        {"kind":"event","payload":{"kind":"runEnded","messages":[{"symbol":"pass"}]}}
        """
      When swift test exits with status 1
      Then the report says of the coverage run:
        """
        tests failing (swift test exited 1), among them `KitTests.ToolTests/testArguments`;
        coverage merged from the test processes' profiles
        """

    Scenario: A test target whose Swift Testing run didn't end
      Given the package's test targets:
        | target    |
        | KitTests  |
        | ToolTests |
      And Swift Testing recorded these events:
        """
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.doubles(_:)/TotalsTests.swift:7:2"}}
        {"kind":"event","payload":{"kind":"runEnded","messages":[{"symbol":"pass"}]}}
        """
      When swift test exits with status 1
      Then the report says of the coverage run:
        """
        tests failing (swift test exited 1), among them `KitTests.doubles(_:)`;
        coverage merged from the test processes' profiles
        """

    Scenario: More than 20 failed tests
      Given the package's test targets:
        | target   |
        | KitTests |
      And Swift Testing recorded these events:
        """
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.case01()/Cases.swift:3:2"}}
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.case02()/Cases.swift:4:2"}}
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.case03()/Cases.swift:5:2"}}
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.case04()/Cases.swift:6:2"}}
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.case05()/Cases.swift:7:2"}}
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.case06()/Cases.swift:8:2"}}
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.case07()/Cases.swift:9:2"}}
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.case08()/Cases.swift:10:2"}}
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.case09()/Cases.swift:11:2"}}
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.case10()/Cases.swift:12:2"}}
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.case11()/Cases.swift:13:2"}}
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.case12()/Cases.swift:14:2"}}
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.case13()/Cases.swift:15:2"}}
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.case14()/Cases.swift:16:2"}}
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.case15()/Cases.swift:17:2"}}
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.case16()/Cases.swift:18:2"}}
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.case17()/Cases.swift:19:2"}}
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.case18()/Cases.swift:20:2"}}
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.case19()/Cases.swift:21:2"}}
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.case20()/Cases.swift:22:2"}}
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.case21()/Cases.swift:23:2"}}
        {"kind":"event","payload":{"kind":"issueRecorded","messages":[{"symbol":"fail"}],"testID":"KitTests.case22()/Cases.swift:24:2"}}
        {"kind":"event","payload":{"kind":"runEnded","messages":[{"symbol":"pass"}]}}
        """
      When swift test exits with status 1
      Then the report says of the coverage run:
        """
        tests failing (swift test exited 1):
        `KitTests.case01()`, `KitTests.case02()`, `KitTests.case03()`, `KitTests.case04()`, `KitTests.case05()`,
        `KitTests.case06()`, `KitTests.case07()`, `KitTests.case08()`, `KitTests.case09()`, `KitTests.case10()`,
        `KitTests.case11()`, `KitTests.case12()`, `KitTests.case13()`, `KitTests.case14()`, `KitTests.case15()`,
        `KitTests.case16()`, `KitTests.case17()`, `KitTests.case18()`, `KitTests.case19()`, `KitTests.case20()` and 2 more;
        coverage merged from the test processes' profiles
        """

    # A failure in a class's setUp belongs to no test.
    Scenario: No failed test is known by name
      Given the package's test targets:
        | target   |
        | KitTests |
      And XCTest printed:
        """
        /pkg/Tests/KitTests/TotalsTests.swift:4: error: -[KitTests.TotalsTests (null)] : failed - no database
        """
      And Swift Testing recorded these events:
        """
        {"kind":"event","payload":{"kind":"runEnded","messages":[{"symbol":"pass"}]}}
        """
      When swift test exits with status 1
      Then the report says of the coverage run:
        """
        tests failing (swift test exited 1);
        coverage merged from the test processes' profiles
        """
