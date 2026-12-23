import Kit
import Testing

extension Tag {
    @Tag static var slow: Self
}

@Suite(.enabled(if: isReady())) struct TraitTests {
    @Test("Runs when ready", .enabled(if: isReady()), .tags(.slow)) func gated() {}
    @Test(.enabled(if: isReady()), arguments: [isReady()]) func argued(ready: Bool) {}
}
