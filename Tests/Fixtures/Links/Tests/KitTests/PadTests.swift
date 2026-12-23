import Kit
import Testing

@Test func padsByCount() { pad(by: 1) }
@Test func padsByText() { pad(by: "a") }
@Test func padsUncalled() {
    let pads: (String) -> Void = pad
    pads("b")
}
@Test func padsInside() {
    struct Local {
        func run() { pad(by: "local") }
    }
    func nested() { pad(by: "nested") }
    let closure = { pad(by: "closure") }
    nested()
    closure()
    Local().run()
}
