Feature: Clones that one commit changed and another copy didn't get
  Two copies of the same code should usually change together. SwiftStats compares a package with an earlier scan of it,
  and lists the clones SwiftCloneDetector found then of which one copy was edited since and another wasn't: perhaps a
  fix was made in one place only.

  A copy counts as edited when a commit edited its own code. An edit elsewhere in the function that holds it doesn't
  count, nor does moving, reindenting or commenting it, nor a sweep: a commit that changed so many of the package's
  Swift files that it says nothing about any one function. Here a sweep is a commit that changed more than one.

  Docs/PRD.md §8 gives the whole rule.

  Background:
    Given the configuration:
      """yaml
      history:
        bulk_files: 1
      """
    And the file Sources/Shop/Totals.swift of module Shop:
      """swift
      func price(_ items: [Item]) -> Int {
          var total = 0
          for item in items {
              total += item.price
          }
          return total
      }

      func weight(_ items: [Item]) -> Int {
          var total = 10
          for item in items {
              total += item.price
          }
          return total + 1
      }
      """
    And SwiftCloneDetector finds a sequence clone at:
      | file                       | lines |
      | Sources/Shop/Totals.swift  | 3-5   |
      | Sources/Shop/Totals.swift  | 11-13 |

  Rule: A copy is changed when a commit edited its own code

    Scenario: A fix made in one copy only
      Given the later commit "Count each item's quantity" writes the file Sources/Shop/Totals.swift:
        """swift
        func price(_ items: [Item]) -> Int {
            var total = 0
            for item in items {
                total += item.price * item.quantity
            }
            return total
        }

        func weight(_ items: [Item]) -> Int {
            var total = 10
            for item in items {
                total += item.price
            }
            return total + 1
        }
        """
      When SwiftStats compares the clones with the first commit's
      Then the divergent clones are:
        | changed                          | unchanged                         |
        | func price(_: [Item]) -> Int     | func weight(_: [Item]) -> Int     |

    # The sweep left every line of the loop in another file, where a diff of the two files shows it as new. The second
    # commit changed the function, but not the loop.
    Scenario: A sweep moves a copy, and another commit edits the function around it
      Given the later commit "One function to a file" writes the file Sources/Shop/Price.swift:
        """swift
        func price(_ items: [Item]) -> Int {
            var total = 0
            for item in items {
                total += item.price
            }
            return total
        }
        """
      And the later commit "One function to a file" writes the file Sources/Shop/Totals.swift:
        """swift
        func weight(_ items: [Item]) -> Int {
            var total = 10
            for item in items {
                total += item.price
            }
            return total + 1
        }
        """
      And the later commit "Add the delivery fee" writes the file Sources/Shop/Price.swift:
        """swift
        func price(_ items: [Item]) -> Int {
            var total = 5
            for item in items {
                total += item.price
            }
            return total
        }
        """
      When SwiftStats compares the clones with the first commit's
      Then there are no divergent clones

    # Each commit is asked what it did itself, so the sweep's edit isn't taken for the other commit's.
    Scenario: A sweep edits a copy, and another commit edits the function around it
      Given the later commit "Rename price to cost" writes the file Sources/Shop/Totals.swift:
        """swift
        func price(_ items: [Item]) -> Int {
            var total = 0
            for item in items {
                total += item.cost
            }
            return total
        }

        func weight(_ items: [Item]) -> Int {
            var total = 10
            for item in items {
                total += item.price
            }
            return total + 1
        }
        """
      And the later commit "Rename price to cost" writes the file Sources/Shop/Item.swift:
        """swift
        func cost() -> Int { 1 }
        """
      And the later commit "Add the delivery fee" writes the file Sources/Shop/Totals.swift:
        """swift
        func price(_ items: [Item]) -> Int {
            var total = 5
            for item in items {
                total += item.cost
            }
            return total
        }

        func weight(_ items: [Item]) -> Int {
            var total = 10
            for item in items {
                total += item.price
            }
            return total + 1
        }
        """
      When SwiftStats compares the clones with the first commit's
      Then there are no divergent clones

    # The sweep left the copy in place with more in it. The fix is still a fix to the copy.
    Scenario: A sweep adds to a copy, and another commit fixes that copy only
      Given the later commit "Audit every sale" writes the file Sources/Shop/Totals.swift:
        """swift
        func price(_ items: [Item]) -> Int {
            var total = 0
            for item in items {
                audit(item, against: ledger, at: .now)
                total += item.price
            }
            return total
        }

        func weight(_ items: [Item]) -> Int {
            var total = 10
            for item in items {
                total += item.price
            }
            return total + 1
        }
        """
      And the later commit "Audit every sale" writes the file Sources/Shop/Ledger.swift:
        """swift
        func audit() -> Int { 1 }
        """
      And the later commit "Count each item's quantity" writes the file Sources/Shop/Totals.swift:
        """swift
        func price(_ items: [Item]) -> Int {
            var total = 0
            for item in items {
                audit(item, against: ledger, at: .now)
                total += item.price * item.quantity
            }
            return total
        }

        func weight(_ items: [Item]) -> Int {
            var total = 10
            for item in items {
                total += item.price
            }
            return total + 1
        }
        """
      When SwiftStats compares the clones with the first commit's
      Then the divergent clones are:
        | changed                          | unchanged                         |
        | func price(_: [Item]) -> Int     | func weight(_: [Item]) -> Int     |
