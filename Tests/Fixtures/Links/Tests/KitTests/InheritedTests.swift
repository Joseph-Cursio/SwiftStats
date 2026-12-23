import Kit
import Testing

struct Diver: Speaker {
    func speak() -> String { String(depth()) }
}

@Test func measuresInherited() {
    let solid: any Solid = Crate()
    #expect(solid.volume() == 8)
    #expect(solid.label == "box")
}
@Test func measuresOwn() {
    let solid: any Solid = Vase()
    #expect(solid.volume() == 2)
}
@Test func speaksInherited() {
    let speaker: any Speaker = Host(name: "h")
    #expect(speaker.speak() == "hello")
}
@Test func startsInherited() {
    let engine: Engine = Truck()
    #expect(engine.start() == 2)
}
@Test func startsNearest() {
    let engine: Engine = Boat()
    #expect(engine.start() == 3)
}
@Test func speaksAsDouble() {
    let speaker: any Speaker = Diver()
    #expect(speaker.speak() == "1")
}

final class FakeLoader: NetLoader {
    override func load() -> Int { super.load() + 1 }
}

func make<Made: Makeable>(_ type: Made.Type) -> Made { Made(length: 1) }

@Test func loadsNearest() {
    let loader: any Loader = QuickLoader()
    #expect(loader.load() == 2)
}
@Test func loadsThroughSuper() {
    #expect(FakeLoader().load() == 2)
    #expect(SlowLoader().save() == 2)
}
@Test func sizesByDefault() {
    let sized: any Sized = Small()
    #expect(sized.size() == 1)
}
@Test func sizesItself() {
    let sized: any Sized = Large()
    #expect(sized.size() == 9)
}
@Test func makesDirectly() { _ = Window(length: 1); _ = Door(length: 1) }
@Test func makesThroughRequirement() { _ = make(Window.self); _ = make(Door.self) }
@Test func turns() {
    let dial = Watched()
    dial.turn = 2
    #expect(dial.turn == 1)
}
