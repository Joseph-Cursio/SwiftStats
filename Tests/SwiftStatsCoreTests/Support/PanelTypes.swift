//
//  PanelTypes.swift
//  SwiftStatsCoreTests
//
//  What `CouplingSignalHarness`'s package holds of types with Objective-C
//  USRs (issue 111): `Lib`'s class `Panel`, with methods, one of them
//  `@objc`, and a nested struct; extensions of it in `Lib`, by a typealias,
//  and in `Other`, each member with the USR the compiler gives such a
//  one; and an extension of `NSObject` in `Other`.
//

/// `Lib`'s `Panel` and what extends it.
enum PanelTypes {
    /// `Lib`'s part.
    static let library = """
        class Panel: NSObject {
            func raise() -> Int { 27 }
            func lower() -> Int { 28 }
            @objc func tap() -> Int { 29 }
            struct Edge {
                func trim() -> Int { 30 }
            }
        }
        class PanelMore: NSObject {
            func widen() -> Int { 31 }
        }
        typealias Sheet = Panel
        extension Sheet {
            @objc func fold() -> Int { 32 }
        }
        func panelUser() -> Int { 33 }

        """
    /// `Other`'s part.
    static let extensions = """
        extension Panel {
            func slide() -> Int { 7 }
            @objc func poke() -> Int { 8 }
        }
        extension NSObject {
            @objc func stray() -> Int { 9 }
        }

        """
    /// The production types, by path, with their USRs, all of `Lib`.
    static let types = [
        "Panel": "c:@M@Lib@objc(cs)Panel", "Panel.Edge": "s:3Lib5PanelC4EdgeV",
        "PanelMore": "c:@M@Lib@objc(cs)PanelMore"
    ]
    /// The members' USRs, by name.
    static let members = [
        "fold": "c:@CM@Lib@objc(cs)Panel(im)fold", "lower": "s:3Lib5PanelC5lowerSiyF",
        "poke": "c:@CM@Other@Lib@objc(cs)Panel(im)poke", "raise": "s:3Lib5PanelC5raiseSiyF",
        "slide": "s:3Lib5PanelC5OtherE5slideSiyF", "stray": "c:@CM@Other@@objc(cs)NSObject(im)stray",
        "tap": "c:@M@Lib@objc(cs)Panel(im)tap", "trim": "s:3Lib5PanelC4EdgeV4trimSiyF",
        "widen": "s:3Lib9PanelMoreC5widenSiyF"
    ]
}
