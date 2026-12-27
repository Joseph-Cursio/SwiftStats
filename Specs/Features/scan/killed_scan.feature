Feature: What a killed scan leaves running
  `scan --index`, `scan --coverage` and `scan --mutation` run commands that
  can take minutes: a build, or the package's tests. A scan that is
  interrupted, by Ctrl-C for one, stops them first. One that is killed
  outright, by `kill -9` or a force quit, can't, and they go on. The next
  scan would share the build directory with them, so it doesn't start that
  step until they have ended, and it says which process to stop. So it does
  for the compile jobs and test processes such a command leaves when it
  ends, which it starts but doesn't always stop.

  # N stands for the number of the process, as `ps` lists it. `kill -INT`
  # does what Ctrl-C does. Without `-INT` the command would end but the tests
  # it runs would not. The rest of the scan goes on, and is stored.
  Rule: The step fails and names the process while it runs

    Scenario Outline: A build that a killed scan --<step> started is still running
      Given a scan --<step> that was killed while its build ran
      When SwiftStats scans the package again with --<step>
      Then that step fails, since "a process an earlier scan --<step> started is still running; stop it with `kill -INT N`, or wait for it to end, then scan again"

      Examples:
        | step     |
        | index    |
        | coverage |

    # --mutation is the same while its first build runs. Once SwiftMutator
    # runs, SwiftMutator's own lock says so.

  Rule: Nothing else that happened to the earlier scan holds up the next one

    Scenario: The build has ended since
      Given a scan --index that was killed while its build ran
      And that build has ended since
      When SwiftStats scans the package again with --index
      Then that step runs a build of its own

    # They build in different directories.
    Scenario: The killed scan was running the other step
      Given a scan --index that was killed while its build ran
      When SwiftStats scans the package again with --coverage
      Then that step runs a build of its own

  # `swift build` can end before the compile jobs it started do, even when
  # Ctrl-C stops it. They end by themselves, mostly within seconds, so a scan
  # started again at once waits for them, for 10 seconds at most.
  Rule: Compile jobs a stopped scan left get a few seconds to end

    Scenario: A new scan at once after Ctrl-C
      Given a scan --index that Ctrl-C stopped while its build ran
      And a compile job of that build ends a second after the next scan reaches it
      When SwiftStats scans the package again with --index
      Then that step runs a build of its own, once the compile job has ended

    # N is the compile job's number now.
    Scenario: A compile job that goes on
      Given a scan --index that Ctrl-C stopped while its build ran
      And a compile job of that build is still running
      When SwiftStats scans the package again with --index
      Then that step fails, since "a process an earlier scan --index started is still running; stop it with `kill -INT N`, or wait for it to end, then scan again"

  # A test process runs for as long as its tests take, so there is no use in
  # waiting. Its coverage would be counted among the next scan's.
  Rule: Tests a killed scan left hold up the next one, though nothing runs them

    Scenario: The scan was killed, and so was its `swift test`
      Given a scan --coverage that was killed while its tests ran
      And its swift test was killed too, which left a test process running
      When SwiftStats scans the package again with --coverage
      Then that step fails, since "a process an earlier scan --coverage started is still running; stop it with `kill -INT N`, or wait for it to end, then scan again"

    # SwiftMutator ends its tests when only it is killed, but not when all of
    # it is, as by `killall -9 swift-mutator`.
    Scenario: The scan was killed, and so was its SwiftMutator
      Given a scan --mutation that was killed while its tests ran
      And its SwiftMutator was killed too, which left a test process running
      When SwiftStats scans the package again with --mutation
      Then that step fails, since "a process an earlier scan --mutation started is still running; stop it with `kill -INT N`, or wait for it to end, then scan again"

    # That scan ends too, and removes the copy that the tests still run in.
    Scenario: Only the scan's SwiftMutator was killed
      Given a scan --mutation whose tests are still running
      And its SwiftMutator was killed, which ended the scan but left a test process running
      When SwiftStats scans the package again with --mutation
      Then that step fails, since "a process an earlier scan --mutation started is still running; stop it with `kill -INT N`, or wait for it to end, then scan again"

  Rule: A scan that still runs is another scan

    Scenario Outline: Two scans --<step> at once
      Given a scan --<step> whose build is still running
      When SwiftStats scans the package again with --<step>
      Then that step fails, since "another scan --<step> is running in this package"

      Examples:
        | step     |
        | index    |
        | coverage |
