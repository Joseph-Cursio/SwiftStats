import PropertyBased
@testable import SwiftStatsCore
import Testing

/// The property of the site classes (M7b design §5.3 with errata E6, E7,
/// E10 and E18): a type mention has the class of the place it was written
/// at. The places are a table of small pieces of Swift, each mention marked
/// with its class when the piece was written, from the design's words and by
/// an author who hadn't read `ReferenceSite` (`SiteSnippetGen+Contexts`),
/// but for the pattern cases after a module selector, which came later from
/// one who had (`+PatternContexts`). A drawn file holds three of them, each
/// a decoy for the others, with blanks, line breaks and comments between
/// their tokens. It has examples (`+Examples`) and meta-tests feeding
/// planted defects' classes to its check (`+Defects`).
@Suite("Reference site: properties", .tags(.pbt))
struct ReferenceSitePBT {
    /// The runs. The rarest label comes in 97 of 1,000 draws
    /// (`SiteSnippetGenTests`), so design D14 with the margin of a half asks
    /// for ln(10⁻⁶) / ln(1 - 0.097 / 1.5), which is 207.
    static let runs = 300
    /// The labels that must fire: each context, and a mention at byte 0.
    static let antecedents = SiteContext.allCases.map(SiteWorld.label) + [SiteWorld.leads]

    /// Whether `sites`, the classes the product gives `world`'s mentions in
    /// order, are what their snippets' words give: a class, or nil where
    /// the mention isn't found. Records an issue naming each that isn't.
    static func check(_ sites: [ReferenceSite?], of world: SiteWorld) -> Bool {
        let asked = world.asked
        let wrong = zip(asked, sites).compactMap { mention, site -> String? in
            let expected: ReferenceSite? = if case .site(let given) = mention.expected {
                given
            } else {
                nil
            }
            guard site != expected else {
                return nil
            }
            let place = "\(mention.occurrence.name) at \(mention.occurrence.line):\(mention.occurrence.column)"
            return "\(place) (\(mention.context)) \(name(site)), not \(name(expected))"
        }
        return FunctionIdentityPBT.holds(
            [
                (asked.count == sites.count, "gives \(sites.count) classes for \(asked.count) mentions"),
                (wrong.isEmpty, "calls \(wrong.joined(separator: "; "))")
            ],
            subject: "the site class"
        )
    }

    /// `site` in words.
    private static func name(_ site: ReferenceSite?) -> String {
        site.map { "\($0)" } ?? "not found"
    }

    /// Invariant: every type mention's site is the class its place was
    /// written with: a qualifier, else a signature, else an attribute's
    /// name, else an extension's head, else plain; or it isn't found.
    /// Why it holds: design §5.3's steps 1 to 5 with errata E6, E7, E10 and
    /// E18, on SwiftStats' own parse, and §3.9's positions.
    /// Why it might not: a chain's middle part, a pattern's second mention
    /// at the case name, a module selector, a mention at byte 0 or past a
    /// byte order mark, and a comment naming a type; key paths, which have
    /// no ruling, are left out.
    /// Oracle: reference, a table of classes written from the design's
    /// words; it shares swift-syntax's parse with the product and reads
    /// positions with `ByteAnchor`; planted defects: a signature inside an
    /// attribute's name, a head inside an extension's body, the mention at
    /// byte 0 lost, a chain's middle part no qualifier (in a type, in an
    /// expression), a pattern's second mention lost (always, before generic
    /// arguments, before a typealias), a pattern's or an explicit init's
    /// base a qualifier, a nested typealias's base none, an attribute's name
    /// plain and an extension's head a signature (also meta-tests), a
    /// module selector's module read for the name, and a pattern's case
    /// looked for at that module.
    /// Tier: Strict (stop-ship).
    @Test(
        "a type mention's site is the class of the place it was written at, whatever stands between the tokens",
        .timeLimit(PBTBudget.timeLimit)
    )
    func siteIsTheContextItWasPlacedIn() async {
        let latch = FirstFailureLatch()
        let tally = AntecedentTally()
        await propertyCheck(count: PBTBudget.runs(Self.runs), input: SiteSnippetGen.drawn) { world in
            PBTTrace.note(world)
            world.labels.forEach(tally.fire)
            var classifier = ReferenceSite.Classifier(
                parsed: world.parsed,
                occurrences: world.occurrences,
                namesPackageType: SiteWorld.namesPackageType
            )
            let sites = world.asked.map { mention in
                classifier.site(of: OccurrenceFacts.Located(file: mention.file, occurrence: mention.occurrence))
            }
            if Self.check(sites, of: world) == false {
                PBTTrace.firstFailure(world, latch: latch)
            }
        }
        tally.report()
        tally.requireFired(Self.antecedents, unlessFailed: latch, sourceLocation: #_sourceLocation)
    }
}
