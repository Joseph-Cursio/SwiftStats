Feature: Which functions of two near copies are compared
  SwiftCloneDetector can find that two whole types are near copies. SwiftStats then sets their functions against each
  other by signature, to say which was edited since and which wasn't. That two types are close doesn't make each pair of
  their functions so: two rules can share all they do but the one method that tells them apart. So two functions are
  only set against each other when they are alike themselves: when they share three fifths of their code, whatever their
  names, numbers and text.

  Docs/PRD.md §8 gives the whole rule.

  Background:
    Given the file Sources/Shop/Rules.swift of module Shop:
      """swift
      struct StockRule {
          func start(_ items: [Item]) -> Int {
              let first = items.count
              return first + 1
          }

          func finish() {
              for item in found {
                  report(item, at: 1)
              }
          }
      }

      struct PriceRule {
          func start(_ items: [Item]) -> Int {
              let count = items.count
              return count + 2
          }

          func finish() {
              guard let last = stack.popLast(), last.isOpen else { return }
              switch last.kind {
              case .sale: total -= last.price
              case .refund: total = max(total, 0)
              }
          }
      }
      """
    And SwiftCloneDetector finds a near-miss clone at:
      | file                     | lines |
      | Sources/Shop/Rules.swift | 1-12  |
      | Sources/Shop/Rules.swift | 14-27 |

  Rule: Functions of one signature are compared when they are alike

    Scenario Outline: An edit to one method of a near copy
      Given the later commit "Edit a rule" replaces <old> with <new> in the file Sources/Shop/Rules.swift
      When SwiftStats compares the clones with the first commit's
      Then the divergent clones are:
        | changed   | unchanged   |
        | <changed> | <unchanged> |

      Examples: Both rules start alike
        | old         | new         | changed                                     | unchanged                                   |
        | "first + 1" | "first + 3" | StockRule::func start(_: [Item]) -> Int     | PriceRule::func start(_: [Item]) -> Int     |
        | "count + 2" | "count + 3" | PriceRule::func start(_: [Item]) -> Int     | StockRule::func start(_: [Item]) -> Int     |

    # Both types have a `finish()`, and nothing else about the two is the same.
    Scenario: An edit to a method the other type has only by name
      Given the later commit "Edit a rule" replaces "at: 1" with "at: 2" in the file Sources/Shop/Rules.swift
      When SwiftStats compares the clones with the first commit's
      Then there are no divergent clones
