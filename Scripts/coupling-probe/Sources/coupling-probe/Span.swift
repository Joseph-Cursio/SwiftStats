//
//  Span.swift
//  coupling-probe
//
//  One fact of the spans mode: a kind of syntax, and where it starts and
//  ends as the compiler counts, in 1-based lines and UTF-8 columns, the
//  end exclusive.
//

/// A piece of syntax and its place.
struct Span: Encodable {
    /// What it is.
    let kind: SpanKind
    /// Where it starts.
    let start: SitePosition
    /// Just past its end.
    let end: SitePosition
    /// A text that belongs to it, as its kind says.
    private(set) var name: String?
    /// A second text, which others know it by, as its kind says.
    private(set) var label: String?
    /// The modifiers of the declaration it is, as its kind says.
    private(set) var modifiers: String?
    /// The start of the span it goes with, as its kind says.
    private(set) var partner: SitePosition?
    /// A fact about it, as its kind says; false when its kind has none.
    private(set) var flag = false

    /// The span with a name.
    func named(_ name: String?) -> Self {
        var copy = self
        copy.name = name
        return copy
    }

    /// The span with its label.
    func labelled(_ label: String?) -> Self {
        var copy = self
        copy.label = label
        return copy
    }

    /// The span with its modifiers.
    func modified(_ modifiers: String) -> Self {
        var copy = self
        copy.modifiers = modifiers
        return copy
    }

    /// The span with the start of the one it goes with.
    func with(_ partner: SitePosition) -> Self {
        var copy = self
        copy.partner = partner
        return copy
    }

    /// The span with its fact.
    func flagged(_ flag: Bool) -> Self {
        var copy = self
        copy.flag = flag
        return copy
    }
}
