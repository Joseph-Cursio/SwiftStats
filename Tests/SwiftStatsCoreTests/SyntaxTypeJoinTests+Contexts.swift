@testable import SwiftStatsCore
import Testing

/// Two types of one name in two places that are no function records: stored
/// properties' initial values, enum cases' default values and attributes
/// (M7b, design §3.4). Each is found by the place its `localTo` names, so
/// both are stored, with their own edges.
extension SyntaxTypeJoinTests {
    /// A source with several local types called `Kept`, and what each holds.
    struct Namesakes: Sendable, CustomTestStringConvertible {
        /// Where the types are.
        let testDescription: String
        /// The source, after the types they hold.
        let source: String
        /// The type each `Kept` with a stored property holds, by the end of
        /// its `localTo`.
        let holds: [String: String]
    }

    /// The types the local ones hold.
    private static let held = "struct Alpha {}\nstruct Beta {}\nprotocol P {}\nprotocol Q {}\n"
    /// An initial value that declares a `Kept` holding nothing of the target.
    private static let plain = "{ struct Kept { let here = 1 }; return 1 }()"

    /// The places.
    static let namesakes = [
        Namesakes(
            testDescription: "two types' properties, the first holding nothing",
            source: "struct One { let far: Int = \(plain) }\nstruct Two { let far: Int = \(value("Alpha")) }",
            holds: ["Lib::Two::let far: Int = <initializer>": "Alpha"]
        ),
        Namesakes(
            testDescription: "two properties of a private type, whose keys name the file",
            source: "private struct One { let near: Int = \(plain)\n let far: Int = \(value("Alpha")) }",
            holds: ["Lib::One::let far: Int = <initializer> @ Sources/Lib/File.swift": "Alpha"]
        ),
        Namesakes(
            testDescription: "a type written with uneven spaces, which the two tools space differently",
            source: "struct One { let odd: (any P& Q)? = { struct Kept { let alpha: Alpha }; return nil }()\n"
                + "let even: Int = \(value("Beta")) }",
            holds: [
                "Lib::One::let odd: (any P&Q)? = <initializer>": "Alpha",
                "Lib::One::let even: Int = <initializer>": "Beta"
            ]
        ),
        Namesakes(
            testDescription: "globals, one in each clause of an #if",
            source: "#if DEBUG\nlet far: Int = \(value("Alpha"))\n#else\nlet far: Int = \(value("Beta"))\n#endif",
            holds: [
                "Lib::let far: Int = <initializer> #if DEBUG": "Alpha",
                "Lib::let far: Int = <initializer> #if !(DEBUG)": "Beta"
            ]
        ),
        Namesakes(
            testDescription: "an initial value and a function in it",
            source: "struct One { let far: Int = {\nstruct Kept { let beta: Beta }\n"
                + "func help() -> Int { struct Kept { let alpha: Alpha }; return 1 }\nreturn help() }() }",
            holds: [
                "Lib::One::let far: Int = <initializer>": "Beta",
                "Lib::One::let far: Int = <initializer> / func help() -> Int": "Alpha"
            ]
        ),
        Namesakes(
            testDescription: "two local types of one name, whose properties are numbered",
            source: "func outer(_ flag: Bool) {\n"
                + "if flag { struct Host { let far: Int = \(value("Alpha")) } }\n"
                + "else { struct Host { let far: Int = \(value("Beta")) } }\n}",
            holds: [
                "Lib::func outer(_: Bool) / Host::let far: Int = <initializer>": "Alpha",
                "Lib::func outer(_: Bool) / Host::let far: Int = <initializer> #2": "Beta"
            ]
        ),
        Namesakes(
            testDescription: "two enum cases' default values",
            source: "enum One { case near(Int = \(value("Alpha"))), far(Int = \(value("Beta"))) }",
            holds: ["Lib::One::case near <default>": "Alpha", "Lib::One::case far <default>": "Beta"]
        ),
        Namesakes(
            testDescription: "two properties' attributes",
            source: "struct One {\n@Made(\(value("Alpha"))) var near: Int\n@Made(\(value("Beta"))) var far: Int\n}",
            holds: ["Lib::One::var near: Int <attributes>": "Alpha", "Lib::One::var far: Int <attributes>": "Beta"]
        )
    ]

    /// An initial value that declares a `Kept` holding a `type`.
    private static func value(_ type: String) -> String {
        "{ struct Kept { let held: \(type) }; return 1 }()"
    }

    @Test("each of two local types of one name outside functions is stored with its own edges", arguments: namesakes)
    func namesakesOutsideFunctions(sample: Namesakes) throws {
        let built = try SyntaxCouplingHarness.single(Self.held + sample.source + "\n").built()
        let edges = built.report.typeEdges.filter { $0.source.typePath == "Kept" }
        let found = edges.map { edge in
            (edge.source.localTo.replacing("Lib::<context> ", with: ""), edge.target.typePath)
        }

        #expect(Dictionary(uniqueKeysWithValues: found) == sample.holds)
        #expect(built.warnings.contains { $0.message.contains("joins no type record") } == false)
        #expect(built.warnings.contains { $0.message.contains("has no SwiftCodeMetrics type") } == false)
    }

    @Test("types of one name in two default values of one enum case are one type, as their keys are equal")
    func namesakesInOneCase() throws {
        let values = "Int = \(Self.value("Alpha")), far: Int = \(Self.value("Beta"))"
        let source = Self.held + "enum One { case near(\(values)) }\n"
        let built = try SyntaxCouplingHarness.single(source).built()

        #expect(built.report.types.filter { $0.typePath == "Kept" }.count == 1)
        #expect(built.warnings.contains { $0.message.contains("has no SwiftCodeMetrics type") } == false)
    }
}
