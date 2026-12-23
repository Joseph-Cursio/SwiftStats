import Kit
import Testing

func anySpeaker() -> any Speaker { Dog() }

@Test func speaks() { #expect(Dog().speak() == "woof") }
@Test func speaksAsAny() { #expect(anySpeaker().speak() == "woof") }
@Test func greets() { #expect(greet(Cat()) == "meow") }
@Test func measures() {
    let shape: Shape = Square()
    #expect(shape.area() == 4)
}
