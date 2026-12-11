//
//  SiteAnswer.swift
//  coupling-probe
//
//  One mention's class: the mention as asked, and its site class, or none
//  when §5.3 step 1 finds no token at its position that spells its name.
//

/// A classified mention.
struct SiteAnswer: Encodable {
    /// The mention as the request gave it.
    let mention: SiteMention
    /// The class's raw value; nil when no token was found.
    let site: String?

    /// The answer `site` gives `mention`.
    init(mention: SiteMention, site: SiteClass?) {
        self.mention = mention
        self.site = site?.rawValue
    }
}
