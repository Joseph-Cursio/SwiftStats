//
//  MacroWarningTests+Uses.swift
//  SwiftStatsCoreTests
//
//  The uses of macros whose expansions repeat a warning, for
//  `MacroWarningTests`.
//

extension MacroWarningTests {
    /// Every kind of macro, as the compiler places its expansion.
    static let uses = [
        Use("a call", "#expect", "func f() { #expect(‹guess() == 1)› }"),
        Use("a call over lines", "#expect", "func f() {\n    #expect(\n        ‹guess()\n            == 1\n    )›\n}"),
        Use(
            "a call with a trailing closure",
            "#expect",
            "func f() {\n    #expect(throws: E.self) {\n        ‹guess()\n    }›\n}"
        ),
        Use(
            "a call after characters of several bytes",
            "#expect",
            "func é() { #expect(\"é👩‍👩‍👧\" == \"é\" && ‹guess() == 1)› }"
        ),
        Use("a call in a call", "#require", "func f() { #expect(try #require(‹guess()) == 1)› }"),
        Use("a call as a declaration", "#make", "struct S { #make(‹guess())› }"),
        Use("a call that ends a declaration", "#same", "struct S { var x = #same(‹guess())› }"),
        Use("a macro on a variable", "@Peer", "struct S { @Peer var a = ‹guess()›; var other = 1 }"),
        Use("a macro on a function", "@Peer", "struct S { @Peer func a() { _ = ‹guess() }› }"),
        Use("a macro on a variable whose value is a call", "@Peer", "struct S { @Peer var a = #same(‹guess())› }"),
        Use(
            "a macro a type's macro puts on a member",
            "@Tracked",
            "@Observed class C {\n    public var x = ‹guess()›\n}"
        ),
        Use("a macro that adds members", "@Member", "@Member struct S {\n    var b = ‹guess()\n    // The end.\n›}"),
        Use("a macro that adds members, on one line", "@Member", "@Member struct S { var b = ‹guess() ›}"),
        Use(
            "a macro that adds members, no space before the brace",
            "@Member",
            "@Member struct S {var b = ‹guess(); var c = 1›}"
        ),
        Use(
            "a macro that adds members, after a type's brace",
            "@Member",
            "@Member struct S {\n    var b = ‹guess()\n    struct In { var c = 1 }›}"
        ),
        Use("a call in what a peer macro copies", "#same", "struct S { @Peer var a = #same(‹guess()) + #same(3)› }"),
        Use(
            "a call in what a member macro adds, after a call",
            "#same",
            "@Member struct S { var a = #same(‹guess()); var b = #same(3)›}"
        ),
        Use("a macro that adds an extension", "@Ext", "@Ext struct S {\n    var c = ‹guess()\n}›"),
        Use(
            "a macro that adds an extension, on a type in another",
            "@Ext",
            "enum Space {\n    @Ext struct S { var c = ‹guess() }\n\n    static let other = 1\n}›"
        ),
        Use("a macro two types' macros put on a member", "@Peer", "@Out struct S { struct In { var a = ‹guess()› } }"),
        Use("a call in what a member macro adds", "#same", "@Member struct S {\n    var b = ‹guess()\n›}"),
        Use("a macro that adds an accessor", "@Acc", "struct S { @Acc var a: Int = ‹guess()› }"),
        Use("an accessor beside another", "@Acc", "struct S { @Acc var a: Int {› get { ‹guess() } } }"),
        Use(
            "an accessor beside another, over lines",
            "@Acc",
            "struct S {\n    @Acc static var a: Int\n    {› // Read only.\n        get { ‹guess() }\n    }\n}"
        ),
        Use("an accessor of a subscript", "@Acc", "struct S { @Acc subscript(i: Int) -> Int {› get { ‹guess() } } }"),
        Use("an accessor beside an observer", "@Acc", "@Acc var a: Int = ‹guess() {› didSet { } }"),
        Use("an accessor a type's macro adds", "@Acc", "@Tracking struct S { var a: Int {›get{‹guess()}}}"),
        Use("a type's macro in what a call makes", "@Peer", "func f() { #make(‹guess())› }"),
        Use("a type's macro in what a call ending a variable makes", "@Peer", "struct S { var a = #make(‹guess())› }")
    ]
}
