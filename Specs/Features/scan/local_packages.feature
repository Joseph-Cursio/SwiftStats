Feature: Local packages that a scan leaves out
  A scan covers one package. When that package keeps code in local packages inside its own folder, the scan and the
  report say which weren't scanned and how much they hold, so the numbers don't look like the whole project's.
  Docs/PRD.md §7.14 gives the whole rule.

  Rule: A package in the folder that the scanned one depends on is named, with its size

    Scenario: Most of the code is in a local package
      Given the packages:
        | folder             | depends on     | lines |
        | App                | Packages/Rules | 40    |
        | App/Packages/Rules |                | 900   |
      When SwiftStats scans the package App
      Then the report says these packages weren't scanned:
        | folder         | files | lines |
        | Packages/Rules | 1     | 900   |
      And the scan says "Not scanned: 1 local package in this folder that App depends on (1 source file, 900 lines). This scan covers 1 source file, 40 lines. The report lists what it leaves out."

    Scenario: One local package depends on another
      Given the packages:
        | folder              | depends on     | lines |
        | App                 | Packages/Rules | 40    |
        | App/Packages/Rules  | ../Models      | 900   |
        | App/Packages/Models |                | 70    |
      When SwiftStats scans the package App
      Then the report says these packages weren't scanned:
        | folder          | files | lines |
        | Packages/Rules  | 1     | 900   |
        | Packages/Models | 1     | 70    |

  Rule: Other packages aren't named

    Scenario: The package it depends on is beside it
      Given the packages:
        | folder | depends on | lines |
        | App    | ../Rules   | 40    |
        | Rules  |            | 900   |
      When SwiftStats scans the package App
      Then the report doesn't say that a package wasn't scanned

    # Most of these are test fixtures and samples.
    Scenario: Nothing depends on the package in its folder
      Given the packages:
        | folder              | depends on | lines |
        | App                 |            | 40    |
        | App/Fixtures/Sample |            | 900   |
      When SwiftStats scans the package App
      Then the report doesn't say that a package wasn't scanned

    Scenario: The configuration excludes the package's folder
      Given the packages:
        | folder           | depends on   | lines |
        | App              | Vendor/Rules | 40    |
        | App/Vendor/Rules |              | 900   |
      And the configuration:
        """yaml
        excluded:
          - "Vendor/**"
        """
      When SwiftStats scans the package App
      Then the report doesn't say that a package wasn't scanned
