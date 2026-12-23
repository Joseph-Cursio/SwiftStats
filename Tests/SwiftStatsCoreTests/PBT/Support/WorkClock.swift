//
//  WorkClock.swift
//  SwiftStatsCoreTests
//
//  How much work a property's check has done: the processor time of the
//  thread it runs on. Time on the wall also counts the wait for a core
//  behind other tests and other programs, so a sixty-second limit on it
//  failed properties whose laws held (issue 68). A check that never
//  suspends stays on one thread, with no other test on it, and none here
//  does. One that did might go on after another test's work on the same
//  thread, which would count, or on another thread, where the time between
//  the two readings doesn't, since neither thread's clock shows it.
//

import Darwin

/// The processor time one check has used, read on the thread it runs on.
struct WorkClock {
    /// One reading of a thread's clock.
    struct Reading {
        /// The thread's system-wide identifier.
        let thread: UInt64
        /// The processor time the thread has used.
        let used: Duration

        /// The calling thread's clock now.
        static func now() -> Self {
            var identifier: UInt64 = 0
            pthread_threadid_np(nil, &identifier)
            return Self(thread: identifier, used: .nanoseconds(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)))
        }
    }

    /// The work done up to the last reading.
    private(set) var work = Duration.zero
    /// The last reading.
    private var last: Reading

    /// A clock that starts at `reading`, with no work done.
    init(startingAt reading: Reading) {
        last = reading
    }

    /// Adds the work done since the last reading, when `reading` is of the
    /// same thread; returns all the work done so far.
    @discardableResult
    mutating func read(_ reading: Reading) -> Duration {
        if reading.thread == last.thread {
            work += reading.used - last.used
        }
        last = reading
        return work
    }
}
