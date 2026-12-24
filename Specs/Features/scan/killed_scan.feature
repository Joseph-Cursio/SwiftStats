Feature: What a killed scan leaves running
  `scan --index`, `scan --coverage` and `scan --mutation` run commands that
  can take minutes: a build, or the package's tests. A scan that is
  interrupted, by Ctrl-C for one, stops them first. One that is killed
  outright, by `kill -9` or a force quit, can't, and they go on. The next
  scan would share the build directory with them, so it doesn't start that
  step until they have ended, and it says which process to stop.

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

  Rule: A scan that still runs is another scan

    Scenario Outline: Two scans --<step> at once
      Given a scan --<step> whose build is still running
      When SwiftStats scans the package again with --<step>
      Then that step fails, since "another scan --<step> is running in this package"

      Examples:
        | step     |
        | index    |
        | coverage |
