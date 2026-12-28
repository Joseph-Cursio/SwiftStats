//
//  SiteSnippet.swift
//  SwiftStatsCoreTests
//
//  A small piece of Swift whose mentions of types are marked with the class
//  each must have. The class comes from the words of §5.3, never from a run.
//
//  Written from M7b's design, §5.2 and §5.3 with errata E6, E7, E10 and E18,
//  and the type signatures; its author had not read `ReferenceSite`, its
//  tests, or the checker's own site classes.
//

/// A piece of Swift with its marked occurrences.
struct SiteSnippet: Sendable {
    /// The kind of place it is written for.
    let context: SiteContext
    /// Its text, with a `SiteJoint`'s character wherever one is.
    let template: String
    /// The occurrences the index files in it.
    let marks: [SiteMark]
    /// Whether its file is one of the parsed ones.
    let isParsed: Bool

    /// Its text in parts.
    var parts: [SitePart] {
        var found: [SitePart] = []
        var text = ""
        for character in template {
            guard let joint = SiteJoint(rawValue: character) else {
                text.append(character)
                continue
            }
            if text.isEmpty == false {
                found.append(.text(text))
                text = ""
            }
            found.append(.joint(joint))
        }
        return text.isEmpty ? found : found + [.text(text)]
    }

    /// The places between its tokens, in order.
    var joints: [SiteJoint] {
        parts.compactMap { part in
            guard case .joint(let joint) = part else {
                return nil
            }
            return joint
        }
    }

    /// Whether a mention stands at its first byte, so that it can stand at
    /// the first byte of a file.
    var startsWithMention: Bool {
        marks.contains { $0.expected != .notAsked && template.hasPrefix($0.place) }
    }

    /// A snippet of a parsed file.
    init(_ context: SiteContext, _ template: String, _ marks: [SiteMark]) {
        self.init(context, template, marks, isParsed: true)
    }

    /// A snippet of a file that is parsed when `isParsed` is set.
    init(_ context: SiteContext, _ template: String, _ marks: [SiteMark], isParsed: Bool) {
        self.context = context
        self.template = template
        self.marks = marks
        self.isParsed = isParsed
    }

    /// Whether `character` can be part of a word.
    private static func isInWord(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "_"
    }

    /// The UTF-8 offsets in `text` of the words that spell `place`.
    private static func offsets(of place: String, in text: String) -> [Int] {
        text.split { isInWord($0) == false }
            .filter { $0 == place }
            .map { text.utf8.distance(from: text.startIndex, to: $0.startIndex) }
    }

    /// Its text with `fillers` in its joints, one for each, in order.
    func text(filling fillers: [String]) -> String {
        filled(fillers).map(\.text).joined()
    }

    /// The UTF-8 offset in `text(filling:)` of the first word that spells
    /// `place`, or nil when there is none. A filler's words don't count.
    func offset(of place: String, filling fillers: [String]) -> Int? {
        var start = 0
        for (text, isFiller) in filled(fillers) {
            if isFiller == false, let offset = Self.offsets(of: place, in: text).first {
                return start + offset
            }
            start += text.utf8.count
        }
        return nil
    }

    /// How many of its words spell `place`.
    func count(of place: String) -> Int {
        parts.map { part in
            guard case .text(let text) = part else {
                return 0
            }
            return Self.offsets(of: place, in: text).count
        }
        .reduce(0, +)
    }

    /// Its parts as text, each with whether it is a filler.
    private func filled(_ fillers: [String]) -> [(text: String, isFiller: Bool)] {
        var remaining = fillers[...]
        return parts.map { part in
            switch part {
            case .joint(let joint):
                (remaining.popFirst() ?? joint.least, true)

            case .text(let text):
                (text, false)
            }
        }
    }
}
