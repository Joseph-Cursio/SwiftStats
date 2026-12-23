//
//  PropertyRunOut.swift
//  SwiftStatsCoreTests
//
//  Which running tasks had a property check that a limit stopped. Such a
//  check drew fewer inputs than its count, so an antecedent that never
//  fired says nothing about the law, and `AntecedentTally` asks here
//  before it says so. Kept by task, since a test's body and its check
//  share one and each case of a test has its own. A task's identity may
//  be used again once it ends, so each check clears its own first, and
//  the tally clears it as it asks. A class behind an `NSLock`, as
//  `FirstFailureLatch` is.
//

import Foundation

/// The tasks whose last property check a limit stopped.
final class PropertyRunOut: @unchecked Sendable { // every `var` is behind `lock`
    /// The one record of this process.
    private static let shared = PropertyRunOut()

    /// The running task's identity; nil outside a task.
    private static var task: Int? {
        withUnsafeCurrentTask { $0?.hashValue }
    }

    /// Guards `tasks`.
    private let lock = NSLock()
    /// The tasks whose last check a limit stopped.
    private var tasks: Set<Int> = []

    /// Notes that a limit stopped the running task's check.
    static func note() {
        if let task {
            shared.lock.withLock { _ = shared.tasks.insert(task) }
        }
    }

    /// Forgets the running task's last check, as a new one starts; whether
    /// a limit had stopped it.
    @discardableResult
    static func clear() -> Bool {
        guard let task else {
            return false
        }
        return shared.lock.withLock { shared.tasks.remove(task) != nil }
    }

    deinit {
        // Nothing to release.
    }
}
