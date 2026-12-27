//
//  MutationLock.swift
//  SwiftStatsCore
//
//  The lock a mutation step holds (M6, design §1.2): `StepLock` on
//  `.swiftstats/mutation/.lock`, taken before the copy is touched and held
//  until the step ends, so a second `scan --mutation` in the same package
//  fails at once rather than removing the first one's copy. The warm build
//  holds it too, so one that a killed scan left running still does (issue
//  62); SwiftMutator doesn't, since it has a lock of its own
//  (`MutationLiveRun`). The step itself looks for compile jobs and tests
//  that outlived either (`MutationSession`): `scan` also takes this lock
//  only to forget kept results, which touches no copy.
//

import Foundation

/// Runs work while holding a package's mutation lock.
enum MutationLock {
    /// `body`'s result, run with the lock of the package whose mutation
    /// folder is `directory` held; a failure, without running `body`, when
    /// the lock can't be taken (`StepLock`).
    static func holding<Value>(
        _ directory: MutationDirectory,
        _ body: (StepLock) throws(MutationFailure) -> Value
    ) throws(MutationFailure) -> Value {
        let lock: StepLock
        do {
            lock = try StepLock(.mutation, in: directory.root.deletingLastPathComponent())
        } catch {
            throw MutationFailure(description: error.description)
        }
        defer { lock.release() }
        return try body(lock)
    }
}
