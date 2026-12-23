import Foundation

/// Work that waits, on a thread of its own. Reading an index store blocks
/// its thread until a task has run (`BlockingAsync`), so scenarios that did
/// it on Swift concurrency's threads could take every one of them, and then
/// wait for each other for ever.
enum OwnThread {
    /// What `body` returns or throws, once it has run on a new thread.
    static func run<Value: Sendable>(_ body: @escaping @Sendable () throws -> Value) async throws -> Value {
        try await withCheckedThrowingContinuation { continuation in
            Thread { continuation.resume(with: Result(catching: body)) }.start()
        }
    }
}
