//
//  CrossCheckFactsGen+AttributeLabels.swift
//  SwiftStatsCoreTests
//
//  The labels rule 16's cases give (M7b, design erratum E10): an
//  `attributeName` item in each family it reaches, edges, referrers and
//  cycles; an `attributeName` edge whose pair names the type as an
//  attribute and at no other site, at each other site SwiftCodeMetrics
//  doesn't walk, and with an implicit reference or a member; and an
//  unclassified edge whose pair names it as an attribute and at a plain
//  site, which rule 16 must not take. The masks are the pair's rows' OR.
//

extension CrossCheckFactsGen {
    /// The label of an `attributeName` item in each family it reaches.
    static let attributeFamilies: [CrossCheckReference.Family: String] = [
        .cycles: "an attributeName cycle",
        .edges: "an attributeName edge",
        .referrers: "an attributeName referrer"
    ]

    /// The label of an `attributeName` edge whose pair names the type only
    /// as an attribute.
    static let attributeAlone = "an attribute's name alone"

    /// The label of an unclassified edge whose pair names the type as an
    /// attribute and at a plain site.
    static let attributeBesidePlain = "an attribute's name beside a plain mention"

    /// The label of an `attributeName` edge whose pair also has each bit.
    static let attributeBeside = [
        CrossCheckReference.Mask.siteQualifier: "an attribute's name beside a qualifier",
        CrossCheckReference.Mask.siteSignature: "an attribute's name beside a signature",
        CrossCheckReference.Mask.siteExtensionHead: "an attribute's name beside an extension's head",
        CrossCheckReference.Mask.implicit: "an attribute's name beside an implicit reference",
        CrossCheckReference.Mask.member: "an attribute's name beside a member"
    ]

    /// Every label of this file.
    static let attributeLabels = attributeFamilies.values.sorted() + attributeBeside.values.sorted()
        + [attributeAlone, attributeBesidePlain]

    /// The attribute labels `facts` reach, given the reference's `items`.
    static func attributeLabels(
        of facts: CrossCheckReference.Facts,
        items: [CrossCheckReference.Item]
    ) -> Set<String> {
        typealias Mask = CrossCheckReference.Mask
        let named = items.filter { $0.kind == .attributeName }
        var labels = Set(named.compactMap { attributeFamilies[$0.family] })
        var masks: [[String]: Int] = [:]
        for row in facts.typeEdges where row.mask & Mask.edge != 0 {
            if let source = row.source {
                masks[source.parts + row.target.parts, default: 0] |= row.mask
            }
        }
        for item in items where item.family == .edges && item.side == .index {
            let mask = masks[item.key] ?? 0
            if item.kind == .attributeName {
                labels.formUnion(attributeBeside.filter { mask & $0.key != 0 }.values)
                if mask & Mask.sites == Mask.siteAttributeName {
                    labels.insert(attributeAlone)
                }
            } else if item.kind == .unclassified, mask & Mask.siteAttributeName != 0, mask & Mask.sitePlain != 0 {
                labels.insert(attributeBesidePlain)
            }
        }
        return labels
    }
}
