import Foundation
import Gherkin

/// Single values of a JSON document, so a feature can say what a program
/// that reads it finds without showing the whole document.
struct JSONValues {
    /// A value of the document.
    private enum Value: Decodable {
        /// Yes or no.
        case flag(Bool)
        /// A number that isn't whole.
        case fraction(Double)
        /// Values in a list.
        case list([Self])
        /// Nothing.
        case null
        /// Values by key.
        case object([String: Self])
        /// A text.
        case text(String)
        /// A whole number.
        case whole(Int)

        /// The value as a table's cell; a list by its length, and nil for
        /// an object, which has no text of its own.
        var cell: String? {
            switch self {
            case .flag(let flag):
                "\(flag)"

            case .fraction(let number):
                "\(number)"

            case .list(let values):
                values.count == 1 ? "1 item" : "\(values.count) items"

            case .null:
                "null"

            case .object:
                nil

            case .text(let text):
                text

            case .whole(let number):
                "\(number)"
            }
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let object = try? container.decode([String: Self].self) {
                self = .object(object)
            } else if let list = try? container.decode([Self].self) {
                self = .list(list)
            } else if container.decodeNil() {
                self = .null
            } else if let flag = try? container.decode(Bool.self) {
                self = .flag(flag)
            } else if let text = try? container.decode(String.self) {
                self = .text(text)
            } else if let whole = try? container.decode(Int.self) {
                self = .whole(whole)
            } else {
                self = .fraction(try container.decode(Double.self))
            }
        }

        /// The value under the key `part`, or at that place in a list.
        func next(_ part: String) -> Self? {
            switch self {
            case .list(let values):
                Int(part).flatMap { values.indices.contains($0) ? values[$0] : nil }

            case .object(let values):
                values[part]

            case .flag, .fraction, .null, .text, .whole:
                nil
            }
        }
    }

    /// The whole document.
    private let root: Value

    /// Reads `text`, all a command printed.
    init(_ text: String) throws {
        guard let value = try? JSONDecoder().decode(Value.self, from: Data(text.utf8)) else {
            throw StepFailure("What it printed isn't JSON:\n\(text)")
        }
        root = value
    }

    /// The value at `path`, whose parts are the keys and the places in a
    /// list, such as `points.0.value`.
    func text(at path: String) throws -> String {
        let value = try path.split(separator: ".").map(String.init).reduce(root) { value, part in
            guard let next = value.next(part) else {
                throw StepFailure("The JSON has no \"\(path)\": there is no \"\(part)\".")
            }
            return next
        }
        guard let cell = value.cell else {
            throw StepFailure("\"\(path)\" holds other values: name one of them.")
        }
        return cell
    }
}
