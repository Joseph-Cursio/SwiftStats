import Kit
import Testing

let global = Event(name: "global")

struct Fixture {
    let held = Event(name: "held", times: 2)
    func shouted() -> String { held.shout }
}

func even(_ count: Int) -> Bool { count == 0 || odd(count - 1) }
func odd(_ count: Int) -> Bool { count > 0 && (even(count - 1) || Event(name: "odd")[0] == 1) }

@Suite struct EventTests {
    let fixture = Fixture()

    @Test func emitsImplicitly() { emit(.init(name: "a")) }
    @Test func casts() { _ = .init(name: "b") as Event }
    @Test func readsThroughFixture() { #expect(fixture.held.shout == "HELDHELD") }
    @Test func readsThroughHelper() { #expect(fixture.shouted() == "HELDHELD") }
    @Test func readsGlobal() { #expect(global[1] == 1) }
    @Test func adds() { _ = global + global }
    @Test func recurses() { #expect(even(2)) }
    @Test(arguments: [Event(name: "p", times: 1)]) func takes(event: Event) {}
}
