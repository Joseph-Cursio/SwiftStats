Feature: The copy of the package that mutations are tested in
  `scan --mutation` changes code to see whether a test fails, so it works in a
  copy of the package's repository and leaves the package as it is. The copy
  has what git carries, with the edits that aren't committed. Repositories
  inside it are copied as they are on disk, because the package may build with
  them. Nothing is fetched.

  Background:
    Given the file Sources/App/App.swift of module App:
      """swift
      func isLow(_ value: Int) -> Bool { value < 2 }
      """

  Rule: Repositories inside the package are in the copy as they are on disk

    Scenario: A submodule
      Given the submodule Vendor/Core holds the file Sources/Core/Core.swift:
        """
        public let limit = 1
        """
      When SwiftStats runs the mutations of the package
      Then SwiftMutator is given the file Vendor/Core/Sources/Core/Core.swift:
        """
        public let limit = 1
        """

    Scenario: A submodule with an edit that isn't committed
      Given the submodule Vendor/Core holds the file Sources/Core/Core.swift:
        """
        public let limit = 1
        """
      And an edit that isn't committed makes the file Vendor/Core/Sources/Core/Core.swift:
        """
        public let limit = 2
        """
      When SwiftStats runs the mutations of the package
      Then SwiftMutator is given the file Vendor/Core/Sources/Core/Core.swift:
        """
        public let limit = 2
        """

    Scenario: A repository that git doesn't track in this one
      Given the untracked repository Local/Side holds the file Sources/Side/Side.swift:
        """
        public let side = 1
        """
      When SwiftStats runs the mutations of the package
      Then SwiftMutator is given the file Local/Side/Sources/Side/Side.swift:
        """
        public let side = 1
        """

    Scenario: A file in a repository that can't be read is left out, since the package may not use it
      Given the untracked repository Local/Side holds the file Side.swift:
        """
        public let side = 1
        """
      And the untracked repository Local/Side holds the file private.txt:
        """
        Not for everyone.
        """
      But the file Local/Side/private.txt can't be read
      When SwiftStats runs the mutations of the package
      Then SwiftMutator isn't given the file Local/Side/private.txt
      But SwiftMutator is given the file Local/Side/Side.swift:
        """
        public let side = 1
        """

  # Finder's Locked, or `chflags uchg`. A locked copy couldn't be removed.
  Rule: A locked file stays locked in the package only

    Scenario Outline: A locked file <where>
      Given the submodule Vendor/Core holds the file Core.swift:
        """
        public let limit = 1
        """
      And an edit that isn't committed makes the file Notes.txt:
        """
        To do.
        """
      But the file <file> is locked
      When SwiftStats runs the mutations of the package
      Then the copy is removed, and the file <file> is still locked

      Examples:
        | where                    | file                   |
        | of a submodule           | Vendor/Core/Core.swift |
        | that isn't committed yet | Notes.txt              |

  Rule: Results stand only for the submodules they were made with

    Background:
      Given the submodule Vendor/Core holds the file Sources/Core/Core.swift:
        """
        public let limit = 1
        """

    Scenario: A scan after another edit in a submodule can't keep the results
      Given an edit that isn't committed makes the file Vendor/Core/Sources/Core/New.swift:
        """
        public let new = 1
        """
      But an edit after the mutation run makes the file Vendor/Core/Sources/Core/New.swift:
        """
        public let new = 2
        """
      When SwiftStats scans the package again after its mutation run
      Then that scan can't keep the mutation results, since "the uncommitted changes differ"

    Scenario: Testing what changed since an earlier commit names a submodule that moved to another commit
      Given a later commit of the submodule Vendor/Core makes its file Sources/Core/Core.swift:
        """
        public let limit = 2
        """
      When SwiftStats runs the mutations of what changed with the submodule's later commit
      Then the mutation run's note ends with "(`Vendor/Core`), so carried verdicts weren't retested against it"

  Rule: A build that fails in the copy says what the copy may lack

    Scenario: The tests need a file that git ignores
      Given the tests build only with the file Sources/App/Keys.txt, which git ignores
      When SwiftStats runs the mutations of the package
      Then the mutation run fails, since "the warm build (`swift build --build-tests`) exited 1: `error: no Sources/App/Keys.txt`; the copy it ran in holds only this repository, so a local package outside it that is given by a relative path is missing, and so are most files git ignores and the repository's own settings, such as core.autocrlf. Left out, since git ignores them: `Sources/App/Keys.txt`"
