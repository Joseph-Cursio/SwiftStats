//
//  MangledTypesTests.swift
//  SwiftStatsCoreTests
//
//  How the members of types with Objective-C USRs begin their Swift USRs
//  (issue 111). Every expected text is one the compiler gave (Swift 6.4.4,
//  2026-12-22), read from an index store.
//

@testable import SwiftStatsCore
import Testing

/// How types with Objective-C USRs are mangled.
@Suite("Mangled types")
struct MangledTypesTests {
    /// Classes of a module `Core`, each with what follows `s:4Core` in its
    /// members' USRs.
    static let core = [
        ("Plain", "5PlainC"), ("Core", "AAC"), ("CoreCore", "0aA0C"), ("CoreCoreCore", "0aaA0C"),
        ("FooFoo", "03FooB0C"), ("FooBarFoo", "06FooBarB0C"), ("XMLCoreParser", "13XMLCoreParserC"),
        ("ViewCoreController", "04ViewA10ControllerC"), ("Core_Thing", "0A6_ThingC"), ("_Under", "6_UnderC"),
        ("A", "1AC"), ("ABCore", "6ABCoreC"), ("aCore", "01aA0C"), ("Core2", "5Core2C"), ("Two2Core", "04Two2A0C"),
        ("Foo_Bar_foo", "11Foo_Bar_fooC"), ("HTTPServerHTTPServer", "010HTTPServerB0C"), ("CORE", "4COREC"),
        ("ABab_ABab", "05ABab_B0C"), ("ThingCoreThing", "05ThingaB0C"), ("a1B2C3", "6a1B2C3C")
    ]
    /// Classes of `Core` whose names aren't plain ASCII, likewise.
    static let encoded = [
        ("\u{C9}choCore", "0011choCore_yqaC"), ("\u{65E5}\u{672C}", "006wgvHBaC"), ("\u{E9}\u{E9}", "004JcaaC"),
        ("\u{D1}_a", "006__a_HgaC"), ("Core\u{C9}", "008Core_tkaC"), ("ab\u{1F44D}", "008ab_emHCaC"),
        ("\u{C9}a", "005a_geaC"), ("E\u{301}a", "006Ea_ItbC")
    ]

    @Test("a name's words that the module's name or its own beginning holds are letters", arguments: core)
    func words(name: String, mangled: String) {
        #expect(MangledTypes.memberPrefixes(ofType: "c:@M@Core@objc(cs)\(name)", typePath: name) == [
            "s:4Core" + mangled
        ])
    }

    @Test("a name that isn't ASCII is in Punycode, two spellings of one text apart", arguments: encoded)
    func punycode(name: String, mangled: String) {
        #expect(MangledTypes.memberPrefixes(ofType: "c:@M@Core@objc(cs)\(name)", typePath: name) == [
            "s:4Core" + mangled
        ])
    }

    @Test("a name in backticks is mangled without and with them, which the compiler keeps if needed", arguments: [
        ("`default`", "7defaultC"), ("`my class`", "0019myclass_nhaJJBIAciaC"), ("`a-b`", "0010ab_uhJkkgdC"),
        ("`a.b Core`", "0021abCore_qgaIGFCFbCmaiaC"), ("`1st`", "009_1st_FpEpdC")
    ])
    func backticks(name: String, mangled: String) {
        let prefixes = MangledTypes.memberPrefixes(ofType: "c:@M@Core@objc(cs)Raw", typePath: name)

        #expect(prefixes.count == 2)
        #expect(prefixes.contains("s:4Core" + mangled))
    }

    @Test("a module's own words count, its name with an underscore as in its USRs", arguments: [
        ("my", "0A0C"), ("myLib", "0A3LibC"), ("my_lib", "AAC"), ("Lib", "3LibC"), ("libmy", "5libmyC"),
        ("lib_my", "0b1_A0C")
    ])
    func modules(name: String, mangled: String) {
        #expect(MangledTypes.memberPrefixes(ofType: "c:@M@my_lib@objc(cs)\(name)", typePath: name) == [
            "s:6my_lib" + mangled
        ])
    }

    @Test("a name refers back to its first 26 words only")
    func wordLimit() {
        let letters = (0..<26).map { String(Unicode.Scalar(UInt8(ascii: "A") + $0)) + "x" }
        // The module's word is the first, so `Yx` is the last remembered.
        let name = letters.joined() + "YxZxAx"

        #expect(MangledTypes.memberPrefixes(ofType: "c:@M@Core@objc(cs)\(name)", typePath: name) == [
            "s:4Core052\(letters.joined())z2ZxB0C"
        ])
    }

    @Test("an enum, a protocol and a renamed class are mangled by kind and Swift name; other USRs give none")
    func kinds() {
        #expect(MangledTypes.memberPrefixes(ofType: "c:@M@Core@E@Color", typePath: "Color") == ["s:4Core5ColorO"])
        #expect(MangledTypes.memberPrefixes(ofType: "c:@M@Core@objc(pl)Proto", typePath: "Proto") == [
            "s:4Core5ProtoP"
        ])
        #expect(MangledTypes.memberPrefixes(ofType: "c:@M@Core@objc(cs)Renamed", typePath: "First") == [
            "s:4Core5FirstC"
        ])
        #expect(MangledTypes.memberPrefixes(ofType: "s:4Core5PlainC", typePath: "Plain").isEmpty)
        #expect(MangledTypes.memberPrefixes(ofType: "c:objc(cs)NSObject", typePath: "NSObject").isEmpty)
        #expect(MangledTypes.memberPrefixes(ofType: "c:@M@Core", typePath: "Plain").isEmpty)
        #expect(MangledTypes.memberPrefixes(ofType: "c:@M@Core@S@Plain", typePath: "Plain").isEmpty)
    }

    @Test("an extension's `@objc` member names its type's module last; a type of no Swift module is none", arguments: [
        ("c:@CM@App@Core@objc(cs)Plain(im)far1", "c:@M@Core@objc(cs)Plain"),
        ("c:@CM@App@Core@objc(cs)Plain(cm)farS", "c:@M@Core@objc(cs)Plain"),
        ("c:@CM@Core@objc(cs)Plain(im)alias1", "c:@M@Core@objc(cs)Plain"),
        ("c:@CM@App@my_lib@objc(cs)\u{C9}cho(im)far6", "c:@M@my_lib@objc(cs)\u{C9}cho"),
        ("c:@CM@App@@objc(cs)NSObject(im)far8", nil),
        ("c:@M@Core@objc(cs)Plain(im)own", nil),
        ("c:@CM@Core", nil),
        ("s:4Core5PlainC5firstyyF", nil)
    ])
    func extensionMembers(usr: String, type: String?) {
        #expect(MangledTypes.extendedType(ofMember: usr) == type)
        #expect(MangledTypes.isExtensionMember(usr) == usr.hasPrefix("c:@CM@"))
    }
}
