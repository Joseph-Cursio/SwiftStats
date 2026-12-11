/// A theme.
struct Theme {}

/// An arrangement.
struct Arrangement {}

/// A palette.
final class Palette {}

/// Something that refreshes.
protocol Refreshing {}

/// Something themable.
protocol Themable {}

/// Something sized.
protocol Sizing {}

/// Spacing constants: a namespace.
enum Spacing {
    /// The gap.
    static let gap = 8
}

/// Names four concrete types, three protocols, two views and one namespace
/// of its module; one initialiser, two subscripts, three computed
/// properties, four static members and one other instance member.
struct Dashboard {
    /// The model.
    let model: Model
    /// The theme.
    let theme: Theme
    /// The arrangement.
    let arrangement: Arrangement
    /// The palette.
    let palette: Palette
    /// The refresher.
    let refresher: any Refreshing
    /// The themer.
    let themer: any Themable
    /// The sizer.
    let sizer: any Sizing
    /// The header.
    let header: HeaderView
    /// The footer.
    let footer: FooterView

    /// A dashboard of its parts.
    init(
        model: Model,
        theme: Theme,
        arrangement: Arrangement,
        palette: Palette,
        refresher: any Refreshing,
        themer: any Themable,
        sizer: any Sizing,
        header: HeaderView,
        footer: FooterView
    ) {
        self.model = model
        self.theme = theme
        self.arrangement = arrangement
        self.palette = palette
        self.refresher = refresher
        self.themer = themer
        self.sizer = sizer
        self.header = header
        self.footer = footer
    }

    /// The title.
    var title: String { "Dashboard" }
    /// The gap.
    var gap: Int { Spacing.gap }
    /// The count.
    var count: Int { model.count }

    /// A slot by index.
    subscript(index: Int) -> Int { index }
    /// A slot by name.
    subscript(name name: String) -> String { name }

    /// A small size.
    static func small() -> Int { 1 }
    /// A medium size.
    static func medium() -> Int { 2 }
    /// A large size.
    static func large() -> Int { 3 }
    /// A huge size.
    static func huge() -> Int { 4 }

    /// Refreshes.
    func refresh() -> Int { count }
}
