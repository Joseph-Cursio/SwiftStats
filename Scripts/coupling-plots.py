"""The cases of `Scripts/coupling-batch.py`: small pieces of Swift that name
types in a known way. Each has the answer SwiftStats should give, written from
the design's words (`Docs/m7b-design-v2.md`) and never copied from a scan.

This file imports nothing of the repository and runs nothing. It holds the
cases, their answers and the text of the packages they are written into.
`coupling-batch.py` scans the packages and compares.

A case has a number of four digits. In its text, and in every name its
answer gives, `NNNN` stands for that number, so `OwnNNNN` in case 17 is
`Own0017`. Every type, protocol, typealias and free function that a case
declares at file scope carries it, and no case names another's. By custom
`Own` is the type that names another, `Tgt` the type it names, `Loc` a local
type and `Ali` a typealias.

Two sides know which type names which: the index, and SwiftCodeMetrics, which
reads the syntax. SwiftStats compares them, and its cross-check has an item of
some kind wherever they differ. An answer is a list of links, one for each
pair of types a case is about. A link gives the index's row for the pair (its
mask, or no row), whether SwiftCodeMetrics has the edge, and the kinds of the
items.

Citations: `d:724` is line 724 of `Docs/m7b-design-v2.md`; `s:1688` is line
1688 of SwiftCodeMetrics' `Docs/Spec.md` at the pinned version; `E18` is an
erratum of the design.
"""

from typing import NamedTuple

# --------------------------------------------------------------------------
# The model

# The bits of a row's mask, in the design's order (section 5.2).
BITS = ("edge", "sameTarget", "otherTarget", "ownerTarget", "foreignTarget", "nested", "implicit",
        "typeMention", "siteQualifier", "siteSignature", "siteExtensionHead", "sitePlain",
        "memberCase", "member", "siteAttributeName", "siteForeignPlain")
# The bits a mask may leave open: the compiler adds occurrences of its own to a pair the source names.
OPEN_BITS = ("implicit", "member")
# Those of a constructor's call or a wrapper: the design doesn't say which of its occurrences are implicit.
CALL_BITS = "implicit member"
# The kinds of items, in the design's order (section 6.3), without those it marks "fan-out only".
KINDS = ("buildConfiguration", "pluginTarget", "noIndexValue", "noSyntaxValue", "identityShared",
         "crossModuleCycle", "crossModule", "systemModule", "reexport", "testScope", "extensionPlacement",
         "nestingFamily", "localTypePlacement", "qualifierReference", "signatureExpression", "attributeName",
         "ownerlessReferrer", "inferredReceiver", "implicitMemberCase", "typealiasExpansion", "implicitOnly",
         "unclassified")

# An edge between two types of one target, named in that target.
HOME_EDGE = "edge sameTarget ownerTarget"
# Such an edge from a plain mention.
HOME_PLAIN = HOME_EDGE + " typeMention sitePlain"
# Such an edge from a mention on the way to a type nested in the one named.
HOME_QUALIFIER = HOME_EDGE + " typeMention siteQualifier"
# Such an edge from a mention in a default value or in an attribute's arguments.
HOME_SIGNATURE = HOME_EDGE + " typeMention siteSignature"
# Such an edge from an attribute's name.
HOME_ATTRIBUTE = HOME_EDGE + " typeMention siteAttributeName"
# The calls the compiler adds to a built body are implicit references to the builder.
HOME_BUILDER = HOME_ATTRIBUTE + " implicit"
# A type of Ext names a type of Core.
ACROSS_EDGE = "edge otherTarget ownerTarget"
# An extension in Ext of a type of Core names a type of Core.
ABROAD_EDGE = "edge otherTarget foreignTarget"
# An extension in Ext of a type of Core names a type of Ext.
ABROAD_OWN_EDGE = "edge sameTarget foreignTarget"
# A type of Core names another at home, and again in an extension in Ext.
HOME_ABROAD_EDGE = "edge sameTarget otherTarget ownerTarget foreignTarget"
# A container's plain mention of a type of its own target, which is no edge.
BOX_PLAIN = "sameTarget typeMention sitePlain"

SOURCES = ("rows", "limits", "cover", "pairs")
BASE_FILE = "Sources/Base/Base.swift"
CORE_FILE = "Sources/Core/Core.swift"
OTHER_FILE = "Sources/Core/Other.swift"
EXT_FILE = "Sources/Ext/Ext.swift"
# The usual type that names another, the usual local type and the usual type named.
OWN = "OwnNNNN"
LOC = "LocNNNN"
TGT = "TgtNNNN"
# `End.within` of a local type whose function the index's side of a scan doesn't tell.
UNTOLD = "(untold)"


class End(NamedTuple):
    """One type. For a local type, `within` is a text that its enclosing
    function's key must hold (`localTo` in the scan's JSON). `group` marks an
    extension group: SwiftCodeMetrics' name for the extensions of a type that
    the module doesn't declare. `file` is the file of a file-scoped type.
    `shown` is the path as the cross-check's items spell it, where that is
    another Unicode spelling than the type's own."""
    path: str
    module: str = "Core"
    within: str = ""
    group: bool = False
    file: str = ""
    shown: str = ""


class Box(NamedTuple):
    """A container: a function, a global, an extension or a file that names a
    type in code no type owns. The scan describes it by a form and a text with
    a colon between. `form` is record, symbol, type or file, and `text` a part
    of that text."""
    form: str
    text: str


class Mask(NamedTuple):
    """The bits that must be set, and those that may be. No other may."""
    must: frozenset
    may: frozenset


class Item(NamedTuple):
    """One cross-check item of the families `edges` and `referrers`."""
    family: str
    side: str
    source: object
    target: End
    kind: str


class Link(NamedTuple):
    """A pair of types, or of a container and a type: `source` names `target`.

    `mask` is that of the index's row, None when it has no row. `syntax` says
    whether SwiftCodeMetrics has the edge. `edge` is the kind of the edge's
    item and `referrer` that of the referrer's, each None when there is no
    such item."""
    source: object
    target: End
    mask: object
    syntax: bool
    edge: object
    referrer: object

    @property
    def index_edge(self):
        return self.mask is not None and "edge" in self.mask.must

    @property
    def index_referrer(self):
        return self.mask is not None and "sameTarget" in self.mask.must

    def items(self):
        """The items this link gives. The self-check makes sure that a kind
        is given exactly where the two sides differ."""
        found = []
        if self.edge is not None:
            found.append(Item("edges", "index" if self.index_edge else "syntax", self.source, self.target, self.edge))
        if self.referrer is not None:
            found.append(Item("referrers", "index" if self.index_referrer else "syntax",
                              self.source, self.target, self.referrer))
        return found


class Cycle(NamedTuple):
    """One cross-check item of the family `cycles`."""
    side: str
    members: tuple
    kind: str


class Answer(NamedTuple):
    """What a scan should say of one case. `warnings` are texts that a warning
    of the scan must hold, one warning each; any other warning fails."""
    links: tuple
    cycles: tuple = ()
    warnings: tuple = ()


class CheckerFailure(NamedTuple):
    """A check of `coupling-check.py` that fails on a known limit: its mode, a
    part of its title, and a name that every line it lists must hold."""
    mode: str
    title: str
    name: str


class Limit(NamedTuple):
    """A known limit: a shape SwiftStats gets wrong. `today` is the wrong
    answer a scan gives now; the case's own answer is the right one. Where the
    design's rule itself gives today's answer, or none, the right one follows
    from what the kinds mean when they are printed (the table at d:708).
    `issue` says where the limit is written down. `checker` has a
    CheckerFailure for each check that fails on it today."""
    name: str
    today: Answer
    issue: str
    checker: tuple = ()


class Case(NamedTuple):
    """One case. `source` is the part of this file it comes from (`SOURCES`).
    `row` groups cases of one shape, `note` says what the case is, and `cites`
    are the lines its answer rests on. `text` maps a file's path in the package
    to the case's part of that file. `inactive` holds the paths of types that
    the index doesn't have, or has under another name; every other type an
    answer names must be in it. `labels` are what the self-check counts, such
    as a form, a place and a holder.

    A row is a letter for the subject and a number, or a word:
      A  a difference whose reason the cross-check misses or gets wrong
      B  code under an `#if`
      C  controls: the two sides mostly agree
      E  extensions, mostly of types outside the module
      F  types of one nesting family
      K  cycles
      L  local types
      M  an enum case whose type isn't named
      O  code that no type owns
      P  how a type's key is written, and targets that aren't libraries
      Q  a type named on the way to one nested in it
      R  imports and re-exports
      S  default values, and arguments of attributes and extensions
      T  a type named as an attribute
      U  source that SwiftCodeMetrics or the index may misread
      V  a member of a value whose type isn't named
      X  more than one module
      Y  typealiases
      Z  a reference that only the compiler writes"""
    number: int
    source: str
    row: str
    note: str
    text: dict
    answer: Answer
    cites: tuple
    inactive: tuple = ()
    labels: tuple = ()
    limit: object = None

    @property
    def digits(self):
        return "%04d" % self.number


class ModulePair(NamedTuple):
    """One item of the family `modulePairs`: `source` imports or uses
    `target`."""
    source: str
    target: str
    side: str
    kind: str


class ModuleValue(NamedTuple):
    """One item of the family `moduleValues`: `value` is its name, such as
    `ceAll`."""
    module: str
    value: str
    kind: str


class Package(NamedTuple):
    """One package. `manifest` is the text of Package.swift. `heads` maps a
    file's path to the text above the cases in it, such as imports. `extra`
    maps a path to the text of a file no case is in. `pairs` and `values` are
    the module items the scan must give, and it may give no other. `tests` are
    the test targets that must have a `testScope` item. `config` holds lines
    added to the scan's configuration. `cites` are the lines that the module
    items rest on. `unchecked` names the modes of `coupling-check.py` that
    can't take the scan. A package that `is_ordinary` can be written with some
    of its cases only."""
    name: str
    manifest: str
    cases: tuple
    heads: dict = {}
    extra: dict = {}
    pairs: tuple = ()
    values: tuple = ()
    tests: tuple = ()
    config: str = ""
    cites: tuple = ()
    unchecked: tuple = ()
    is_ordinary: bool = False


# --------------------------------------------------------------------------
# Writing answers


def mask(must, may=""):
    """A mask from two texts of bit names with spaces between."""
    return Mask(frozenset(must.split()), frozenset(may.split()))


def end(value):
    """A type, given as its path when it is a plain type of Core."""
    return End(value) if isinstance(value, str) else value


def agree(source, target, must, may=""):
    """Both sides have the edge and the referrer: no item."""
    return Link(end(source), end(target), mask(must, may), True, None, None)


def index_only(source, target, kind, must, may=""):
    """Only the index has the edge. Its referrer has the same kind; a row
    without `sameTarget` has no referrer."""
    bits = mask(must, may)
    return Link(end(source), end(target), bits, False, kind, kind if "sameTarget" in bits.must else None)


def syntax_only(source, target, kind):
    """Only SwiftCodeMetrics has the edge, and so the referrer."""
    return Link(end(source), end(target), None, True, kind, kind)


def row_only(source, target, kind, must, may=""):
    """The index has a row that is no edge: a container's, or one between a
    type and a type nested in it. A `kind` of None is a row with no item."""
    return Link(end(source), end(target), mask(must, may), False, None, kind)


def container_row(text, target, must=BOX_PLAIN, may="", form="record"):
    """The row of a container that names a type of its own target."""
    return row_only(Box(form, text), target, "ownerlessReferrer", must, may)


def alias_row(target, must=BOX_PLAIN, path=CORE_FILE):
    """The row of a file whose top-level typealias names `target`."""
    return container_row(path, target, must, form="file")


def local_link(owner, local, kind="nestingFamily"):
    """`owner` names its own local type, as in `_ = LocNNNN.self`."""
    return index_only(owner, local, kind, HOME_PLAIN)


def placed(owner, local, target, must, may=""):
    """The declaration of `local` names `target`. The index credits that to
    `owner`, SwiftCodeMetrics to `local`: two edges, each on one side."""
    return [index_only(owner, target, "localTypePlacement", must, may),
            syntax_only(local, target, "localTypePlacement")]


def nothing(source, target):
    """Neither side has the pair."""
    return Link(end(source), end(target), None, False, None, None)


def no_record(name):
    """The warning on a local type of Core whose enclosing function has no
    record in the index: one in an initial value, or in an enum case's default
    value."""
    return "local type %s in %s: its enclosing function joins no record" % (name, CORE_FILE)


def answer(links, cycles=(), warnings=()):
    return Answer(tuple(links), tuple(cycles), tuple(warnings))


def numbered(value, digits):
    """`value` with `digits` for every `NNNN` in it, however deep."""
    if isinstance(value, str):
        return value.replace("NNNN", digits)
    if value is None or isinstance(value, (int, frozenset)):
        return value
    if isinstance(value, dict):
        return {numbered(key, digits): numbered(item, digits) for key, item in value.items()}
    if hasattr(value, "_fields"):
        return type(value)(*(numbered(item, digits) for item in value))
    return tuple(numbered(item, digits) for item in value)


def case(number, source, row, note, text, links, cites, cycles=(), warnings=(), **more):
    """A case with its number written in. `text` is the case's part of
    `CORE_FILE`, or a dictionary from paths to parts. `links`, `cycles` and
    `warnings` make its answer. `cites` has spaces between."""
    if isinstance(text, str):
        text = {CORE_FILE: text}
    made = Case(number, source, row, note, text, answer(links, cycles, warnings), tuple(cites.split()), **more)
    return numbered(made, made.digits)


# --------------------------------------------------------------------------
# Writing packages

MANIFEST = """// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "%s",
    platforms: [.macOS(.v14)],
%s    targets: [
%s
    ],
    swiftLanguageModes: [.v5]
)
"""
ORDINARY_TARGETS = (
    '.target(name: "Base")',
    '.target(name: "Core", dependencies: ["Base"])',
    '.target(name: "Ext", dependencies: ["Base", "Core"])',
)
# Ext imports both, so that no case leans on a re-export.
ORDINARY_HEADS = {
    BASE_FILE: "public enum BaseMark {}\n",
    CORE_FILE: "import Base\n",
    EXT_FILE: "import Base\nimport Core\n",
}


def manifest(name, targets, dependencies=""):
    """A Package.swift. `targets` has a line for each target, and
    `dependencies` is the whole line of the packages it depends on."""
    return MANIFEST % (name, dependencies, ",\n".join("        " + line for line in targets))


def ordinary(name, cases):
    """A package of the three ordinary targets."""
    return Package(name, manifest(name, ORDINARY_TARGETS), tuple(cases), heads=ORDINARY_HEADS,
                   is_ordinary=True)


def files_of(package):
    """The text of every file of a package, by path. Above each case's part of
    a file stands a comment with its number and row."""
    texts = {"Package.swift": package.manifest, **package.extra, **package.heads}
    for each in package.cases:
        for path, part in each.text.items():
            title = "\n// case %s %s\n" % (each.digits, each.row)
            texts[path] = texts.get(path, "") + title + part.strip("\n") + "\n"
    return texts


# --------------------------------------------------------------------------
# Rows by hand: numbers 1 to 299


def control_rows():
    """Group C: controls, where the two sides mostly agree."""
    plain = agree(OWN, TGT, HOME_PLAIN)
    called = agree(OWN, TGT, HOME_PLAIN, CALL_BITS)
    conforming = agree(OWN, TGT, HOME_PLAIN, "implicit")
    return [
        case(1, "rows", "C01", "a stored property", """
struct TgtNNNN {}
struct OwnNNNN {
    var held: TgtNNNN?
}
""", [plain], "d:662 d:538 s:1684"),
        case(2, "rows", "C02", "a parameter and a result", """
struct TgtNNNN {}
struct OwnNNNN {
    func pass(_ item: TgtNNNN) -> TgtNNNN { item }
}
""", [plain], "d:662 d:538 s:1687"),
        case(3, "rows", "C02", "a thrown type", """
struct TgtNNNN: Error {}
struct OwnNNNN {
    func risk() throws(TgtNNNN) {}
}
""", [plain], "d:662 d:538 s:1687"),
        case(4, "rows", "C03", "a constructor in a body", """
struct TgtNNNN {}
struct OwnNNNN {
    func run() { _ = TgtNNNN() }
}
""", [called], "d:662 d:538 d:554 s:1689"),
        case(5, "rows", "C04", "static members in a body", """
struct TgtNNNN {
    static let limit = 1
    static func reset() {}
}
struct OwnNNNN {
    func run() {
        _ = TgtNNNN.limit
        TgtNNNN.reset()
    }
}
""", [agree(OWN, TGT, HOME_PLAIN + " member", "implicit")], "d:662 d:535 d:523 s:1689"),
        case(6, "rows", "C05", "an enum case's payload", """
struct TgtNNNN {}
enum OwnNNNN {
    case one(TgtNNNN)
}
""", [plain], "d:662 d:538 s:1685"),
        case(7, "rows", "C06", "a conformance", """
protocol TgtNNNN {}
struct OwnNNNN: TgtNNNN {}
""", [conforming], "d:662 d:538 s:1680 s:1699"),
        case(8, "rows", "C06", "a superclass", """
class TgtNNNN {}
class OwnNNNN: TgtNNNN {}
""", [conforming], "d:662 d:538 s:1680 s:1698"),
        case(9, "rows", "C06", "a refined protocol", """
protocol TgtNNNN {}
protocol OwnNNNN: TgtNNNN {}
""", [conforming], "d:662 d:538 s:1680 s:1700"),
        case(10, "rows", "C07", "a generic parameter's constraint", """
protocol TgtNNNN {}
struct OwnNNNN<Item: TgtNNNN> {}
""", [plain], "d:662 d:538 s:1681"),
        case(11, "rows", "C07", "a type's where clause", """
protocol TgtNNNN {}
struct OwnNNNN<Item> where Item: TgtNNNN {}
""", [plain], "d:662 d:538 s:1681"),
        case(12, "rows", "C07", "an associated type's constraint", """
protocol TgtNNNN {}
protocol OwnNNNN {
    associatedtype Item: TgtNNNN
}
""", [plain], "d:662 d:538 s:1682"),
        case(13, "rows", "C08", "a member typealias", """
struct TgtNNNN {}
struct OwnNNNN {
    typealias Short = TgtNNNN
}
""", [plain], "d:662 d:538 s:1686"),
        case(14, "rows", "C09", "a wrapper on a stored property", """
@propertyWrapper
struct TgtNNNN {
    var wrappedValue: Int
}
struct OwnNNNN {
    @TgtNNNN var level = 1
}
""", [agree(OWN, TGT, HOME_ATTRIBUTE, CALL_BITS)], "d:749 d:563 d:750 s:1688"),
        case(15, "rows", "C10", "an extension in another file", {
            CORE_FILE: """
struct TgtNNNN {}
struct OwnNNNN {}
""",
            OTHER_FILE: """
extension OwnNNNN {
    func take(_ item: TgtNNNN) {}
}
"""}, [plain], "d:662 d:538 s:235 s:1687"),
        case(16, "rows", "C11", "an extension's where clause", """
struct TgtNNNN {}
struct OwnNNNN<Item> {}
extension OwnNNNN where Item == TgtNNNN {
    func open() {}
}
""", [agree(OWN, TGT, HOME_EDGE + " typeMention siteExtensionHead")], "d:537 d:662 s:1681"),
        case(17, "rows", "C12", "an extension's conformance, in another file", {
            CORE_FILE: """
protocol TgtNNNN {}
struct OwnNNNN {}
""",
            OTHER_FILE: """
extension OwnNNNN: TgtNNNN {}
"""}, [conforming], "d:662 d:538 s:1683"),
        case(18, "rows", "C13", "an argument of a local variable's attribute", """
struct TgtNNNN { static let top = 9 }
@propertyWrapper struct CapNNNN {
    var wrappedValue: Int
    init(wrappedValue: Int, _ top: Int) { self.wrappedValue = min(wrappedValue, top) }
}
struct OwnNNNN {
    func run() {
        @CapNNNN(TgtNNNN.top) var level = 1; level += 1
    }
}
""", [agree(OWN, TGT, HOME_SIGNATURE + " member", "implicit"),
      index_only(OWN, "CapNNNN", "attributeName", HOME_ATTRIBUTE, CALL_BITS)], "d:755 d:536 d:749 d:725"),
        case(19, "rows", "C14", "an enum case pattern in a body", """
enum TgtNNNN: Error { case gone }
struct OwnNNNN {
    func risk() throws {}
    func run() {
        do { try risk() } catch TgtNNNN.gone {} catch {}
    }
}
""", [agree(OWN, TGT, HOME_PLAIN + " memberCase")], "d:548 d:550 d:662 s:1689"),
        case(20, "rows", "C15", "an array type's metatype in a body", """
struct TgtNNNN {}
struct OwnNNNN {
    func run() { _ = [TgtNNNN].self }
}
""", [plain], "d:662 d:538 s:1361 s:3296"),
        case(21, "rows", "C15", "an array type's constructor in a body", """
struct TgtNNNN {}
struct OwnNNNN {
    func run() { _ = [TgtNNNN]() }
}
""", [plain], "d:662 d:538 s:1361 s:3296"),
        case(22, "rows", "C15", "an optional type's metatype in a body", """
struct TgtNNNN {}
struct OwnNNNN {
    func run() { _ = TgtNNNN?.self }
}
""", [plain], "d:662 d:538 s:1361 s:3296"),
        case(23, "rows", "C16", "a conditional cast", """
struct TgtNNNN {}
struct OwnNNNN {
    func run(_ value: Any) { _ = value as? TgtNNNN }
}
""", [plain], "d:662 d:538 s:1376 s:1689"),
        case(24, "rows", "C16", "a type check", """
struct TgtNNNN {}
struct OwnNNNN {
    func run(_ value: Any) { _ = value is TgtNNNN }
}
""", [plain], "d:662 d:538 s:1376 s:1689"),
        case(25, "rows", "C17", "a generic argument", """
struct TgtNNNN {}
struct BoxNNNN<Item> {}
struct OwnNNNN {
    var held: BoxNNNN<TgtNNNN>?
}
""", [plain, agree(OWN, "BoxNNNN", HOME_PLAIN)], "d:662 d:538 s:1348 s:1684"),
        case(26, "rows", "C18", "a module's name before the type", """
struct TgtNNNN {}
struct OwnNNNN {
    var held: Core.TgtNNNN?
}
""", [plain], "d:546 d:662 s:1380 s:1381"),
        case(27, "rows", "C18", "a module selector in a type", """
struct TgtNNNN {}
struct OwnNNNN {
    var held: Core::TgtNNNN?
}
""", [plain], "d:534 d:754 d:662 s:1380"),
        case(28, "rows", "C18", "a module selector before a constructor", """
struct TgtNNNN {}
struct OwnNNNN {
    func run() { _ = Core::TgtNNNN() }
}
""", [called], "d:534 d:754 d:662 s:1380"),
        case(29, "rows", "C19", "a nested function's parameter", """
struct TgtNNNN {}
struct OwnNNNN {
    func run() {
        func take(_ item: TgtNNNN) {}
    }
}
""", [plain], "d:662 d:538 s:1689 s:3274"),
        case(30, "rows", "C19", "a closure in a method", """
struct TgtNNNN {}
struct OwnNNNN {
    func run() {
        [1].forEach { _ in _ = TgtNNNN() }
    }
}
""", [called], "d:662 d:538 s:1689"),
        case(31, "rows", "C20", "a protocol's requirement", """
struct TgtNNNN {}
protocol OwnNNNN {
    func take(_ item: TgtNNNN)
}
""", [plain], "d:662 d:538 s:3246"),
        case(32, "rows", "C20", "a method in a protocol's extension", """
struct TgtNNNN {}
protocol OwnNNNN {}
extension OwnNNNN {
    func run() { _ = TgtNNNN() }
}
""", [called], "d:662 d:538 s:235 s:1689"),
        case(33, "rows", "C21", "a static property's initial value", """
struct TgtNNNN {}
struct OwnNNNN {
    static let held = TgtNNNN()
}
""", [called], "d:662 d:538 s:3239"),
        case(34, "rows", "C22", "a key path's root", """
struct TgtNNNN { var total = 1 }
struct OwnNNNN {
    let path = \\TgtNNNN.total
}
""", [agree(OWN, TGT, HOME_PLAIN + " member", "implicit")], "d:662 d:535 d:538 d:523 s:1346"),
        case(35, "rows", "C23", "a generic parameter with a type's name", """
struct TgtNNNN {}
struct OwnNNNN<TgtNNNN> {
    var held: TgtNNNN?
}
""", [nothing(OWN, TGT)], "d:517 d:662 s:1711"),
        case(36, "rows", "C24", "an alias of another module's type", {
            CORE_FILE: """
public struct TgtNNNN {}
""",
            EXT_FILE: """
typealias AliNNNN = TgtNNNN
struct OwnNNNN {
    var held: AliNNNN?
}
"""}, [nothing(End(OWN, "Ext"), TGT),
       row_only(Box("file", EXT_FILE), TGT, None, "otherTarget typeMention sitePlain")], "d:734 d:667 d:512 s:1714"),
        case(37, "rows", "C25", "a type named directly and through an alias", """
struct TgtNNNN {}
typealias AliNNNN = TgtNNNN
struct OwnNNNN {
    var one: AliNNNN?
    var two: TgtNNNN?
}
""", [plain, alias_row(TGT)], "d:662 d:538 d:734 d:726"),
        # The characters before the mention must stand on its line: the index counts bytes.
        case(38, "rows", "C27", "a mention after characters of several bytes", """
enum TgtNNNN { struct Item {} }
/* \u00e9\u00e9 \U0001F9ED */ struct OwnNNNN { var held: TgtNNNN.Item? }
""", [index_only(OWN, TGT, "qualifierReference", HOME_QUALIFIER),
      agree(OWN, "TgtNNNN.Item", HOME_PLAIN)], "d:723 d:534 d:535 d:546 s:1392"),
    ]


def condition_rows():
    """Group B: a type or a reference under an `#if`."""
    left_out = syntax_only(OWN, TGT, "buildConfiguration")
    return [
        case(50, "rows", "B01", "the naming type is inactive", """
struct TgtNNNN {}
#if NEVER
struct OwnNNNN {
    var held: TgtNNNN?
}
#endif
""", [left_out], "d:710 d:833 s:275", inactive=(OWN,)),
        case(51, "rows", "B02", "the named type is inactive", """
#if NEVER
struct TgtNNNN {}
struct TwoNNNN { var held: TgtNNNN? }
#endif
struct OwnNNNN {
    #if NEVER
    var held: TgtNNNN?
    #endif
}
""", [left_out, syntax_only("TwoNNNN", TGT, "buildConfiguration")], "d:710 d:833 s:275", inactive=(TGT, "TwoNNNN")),
        case(52, "rows", "B03", "a type nested in an inactive one", """
struct TgtNNNN {}
#if NEVER
struct OutNNNN {
    struct Inn { var held: TgtNNNN? }
}
#endif
""", [syntax_only("OutNNNN.Inn", TGT, "buildConfiguration")], "d:710 d:833 s:275",
             inactive=("OutNNNN", "OutNNNN.Inn")),
        case(53, "rows", "B04", "an inactive reference in a body", """
struct TgtNNNN {}
struct OwnNNNN {
    func run() {
        #if !os(macOS)
        _ = TgtNNNN()
        #endif
    }
}
""", [left_out], "d:802 d:799 d:833 s:275"),
        case(54, "rows", "B04", "an inactive stored property", """
struct TgtNNNN {}
struct OwnNNNN {
    #if !os(macOS)
    var held: TgtNNNN?
    #endif
}
""", [left_out], "d:802 d:799 d:833 s:275"),
        case(55, "rows", "B05", "a type declared in both branches", """
struct TgtNNNN {}
struct OthNNNN {}
#if NEVER
struct OwnNNNN { var held: TgtNNNN? }
#else
struct OwnNNNN { var held: OthNNNN? }
#endif
""", [left_out, agree(OWN, "OthNNNN", HOME_PLAIN)], "d:802 d:710 d:662 s:3289"),
        case(56, "rows", "B06", "one inactive reference and one outside", """
struct TgtNNNN {}
struct OwnNNNN {
    var held: TgtNNNN?
    #if NEVER
    var spare: TgtNNNN?
    #endif
}
""", [agree(OWN, TGT, HOME_PLAIN)], "d:803 d:538"),
        case(57, "rows", "B07", "an inactive extension of an outside type", """
struct TgtNNNN {}
#if NEVER
extension Array {
    func take(_ item: TgtNNNN) {}
}
#endif
""", [syntax_only(End("Array", group=True), TGT, "extensionPlacement")], "d:706 d:720 d:802 d:833 s:239"),
        case(58, "rows", "B08", "a mention through an alias, in an inactive branch", """
struct TgtNNNN {}
typealias AliNNNN = TgtNNNN
struct OwnNNNN {
    #if NEVER
    var held: AliNNNN?
    #endif
}
""", [syntax_only(OWN, TGT, "typealiasExpansion"), alias_row(TGT)], "d:734 d:802 d:833 d:726"),
        case(59, "rows", "B09", "a block the compiler doesn't parse", """
struct TgtNNNN {}
#if compiler(>=99.0)
struct OwnNNNN {
    var held: TgtNNNN?
}
#endif
""", [left_out], "d:710 d:833 s:275", inactive=(OWN,)),
        case(60, "rows", "B11", "a reference in an active branch", """
struct TgtNNNN {}
struct OwnNNNN {
    #if os(macOS)
    var held: TgtNNNN?
    #endif
}
""", [agree(OWN, TGT, HOME_PLAIN)], "d:803 d:538"),
    ]


def family_rows():
    """Group F: both types in one nesting family."""
    one, two = "OwnNNNN.One", "OwnNNNN.Two"
    inner_row = "sameTarget ownerTarget nested typeMention sitePlain"
    in_run = End(LOC, within="run")
    in_inner = End(LOC, within="inner")
    in_value = End(LOC, within="count")
    middle = End("MidNNNN", within="run")

    def kin(source, target, must=HOME_PLAIN, may=""):
        return index_only(source, target, "nestingFamily", must, may)

    def ring(*members):
        return [Cycle("index", tuple(end(member) for member in members), "nestingFamily")]

    return [
        case(65, "rows", "F01", "two siblings naming each other", """
enum OwnNNNN {
    struct One { var twos: [Two] = [] }
    struct Two { var ones: [One] = [] }
}
""", [kin(one, two), kin(two, one)], "d:721 d:832 d:844 s:242", cycles=ring(one, two)),
        case(66, "rows", "F02", "parent and child naming each other", """
struct OwnNNNN {
    var kids: [Inn] = []
    struct Inn { var host: [OwnNNNN] = [] }
}
""", [row_only(OWN, "OwnNNNN.Inn", "nestingFamily", inner_row),
      row_only("OwnNNNN.Inn", OWN, "nestingFamily", inner_row)], "d:721 d:515 d:832 s:1710"),
        case(67, "rows", "F03", "a private type and its sibling", """
struct OwnNNNN {
    private struct One { var twos: [Two] = [] }
    struct Two {}
}
""", [kin(End(one, file=CORE_FILE), two)], "d:741 d:721 d:832"),
        case(68, "rows", "F04", "a sibling in another file's extension", {
            CORE_FILE: """
struct OwnNNNN {
    struct Two {}
}
""",
            OTHER_FILE: """
extension OwnNNNN {
    struct One { var twos: [Two] = [] }
}
"""}, [kin(one, two)], "d:721 d:832 s:235 s:242"),
        case(69, "rows", "F05", "a type and its local type", """
struct OwnNNNN {
    func run() {
        struct LocNNNN { func take(_ host: OwnNNNN) {} }
        _ = LocNNNN()
    }
}
""", [kin(OWN, in_run, HOME_PLAIN, CALL_BITS), kin(in_run, OWN)], "d:721 d:832 d:844 s:234 s:242",
             cycles=ring(OWN, in_run)),
        case(70, "rows", "F06", "a local type of a local type, naming the outermost type", """
struct OwnNNNN {
    func run() {
        struct MidNNNN {
            func inner() {
                struct LocNNNN { func take(_ host: OwnNNNN) {} }; _ = LocNNNN.self
            }
        }
        _ = MidNNNN.self
    }
}
""", [kin(in_inner, OWN), kin(OWN, middle), kin(middle, in_inner)], "d:822 d:721 d:832 d:844 s:242",
             cycles=ring(OWN, middle, in_inner)),
        case(71, "rows", "F07", "a local type in a property's initial value", """
struct OwnNNNN {
    var count: Int = {
        struct LocNNNN { func size() -> Int { 1 } }
        return LocNNNN().size()
    }()
}
""", [kin(OWN, in_value, HOME_PLAIN + " member", "implicit")], "d:721 d:832 d:378 s:242",
             warnings=[no_record(LOC)]),
        case(72, "rows", "F08", "a local type in a local type's initial value, naming the outermost type", """
struct OwnNNNN {
    func run() {
        struct MidNNNN {
            var count: Int = {
                struct LocNNNN { func take(_ host: OwnNNNN) {} }; return 1
            }()
        }
        _ = MidNNNN.self
    }
}
""", [kin(in_value, OWN), kin(OWN, middle)], "d:812 d:721 d:832 d:378 s:242", warnings=[no_record(LOC)]),
        case(73, "rows", "F09", "two local types of one method", """
struct OwnNNNN {
    func run() {
        struct TwoNNNN {}
        struct LocNNNN { func take(_ item: TwoNNNN) {} }
        _ = LocNNNN.self
    }
}
""", [kin(in_run, End("TwoNNNN", within="run")), kin(OWN, in_run)], "d:721 d:832 s:234 s:242"),
        case(74, "rows", "F10", "siblings in a type written with backticks", """
struct `OwnNNNN` {
    struct One { var twos: [Two] = [] }
    struct Two {}
}
""", [kin("`OwnNNNN`.One", "`OwnNNNN`.Two")], "d:721 d:832 s:242"),
        case(75, "rows", "F11", "an extension that leaves the backticks out", """
struct `OwnNNNN` {}
extension OwnNNNN {
    struct Inn { var host: [OwnNNNN] = [] }
}
""", [row_only("OwnNNNN.Inn", "`OwnNNNN`", "nestingFamily", inner_row)], "d:721 d:515 d:832"),
        case(76, "rows", "F14", "a type nested in an extension, naming the extended type", """
struct OwnNNNN {}
extension OwnNNNN {
    struct Inn { var host: [OwnNNNN] = [] }
}
""", [row_only("OwnNNNN.Inn", OWN, "nestingFamily", inner_row)], "d:721 d:515 d:832 s:242"),
    ]


def cycle_rows():
    """Group K: cycles that one side has, or both."""
    there = agree(OWN, TGT, HOME_PLAIN)
    back = agree(TGT, OWN, HOME_PLAIN)
    pair = (end(OWN), end(TGT))
    make_own = container_row("makeOwnNNNN", OWN, may=CALL_BITS)
    take_own = container_row("takeOwnNNNN", OWN)
    three = End("ThrNNNN")
    local = End(LOC, within="run")
    abroad = End("AbrNNNN", "Ext")

    def ring(kind, side="index"):
        return [Cycle(side, pair, kind)]

    return [
        case(80, "rows", "K01", "a cycle both sides have", """
struct OwnNNNN { var held: [TgtNNNN] = [] }
struct TgtNNNN { var host: [OwnNNNN] = [] }
""", [there, back], "d:672 d:662 s:1778"),
        case(81, "rows", "K02", "a cycle closed by a qualifier", """
struct OwnNNNN {
    var held: [TgtNNNN] = []
    struct Inn {}
}
struct TgtNNNN { var item: OwnNNNN.Inn? }
""", [there, agree(TGT, "OwnNNNN.Inn", HOME_PLAIN),
      index_only(TGT, OWN, "qualifierReference", HOME_QUALIFIER)],
             "d:844 d:723 d:832 s:1690", cycles=ring("qualifierReference")),
        case(82, "rows", "K02", "a cycle closed by a default value", """
struct OwnNNNN { var held: TgtNNNN? }
struct TgtNNNN {
    func take(_ kind: Any.Type = OwnNNNN.self) {}
}
""", [there, index_only(TGT, OWN, "signatureExpression", HOME_SIGNATURE)],
             "d:844 d:724 d:536 d:832", cycles=ring("signatureExpression")),
        case(83, "rows", "K02", "a cycle closed by a result builder", """
@resultBuilder
struct OwnNNNN {
    var held: TgtNNNN?
    static func buildBlock(_ part: Int) -> Int { part }
}
struct TgtNNNN {
    @OwnNNNN var count: Int { 1 }
}
""", [there, index_only(TGT, OWN, "attributeName", HOME_BUILDER)],
             "d:844 d:725 d:749 d:751 d:832", cycles=ring("attributeName")),
        case(84, "rows", "K02", "a cycle closed by an inferred member", """
struct OwnNNNN {
    var held: TgtNNNN?
    var total: Int { 1 }
}
func makeOwnNNNN() -> OwnNNNN { OwnNNNN() }
struct TgtNNNN {
    func run() { _ = makeOwnNNNN().total }
}
""", [there, make_own, index_only(TGT, OWN, "inferredReceiver", HOME_EDGE + " member", "implicit")],
             "d:844 d:730 d:726 d:832", cycles=ring("inferredReceiver")),
        case(85, "rows", "K02", "a cycle closed by an implicit enum case", """
enum OwnNNNN {
    case calm
    case full(TgtNNNN)
}
func takeOwnNNNN(_ item: OwnNNNN) {}
struct TgtNNNN {
    func run() { takeOwnNNNN(.calm) }
}
""", [there, take_own, index_only(TGT, OWN, "implicitMemberCase", HOME_EDGE + " memberCase", "implicit")],
             "d:844 d:731 d:726 d:832", cycles=ring("implicitMemberCase")),
        case(86, "rows", "K02", "a cycle closed by a literal", """
struct OwnNNNN: ExpressibleByBooleanLiteral {
    var held: TgtNNNN?
    init(booleanLiteral value: Bool) {}
}
func takeOwnNNNN(_ item: OwnNNNN) {}
struct TgtNNNN {
    func run() { takeOwnNNNN(true) }
}
""", [there, take_own, index_only(TGT, OWN, "implicitOnly", HOME_EDGE + " implicit")],
             "d:844 d:736 d:726 d:832", cycles=ring("implicitOnly")),
        case(87, "rows", "K02", "a cycle closed by a default value and an extension abroad", {
            CORE_FILE: """
public struct OwnNNNN { var held: TgtNNNN? }
public struct TgtNNNN {
    func take(_ kind: Any.Type = OwnNNNN.self) {}
}
""",
            EXT_FILE: """
extension TgtNNNN {
    func open(_ host: OwnNNNN) {}
}
"""}, [there, index_only(TGT, OWN, "extensionPlacement",
                         HOME_ABROAD_EDGE + " typeMention siteSignature siteForeignPlain")],
             "d:844 d:720 d:820 d:832", cycles=ring("extensionPlacement")),
        case(88, "rows", "K03", "a cycle closed through an alias", """
struct OwnNNNN { var held: [TgtNNNN] = [] }
typealias AliNNNN = OwnNNNN
struct TgtNNNN { var host: [AliNNNN] = [] }
""", [there, alias_row(OWN), syntax_only(TGT, OWN, "typealiasExpansion")], "d:844 d:734 d:833 d:726",
             cycles=ring("typealiasExpansion", "syntax")),
        case(89, "rows", "K04", "a cycle of three in the index, of two in the syntax", """
struct OwnNNNN { var held: [TgtNNNN] = [] }
struct TgtNNNN {
    var host: [OwnNNNN] = []
    func run() { _ = makeThrNNNN().total }
}
struct ThrNNNN {
    var host: [OwnNNNN] = []
    var total: Int { 1 }
}
func makeThrNNNN() -> ThrNNNN { ThrNNNN() }
""", [there, back, agree(three, OWN, HOME_PLAIN),
      index_only(TGT, three, "inferredReceiver", HOME_EDGE + " member", "implicit"),
      container_row("makeThrNNNN", three, may=CALL_BITS)], "d:672 d:844 d:730 d:726 d:832",
             cycles=[Cycle("index", pair + (three,), "inferredReceiver"),
                     Cycle("syntax", pair, "inferredReceiver")]),
        case(90, "rows", "K05", "a cycle with an inactive type", """
struct OwnNNNN {
    #if NEVER
    var held: [TgtNNNN] = []
    #endif
}
#if NEVER
struct TgtNNNN { var host: [OwnNNNN] = [] }
#endif
""", [syntax_only(OWN, TGT, "buildConfiguration"), syntax_only(TGT, OWN, "buildConfiguration")],
             "d:843 d:710 d:833", inactive=(TGT,), cycles=ring("buildConfiguration", "syntax")),
        case(91, "rows", "K06", "a cycle across modules beside one in a module", {
            CORE_FILE: """
public struct OwnNNNN { var held: [TgtNNNN] = [] }
public struct TgtNNNN { var host: [OwnNNNN] = [] }
""",
            EXT_FILE: """
extension OwnNNNN {
    func give() -> AbrNNNN? { nil }
}
struct AbrNNNN { var host: OwnNNNN? }
"""}, [there, back,
       index_only(OWN, abroad, "crossModule", ABROAD_OWN_EDGE + " typeMention siteForeignPlain"),
       syntax_only(End(OWN, "Ext", group=True), abroad, "extensionPlacement"),
       index_only(abroad, OWN, "crossModule", ACROSS_EDGE + " typeMention sitePlain")],
             "d:715 d:842 d:844 d:716 d:720 d:832 d:833",
             cycles=[Cycle("index", pair + (abroad,), "crossModuleCycle"),
                     Cycle("syntax", pair, "crossModule")]),
        case(92, "rows", "K07", "a cycle closed by a local type's property", """
struct TgtNNNN { var host: [OwnNNNN] = [] }
struct OwnNNNN {
    func run() {
        struct LocNNNN { var held: TgtNNNN? }
    }
}
""", [back, *placed(OWN, local, TGT, HOME_PLAIN)], "d:844 d:722 d:832 d:833",
             cycles=ring("localTypePlacement")),
        case(93, "rows", "K10", "a cycle closed by an inactive reference", """
struct OwnNNNN { var held: TgtNNNN? }
struct TgtNNNN {
    func run() {
        #if !os(macOS)
        _ = OwnNNNN()
        #endif
    }
}
""", [there, syntax_only(TGT, OWN, "buildConfiguration")], "d:802 d:844 d:833",
             cycles=ring("buildConfiguration", "syntax")),
    ]


def local_type_rows():
    """Group L: local types that SwiftStats gets right. The others are known
    limits."""
    in_run = End(LOC, within="run")
    in_walk = End(LOC, within="walk")
    in_value = End(LOC, within="value")
    return [
        case(101, "rows", "L01", "a local type in a method", """
struct TgtNNNN {}
struct OwnNNNN {
    func run() {
        struct LocNNNN { var held: TgtNNNN? }
    }
}
""", placed(OWN, in_run, TGT, HOME_PLAIN) + [nothing(OWN, in_run)], "d:722 d:832 d:833"),
        case(102, "rows", "L01", "a local type its method also names", """
struct TgtNNNN {}
struct OwnNNNN {
    func run() {
        struct LocNNNN { var held: TgtNNNN? }
        _ = LocNNNN.self
    }
}
""", placed(OWN, in_run, TGT, HOME_PLAIN) + [local_link(OWN, in_run)], "d:722 d:721 s:242"),
        case(103, "rows", "L02", "in a method of an extension", """
struct TgtNNNN {}
struct OwnNNNN {}
extension OwnNNNN {
    func run() {
        struct LocNNNN { var held: TgtNNNN? }
    }
}
""", placed(OWN, in_run, TGT, HOME_PLAIN), "d:722"),
        case(104, "rows", "L03", "in a local type's method", """
struct TgtNNNN {}
struct OwnNNNN {
    func run() {
        struct MidNNNN {
            func walk() {
                struct LocNNNN { var held: TgtNNNN? }
            }
        }
    }
}
""", placed(End("MidNNNN", within="run"), End(LOC, within="walk"), TGT, HOME_PLAIN)
             + [nothing(OWN, TGT)], "d:722"),
        case(105, "rows", "L04", "in a stored property's initial value", """
struct TgtNNNN {}
struct OwnNNNN {
    let value: Int = {
        struct LocNNNN { var held: TgtNNNN? }
        return 1
    }()
}
""", placed(OWN, in_value, TGT, HOME_PLAIN), "d:722 d:378", warnings=[no_record(LOC)]),
        case(106, "rows", "L04", "in a lazy property's initial value", """
struct TgtNNNN {}
struct OwnNNNN {
    lazy var value: Int = {
        struct LocNNNN { var held: TgtNNNN? }
        return 1
    }()
}
""", placed(OWN, in_value, TGT, HOME_PLAIN), "d:722 d:378", warnings=[no_record(LOC)]),
        case(107, "rows", "L05", "in a nested function", """
struct TgtNNNN {}
struct OwnNNNN {
    func run() {
        func walk() {
            struct LocNNNN { var held: TgtNNNN? }
        }
    }
}
""", placed(OWN, End(LOC, within="walk"), TGT, HOME_PLAIN), "d:722"),
        case(108, "rows", "L05", "in a function nested in an extension's method", """
struct TgtNNNN {}
struct OwnNNNN {}
extension OwnNNNN {
    func run() {
        func walk() {
            struct LocNNNN { var held: TgtNNNN? }
        }
    }
}
""", placed(OWN, End(LOC, within="walk"), TGT, HOME_PLAIN), "d:722"),
        case(109, "rows", "L06", "in the initial value of an extension's static property", """
struct TgtNNNN {}
struct OwnNNNN {}
extension OwnNNNN {
    static let value: Int = {
        struct LocNNNN { var held: TgtNNNN? }
        return 1
    }()
}
""", placed(OWN, in_value, TGT, HOME_PLAIN), "d:722 d:378", warnings=[no_record(LOC)]),
        case(110, "rows", "L06", "the same with a private owner", """
struct TgtNNNN {}
private struct OwnNNNN {}
extension OwnNNNN {
    static let value: Int = {
        struct LocNNNN { var held: TgtNNNN? }
        return 1
    }()
}
""", placed(End(OWN, file=CORE_FILE), in_value, TGT, HOME_PLAIN), "d:722 d:378",
             warnings=[no_record(LOC)]),
        case(111, "rows", "L07", "nested in a local type of a global's initial value", """
struct TgtNNNN {}
let globalNNNN: Int = {
    struct OutNNNN {
        struct LocNNNN { var held: TgtNNNN? }
    }
    return 1
}()
""", placed(End("OutNNNN", within="global"), End("OutNNNN.LocNNNN", within="global"), TGT, HOME_PLAIN),
             "d:722 d:810 d:378", warnings=[no_record("OutNNNN"), no_record("OutNNNN.LocNNNN")]),
        case(112, "rows", "L08", "in the initial value of a local type's stored property", """
struct TgtNNNN {}
struct OwnNNNN {
    func run() {
        struct OutNNNN {
            let value: Int = { struct LocNNNN { var held: TgtNNNN? }; return 1 }()
        }
    }
}
""", placed(OWN, in_value, TGT, HOME_PLAIN) + [nothing(End("OutNNNN", within="run"), TGT)],
             "d:808 d:810 d:722 d:378", warnings=[no_record(LOC)]),
        case(113, "rows", "L09", "in the default value of a local enum's case", """
struct TgtNNNN {}
struct OwnNNNN {
    func run() {
        enum OutNNNN {
            case one(Int = { struct LocNNNN { var held: TgtNNNN? }; return 1 }())
        }
    }
}
""", placed(End("OutNNNN", within="run"), End(LOC, within="one"), TGT, HOME_SIGNATURE)
             + [nothing(OWN, TGT)], "d:811 d:824 d:536 d:378", warnings=[no_record(LOC)]),
        case(114, "rows", "L10", "in a parameter's default value", """
struct TgtNNNN {}
struct OwnNNNN {
    func run(_ count: Int = {
        struct LocNNNN { var held: TgtNNNN? }
        return 1
    }()) {}
}
""", placed(OWN, in_run, TGT, HOME_SIGNATURE), "d:722 d:824 d:536"),
        case(115, "rows", "L11", "the owner's default value and the local type's method", """
struct TgtNNNN {}
struct OwnNNNN {
    func run(_ kind: Any.Type = TgtNNNN.self) {
        struct LocNNNN {
            func take(_ item: TgtNNNN) {}
        }
    }
}
""", [index_only(OWN, TGT, "signatureExpression", HOME_SIGNATURE),
      agree(in_run, TGT, HOME_PLAIN)], "d:823 d:724"),
        case(116, "rows", "L12", "the same, and the local type's stored property", """
struct TgtNNNN {}
struct OwnNNNN {
    func run(_ kind: Any.Type = TgtNNNN.self) {
        struct LocNNNN {
            var held: TgtNNNN?
            func take(_ item: TgtNNNN) {}
        }
    }
}
""", [index_only(OWN, TGT, "localTypePlacement", HOME_SIGNATURE + " sitePlain"),
      agree(in_run, TGT, HOME_PLAIN)], "d:823 d:722"),
        case(117, "rows", "L13", "the owner and the local type each hold it", """
struct TgtNNNN {}
struct OwnNNNN {
    var held: TgtNNNN?
    func run() {
        struct LocNNNN { var held: TgtNNNN? }
    }
}
""", [agree(OWN, TGT, HOME_PLAIN), syntax_only(in_run, TGT, "localTypePlacement")], "d:722"),
        case(118, "rows", "L14", "a local type's conformance", """
protocol TgtNNNN {}
struct OwnNNNN {
    func run() {
        struct LocNNNN: TgtNNNN {}
    }
}
""", placed(OWN, in_run, TGT, HOME_PLAIN, "implicit"), "d:722 d:824"),
        case(119, "rows", "L14", "a local enum's payload", """
struct TgtNNNN {}
struct OwnNNNN {
    func run() {
        enum LocNNNN { case one(TgtNNNN) }
    }
}
""", placed(OWN, in_run, TGT, HOME_PLAIN), "d:722 d:823"),
        case(120, "rows", "L14", "a local type's own typealias", """
struct TgtNNNN {}
struct OwnNNNN {
    func run() {
        struct LocNNNN { typealias Kept = TgtNNNN }
    }
}
""", placed(OWN, in_run, TGT, HOME_PLAIN), "d:722 d:823"),
        case(121, "rows", "L14", "a local type's constraint", """
protocol TgtNNNN {}
struct OwnNNNN {
    func run() {
        struct LocNNNN<Item: TgtNNNN> {}
    }
}
""", placed(OWN, in_run, TGT, HOME_PLAIN), "d:722 d:823"),
        case(122, "rows", "L15", "a local type that holds an alias", """
struct TgtNNNN {}
typealias AliNNNN = TgtNNNN
struct OwnNNNN {
    func run() {
        struct LocNNNN { var held: AliNNNN? }
    }
}
""", [syntax_only(in_run, TGT, "typealiasExpansion"), nothing(OWN, TGT), alias_row(TGT)], "d:734 d:722 d:726"),
        case(123, "rows", "L16", "a local type's conformance through a composition's alias", """
protocol TgtNNNN {}
protocol TwoNNNN {}
typealias AliNNNN = TgtNNNN & TwoNNNN
struct OwnNNNN {
    func run() {
        struct LocNNNN: AliNNNN {}
    }
}
""", placed(OWN, in_run, TGT, HOME_EDGE + " implicit")
             + placed(OWN, in_run, "TwoNNNN", HOME_EDGE + " implicit")
             + [alias_row(TGT), alias_row("TwoNNNN")], "d:824 d:722 s:3247"),
        # Both types named Pair must start on one line.
        case(124, "rows", "L22", "the owner starts on a line with its namesake", """
struct TgtNNNN {}
enum OneNNNN { struct Pair { let here = 1 } }; enum OwnNNNN { struct Pair {
    static let value: Int = { struct LocNNNN { var held: TgtNNNN? }; return 1 }()
} }
""", placed("OwnNNNN.Pair", in_value, TGT, HOME_PLAIN) + [nothing("OneNNNN.Pair", TGT)],
             "d:768 d:769 d:722 d:378", warnings=[no_record(LOC)]),
        # Both types named LocNNNN must start on one line.
        case(125, "rows", "L23", "a local type starts on a line with its namesake", """
struct TgtNNNN {}
struct LocNNNN {}; enum OwnNNNN { static let value: Int = { struct LocNNNN { var held: TgtNNNN? }
    return 1
}() }
""", [index_only(OWN, TGT, "localTypePlacement", HOME_PLAIN),
      syntax_only(in_value, TGT, "identityShared")], "d:773 d:714 d:722 d:378",
             warnings=[no_record(LOC)]),
        case(126, "rows", "L26", "one name in a method and in the function nested in it", """
struct TgtNNNN {}
struct TwoNNNN {}
struct OwnNNNN {
    func run() {
        struct LocNNNN { var held: TgtNNNN? }
        func walk() {
            struct LocNNNN { var other: TwoNNNN? }
            _ = LocNNNN.self
        }
        _ = LocNNNN.self
    }
}
""", placed(OWN, in_run, TGT, HOME_PLAIN) + placed(OWN, in_walk, "TwoNNNN", HOME_PLAIN)
             + [local_link(OWN, in_run), local_link(OWN, in_walk)], "d:374 d:384 d:722 d:721"),
    ]


def qualifier_rows():
    """Group Q: a type named on the way to one nested in it."""
    outer = index_only(OWN, "OutNNNN", "qualifierReference", HOME_QUALIFIER)
    middle = index_only(OWN, "OutNNNN.Mid", "qualifierReference", HOME_QUALIFIER)
    # A nested typealias is a member of the type around it (d:523).
    away = index_only(OWN, "OutNNNN", "qualifierReference", HOME_QUALIFIER + " member")
    return [
        case(131, "rows", "Q01", "a qualifier in a stored property's type", """
struct OutNNNN { struct Item {} }
struct OwnNNNN { var held: OutNNNN.Item? }
""", [outer, agree(OWN, "OutNNNN.Item", HOME_PLAIN)], "d:535 d:723 s:1690"),
        case(132, "rows", "Q02", "a qualifier and an inferred member", """
struct OutNNNN {
    struct Item {}
    var total = 1
}
func makeNNNN() -> OutNNNN { OutNNNN() }
struct OwnNNNN {
    var held: OutNNNN.Item?
    func run() { _ = makeNNNN().total }
}
""", [index_only(OWN, "OutNNNN", "qualifierReference", HOME_QUALIFIER + " member", "implicit"),
      agree(OWN, "OutNNNN.Item", HOME_PLAIN),
      container_row("makeNNNN", "OutNNNN", may=CALL_BITS)], "d:723 d:726"),
        case(133, "rows", "Q03", "a chain of three in a type", """
enum OutNNNN { enum Mid { struct Item {} } }
struct OwnNNNN { var held: OutNNNN.Mid.Item? }
""", [outer, middle, agree(OWN, "OutNNNN.Mid.Item", HOME_PLAIN)], "d:543 d:723"),
        case(134, "rows", "Q04", "a chain of three that makes a value", """
enum OutNNNN { enum Mid { struct Item {} } }
struct OwnNNNN {
    func run() { _ = OutNNNN.Mid.Item() }
}
""", [outer, middle, agree(OWN, "OutNNNN.Mid.Item", HOME_PLAIN, CALL_BITS)], "d:544 d:546 d:723 s:3235"),
        case(135, "rows", "Q04", "a chain of three before .self", """
enum OutNNNN { enum Mid { struct Item {} } }
struct OwnNNNN {
    func run() { _ = OutNNNN.Mid.Item.self }
}
""", [outer, middle, agree(OWN, "OutNNNN.Mid.Item", HOME_PLAIN)], "d:544 d:546 d:723 s:3235"),
        case(136, "rows", "Q04", "a chain with a generic middle part", """
enum OutNNNN { enum Mid<Kind> { struct Item {} } }
struct OwnNNNN {
    var held: OutNNNN.Mid<Int>.Item?
}
""", [outer, middle, agree(OWN, "OutNNNN.Mid.Item", HOME_PLAIN)], "d:544 d:723 s:3246"),
        case(137, "rows", "Q05", "a middle part before a static member", """
enum OutNNNN {
    struct Mid { static let shared = Mid() }
}
struct OwnNNNN {
    func run() { _ = OutNNNN.Mid.shared }
}
""", [outer, agree(OWN, "OutNNNN.Mid", HOME_PLAIN + " member", "implicit")], "d:546 d:723"),
        case(138, "rows", "Q06", "an explicit initialiser of a nested type", """
enum OutNNNN {
    struct Item { var count: Int }
}
struct OwnNNNN {
    func run() { _ = OutNNNN.Item.init(count: 1) }
}
""", [outer, agree(OWN, "OutNNNN.Item", HOME_PLAIN, CALL_BITS)], "d:554 d:723"),
        case(139, "rows", "Q06", "an explicit initialiser", """
struct TgtNNNN {}
struct OwnNNNN {
    func run() { _ = TgtNNNN.init() }
}
""", [agree(OWN, TGT, HOME_PLAIN, CALL_BITS)], "d:554"),
        case(140, "rows", "Q07", "a nested alias and a static method", """
struct TgtNNNN { static func make() {} }
enum OutNNNN { typealias Away = TgtNNNN }
struct OwnNNNN {
    func run() { OutNNNN.Away.make() }
}
""", [away, agree(OWN, TGT, HOME_EDGE + " member"), agree("OutNNNN", TGT, HOME_PLAIN)], "d:556 d:723 d:734 s:1392"),
        case(141, "rows", "Q08", "a nested alias before .self", """
struct TgtNNNN {}
enum OutNNNN { typealias Away = TgtNNNN }
struct OwnNNNN {
    func run() { _ = OutNNNN.Away.self }
}
""", [away, syntax_only(OWN, TGT, "typealiasExpansion"),
      agree("OutNNNN", TGT, HOME_PLAIN)], "d:556 d:723 d:734 s:1392"),
        case(142, "rows", "Q09", "a nested alias as a type", """
struct TgtNNNN {}
enum OutNNNN { typealias Away = TgtNNNN }
struct OwnNNNN { var held: OutNNNN.Away? }
""", [away, syntax_only(OWN, TGT, "typealiasExpansion"),
      agree("OutNNNN", TGT, HOME_PLAIN)], "d:556 d:723 d:734 s:1392"),
        case(143, "rows", "Q10", "a pattern through a nested alias", """
enum TgtNNNN: Error { case gone }
enum OutNNNN { typealias Away = TgtNNNN }
struct OwnNNNN {
    func risk() throws {}
    func run() {
        do { try risk() } catch OutNNNN.Away.gone {} catch {}
    }
}
""", [away, agree(OWN, TGT, HOME_PLAIN + " memberCase"),
      agree("OutNNNN", TGT, HOME_PLAIN)], "d:555 d:556 d:723 s:1392"),
        case(144, "rows", "Q11", "an alias the compiler makes", """
enum TgtNNNN: Int { case one }
struct OwnNNNN {
    func run() { _ = TgtNNNN.RawValue.self }
}
""", [agree(OWN, TGT, HOME_QUALIFIER, "member")], "d:556 s:3235"),
        case(145, "rows", "Q12", "a type nested in a superclass", """
class TgtNNNN { struct Item {} }
class SubNNNN: TgtNNNN {}
struct OwnNNNN { var held: SubNNNN.Item? }
""", [index_only(OWN, "SubNNNN", "qualifierReference", HOME_QUALIFIER),
      agree(OWN, "TgtNNNN.Item", HOME_PLAIN),
      nothing(OWN, TGT),
      agree("SubNNNN", TGT, HOME_PLAIN, "implicit")], "d:535 d:723 s:3246"),
        # SwiftCodeMetrics reads the lower-case name in the property's type only.
        case(146, "rows", "Q13", "a nested type named init", """
enum OutNNNN { struct `init` {} }
struct OwnNNNN {
    var held: OutNNNN.`init`?
    func run() { _ = OutNNNN.`init`.self }
}
""", [agree(OWN, "OutNNNN", HOME_QUALIFIER),
      agree(OWN, "OutNNNN.`init`", HOME_PLAIN)], "d:554 d:535 s:3235 s:1346"),
        case(147, "rows", "Q14", "a qualifier in a default value", """
enum OutNNNN { struct Item {} }
struct OwnNNNN {
    func run(_ kind: Any.Type = OutNNNN.Item.self) {}
}
""", [outer, index_only(OWN, "OutNNNN.Item", "signatureExpression", HOME_SIGNATURE)], "d:540 d:723 d:724"),
    ]


def default_value_rows():
    """Group S: default values, and arguments of attributes and extensions."""
    kind = "signatureExpression"
    member = index_only(OWN, TGT, kind, HOME_SIGNATURE + " member", "implicit")
    pattern = index_only(OWN, TGT, kind, HOME_SIGNATURE + " memberCase")
    shared = """
struct TgtNNNN {
    static let shared = TgtNNNN()
    var total = 1
}
"""
    thrown = "enum TgtNNNN: Error { case gone }\n"
    boxed = "enum TgtNNNN<Item>: Error { case gone }\n"
    named = thrown + "typealias AliNNNN = TgtNNNN\n"
    cases = [
        case(151, "rows", "S01", "a function's default value", shared + """
struct OwnNNNN {
    func run(_ count: Int = TgtNNNN.shared.total) {}
}
""", [member], "d:536 d:724"),
        case(152, "rows", "S01", "an initialiser's default value", shared + """
struct OwnNNNN {
    init(_ count: Int = TgtNNNN.shared.total) {}
}
""", [member], "d:536 d:724"),
        case(153, "rows", "S01", "a subscript's default value", shared + """
struct OwnNNNN {
    subscript(count: Int = TgtNNNN.shared.total) -> Int { count }
}
""", [member], "d:536 d:724"),
        case(154, "rows", "S02", "an enum case's default value", shared + """
enum OwnNNNN { case one(Int = TgtNNNN.shared.total) }
""", [member], "d:536 d:724"),
        case(155, "rows", "S03", "an argument of a stored property's attribute", """
enum TgtNNNN { static let top = 1 }
@propertyWrapper struct CapNNNN {
    var wrappedValue: Int
    init(wrappedValue: Int, _ limit: Int) { self.wrappedValue = min(wrappedValue, limit) }
}
struct OwnNNNN { @CapNNNN(TgtNNNN.top) var value = 1 }
""", [member, agree(OWN, "CapNNNN", HOME_ATTRIBUTE, CALL_BITS)], "d:536 d:724 d:749 d:755"),
        case(156, "rows", "S04", "an extension's generic argument", """
struct TgtNNNN {}
struct OwnNNNN<Item> {}
extension OwnNNNN<TgtNNNN> { func run() {} }
""", [index_only(OWN, TGT, kind, HOME_EDGE + " typeMention siteExtensionHead")], "d:537 d:724"),
        case(157, "rows", "S05", "an explicit initialiser in a default value", """
struct TgtNNNN { var total = 1 }
struct OwnNNNN {
    func run(_ count: Int = TgtNNNN.init().total) {}
}
""", [member], "d:554 d:536 d:724"),
        case(158, "rows", "S06", "a pattern in a default value", thrown + """
func riskNNNN() throws {}
struct OwnNNNN {
    func run(_ work: () -> Void = { do { try riskNNNN() } catch TgtNNNN.gone {} catch {} }) {}
}
""", [pattern], "d:550 d:724"),
        case(159, "rows", "S07", "a pattern with generic arguments in a default value", boxed + """
func riskNNNN() throws {}
struct OwnNNNN {
    func run(_ work: () -> Void = { do { try riskNNNN() } catch TgtNNNN<Int>.gone {} catch {} }) {}
}
""", [pattern], "d:555 d:724"),
        case(160, "rows", "S08", "a pattern through an alias in a default value", named + """
func riskNNNN() throws {}
struct OwnNNNN {
    func run(_ work: () -> Void = { do { try riskNNNN() } catch AliNNNN.gone {} catch {} }) {}
}
""", [pattern, alias_row(TGT)], "d:555 d:724 d:726"),
    ]
    forms = (("a pattern", thrown, TGT, []),
             ("a pattern with generic arguments", boxed, "TgtNNNN<Int>", []),
             ("a pattern through an alias", named, "AliNNNN", [alias_row(TGT)]))
    for step, (words, head, name, more) in enumerate(forms):
        caught = "do { try riskNNNN() } catch %s.Core::gone {} catch {}" % name
        cases.append(case(161 + step, "rows", "S09", words + " with a module selector, in a default value",
                          head + """
func riskNNNN() throws {}
struct OwnNNNN {
    func run(_ work: () -> Void = { %s }) {}
}
""" % caught, [pattern] + more, "d:557 d:724"))
        cases.append(case(164 + step, "rows", "S09", words + " with a module selector, in a body",
                          head + """
func riskNNNN() throws {}
struct OwnNNNN {
    func run() { %s }
}
""" % caught, [agree(OWN, TGT, HOME_PLAIN + " memberCase")] + more, "d:557 s:1689"))
    return cases + [
        case(167, "rows", "S10", "a nested alias in a default value", """
struct TgtNNNN {}
enum OutNNNN { typealias Away = TgtNNNN }
struct OwnNNNN {
    func run(_ kind: Any.Type = OutNNNN.Away.self) {}
}
""", [index_only(OWN, "OutNNNN", "qualifierReference", HOME_QUALIFIER + " member"),
      nothing(OWN, TGT),
      agree("OutNNNN", TGT, HOME_PLAIN)], "d:556 d:540 d:723 d:724 d:734"),
        case(168, "rows", "S11", "a pattern in an extension abroad", {
            CORE_FILE: """
public enum TgtNNNN: Error { case gone }
public struct OwnNNNN {}
""",
            EXT_FILE: """
extension OwnNNNN {
    func risk() throws {}
    func run() {
        do { try risk() } catch TgtNNNN.gone {} catch {}
    }
}
"""}, [index_only(OWN, TGT, "extensionPlacement",
                  ABROAD_EDGE + " typeMention siteForeignPlain memberCase")], "d:550 d:720 d:667"),
    ]


def attribute_name_rows():
    """Group T: a type named as an attribute."""
    kind = "attributeName"
    named = index_only(OWN, TGT, kind, HOME_ATTRIBUTE)
    wrapped = index_only(OWN, TGT, kind, HOME_ATTRIBUTE, CALL_BITS)
    built = index_only(OWN, TGT, kind, HOME_BUILDER)
    builder = """
@resultBuilder enum TgtNNNN {
    static func buildBlock(_ parts: Int...) -> Int { 1 }
}
"""
    actor = "@globalActor actor TgtNNNN { static let shared = TgtNNNN() }\n"
    wrapper = "@propertyWrapper struct TgtNNNN { var wrappedValue: Int }\n"
    boxed = "struct TagNNNN {}\n@propertyWrapper struct TgtNNNN<Item> { var wrappedValue: Int }\n"
    return [
        case(171, "rows", "T01", "a result builder on a computed property", builder + """
struct OwnNNNN { @TgtNNNN var value: Int { 1 } }
""", [built], "d:749 d:725 d:516"),
        case(172, "rows", "T01", "a result builder on a function", builder + """
struct OwnNNNN { @TgtNNNN func run() -> Int { 1 } }
""", [built], "d:749 d:725 d:516"),
        case(173, "rows", "T01", "a result builder on a parameter", builder + """
struct OwnNNNN { func run(@TgtNNNN _ work: () -> Int) {} }
""", [named], "d:749 d:725"),
        case(174, "rows", "T02", "a global actor on a type", actor + """
@TgtNNNN struct OwnNNNN {}
""", [named], "d:749 d:725"),
        case(175, "rows", "T02", "a global actor on a function", actor + """
struct OwnNNNN { @TgtNNNN func run() {} }
""", [named], "d:749 d:725"),
        case(176, "rows", "T02", "a global actor in a parameter's type", actor + """
struct OwnNNNN { func run(_ work: @TgtNNNN () -> Void) {} }
""", [named], "d:565 d:749 d:725"),
        case(177, "rows", "T02", "a global actor on a closure", actor + """
struct OwnNNNN {
    func run() { _ = { @TgtNNNN in } }
}
""", [named], "d:565 d:749 d:725"),
        case(178, "rows", "T03", "a property wrapper on a local variable", wrapper + """
struct OwnNNNN {
    func run() {
        @TgtNNNN var value = 1
        value += 1
    }
}
""", [wrapped], "d:749 d:750 d:725"),
        case(179, "rows", "T03", "a property wrapper on a parameter", wrapper + """
struct OwnNNNN { func run(@TgtNNNN value: Int) {} }
""", [wrapped], "d:749 d:750 d:725"),
        case(180, "rows", "T04", "a global actor in a stored property's type", actor + """
struct OwnNNNN { var held: (@TgtNNNN () -> Void)? }
""", [named], "d:565 d:749 d:725"),
        case(181, "rows", "T05", "a generic wrapper on a local variable", boxed + """
struct OwnNNNN {
    func run() {
        @TgtNNNN<TagNNNN> var value = 1
        value += 1
    }
}
""", [wrapped,
      index_only(OWN, "TagNNNN", kind, HOME_ATTRIBUTE)], "d:563 d:749 d:725"),
        case(182, "rows", "T06", "a generic wrapper on a stored property", boxed + """
struct OwnNNNN { @TgtNNNN<TagNNNN> var value = 1 }
""", [agree(OWN, TGT, HOME_ATTRIBUTE, CALL_BITS),
      agree(OWN, "TagNNNN", HOME_ATTRIBUTE)], "d:563 d:749 s:1688 s:1346"),
        case(183, "rows", "T07", "a qualified attribute on a function", """
enum OutNNNN {
    @globalActor actor Inner { static let shared = Inner() }
}
struct OwnNNNN { @OutNNNN.Inner func run() {} }
""", [index_only(OWN, "OutNNNN", "qualifierReference", HOME_QUALIFIER),
      index_only(OWN, "OutNNNN.Inner", kind, HOME_ATTRIBUTE)], "d:563 d:565 d:723 d:725"),
        case(184, "rows", "T07", "a qualified attribute on a stored property", """
enum OutNNNN {
    @propertyWrapper struct Inner { var wrappedValue: Int }
}
struct OwnNNNN { @OutNNNN.Inner var value = 1 }
""", [index_only(OWN, "OutNNNN", "qualifierReference", HOME_QUALIFIER),
      agree(OWN, "OutNNNN.Inner", HOME_ATTRIBUTE, CALL_BITS)], "d:563 d:565 d:723 d:749"),
        case(185, "rows", "T08", "a lower-case wrapper on a stored property", """
@propertyWrapper struct clampedNNNN { var wrappedValue: Int }
struct OwnNNNN { @clampedNNNN var value = 1 }
""", [index_only(OWN, "clampedNNNN", kind, HOME_ATTRIBUTE, CALL_BITS)], "d:753 d:725"),
        case(186, "rows", "T09", "an attribute after a module selector", actor + """
struct OwnNNNN { @Core::TgtNNNN func run() {} }
""", [named], "d:754 d:749 d:725"),
        case(187, "rows", "T10", "a global actor in an extension's where clause", actor + """
struct OwnNNNN<Item> {}
extension OwnNNNN where Item == @TgtNNNN () -> Void { func work() {} }
""", [named], "d:565 d:749 d:725"),
        case(188, "rows", "T11", "a global actor on a closure in a default value", actor + """
struct OwnNNNN {
    func run(_ work: Any = { @TgtNNNN in }) {}
}
""", [index_only(OWN, TGT, "signatureExpression", HOME_SIGNATURE)], "d:565 d:724"),
        case(189, "rows", "T12", "a builder taken from a protocol's requirement", builder + """
protocol PlanNNNN { @TgtNNNN var value: Int { get } }
struct OwnNNNN: PlanNNNN { var value: Int { 1 } }
""", [index_only(OWN, TGT, "implicitOnly", HOME_EDGE + " implicit"),
      index_only("PlanNNNN", TGT, kind, HOME_ATTRIBUTE),
      agree(OWN, "PlanNNNN", HOME_PLAIN, "implicit")], "d:752 d:736 d:749 d:725"),
    ]


# A type and a free function that gives a value of it, so that a case can use
# a member without naming the type.
TOTALLED = """
struct TgtNNNN { var total = 1 }
func makeTgtNNNN() -> TgtNNNN { TgtNNNN() }
"""
TOTALLED_PUBLIC = """
public struct TgtNNNN { public var total = 1 }
public func makeTgtNNNN() -> TgtNNNN { TgtNNNN() }
"""
MAKER_ROW = container_row("makeTgtNNNN", TGT, may=CALL_BITS)
# `HlpNNNN().take(…)` in a method of `OwnNNNN`. The type of the parameter is `TgtNNNN`.
HELPER_LINKS = [agree(OWN, "HlpNNNN", HOME_PLAIN + " member", "implicit"), agree("HlpNNNN", TGT, HOME_PLAIN)]


def across_module_rows():
    """Group X: a type of Ext names a type of Core."""
    ext_own = End(OWN, "Ext")
    helper = [index_only(ext_own, "HlpNNNN", "crossModule", ACROSS_EDGE + " typeMention sitePlain member", "implicit"),
              agree("HlpNNNN", TGT, HOME_PLAIN)]
    return [
        case(201, "rows", "X01", "a stored property's type in another module", {
            CORE_FILE: "public struct TgtNNNN {}",
            EXT_FILE: "struct OwnNNNN { var held: TgtNNNN? }",
        }, [index_only(ext_own, TGT, "crossModule", ACROSS_EDGE + " typeMention sitePlain")], "d:716 d:667 s:1720"),
        case(202, "rows", "X02", "a default value naming another module's type", {
            CORE_FILE: "public struct TgtNNNN {}",
            EXT_FILE: """
struct OwnNNNN {
    func take(_ kind: Any.Type = TgtNNNN.self) {}
}
""",
        }, [index_only(ext_own, TGT, "crossModule", ACROSS_EDGE + " typeMention siteSignature")], "d:716 d:700 d:536"),
        case(203, "rows", "X02", "a qualifier from another module", {
            CORE_FILE: "public enum TgtNNNN { public struct Part {} }",
            EXT_FILE: "struct OwnNNNN { var held: TgtNNNN.Part? }",
        }, [index_only(ext_own, TGT, "crossModule", ACROSS_EDGE + " typeMention siteQualifier"),
            index_only(ext_own, "TgtNNNN.Part", "crossModule", ACROSS_EDGE + " typeMention sitePlain")],
             "d:716 d:700 d:535"),
        case(204, "rows", "X02", "another module's result builder on a parameter", {
            CORE_FILE: """
@resultBuilder
public enum TgtNNNN {
    public static func buildBlock(_ part: Int) -> Int { part }
}
""",
            EXT_FILE: """
struct OwnNNNN {
    func take(@TgtNNNN _ make: () -> Int) {}
}
""",
        }, [index_only(ext_own, TGT, "crossModule", ACROSS_EDGE + " typeMention siteAttributeName")],
             "d:716 d:700 d:563"),
        case(205, "rows", "X02", "another module's enum case, its type never named", {
            CORE_FILE: """
public enum TgtNNNN { case fast }
public struct HlpNNNN {
    public init() {}
    public func take(_ kind: TgtNNNN) {}
}
""",
            EXT_FILE: """
struct OwnNNNN {
    func work() { HlpNNNN().take(.fast) }
}
""",
        }, helper + [index_only(ext_own, TGT, "crossModule", ACROSS_EDGE + " memberCase", "implicit")],
             "d:716 d:700 d:522"),
        case(206, "rows", "X02", "a member of another module's type, never named", {
            CORE_FILE: TOTALLED_PUBLIC,
            EXT_FILE: """
struct OwnNNNN {
    func work() { _ = makeTgtNNNN().total }
}
""",
        }, [MAKER_ROW, index_only(ext_own, TGT, "crossModule", ACROSS_EDGE + " member", "implicit")],
             "d:716 d:700 d:523 d:726"),
        case(207, "rows", "X02", "a literal of another module's type", {
            CORE_FILE: """
public struct TgtNNNN: ExpressibleByBooleanLiteral {
    public init(booleanLiteral value: Bool) {}
}
public struct HlpNNNN {
    public init() {}
    public func take(_ kind: TgtNNNN) {}
}
""",
            EXT_FILE: """
struct OwnNNNN {
    func work() { HlpNNNN().take(true) }
}
""",
        }, helper + [index_only(ext_own, TGT, "crossModule", ACROSS_EDGE + " implicit")], "d:716 d:700 d:516 d:736"),
    ]


def abroad_extension_rows():
    """Group X: an extension in Ext of a type of Core names a type."""
    abroad = "extension OwnNNNN { func show(_ item: TgtNNNN) {} }"

    def home_and_abroad(site, may=""):
        return index_only(OWN, TGT, "extensionPlacement",
                          HOME_ABROAD_EDGE + " typeMention siteForeignPlain " + site, may)

    return [
        case(208, "rows", "X03", "an extension abroad naming a type of the owner's module", {
            CORE_FILE: """
public struct OwnNNNN {}
public struct TgtNNNN {}
""",
            EXT_FILE: abroad,
        }, [index_only(OWN, TGT, "extensionPlacement", ABROAD_EDGE + " typeMention siteForeignPlain")],
             "d:720 d:525 d:667"),
        case(209, "rows", "X04", "an extension abroad naming a type of its own module", {
            CORE_FILE: "public struct OwnNNNN {}",
            EXT_FILE: """
struct TgtNNNN {}
extension OwnNNNN { func show(_ item: TgtNNNN) {} }
""",
        }, [index_only(OWN, End(TGT, "Ext"), "crossModule", ABROAD_OWN_EDGE + " typeMention siteForeignPlain"),
            syntax_only(End(OWN, "Ext", group=True), End(TGT, "Ext"), "extensionPlacement")],
             "d:716 d:720 d:853 d:833"),
        case(210, "rows", "X05", "a default value at home and a plain mention abroad", {
            CORE_FILE: """
public struct OwnNNNN {
    func take(_ kind: Any.Type = TgtNNNN.self) {}
}
public struct TgtNNNN {}
""",
            EXT_FILE: abroad,
        }, [home_and_abroad("siteSignature")], "d:820 d:720 d:832"),
        case(211, "rows", "X06", "a qualifier at home and a plain mention abroad", {
            CORE_FILE: """
public struct OwnNNNN { var held: TgtNNNN.Part? }
public enum TgtNNNN { struct Part {} }
""",
            EXT_FILE: abroad,
        }, [home_and_abroad("siteQualifier"),
            agree(OWN, "TgtNNNN.Part", HOME_PLAIN)], "d:820 d:720 d:535 s:1392"),
        case(212, "rows", "X06", "an attribute's name at home and a plain mention abroad", {
            CORE_FILE: """
public struct OwnNNNN {
    @TgtNNNN func work() {}
}
@globalActor
public actor TgtNNNN {
    public static let shared = TgtNNNN()
}
""",
            EXT_FILE: abroad,
        }, [home_and_abroad("siteAttributeName")], "d:820 d:720 d:563"),
        case(213, "rows", "X06", "a member at home, its type never named, and a plain mention abroad", {
            CORE_FILE: TOTALLED_PUBLIC + """
public struct OwnNNNN {
    func work() { _ = makeTgtNNNN().total }
}
""",
            EXT_FILE: abroad,
        }, [MAKER_ROW, home_and_abroad("member", "implicit")], "d:820 d:720 d:523 d:726"),
        case(214, "rows", "X06", "an enum case at home, its type never named, and a plain mention abroad", {
            CORE_FILE: """
public enum TgtNNNN { case fast }
struct HlpNNNN { func take(_ kind: TgtNNNN) {} }
public struct OwnNNNN {
    func work() { HlpNNNN().take(.fast) }
}
""",
            EXT_FILE: abroad,
        }, HELPER_LINKS + [home_and_abroad("memberCase", "implicit")], "d:820 d:720 d:522"),
        case(215, "rows", "X06", "a literal at home and a plain mention abroad", {
            CORE_FILE: """
public struct TgtNNNN: ExpressibleByBooleanLiteral {
    public init(booleanLiteral value: Bool) {}
}
struct HlpNNNN { func take(_ kind: TgtNNNN) {} }
public struct OwnNNNN {
    func work() { HlpNNNN().take(true) }
}
""",
            EXT_FILE: abroad,
        }, HELPER_LINKS + [home_and_abroad("implicit")], "d:820 d:720 d:516"),
        case(216, "rows", "X06", "an extension's generic argument at home and a plain mention abroad", {
            CORE_FILE: """
public struct OwnNNNN<Kind> {}
public struct TgtNNNN {}
extension OwnNNNN<TgtNNNN> { func work() {} }
""",
            EXT_FILE: abroad,
        }, [home_and_abroad("siteExtensionHead")], "d:820 d:720 d:537"),
        case(217, "rows", "X07", "a stored property at home and a plain mention abroad", {
            CORE_FILE: """
public struct OwnNNNN { var held: TgtNNNN? }
public struct TgtNNNN {}
""",
            EXT_FILE: abroad,
        }, [agree(OWN, TGT, HOME_ABROAD_EDGE + " typeMention sitePlain siteForeignPlain")],
             "d:662 d:668 d:521 d:525 s:1684"),
        case(218, "rows", "X09", "a default value at home and another abroad", {
            CORE_FILE: """
public struct OwnNNNN {
    func take(_ kind: Any.Type = TgtNNNN.self) {}
}
public struct TgtNNNN {}
""",
            EXT_FILE: """
extension OwnNNNN {
    func show(_ kind: Any.Type = TgtNNNN.self) {}
}
""",
        }, [index_only(OWN, TGT, "signatureExpression", HOME_ABROAD_EDGE + " typeMention siteSignature")],
             "d:724 d:720 d:832"),
        case(219, "rows", "X10", "a default value in an extension abroad only", {
            CORE_FILE: """
public struct OwnNNNN {}
public struct TgtNNNN {}
""",
            EXT_FILE: """
extension OwnNNNN {
    func show(_ kind: Any.Type = TgtNNNN.self) {}
}
""",
        }, [index_only(OWN, TGT, "extensionPlacement", ABROAD_EDGE + " typeMention siteSignature")],
             "d:720 d:667 d:519"),
    ]


def abroad_type_rows():
    """Group X: cycles, nested types and local types with an extension in Ext
    of a type of Core."""
    return [
        case(220, "rows", "X12", "a cycle across modules, closed by an extension abroad", {
            CORE_FILE: "public struct OwnNNNN {}",
            EXT_FILE: """
struct TgtNNNN { var held: OwnNNNN? }
extension OwnNNNN { func make() -> TgtNNNN? { nil } }
""",
        }, [index_only(OWN, End(TGT, "Ext"), "crossModule", ABROAD_OWN_EDGE + " typeMention siteForeignPlain"),
            syntax_only(End(OWN, "Ext", group=True), End(TGT, "Ext"), "extensionPlacement"),
            index_only(End(TGT, "Ext"), OWN, "crossModule", ACROSS_EDGE + " typeMention sitePlain")],
             "d:715 d:842 d:716 d:720",
             cycles=[Cycle("index", (End(OWN), End(TGT, "Ext")), "crossModuleCycle")]),
        case(221, "rows", "X13", "a type nested in an extension abroad, naming the extended type", {
            CORE_FILE: "public struct OwnNNNN {}",
            EXT_FILE: """
extension OwnNNNN {
    struct Note { var held: OwnNNNN? }
}
""",
        # Only two types of one target are `nested`.
        }, [index_only(End("OwnNNNN.Note", "Ext"), OWN, "crossModule", ACROSS_EDGE + " typeMention sitePlain")],
             "d:716 d:495 d:515"),
        case(222, "rows", "X14", "two types nested in an extension abroad", {
            CORE_FILE: "public struct OwnNNNN {}",
            EXT_FILE: """
extension OwnNNNN {
    struct One { var held: Two? }
    struct Two {}
}
""",
        }, [index_only(End("OwnNNNN.One", "Ext"), End("OwnNNNN.Two", "Ext"), "nestingFamily",
                       HOME_PLAIN)], "d:721 s:242"),
        case(223, "rows", "X16", "a local type in an extension abroad, holding a type of the owner's module", {
            CORE_FILE: """
public struct OwnNNNN {}
public struct TgtNNNN {}
""",
            EXT_FILE: """
extension OwnNNNN {
    func work() {
        struct LocNNNN { var held: TgtNNNN? }
    }
}
""",
        }, [index_only(OWN, TGT, "extensionPlacement", ABROAD_EDGE + " typeMention siteForeignPlain"),
            nothing(End(LOC, "Ext", within="work"), TGT)], "d:720 d:722 d:667"),
        case(224, "rows", "X19", "a local type in a default value at home and a plain mention abroad", {
            CORE_FILE: """
public struct OwnNNNN {
    func take(_ size: Int = {
        struct LocNNNN { var held: TgtNNNN? }
        return 1
    }()) {}
}
public struct TgtNNNN {}
""",
            EXT_FILE: "extension OwnNNNN { func show(_ item: TgtNNNN) {} }",
        }, [index_only(OWN, TGT, "extensionPlacement",
                       HOME_ABROAD_EDGE + " typeMention siteSignature siteForeignPlain"),
            syntax_only(End(LOC, within="take"), TGT, "localTypePlacement")], "d:720 d:722 d:820 d:824"),
    ]


def outside_type_rows():
    """Group E: extensions, mostly of types outside the module. The cases
    extend the same few types, so a member's name has the case's number too."""
    head = "sameTarget typeMention siteExtensionHead"

    def from_group(path):
        return syntax_only(End(path, group=True), TGT, "extensionPlacement")

    return [
        case(230, "rows", "E01", "an outside type's extension with a `where` clause", """
struct TgtNNNN {}
extension Array where Element == TgtNNNN { func workNNNN() {} }
""", [container_row("Array", TGT, head, form="type"), from_group("Array")], "d:720 d:726 d:706 d:833 s:1681"),
        case(231, "rows", "E02", "a method in an outside type's extension", """
struct TgtNNNN {}
extension String { func takeNNNN(_ item: TgtNNNN) {} }
""", [container_row("takeNNNN", TGT), from_group("String")], "d:720 d:726 d:491 d:833 s:239"),
        case(232, "rows", "E02", "an outside type's conformance", """
protocol TgtNNNN {}
extension String: TgtNNNN {}
""", [container_row(TGT, TGT, form="symbol"), from_group("String")], "d:720 d:726 d:491 d:833 s:1683"),
        case(233, "rows", "E03", "an outside type extended through a typealias", """
struct TgtNNNN {}
typealias AliNNNN = String
extension AliNNNN { func takeNNNN(_ item: TgtNNNN) {} }
""", [container_row("takeNNNN", TGT), from_group("String")], "d:720 d:726 d:491 d:833 s:3250"),
        # `|` is in the description of every container of the form `type` (d:491).
        case(234, "rows", "E04", "an outside type's extension with a generic argument", """
struct TgtNNNN {}
extension Array<TgtNNNN> { func workNNNN() {} }
""", [container_row("Core|Array<TgtNNNN>|", TGT, head, form="type"), nothing(End("Array", group=True), TGT)],
             "d:726 d:724 d:537 d:691"),
        case(235, "rows", "E04", "an extension of an array type written with brackets", """
struct TgtNNNN {}
extension [TgtNNNN] { func workNNNN() {} }
""", [container_row("Core|[TgtNNNN]|", TGT, form="type"), nothing(End("Array", group=True), TGT)],
             "d:726 d:724 d:537 d:691"),
        case(236, "rows", "E05", "a type nested in an outside type's extension", """
struct TgtNNNN {}
extension String {
    struct OwnNNNN { var held: TgtNNNN? }
}
""", [agree("String.OwnNNNN", TGT, HOME_PLAIN)], "d:662 d:774 s:3222 s:1684"),
        case(237, "rows", "E05", "a type with an escaped name in an outside type's extension", """
struct TgtNNNN {}
extension String {
    struct `OwnNNNN` { var held: TgtNNNN? }
}
""", [agree("String.`OwnNNNN`", TGT, HOME_PLAIN)], "d:662 d:681 d:774 s:3222"),
        case(238, "rows", "E06", "two types nested in an outside type's extension", """
extension String {
    struct OwnNNNN { var held: TgtNNNN? }
    struct TgtNNNN {}
}
""", [index_only("String.OwnNNNN", "String.TgtNNNN", "nestingFamily", HOME_PLAIN)], "d:721 s:242 s:3250"),
        case(239, "rows", "E07", "the module's own type extended through a typealias", """
struct OwnNNNN {}
struct TgtNNNN {}
typealias AliNNNN = OwnNNNN
extension AliNNNN { func take(_ item: TgtNNNN) {} }
""", [alias_row(OWN), agree(OWN, TGT, HOME_PLAIN)], "d:662 d:726 s:236"),
    ]


def ownerless_rows():
    """Group O: a type named in code that no type owns."""
    return [
        case(245, "rows", "O01", "a free function", """
struct TgtNNNN {}
func takeNNNN(_ item: TgtNNNN) {}
""", [container_row("takeNNNN", TGT)], "d:726 d:667 d:527"),
        case(246, "rows", "O02", "a global's initial value", """
struct TgtNNNN {}
let heldNNNN = TgtNNNN()
""", [container_row("heldNNNN", TGT, may=CALL_BITS, form="symbol")], "d:726 d:667 s:220"),
        case(247, "rows", "O02", "a computed global's body", """
struct TgtNNNN { var total = 1 }
var sizeNNNN: Int { TgtNNNN().total }
""", [container_row("sizeNNNN", TGT, BOX_PLAIN + " member", "implicit")], "d:726 d:667 d:523"),
        case(248, "rows", "O03", "a top-level typealias", """
struct TgtNNNN {}
typealias AliNNNN = TgtNNNN
""", [alias_row(TGT)], "d:726 d:667"),
        case(249, "rows", "O05", "a free function naming another module's type", {
            CORE_FILE: "public struct TgtNNNN {}",
            EXT_FILE: "func takeNNNN(_ item: TgtNNNN) {}",
        }, [row_only(Box("record", "takeNNNN"), TGT, None, "otherTarget typeMention sitePlain")], "d:667 d:690 d:512"),
    ]


def never_named_rows():
    """Groups V, M and Z: the type is used and never named."""
    inferred = index_only(OWN, TGT, "inferredReceiver", HOME_EDGE + " member", "implicit")
    picked = index_only(OWN, TGT, "implicitMemberCase", HOME_EDGE + " memberCase", "implicit")
    unwritten = index_only(OWN, TGT, "implicitOnly", HOME_EDGE + " implicit")
    case_maker = container_row("makeTgtNNNN", TGT, BOX_PLAIN + " memberCase")

    def member_only(number, row, note, body, cites):
        text = TOTALLED + "struct OwnNNNN {\n    func work() { %s }\n}" % body
        return case(number, "rows", row, note, text, [MAKER_ROW, inferred], cites)

    def through_helper(number, row, note, target, argument, link, cites):
        text = target + """
struct HlpNNNN { func take(_ item: TgtNNNN) {} }
struct OwnNNNN {
    func work() { HlpNNNN().take(%s) }
}
""" % argument
        return case(number, "rows", row, note, text, HELPER_LINKS + [link], cites)

    return [
        member_only(255, "V01", "a member of a local variable with no written type",
                    "let made = makeTgtNNNN(); _ = made.total", "d:730 d:523 s:1720"),
        member_only(256, "V02", "a member of a closure's parameter",
                    "_ = [makeTgtNNNN()].map { $0.total }", "d:730 d:523 s:1720"),
        member_only(257, "V02", "a key path with no written root",
                    r"_ = [makeTgtNNNN()].map(\.total)", "d:730 d:523 s:3220"),
        through_helper(258, "V03", "an implicit static member",
                       "struct TgtNNNN { static let shared = TgtNNNN() }", ".shared", inferred, "d:730 d:523 s:1720"),
        through_helper(259, "V03", "an implicit initialiser",
                       "struct TgtNNNN { init() {} }", ".init()", inferred, "d:730 d:523 d:554"),
        case(260, "rows", "V04", "an operator between two values with no written type", """
struct TgtNNNN {
    static func == (left: TgtNNNN, right: TgtNNNN) -> Bool { true }
}
func makeTgtNNNN() -> TgtNNNN { TgtNNNN() }
struct OwnNNNN {
    func work() { _ = makeTgtNNNN() == makeTgtNNNN() }
}
""", [MAKER_ROW, inferred], "d:730 d:523"),
        case(261, "rows", "V05", "a value called as a function", """
struct TgtNNNN { func callAsFunction() -> Int { 1 } }
func makeTgtNNNN() -> TgtNNNN { TgtNNNN() }
struct OwnNNNN {
    func work() { _ = makeTgtNNNN()() }
}
""", [MAKER_ROW, inferred], "d:730 d:523"),
        case(262, "rows", "V05", "a member looked up dynamically", """
@dynamicMemberLookup
struct TgtNNNN { subscript(dynamicMember name: String) -> Int { 1 } }
func makeTgtNNNN() -> TgtNNNN { TgtNNNN() }
struct OwnNNNN {
    func work() { _ = makeTgtNNNN().size }
}
""", [MAKER_ROW, unwritten], "d:736 d:516"),
        through_helper(265, "M01", "an enum case as an argument", "enum TgtNNNN { case fast }", ".fast", picked,
                       "d:731 d:522 s:1720"),
        case(266, "rows", "M02", "an enum case in a pattern", """
enum TgtNNNN { case fast }
func makeTgtNNNN() -> TgtNNNN { TgtNNNN.fast }
struct OwnNNNN {
    func work() {
        switch makeTgtNNNN() { case .fast: break }
    }
}
""", [case_maker, picked], "d:731 d:522 d:535"),
        case(267, "rows", "M03", "an enum case in a pattern and another member", """
enum TgtNNNN { case fast; var size: Int { 1 } }
func makeTgtNNNN() -> TgtNNNN { TgtNNNN.fast }
struct OwnNNNN {
    func work() {
        switch makeTgtNNNN() { case .fast: break }
        _ = makeTgtNNNN().size
    }
}
""", [case_maker,
      index_only(OWN, TGT, "inferredReceiver", HOME_EDGE + " memberCase member", "implicit")], "d:730 d:731 d:522"),
        through_helper(270, "Z01", "a literal", """
struct TgtNNNN: ExpressibleByBooleanLiteral { init(booleanLiteral value: Bool) {} }
""", "true", unwritten, "d:736 d:516"),
        case(271, "rows", "Z02", "a loop over a type that is its own iterator", """
struct TgtNNNN: Sequence, IteratorProtocol { mutating func next() -> Int? { nil } }
func makeTgtNNNN() -> TgtNNNN { TgtNNNN() }
struct OwnNNNN {
    func work() { for _ in makeTgtNNNN() {} }
}
""", [MAKER_ROW, unwritten], "d:736 d:516"),
        case(272, "rows", "Z02", "a loop over a type with an iterator of the module", """
struct TgtNNNN: IteratorProtocol { mutating func next() -> Int? { nil } }
struct SeqNNNN: Sequence { func makeIterator() -> TgtNNNN { TgtNNNN() } }
func makeSeqNNNN() -> SeqNNNN { SeqNNNN() }
struct OwnNNNN {
    func work() { for _ in makeSeqNNNN() {} }
}
""", [container_row("makeSeqNNNN", "SeqNNNN", may=CALL_BITS),
      agree("SeqNNNN", TGT, HOME_PLAIN, CALL_BITS), unwritten,
      # The loop calls `makeIterator` of the sequence too.
      index_only(OWN, "SeqNNNN", "implicitOnly", HOME_EDGE + " implicit")], "d:736 d:516"),
        case(273, "rows", "Z03", "conformances through a typealias of two protocols", """
protocol OneNNNN {}
protocol TwoNNNN {}
typealias AliNNNN = OneNNNN & TwoNNNN
struct OwnNNNN: AliNNNN {}
""", [alias_row("OneNNNN"), alias_row("TwoNNNN"),
      agree(OWN, "OneNNNN", HOME_EDGE + " implicit"), agree(OWN, "TwoNNNN", HOME_EDGE + " implicit")],
             "d:824 d:662 s:3247"),
    ]


def typealias_rows():
    """Group Y: a type named through a typealias."""
    through_alias = syntax_only(OWN, TGT, "typealiasExpansion")

    def of_the_owner(owner):
        """`Part` names the typealias, a member of the type around it."""
        return row_only("OwnNNNN.Part", owner, "nestingFamily", "sameTarget ownerTarget nested member")
    return [
        case(280, "rows", "Y01", "a typealias nested in another type", """
struct TgtNNNN {}
enum DepNNNN { typealias Ali = TgtNNNN }
struct OwnNNNN { var held: DepNNNN.Ali? }
""", [through_alias, agree("DepNNNN", TGT, HOME_PLAIN),
      index_only(OWN, "DepNNNN", "qualifierReference", HOME_QUALIFIER + " member")], "d:734 d:723 d:523 d:556 s:1386"),
        case(281, "rows", "Y02", "a top-level typealias", """
struct TgtNNNN {}
typealias AliNNNN = TgtNNNN
struct OwnNNNN { var held: AliNNNN? }
""", [alias_row(TGT), through_alias], "d:734 d:833 d:726"),
        case(282, "rows", "Y03", "a typealias and a member of the type behind it", """
struct TgtNNNN { var total = 1 }
typealias AliNNNN = TgtNNNN
struct OwnNNNN {
    var held: AliNNNN?
    func work() { _ = held?.total }
}
""", [alias_row(TGT), agree(OWN, TGT, HOME_EDGE + " member", "implicit")], "d:662 d:523 d:734"),
        case(283, "rows", "Y04", "a member typealias of a typealias", """
struct TgtNNNN {}
typealias AliNNNN = TgtNNNN
struct OwnNNNN { typealias Held = AliNNNN }
""", [alias_row(TGT), through_alias], "d:734 s:1391 s:1686"),
        case(284, "rows", "Y05", "an enclosing type's typealias with its target's name", """
enum TgtNNNN { struct Seed {} }
struct OwnNNNN {
    typealias Seed = TgtNNNN.Seed
    struct Part { var held: Seed? }
}
""", [syntax_only("OwnNNNN.Part", "TgtNNNN.Seed", "typealiasExpansion"),
      agree(OWN, "TgtNNNN.Seed", HOME_PLAIN), of_the_owner(OWN),
      index_only(OWN, TGT, "qualifierReference", HOME_QUALIFIER)], "d:734 d:742 d:723 d:515 d:523 d:721"),
        case(285, "rows", "Y06", "the same, the enclosing type's name escaped where it is declared", """
enum TgtNNNN { struct Seed {} }
struct `OwnNNNN` { typealias Seed = TgtNNNN.Seed }
extension OwnNNNN {
    struct Part { var held: Seed? }
}
""", [syntax_only("OwnNNNN.Part", "TgtNNNN.Seed", "typealiasExpansion"),
      agree("`OwnNNNN`", "TgtNNNN.Seed", HOME_PLAIN), of_the_owner("`OwnNNNN`"),
      index_only("`OwnNNNN`", TGT, "qualifierReference", HOME_QUALIFIER)],
             "d:734 d:742 d:774 d:681 d:515 d:523 d:721"),
        # The alias's last part, after the dot, is its target's name.
        case(287, "rows", "Y08", "a typealias whose raw name holds a dot", """
enum DepNNNN { struct TgtNNNN {} }
typealias `raw.TgtNNNN` = DepNNNN.TgtNNNN
struct OwnNNNN { var held: `raw.TgtNNNN`? }
""", [alias_row("DepNNNN", "sameTarget typeMention siteQualifier"), alias_row("DepNNNN.TgtNNNN"),
      syntax_only(OWN, "DepNNNN.TgtNNNN", "typealiasExpansion"), nothing(OWN, "DepNNNN")], "d:734 d:535 d:726"),
        case(288, "rows", "Y12", "a typealias called in a default value", """
struct TgtNNNN { init() {} }
typealias AliNNNN = TgtNNNN
struct OwnNNNN { func take(_ item: Any = AliNNNN()) {} }
""", [alias_row(TGT),
      index_only(OWN, TGT, "inferredReceiver", HOME_EDGE + " member", "implicit")], "d:730 d:523 d:724"),
    ]


def hand_rows():
    return (control_rows() + condition_rows() + family_rows() + cycle_rows()
            + local_type_rows() + qualifier_rows() + default_value_rows() + attribute_name_rows()
            + across_module_rows() + abroad_extension_rows() + abroad_type_rows() + outside_type_rows()
            + ownerless_rows() + never_named_rows() + typealias_rows())


# --------------------------------------------------------------------------
# Layouts: numbers 301 to 399
#
# Rows by hand that need a package of their own kind. Where a row is about an
# import, each case has a target of its own, so that no two cases share a
# module item.

# One name in two Unicode spellings, which to the compiler are two names.
COMPOSED, DECOMPOSED = "\u00c9choNNNN", "E\u0301choNNNN"
# The file with the second spelling.
MORE_FILE = "Sources/Core/More.swift"


def import_case(number, row, note, module, imports, cites):
    """A case about what `module` imports. Its two types are a control."""
    text = imports + "\nstruct OwnNNNN { var held: TgtNNNN? }\nstruct TgtNNNN {}"
    return case(number, "rows", row, note, {"Sources/%s/%s.swift" % (module, module): text},
                [agree(End(OWN, module), End(TGT, module), HOME_PLAIN)], cites)


def across_case(number, row, note, source, target, body, cites):
    """A case where a type of the target `source` names one of `target`."""
    return case(number, "rows", row, note, {
        "Sources/%s/%s.swift" % (target, target): "public struct TgtNNNN {}",
        "Sources/%s/%s.swift" % (source, source): body,
    }, [index_only(End(OWN, source), End(TGT, target), "crossModule", ACROSS_EDGE + " typeMention sitePlain")], cites)


def reexports_layout():
    """Core re-exports Base. CShim has no Swift source, so it is no target of
    the scan, and `cePackage` leaves it out on both sides."""
    held = "struct OwnNNNN { var held: TgtNNNN? }"
    cases = (
        across_case(301, "X17", "a stored property of a type reached through a re-export", "UI", "Base", held,
                    "d:716 d:667"),
        across_case(302, "R01", "a signature with a type reached through a re-export", "UI", "Base",
                    "struct OwnNNNN { func take(_ it: TgtNNNN) {} }", "d:718 d:716 d:835 d:836 d:837"),
        # App gives UI a dependent, without which UI's instability is 1 on both sides.
        across_case(303, "R01", "a module that depends on the one with the re-exported pair", "App", "UI", held,
                    "d:838 d:656 d:716"),
        across_case(304, "R02", "a re-exporting module imported, nothing of the re-exported one used", "Idle", "Core",
                    held, "d:718 d:716"),
        case(305, "rows", "R08", "an import of a C target", {
            "Sources/Shimmed/Shimmed.swift": """
import CShim
struct OwnNNNN {
    var held: TgtNNNN?
    func value() -> Int32 { shimValue() }
}
struct TgtNNNN {}
""",
        }, [agree(End(OWN, "Shimmed"), End(TGT, "Shimmed"), HOME_PLAIN)], "d:789 d:792"),
        across_case(306, "R09", "a C target and a re-export in one importing module", "Mixed", "Base", """
import CShim
struct OwnNNNN {
    var held: TgtNNNN?
    func value() -> Int32 { shimValue() }
}
""", "d:792 d:793 d:836"),
        across_case(307, "R11", "a system import and a re-export in one importing module", "Even", "Base",
                    "import Foundation\n" + held, "d:835 d:836 d:717 d:718"),
    )
    return Package(
        "reexports",
        manifest("reexports", (
            '.target(name: "CShim")',
            '.target(name: "Base")',
            '.target(name: "Core", dependencies: ["Base"])',
            '.target(name: "UI", dependencies: ["Core"])',
            '.target(name: "App", dependencies: ["UI"])',
            '.target(name: "Idle", dependencies: ["Core"])',
            '.target(name: "Shimmed", dependencies: ["CShim"])',
            '.target(name: "Mixed", dependencies: ["CShim", "Core"])',
            '.target(name: "Even", dependencies: ["Core"])',
        )),
        cases,
        heads={
            CORE_FILE: "@_exported import Base\n",
            "Sources/UI/UI.swift": "import Core\n",
            "Sources/App/App.swift": "import UI\n",
            "Sources/Idle/Idle.swift": "import Core\n",
            "Sources/Mixed/Mixed.swift": "import Core\n",
            "Sources/Even/Even.swift": "import Core\n",
        },
        extra={
            "Sources/CShim/include/CShim.h": "int shimValue(void);\n",
            "Sources/CShim/CShim.c": '#include "CShim.h"\n\nint shimValue(void) { return 1; }\n',
        },
        pairs=(
            ModulePair("UI", "Base", "index", "reexport"),
            ModulePair("Mixed", "Base", "index", "reexport"),
            ModulePair("Even", "Base", "index", "reexport"),
            ModulePair("Even", "Foundation", "syntax", "systemModule"),
        ),
        # Even has a pair on each side, so its `ceAll` is 2 on both.
        values=(
            ModuleValue("UI", "ceAll", "reexport"),
            ModuleValue("UI", "cePackage", "reexport"),
            ModuleValue("UI", "instability", "reexport"),
            ModuleValue("Mixed", "ceAll", "reexport"),
            ModuleValue("Mixed", "cePackage", "reexport"),
            ModuleValue("Even", "cePackage", "reexport"),
            ModuleValue("Base", "caDirect", "reexport"),
        ),
        cites=("d:646", "d:652", "d:653", "d:654", "d:656", "d:717", "d:718", "d:834", "d:840", "s:1761", "s:1762"),
    )


def systems_layout():
    """Imports of system modules."""
    cases = (
        import_case(311, "R03", "a system import", "Foundational", "import Foundation", "d:717 d:581"),
        import_case(312, "R04", "a system import in an active #if", "Conditional",
                    "#if canImport(Darwin)\nimport Darwin\n#endif", "d:710 d:717"),
        import_case(313, "R05", "a toolchain module the index doesn't record", "Shims", "import SwiftShims",
                    "d:717 d:743"),
        import_case(314, "R06", "the same in an active #if", "Builtins",
                    "#if compiler(>=6.0)\nimport Builtin\n#endif", "d:745 d:710"),
        import_case(315, "R07", "the same in an inactive #if", "Inactive",
                    "#if NEVER\nimport SwiftShims\n#endif", "d:745"),
        import_case(316, "B10", "an import in an inactive #if", "Elsewhere",
                    "#if canImport(Glibc)\nimport Glibc\n#endif", "d:710"),
        import_case(317, "R10", "an inactive import and a system import", "Paired",
                    "#if canImport(Glibc)\nimport Glibc\n#endif\nimport Foundation", "d:840 d:710 d:717"),
        import_case(318, "R15", "the modules both sides leave out, and the module itself", "Implicit",
                    "import Swift\nimport _Concurrency\nimport _StringProcessing\nimport Implicit", "d:646 s:1761"),
        across_case(319, "R12", "a target whose name isn't its module's", "Kitted", "base-kit",
                    "import base_kit\nstruct OwnNNNN { var held: TgtNNNN? }", "d:650 d:716"),
    )
    system = (("Foundational", "Foundation"), ("Conditional", "Darwin"), ("Shims", "SwiftShims"),
              ("Builtins", "Builtin"), ("Inactive", "SwiftShims"))
    inactive = (("Elsewhere", "Glibc"), ("Paired", "Glibc"))
    return Package(
        "systems",
        manifest("systems", (
            '.target(name: "Foundational")',
            '.target(name: "Conditional")',
            '.target(name: "Shims")',
            '.target(name: "Builtins", swiftSettings: [.enableExperimentalFeature("BuiltinModule")])',
            '.target(name: "Inactive")',
            '.target(name: "Elsewhere")',
            '.target(name: "Paired")',
            '.target(name: "Implicit")',
            '.target(name: "base-kit")',
            '.target(name: "Kitted", dependencies: ["base-kit"])',
        )),
        cases,
        pairs=(tuple(ModulePair(source, target, "syntax", "systemModule") for source, target in system)
               + tuple(ModulePair(source, target, "syntax", "buildConfiguration") for source, target in inactive)
               + (ModulePair("Paired", "Foundation", "syntax", "systemModule"),)),
        values=(tuple(ModuleValue(source, "ceAll", "systemModule") for source, _ in system)
                + tuple(ModuleValue(source, "ceAll", "buildConfiguration") for source, _ in inactive)),
        cites=("d:646", "d:650", "d:710", "d:717", "d:745", "d:835", "d:840"),
    )


def dependency_layout():
    """Core imports a package of its own, in a folder of this one."""
    target_composed, target_decomposed = "\u00c4rmNNNN", "A\u0308rmNNNN"
    head = "sameTarget typeMention siteExtensionHead"
    dependency = "Packages/Dep/Sources/Dep/Dep.swift"
    extension = "extension %s where Item == %s { func %s() {} }"
    cases = (
        case(321, "rows", "R13", "an import of another package's module", {
            dependency: "public struct FarNNNN {}",
            CORE_FILE: """
struct OwnNNNN {
    var far: FarNNNN?
    var held: TgtNNNN?
}
struct TgtNNNN {}
""",
        }, [agree(OWN, TGT, HOME_PLAIN)], "d:647 d:650 d:652"),
        case(322, "rows", "P14", "two spellings of a dependency's type, each extended", {
            dependency: "public struct %s<Item> {}\npublic struct %s<Item> {}" % (COMPOSED, DECOMPOSED),
            CORE_FILE: "\n".join((
                "struct %s {}" % target_composed, extension % (COMPOSED, target_composed, "work"))),
            MORE_FILE: "\n".join((
                "struct %s {}" % target_decomposed, extension % (DECOMPOSED, target_decomposed, "play"))),
        }, [
            # The two containers are one referrer, whose item is under the spelling that comes first.
            row_only(Box("type", COMPOSED), target_composed, None, head),
            row_only(Box("type", DECOMPOSED), target_decomposed, "identityShared", head),
            # SwiftCodeMetrics reads the two spellings as one name.
            syntax_only(End(DECOMPOSED, group=True), End(target_composed, shown=target_decomposed), "identityShared"),
        ], "d:689 d:691 d:679 d:714 d:537"),
    )
    return Package(
        "dependency",
        manifest("dependency", (
            '.target(name: "Core", dependencies: [.product(name: "Dep", package: "Dep")])',
        ), dependencies='    dependencies: [.package(path: "Packages/Dep")],\n'),
        cases,
        heads={CORE_FILE: "import Dep\n", MORE_FILE: "import Dep\n"},
        extra={"Packages/Dep/Package.swift": """// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Dep",
    products: [.library(name: "Dep", targets: ["Dep"])],
    targets: [.target(name: "Dep")],
    swiftLanguageModes: [.v5]
)
"""},
        cites=("d:647", "d:650", "d:652", "d:653"),
    )


def plugin_layout():
    """A build-tool plugin. The index reads no unit of it."""
    own, target = End(OWN, "Plug"), End(TGT, "Plug")
    paths = (OWN, TGT)
    help_file = "Plugins/Plug/Help.swift"
    cases = (
        case(326, "rows", "P01", "two types of a plugin", {help_file: """
struct OwnNNNN { var held: TgtNNNN? }
struct TgtNNNN {}
"""}, [syntax_only(own, target, "pluginTarget")], "d:711 d:833", inactive=paths),
        case(327, "rows", "P01", "two types of a plugin that name each other", {help_file: """
struct OwnNNNN { var held: [TgtNNNN] = [] }
struct TgtNNNN { var back: [OwnNNNN] = [] }
"""}, [syntax_only(own, target, "pluginTarget"), syntax_only(target, own, "pluginTarget")], "d:711 d:843 d:846",
             cycles=(Cycle("syntax", (own, target), "pluginTarget"),), inactive=paths),
        case(328, "rows", "P02", "a plugin's imports", {"Plugins/Plug/Imports.swift": """
import Foundation
import PackagePlugin
struct OwnNNNN {
    var held: TgtNNNN?
    var place: URL?
}
struct TgtNNNN {}
"""}, [syntax_only(own, target, "pluginTarget")], "d:711 d:745 d:840", inactive=paths),
    )
    return Package(
        "plugin",
        manifest("plugin", (
            '.plugin(name: "Plug", capability: .buildTool())',
            '.target(name: "Core", plugins: ["Plug"])',
        )),
        cases,
        extra={
            CORE_FILE: "public enum CoreMark {}\n",
            "Plugins/Plug/Main.swift": """import PackagePlugin

@main
struct PlugMain: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) async throws -> [Command] { [] }
}
""",
        },
        pairs=(ModulePair("Plug", "PackagePlugin", "syntax", "pluginTarget"),
               ModulePair("Plug", "Foundation", "syntax", "pluginTarget")),
        values=(ModuleValue("Plug", "ceAll", "pluginTarget"),),
        cites=("d:711", "d:745", "d:835", "d:840"),
    )


def tool_layout():
    """An executable with top-level code."""
    main_file, tool_file = "Sources/tool/main.swift", "Sources/tool/Tool.swift"
    top_level = "tool::<top-level code>"
    target, local = End(TGT, "tool"), End(LOC, "tool", within="<top-level code>")
    cases = (
        case(331, "rows", "P03", "a local type in top-level code", {
            main_file: """
do {
    struct LocNNNN { var held: TgtNNNN? }
    _ = LocNNNN.self
}
""",
            tool_file: "struct TgtNNNN {}",
        }, [
            agree(local, target, HOME_PLAIN),
            container_row(top_level, local),
        ], "d:810 d:726 d:491 s:171"),
        case(332, "rows", "O04", "a type made in top-level code", {
            main_file: "_ = TgtNNNN()",
            tool_file: "struct TgtNNNN {}",
        }, [container_row(top_level, target, may=CALL_BITS)], "d:726 d:491 s:171"),
    )
    return Package("tool", manifest("tool", ('.executableTarget(name: "tool")',)), cases, cites=("d:646",))


def between_tests(source, target):
    """An edge between two types of a test target. SwiftCodeMetrics has it, but
    it isn't compared, so it gives no item."""
    return Link(source, target, None, True, None, None)


def tests_layout():
    """Two test targets. The scan's index has no row for their types, so the
    cases list them as inactive."""
    core_tests, spare_tests = "Tests/CoreTests/CoreTests.swift", "Tests/SpareTests/SpareTests.swift"
    core_own, spare_own = End(OWN, "CoreTests"), End(OWN, "SpareTests")
    core_target, spare_target = End(TGT, "CoreTests"), End(TGT, "SpareTests")
    cases = (
        case(336, "rows", "X18", "a test type that names a test type and a type of Core", {
            CORE_FILE: "public struct TgtNNNN {}",
            core_tests: """
struct OwnNNNN {
    var held: FarNNNN?
    var other: TgtNNNN?
}
struct FarNNNN {}
""",
        }, [
            between_tests(core_own, End("FarNNNN", "CoreTests")),
            nothing(core_own, TGT),
        ], "d:663 d:719", inactive=(OWN, "FarNNNN")),
        case(337, "rows", "K09", "two test types that name each other", {spare_tests: """
struct OwnNNNN { var held: [TgtNNNN] = [] }
struct TgtNNNN { var back: [OwnNNNN] = [] }
"""}, [
            between_tests(spare_own, spare_target),
            between_tests(spare_target, spare_own),
        ], "d:670 d:663", inactive=(OWN, TGT)),
        case(338, "rows", "R14", "a test target's import of XCTest", {core_tests: """
import XCTest
final class OwnNNNN: XCTestCase {
    var held: TgtNNNN?
    func testHeld() { XCTAssertNil(held) }
}
struct TgtNNNN {}
"""}, [between_tests(core_own, core_target)], "d:717 d:581",
             inactive=(OWN, TGT)),
        case(339, "rows", "R14", "a test target's import of Testing", {spare_tests: """
import Testing
struct OwnNNNN { var held: TgtNNNN? }
struct TgtNNNN {}
"""}, [between_tests(spare_own, spare_target)], "d:717 d:581",
             inactive=(OWN, TGT)),
    )
    return Package(
        "tests",
        manifest("tests", (
            '.target(name: "Core")',
            '.testTarget(name: "CoreTests", dependencies: ["Core"])',
            '.testTarget(name: "SpareTests")',
        )),
        cases,
        heads={core_tests: "import Core\n"},
        pairs=(ModulePair("CoreTests", "XCTest", "syntax", "systemModule"),
               ModulePair("SpareTests", "Testing", "syntax", "systemModule")),
        values=(ModuleValue("CoreTests", "ceAll", "systemModule"), ModuleValue("SpareTests", "ceAll", "systemModule")),
        tests=("CoreTests", "SpareTests"),
        cites=("d:645", "d:663", "d:717", "d:719", "d:835"),
    )


def excluded_layout():
    """A file the build compiles and the scan's configuration leaves out."""
    skipped = "Sources/Core/Skipped.swift"
    cases = (
        case(341, "rows", "R16", "imports and a mention in a file left out by `excluded:`", {
            CORE_FILE: """
struct OwnNNNN { var held: TgtNNNN? }
struct TgtNNNN {}
struct FarNNNN {}
""",
            skipped: """
import Base
import Foundation
extension OwnNNNN { func far(_ it: FarNNNN) {} }
""",
        }, [agree(OWN, TGT, HOME_PLAIN), nothing(OWN, "FarNNNN")], "d:594 d:794"),
    )
    return Package(
        "excluded",
        manifest("excluded", ('.target(name: "Base")', '.target(name: "Core", dependencies: ["Base"])')),
        cases,
        heads={BASE_FILE: "public enum BaseMark {}\n"},
        config="excluded:\n  - %s\n" % skipped,
        cites=("d:794",),
        # The checker's `syntax` mode fails every scan that has `excluded:`.
        unchecked=("syntax",),
    )


def two_locals(number, row, note, text, cites, functions, shared=()):
    """A case where `OwnNNNN` has two local types of one name. The first names
    `TgtNNNN` and the second `FarNNNN`. `functions` holds `End.within` of the
    two. When they share a key, `shared` holds `End.within` for the links from
    `OwnNNNN` to them, and the kinds are `identityShared`."""
    first, second = (End(LOC, within=name) for name in functions)
    links = [index_only(OWN, TGT, "localTypePlacement", HOME_PLAIN),
             index_only(OWN, "FarNNNN", "localTypePlacement", HOME_PLAIN)]
    links += [local_link(OWN, End(LOC, within=name), "identityShared" if shared else "nestingFamily")
              for name in shared or functions]
    kind = "identityShared" if shared else "localTypePlacement"
    links += [syntax_only(first, TGT, kind), syntax_only(second, "FarNNNN", kind)]
    return case(number, "rows", row, note, text, links, cites)


def identities_layout():
    """Types that share a key, and a file that starts with a byte order mark."""
    marked_file = "Sources/Core/Marked.swift"
    cases = (
        two_locals(350, "P07", "two local types of one name in one method", """
struct OwnNNNN {
    func pick(_ flag: Bool) {
        if flag {
            struct LocNNNN { var held: TgtNNNN? }
            _ = LocNNNN.self
        } else {
            struct LocNNNN { var other: FarNNNN? }
            _ = LocNNNN.self
        }
    }
}
struct TgtNNNN {}
struct FarNNNN {}
""", "d:714 d:643 d:384 d:722 d:833", ("pick", "pick"), ("pick",)),
        two_locals(351, "P08", "two local types of one name in two methods", """
struct OwnNNNN {
    func first() {
        struct LocNNNN { var held: TgtNNNN? }
        _ = LocNNNN.self
    }
    func second() {
        struct LocNNNN { var other: FarNNNN? }
        _ = LocNNNN.self
    }
}
struct TgtNNNN {}
struct FarNNNN {}
""", "d:643 d:722 d:721", ("first", "second")),
        case(352, "rows", "P10", "two local types of one name in two initial values", """
enum OwnNNNN {
    static let one: Int = {
        struct LocNNNN { let mark = 1 }
        return 1
    }()
}
enum FarNNNN {
    static let two: Int = {
        struct LocNNNN { var held: TgtNNNN? }
        return 1
    }()
}
struct TgtNNNN {}
""", [
            index_only("FarNNNN", TGT, "localTypePlacement", HOME_PLAIN),
            syntax_only(End(LOC, within="two"), TGT, "identityShared"),
            nothing(OWN, TGT),
        ], "d:643 d:384 d:714 d:722 d:378", warnings=[no_record(LOC)] * 2),
        case(353, "rows", "P11", "two local types of one name in one enum case's default values", """
enum OwnNNNN {
    case pair(
        Int = { struct LocNNNN { var held: TgtNNNN? }; return 1 }(),
        Int = { struct LocNNNN { var other: FarNNNN? }; return 1 }()
    )
}
struct TgtNNNN {}
struct FarNNNN {}
""", [
            index_only(OWN, TGT, "localTypePlacement", HOME_SIGNATURE),
            index_only(OWN, "FarNNNN", "localTypePlacement", HOME_SIGNATURE),
            syntax_only(End(LOC, within="pair"), TGT, "identityShared"),
            syntax_only(End(LOC, within="pair"), "FarNNNN", "identityShared"),
        ], "d:714 d:643 d:384 d:811 d:824 d:378", warnings=[no_record(LOC)]),
        case(354, "rows", "P13", "a default value that names one of two spellings of a name", {
            CORE_FILE: "struct OwnNNNN { func pick(_ kind: Any.Type = %s.self) {} }\nstruct %s {}"
                       % (COMPOSED, COMPOSED),
            MORE_FILE: "struct %s {}" % DECOMPOSED,
        }, [index_only(OWN, End(COMPOSED, shown=DECOMPOSED), "identityShared", HOME_SIGNATURE)], "d:679 d:680 d:714"),
        case(355, "rows", "C26", "a qualifier on line 1, after a byte order mark", {
            marked_file: "enum ShopNNNN { struct Item {} }",
        }, [
            index_only(OWN, "ShopNNNN", "qualifierReference", HOME_QUALIFIER),
            agree(OWN, "ShopNNNN.Item", HOME_PLAIN, CALL_BITS),
        ], "d:534 d:723 d:535"),
    )
    # Case 355's type has to be on line 1, above the comment that starts a case's part.
    marked = "\ufeffstruct Own0355 { func make() -> Shop0355.Item { Shop0355.Item() } }\n"
    return Package("identities", manifest("identities", ('.target(name: "Core")',)), cases,
                   heads={marked_file: marked}, cites=("d:646",))


def foundation_layout():
    """Rows whose text needs Foundation."""
    cases = (
        two_locals(361, "P09", "two local types of one name in two Objective-C methods", """
final class OwnNNNN: NSObject {
    @objc func first() {
        struct LocNNNN { var held: TgtNNNN? }
        _ = LocNNNN.self
    }
    @objc func second() {
        struct LocNNNN { var other: FarNNNN? }
        _ = LocNNNN.self
    }
}
struct TgtNNNN {}
struct FarNNNN {}
""", "d:643 d:384 d:714 d:722 d:833", ("first", "second"), (UNTOLD,)),
        case(362, "rows", "U05", "a macro's generic argument", """
struct OwnNNNN { let test = #Predicate<TgtNNNN> { $0.total == 1 } }
struct TgtNNNN { var total = 1 }
""", [agree(OWN, TGT, HOME_PLAIN, CALL_BITS)], "d:538 s:297 s:1346"),
    )
    return Package(
        "foundation", manifest("foundation", ('.target(name: "Core")',)), cases,
        heads={CORE_FILE: "import Foundation\n"},
        pairs=(ModulePair("Core", "Foundation", "syntax", "systemModule"),),
        values=(ModuleValue("Core", "ceAll", "systemModule"),),
        cites=("d:717", "d:835"),
    )


def observed_layout():
    """A macro that rewrites the property with the mention."""
    cases = (
        case(366, "rows", "U07", "a stored property of an observable class", """
@Observable
final class OwnNNNN { var held: TgtNNNN? }
struct TgtNNNN {}
""", [agree(OWN, TGT, HOME_PLAIN, "implicit")], "d:538 d:516 s:1684 s:298"),
    )
    return Package(
        "observed", manifest("observed", ('.target(name: "Core")',)), cases,
        heads={CORE_FILE: "import Observation\n"},
        pairs=(ModulePair("Core", "Observation", "syntax", "systemModule"),),
        values=(ModuleValue("Core", "ceAll", "systemModule"),),
        cites=("d:717", "d:835"),
    )


def moved_layout():
    """A source location directive, which changes the lines the compiler gives."""
    cases = (
        case(371, "rows", "U08", "a qualifier below a source location directive", """
#sourceLocation(file: "Elsewhere.swift", line: 1)
struct OwnNNNN { var item: ShopNNNN.Item? }
#sourceLocation()
enum ShopNNNN { struct Item {} }
""", [
            index_only(OWN, "ShopNNNN", "qualifierReference", HOME_QUALIFIER),
            agree(OWN, "ShopNNNN.Item", HOME_PLAIN),
        ], "d:534 d:535 d:723"),
    )
    return Package("moved", manifest("moved", ('.target(name: "Core")',)), cases, cites=("d:646",))


def layouts():
    """The packages, one for each layout."""
    return [reexports_layout(), systems_layout(), dependency_layout(), plugin_layout(), tool_layout(),
            tests_layout(), excluded_layout(), identities_layout(), foundation_layout(), observed_layout(),
            moved_layout()]


# --------------------------------------------------------------------------
# The known limits: numbers 401 to 499
#
# The shapes SwiftStats gets wrong. After each, or after a few alike, comes a
# control: a shape close to it that must come out right.

ISSUE_146 = "SwiftStats issue 146"


def results_entry(title):
    """The entry of `Docs/m7b-results.md` that describes a limit."""
    return "Docs/m7b-results.md, Known limits: " + title


def limits():
    found = []

    def add(number, row, note, text, links, cites, **more):
        found.append(case(number, "limits", row, note, text, links, cites, **more))

    limits_of_owners(add)
    limits_of_lines(add)
    limits_of_names(add)
    limits_of_reasons(add)
    limits_of_mixed_reasons(add)
    limits_of_extensions(add)
    limits_of_the_library(add)
    return found


def limits_of_owners(add):
    """Local types whose owner the cross-check doesn't know. No type encloses
    those of L17 and L18, so the text printed for `localTypePlacement` would
    have to speak of the function too."""
    members = results_entry("E5, local types' members")
    in_run = End(LOC, within="run()")
    in_free = End(LOC, within="freeNNNN()")
    held = "struct LocNNNN { var held: TgtNNNN? }; _ = LocNNNN.self"

    def credited_to(owner, kind="localTypePlacement", family="nestingFamily"):
        """The index credits the local type's mention to `owner`."""
        return [index_only(owner, TGT, kind, HOME_PLAIN), local_link(owner, in_run, family),
                syntax_only(in_run, TGT, kind)]

    def loose(container, local, kind):
        """No type owns the function, so the index credits the mention to a container."""
        return [container_row(container, TGT), container_row(container, local), syntax_only(local, TGT, kind)]

    add(401, "L17", "a local type in a free function",
        "struct TgtNNNN {}\nfunc freeNNNN() { %s }" % held,
        loose("freeNNNN()", in_free, "localTypePlacement"), "d:722 d:726",
        limit=Limit("L17", answer(loose("freeNNNN()", in_free, "unclassified")), members))
    add(402, "L17", "control: the function is a method",
        "struct TgtNNNN {}\nstruct OwnNNNN { func run() { %s } }" % held,
        credited_to(OWN), "d:722 d:721")

    in_method = End(LOC, within="runNNNN()")
    add(403, "L18", "a local type in an extension of a type outside the package",
        "struct TgtNNNN {}\nextension Int { func runNNNN() { %s } }" % held,
        loose("runNNNN()", in_method, "localTypePlacement"), "d:722 d:726",
        limit=Limit("L18", answer(loose("runNNNN()", in_method, "unclassified")), members))
    add(404, "L18", "control: the extended type is the package's",
        "struct TgtNNNN {}\nstruct OwnNNNN {}\nextension OwnNNNN { func run() { %s } }" % held,
        credited_to(OWN), "d:722 d:721")

    named = "struct TgtNNNN {}\nstruct OwnNNNN {}\ntypealias AliNNNN = OwnNNNN\n"
    add(405, "L19", "a local type in an extension spelled by a typealias",
        named + "extension AliNNNN { func run() { %s } }" % held,
        [*credited_to(OWN), alias_row(OWN)], "d:722 d:721 d:813",
        limit=Limit("L19 alias", answer([*credited_to(OWN, "unclassified", "unclassified"), alias_row(OWN)]), members))
    add(406, "L19", "control: the typealias is there, the extension doesn't use it",
        named + "extension OwnNNNN { func run() { %s } }" % held,
        [*credited_to(OWN), alias_row(OWN)], "d:722 d:721")

    add(407, "L19", "a local type in an extension spelled with the module's name",
        "struct TgtNNNN {}\nstruct OwnNNNN {}\nextension Core.OwnNNNN { func run() { %s } }" % held,
        credited_to(OWN), "d:722 d:721",
        limit=Limit("L19 module", answer(credited_to(OWN, "unclassified", "unclassified")), members))
    add(408, "L19", "control: the module's name on the local type's property alone",
        "struct TgtNNNN {}\nstruct OwnNNNN {}\nextension OwnNNNN { func run() { %s } }"
        % held.replace("held: Tgt", "held: Core.Tgt"),
        credited_to(OWN), "d:722 d:721")

    # The family's test leaves backticks out, so the owner's edge to its local type keeps its reason.
    add(409, "L20", "a local type in an extension that leaves out the type's backticks",
        "struct TgtNNNN {}\nstruct `OwnNNNN` {}\nextension OwnNNNN { func run() { %s } }" % held,
        credited_to("`OwnNNNN`"), "d:722 d:721 d:412",
        limit=Limit("L20", answer(credited_to("`OwnNNNN`", "unclassified")),
                    results_entry("One type spelled with and without backticks")))
    add(410, "L20", "control: the extension has the backticks too",
        "struct TgtNNNN {}\nstruct `OwnNNNN` {}\nextension `OwnNNNN` { func run() { %s } }" % held,
        credited_to("`OwnNNNN`"), "d:722 d:721 d:411")


def limits_of_lines(add):
    """Types the cross-check can't tell apart, or whose record it misses."""
    first = End("MidNNNN", within="OwnNNNN::let value")
    second = End("MidNNNN", within="SideNNNN::let value")
    inner = End(LOC, within="run()")
    twice = ("struct OwnNNNN {\n"
             "    let value: Int = {\n"
             "        struct MidNNNN { func run() {\n"
             "            struct LocNNNN { func use(_ held: OwnNNNN) {} }\n"
             "            _ = LocNNNN.self\n"
             "        } }\n"
             "        _ = MidNNNN.self\n"
             "        return 1\n"
             "    }()\n"
             "}\n"
             "struct SideNNNN { let value: Int = { struct %s {}; _ = %s.self; return 1 }() }")

    def family(kind):
        return [index_only(inner, OWN, kind, HOME_PLAIN), local_link(OWN, first, "identityShared"),
                local_link("SideNNNN", second, "identityShared"), local_link(first, inner, "identityShared")]

    def ring(kind):
        """`Own` names `Mid`, which names `Loc`, which names `Own`."""
        return (Cycle("index", (End(OWN), first, inner), kind),)

    add(411, "F12", "a type names the type two steps out, past a name two types share",
        twice % ("MidNNNN", "MidNNNN"), family("nestingFamily"), "d:721 d:714 d:841",
        cycles=ring("identityShared"), warnings=[no_record("MidNNNN")] * 2,
        limit=Limit("F12", answer(family("unclassified"), ring("unclassified"), [no_record("MidNNNN")] * 2),
                    results_entry("A local type inside a type that shares its name with another")
                    + "; the checker's failure is issue 203",
                    (CheckerFailure("edges", "every typeIndex row its referrer counts and cycle", "Core::MidNNNN"),)))
    other = End("ElseNNNN", within="SideNNNN::let value")
    add(412, "F12", "control: the second type has a name of its own",
        twice % ("ElseNNNN", "ElseNNNN"),
        [index_only(inner, OWN, "nestingFamily", HOME_PLAIN), local_link(OWN, first),
         local_link("SideNNNN", other), local_link(first, inner)], "d:721 d:841",
        cycles=ring("nestingFamily"), warnings=[no_record("MidNNNN"), no_record("ElseNNNN")])

    case_only = HOME_EDGE + " memberCase"
    shapes = ("enum TgtNNNN { case on }\ntypealias AliNNNN = TgtNNNN\n"
              "struct OwnNNNN { func run() { struct LocNNNN { %s }; _ = LocNNNN.self } }")
    local = End(LOC, within="run()")

    def by_case(kind):
        return [index_only(OWN, TGT, kind, case_only, "implicit"),
                agree(local, TGT, HOME_PLAIN), local_link(OWN, local), alias_row(TGT)]

    add(413, "L21", "a local type names a type in a method, and in a property only by a case",
        shapes % "let mode: AliNNNN = .on; func use(_ held: TgtNNNN) {}",
        by_case("localTypePlacement"), "d:722 d:823 d:824",
        limit=Limit("L21", answer(by_case("implicitMemberCase")),
                    results_entry("A type that a local type names in a method and also in a form "
                                  "without a plain mention")))
    add(414, "L21", "control: the property alone",
        shapes % "let mode: AliNNNN = .on",
        [*placed(OWN, local, TGT, case_only, "implicit"), local_link(OWN, local), alias_row(TGT)], "d:722 d:824")

    one_line = results_entry("Two types starting on one line")
    namesakes = ("struct TgtNNNN {}\nenum OwnNNNN {}\n"
                 "enum SideNNNN { struct PairNNNN { let here = 1 } }; extension %sOwnNNNN { struct PairNNNN {\n"
                 "    static let value: Int = { struct LocNNNN { var held: TgtNNNN? }; "
                 "_ = LocNNNN.self; return 1 }()\n"
                 "} }")
    valued = End(LOC, within="static let value")
    paired = [index_only("OwnNNNN.PairNNNN", TGT, "localTypePlacement", HOME_PLAIN),
              local_link("OwnNNNN.PairNNNN", valued), syntax_only(valued, TGT, "localTypePlacement")]
    # The index names a type nested in an extension by the extension's own spelling. That alone gives today's
    # answer (limit P04), on two lines as on one, so no case shows what the shared line adds.
    add(415, "L24", "two types on one line, one in an extension spelled with the module's name",
        namesakes % "Core.", paired, "d:777 d:722 d:411", warnings=(no_record(LOC),), inactive=("OwnNNNN.PairNNNN",),
        limit=Limit("L24", answer(
            [index_only("Core.OwnNNNN.PairNNNN", TGT, "noSyntaxValue", HOME_PLAIN),
             local_link("Core.OwnNNNN.PairNNNN", valued, "noSyntaxValue"),
             syntax_only(valued, TGT, "unclassified")], warnings=(no_record(LOC),)), one_line))
    add(416, "L24", "control: the extension spells the type as its declaration does",
        namesakes % "", paired, "d:769 d:775 d:722", warnings=(no_record(LOC),))

    twins = ("struct TgtNNNN {}\nstruct OwnNNNN {\n"
             "    func first() { struct MidNNNN {}; _ = MidNNNN.self }%s"
             "func second() { struct MidNNNN { func run() { "
             "struct LocNNNN { var held: TgtNNNN? }; _ = LocNNNN.self } }; _ = MidNNNN.self }\n}")
    early = End("MidNNNN", within="first()")
    late = End("MidNNNN", within="second()")

    def nested(kind, family_kind):
        return [local_link(OWN, early), local_link(OWN, late),
                index_only(late, TGT, kind, HOME_PLAIN), local_link(late, inner, family_kind),
                syntax_only(inner, TGT, kind)]

    add(417, "L25", "two local types of one name on one line",
        twins % "; ", nested("localTypePlacement", "nestingFamily"), "d:778 d:722 d:384",
        limit=Limit("L25", answer(nested("unclassified", "unclassified")), one_line))
    add(418, "L25", "control: the two on two lines",
        twins % "\n    ", nested("localTypePlacement", "nestingFamily"), "d:722 d:384")


def limits_of_names(add):
    """Types and places that SwiftStats and SwiftCodeMetrics write in two ways."""
    one_file, two_file = "Sources/Core/OneNNNN.swift", "Sources/Core/TwoNNNN.swift"
    hidden = ("struct %sNNNN {}\nprivate struct OwnNNNN {}\n"
              "extension %sOwnNNNN { struct DeepNNNN { var held: %sNNNN? } }")

    def deep(spelled):
        return {one_file: hidden % ("Tgt", spelled, "Tgt"), two_file: hidden % ("Aim", spelled, "Aim")}

    apart = [agree(End("OwnNNNN.DeepNNNN", file=one_file), TGT, HOME_PLAIN),
             agree(End("OwnNNNN.DeepNNNN", file=two_file), "AimNNNN", HOME_PLAIN)]
    # The index has the type under the extension's spelling alone.
    add(419, "P06", "a type in an extension that spells its file's private type with the module's name, in two files",
        deep("Core."), apart, "d:348 d:352 d:411", inactive=("OwnNNNN.DeepNNNN",),
        limit=Limit("P06", answer(
            [index_only("Core.OwnNNNN.DeepNNNN", TGT, "noSyntaxValue", HOME_PLAIN),
             index_only("Core.OwnNNNN.DeepNNNN", "AimNNNN", "noSyntaxValue", HOME_PLAIN),
             syntax_only("OwnNNNN.DeepNNNN", TGT, "noIndexValue"),
             syntax_only("OwnNNNN.DeepNNNN", "AimNNNN", "noIndexValue")]),
                    results_entry("A type in an extension that spells its file's private type another way")))
    add(420, "P06", "control: the extensions spell the type as its declaration does",
        deep(""), apart, "d:348 d:352 d:411")

    classes = ("import Foundation\n\nstruct TgtNNNN {}\n"
               "@objc(TwinNNNN) class OneNNNN: NSObject { var held: TgtNNNN? }\n"
               "struct AimNNNN {}\n"
               "@objc(%sNNNN) class TwoNNNN: NSObject { var held: TgtNNNN?; var more: AimNNNN? }")
    first = agree("OneNNNN", TGT, HOME_PLAIN)
    both = [first, agree("TwoNNNN", TGT, HOME_PLAIN), agree("TwoNNNN", "AimNNNN", HOME_PLAIN)]
    # The index has one type for the two, under the first one's name and with the edges of both.
    add(421, "P12", "two classes with one Objective-C name",
        {"Sources/Core/TwinNNNN.swift": classes % "Twin"}, both, "d:495", inactive=("TwoNNNN",),
        limit=Limit("P12", answer([first, syntax_only("TwoNNNN", TGT, "noIndexValue"),
                                   index_only("OneNNNN", "AimNNNN", "unclassified", HOME_PLAIN),
                                   syntax_only("TwoNNNN", "AimNNNN", "noIndexValue")]),
                    results_entry("Two Objective-C types given one name by @objc(Name)")))
    add(422, "P12", "control: each has a name of its own",
        {"Sources/Core/TwinNNNN.swift": classes % "Other"}, both, "d:495")

    branches = ("struct TgtNNNN {}\n#if NEVER\nstruct %s { var held: TgtNNNN? }\n#else\n"
                "struct OwnNNNN { var held: TgtNNNN? }\n#endif")
    add(423, "backticks", "one type with backticks in one branch of an #if and without in the other",
        branches % "`OwnNNNN`",
        # Both sides should have the first declaration's spelling.
        [agree("`OwnNNNN`", TGT, HOME_PLAIN)], "d:408 d:356", inactive=("`OwnNNNN`",),
        limit=Limit("backticks", answer([index_only(OWN, TGT, "noSyntaxValue", HOME_PLAIN),
                                         syntax_only("`OwnNNNN`", TGT, "buildConfiguration")]),
                    results_entry("One type spelled with and without backticks")))
    add(424, "backticks", "control: both branches spell it alike",
        branches % OWN, [agree(OWN, TGT, HOME_PLAIN)], "d:356 d:408")

    typed = ("struct TgtNNNN {}\nprotocol OneNNNN {}\nprotocol TwoNNNN {}\nstruct OwnNNNN {\n"
             "    let value: (any OneNNNN%sTwoNNNN)? = {\n"
             "        struct LocNNNN { var held: TgtNNNN? }\n        _ = LocNNNN.self\n        return nil\n    }()\n}")

    def keyed(spelled):
        local = End(LOC, within="let value: (any %s)? = <initializer>" % spelled)
        return [index_only(OWN, TGT, "localTypePlacement", HOME_PLAIN), local_link(OWN, local),
                syntax_only(local, TGT, "localTypePlacement"),
                agree(OWN, "OneNNNN", HOME_PLAIN), agree(OWN, "TwoNNNN", HOME_PLAIN)]

    add(425, "spacing", "a local type in an initial value whose property has a space on one side of &",
        typed % "& ", keyed("OneNNNN & TwoNNNN"), "d:378 d:722", warnings=(no_record(LOC),),
        limit=Limit("spacing", answer(keyed("OneNNNN&TwoNNNN"), warnings=(no_record(LOC),)), ISSUE_146))
    add(426, "spacing", "control: a space on both sides",
        typed % " & ", keyed("OneNNNN & TwoNNNN"), "d:378 d:722", warnings=(no_record(LOC),))


def limits_of_reasons(add):
    """Differences the cross-check has no reason for."""
    public = "public struct TgtNNNN { public init() {} }\n"
    never = "\n    #if NEVER\n    var held: TgtNNNN?\n    #endif\n    "
    owner = "public struct OwnNNNN { %spublic init() {} }"
    far = "extension OwnNNNN { func far(_ held: TgtNNNN) {} }"

    def abroad(kind):
        """The edge agrees, thanks to the extension. The referrer is on the syntax side alone."""
        return Link(End(OWN), End(TGT), mask(ABROAD_EDGE + " typeMention siteForeignPlain"), True, None, kind)

    alias = public + "public typealias AliNNNN = TgtNNNN\n" + owner % "var held: AliNNNN?; "
    add(427, "A3", "a typealias at home, the type itself in another target's extension",
        {CORE_FILE: alias, EXT_FILE: far}, [abroad("typealiasExpansion"), alias_row(TGT)], "d:734 d:833",
        limit=Limit("A3 alias", answer([abroad("unclassified"), alias_row(TGT)]), ISSUE_146))
    add(428, "A3", "control: the typealias at home alone",
        alias, [syntax_only(OWN, TGT, "typealiasExpansion"), alias_row(TGT)], "d:734 d:833")
    hidden = public + owner % never
    add(429, "A3", "an inactive #if at home, the type itself in another target's extension",
        {CORE_FILE: hidden, EXT_FILE: far}, [abroad("buildConfiguration")], "d:802 d:833",
        limit=Limit("A3 #if", answer([abroad("unclassified")]), ISSUE_146))
    add(430, "A3", "control: the inactive #if at home alone",
        hidden, [syntax_only(OWN, TGT, "buildConfiguration")], "d:802 d:833")

    home = "public struct OwnNNNN { public init() {} }"
    extended = ("struct TgtNNNN {}\n"
                "extension %s { func far() { struct LocNNNN { var held: TgtNNNN? }; _ = LocNNNN.self } }")
    there = End(LOC, "Ext", within="far()")
    seen = End(TGT, "Ext")
    crossing = ABROAD_OWN_EDGE + " typeMention siteForeignPlain"

    def outside(kind):
        return [index_only(OWN, there, "crossModule", crossing),
                index_only(OWN, seen, "crossModule", crossing),
                syntax_only(there, seen, kind)]

    add(431, "A6", "a local type in another target's extension names a type of that target",
        {CORE_FILE: home, EXT_FILE: extended % OWN}, outside("localTypePlacement"), "d:716 d:722",
        limit=Limit("A6", answer(outside("unclassified")), ISSUE_146))
    near = End(OWN, "Ext")
    add(432, "A6", "control: the extended type is the same target's",
        {EXT_FILE: "struct OwnNNNN {}\n" + extended % OWN},
        [index_only(near, seen, "localTypePlacement", HOME_PLAIN), local_link(near, there),
         syntax_only(there, seen, "localTypePlacement")], "d:722 d:721")

    # Each control gives the typealias another name than its target's.
    seed = End("OutNNNN.SeedNNNN")
    out = "enum OutNNNN { struct SeedNNNN {} }\n"

    def spelled(kind):
        return syntax_only(OWN, seed, kind)

    shapes = (
        (433, "A12 plain", "at file scope", "typealias %s = OutNNNN.SeedNNNN\nstruct OwnNNNN { var held: %s? }",
         [alias_row(seed), alias_row("OutNNNN", "sameTarget typeMention siteQualifier")]),
        (435, "A12 inherited", "in a superclass",
         "class SupNNNN { typealias %s = OutNNNN.SeedNNNN }\nfinal class OwnNNNN: SupNNNN { var held: %s? }",
         [index_only("SupNNNN", "OutNNNN", "qualifierReference", HOME_QUALIFIER), agree("SupNNNN", seed, HOME_PLAIN),
          agree(OWN, "SupNNNN", HOME_PLAIN, CALL_BITS)]),
        (437, "A12 qualified", "in another type, which qualifies it",
         "enum RegNNNN { typealias %s = OutNNNN.SeedNNNN }\nstruct OwnNNNN { var held: RegNNNN.%s? }",
         [index_only("RegNNNN", "OutNNNN", "qualifierReference", HOME_QUALIFIER), agree("RegNNNN", seed, HOME_PLAIN),
          index_only(OWN, "RegNNNN", "qualifierReference", HOME_QUALIFIER + " member")]))
    for number, name, where, text, others in shapes:
        add(number, "A12", "a typealias with its target's own name, " + where,
            out + text % ("SeedNNNN", "SeedNNNN"), [spelled("typealiasExpansion"), *others], "d:734 d:283",
            limit=Limit(name, answer([spelled("unclassified"), *others]), ISSUE_146))
        add(number + 1, "A12", "control: a typealias with a name of its own, " + where,
            out + text % ("AliNNNN", "AliNNNN"), [spelled("typealiasExpansion"), *others], "d:734 d:283")


def limits_of_mixed_reasons(add):
    """Two mentions of one type, each with a reason of its own."""
    with_alias = "struct TgtNNNN {}\ntypealias AliNNNN = TgtNNNN\n"
    never = "    #if NEVER\n    var two: TgtNNNN?\n    #endif\n}"

    def pair(kind):
        return syntax_only(OWN, TGT, kind)

    add(439, "A19", "one mention through a typealias, one in an inactive #if",
        with_alias + "struct OwnNNNN {\n    var one: AliNNNN?\n" + never,
        [pair("typealiasExpansion"), alias_row(TGT)], "d:734 d:802",
        limit=Limit("A19", answer([pair("unclassified"), alias_row(TGT)]), ISSUE_146))
    add(440, "A19", "control: the mention in the inactive #if alone",
        with_alias + "struct OwnNNNN {\n" + never,
        [pair("buildConfiguration"), alias_row(TGT)], "d:802")

    local = End(LOC, within="second()")
    owner = ("struct OwnNNNN {\n    func first(_ kind: Any.Type = TgtNNNN.self) {}\n"
             "    func second() {\n        struct LocNNNN {\n%s\n        }\n        _ = LocNNNN.self\n    }\n}")
    use = "            func use(_ held: %s) {}"

    def local_differs(own, inner):
        return [index_only(OWN, TGT, own, HOME_SIGNATURE), syntax_only(local, TGT, inner),
                local_link(OWN, local)]

    def local_agrees(own, bits=HOME_SIGNATURE):
        return [index_only(OWN, TGT, own, bits), agree(local, TGT, HOME_PLAIN),
                local_link(OWN, local)]

    add(441, "A20", "a default value, and a local type's mention through a typealias",
        with_alias + owner % (use % "AliNNNN"),
        [*local_differs("signatureExpression", "typealiasExpansion"), alias_row(TGT)], "d:724 d:734 d:824",
        limit=Limit("A20 alias", answer([*local_differs("localTypePlacement", "localTypePlacement"),
                                         alias_row(TGT)]), ISSUE_146))
    add(442, "A20", "control: the local type names the type itself",
        with_alias + owner % (use % TGT),
        [*local_agrees("signatureExpression"), alias_row(TGT)], "d:724 d:824")
    add(443, "A20", "a default value, and a local type's mention in an inactive #if",
        "struct TgtNNNN {}\n" + owner % ("            #if NEVER\n" + use % TGT + "\n            #endif"),
        local_differs("signatureExpression", "buildConfiguration"), "d:724 d:802 d:824",
        limit=Limit("A20 #if", answer(local_differs("localTypePlacement", "localTypePlacement")), ISSUE_146))
    add(444, "A20", "control: the #if is active",
        "struct TgtNNNN {}\n" + owner % ("            #if !NEVER\n" + use % TGT + "\n            #endif"),
        local_agrees("signatureExpression"), "d:724 d:824")

    # 442 and 444 are the nearest controls of the next two.
    add(457, "A20", "a default value, and a local type's property through a typealias",
        with_alias + owner % "            var other: AliNNNN?",
        [*local_differs("signatureExpression", "typealiasExpansion"), alias_row(TGT)], "d:724 d:734 d:824",
        limit=Limit("A20 alias property", answer([*local_differs("localTypePlacement", "localTypePlacement"),
                                                  alias_row(TGT)]), ISSUE_146))
    add(458, "A20", "a default value, and a local type's property in an inactive #if",
        "struct TgtNNNN {}\n" + owner % "            #if NEVER\n            var other: TgtNNNN?\n            #endif",
        local_differs("signatureExpression", "buildConfiguration"), "d:724 d:802 d:824",
        limit=Limit("A20 #if property", answer(local_differs("localTypePlacement", "localTypePlacement")),
                    ISSUE_146))

    built = ("@resultBuilder struct TgtNNNN { static func buildBlock(_ parts: Int...) -> Int { parts.count } }\n"
             "struct OwnNNNN {\n    @TgtNNNN func first() -> Int { 1 }\n"
             "    func second() { struct LocNNNN { %s }; _ = LocNNNN.self }\n}")
    add(445, "A20", "an attribute's name, and a plain mention in a local type's method",
        built % "func use(_ held: TgtNNNN) {}", local_agrees("attributeName", HOME_BUILDER),
        "d:725 d:750 d:824",
        limit=Limit("A20 attribute", answer(local_agrees("localTypePlacement", HOME_BUILDER)),
                    ISSUE_146))
    add(446, "A20", "control: the local type doesn't name the type",
        built % "", [index_only(OWN, TGT, "attributeName", HOME_BUILDER),
                     local_link(OWN, local)], "d:725 d:750")


def limits_of_extensions(add):
    """A type in an extension that spells its type another way than the type's
    path, an empty extension, and a typealias of two protocols."""
    pin = " { struct PinNNNN { var held: TgtNNNN? } }\nstruct TgtNNNN {}"

    def pinned(number, name, note, text, path, spelled, others=()):
        """The index names the type by the extension's spelling, `spelled`."""
        found = End(spelled + ".PinNNNN")
        today = [index_only(found, TGT, "noSyntaxValue", HOME_PLAIN),
                 syntax_only(path + ".PinNNNN", TGT, "noIndexValue"), *others]
        add(number, name.split()[0], note, text + pin, [agree(path + ".PinNNNN", TGT, HOME_PLAIN), *others],
            "d:411 d:774", limit=Limit(name, answer(today), ISSUE_146 + ", from issue 50"))

    pinned(447, "P04", "a type in an extension spelled with its module",
           "struct OwnNNNN {}\nextension Core.OwnNNNN", OWN, "Core.OwnNNNN")
    pinned(448, "P05 alias", "a type in an extension spelled through a typealias",
           "struct OwnNNNN {}\ntypealias AliNNNN = OwnNNNN\nextension AliNNNN", OWN, "AliNNNN",
           [alias_row(OWN)])
    pinned(449, "P05 arguments", "a type in an extension spelled with bound arguments",
           "struct OwnNNNN<Item> {}\nextension OwnNNNN<Int>", OWN, "OwnNNNN<Int>")
    add(450, "P04", "control: the extension is spelled as the type is",
        "struct OwnNNNN {}\nextension OwnNNNN" + pin, [agree("OwnNNNN.PinNNNN", TGT, HOME_PLAIN)], "d:411 d:774")
    pinned(451, "P05 outside", "a type in an extension of an outside type, spelled with its module",
           "extension Swift.String", "String", "Swift.String")
    add(452, "P05", "control: the outside type is spelled without its module",
        "extension String" + pin, [agree("String.PinNNNN", TGT, HOME_PLAIN)], "d:411 d:774")

    head = HOME_EDGE + " typeMention siteExtensionHead"
    bound = "struct OwnNNNN<Item> {}\nstruct TgtNNNN {}\nextension OwnNNNN where Item == TgtNNNN "
    itself = "Core|OwnNNNN|"
    add(453, "E08", "a type in the head of an extension with nothing in it",
        bound + "{}", [agree(OWN, TGT, head)], "d:722 d:537 d:662 s:1681",
        limit=Limit("E08", answer([
            syntax_only(OWN, TGT, "unclassified"),
            container_row(itself, TGT, "sameTarget typeMention siteExtensionHead", form="type"),
            container_row(itself, OWN, may="member", form="type")]),
                    "SwiftStats issue 202"))
    add(454, "E08", "control: the extension has a method",
        bound + "{ func work() {} }", [agree(OWN, TGT, head)], "d:722 d:537 d:662 s:1681")

    both = "protocol TgtNNNN {}\nprotocol FarNNNN {}\ntypealias AliNNNN = TgtNNNN & FarNNNN\n"

    def expanded(kind):
        return [link for name in (TGT, "FarNNNN")
                for link in (alias_row(name), syntax_only(OWN, name, kind))]

    add(455, "Y07", "a typealias of two protocols", both + "struct OwnNNNN { var held: (any AliNNNN)? }",
        expanded("typealiasExpansion"), "d:734 s:3260",
        limit=Limit("Y07", answer(expanded("unclassified")), ISSUE_146))
    add(456, "Y07", "control: a typealias of one protocol",
        both.replace(" & FarNNNN", "") + "struct OwnNNNN { var held: (any AliNNNN)? }",
        [alias_row(TGT), syntax_only(OWN, TGT, "typealiasExpansion")], "d:734 s:3260")


def limits_of_the_library(add):
    """Types that SwiftCodeMetrics misses or misreads. Its Spec doesn't settle
    U03 and U04; their right answers are what its issue 40 proposes."""

    def edge(kind):
        return index_only(OWN, TGT, kind, HOME_PLAIN)

    agreed = [agree(OWN, TGT, HOME_PLAIN)]
    unread = "SwiftCodeMetrics issue 40"
    add(461, "U03", "an associated type's default",
        "struct TgtNNNN {}\nprotocol OwnNNNN { associatedtype Held = TgtNNNN }", agreed, "d:738 s:1346 s:1682",
        limit=Limit("U03", answer([edge("unclassified")]), unread))
    add(462, "U03", "control: an associated type's constraint",
        "protocol TgtNNNN {}\nprotocol OwnNNNN { associatedtype Held: TgtNNNN }", agreed, "d:738 s:1346 s:1682")
    add(463, "U04", "the constraint of a member typealias's own parameter",
        "protocol TgtNNNN {}\nstruct OwnNNNN { typealias Held<Item: TgtNNNN> = [Item] }", agreed,
        "d:738 s:1346 s:1686", limit=Limit("U04", answer([edge("unclassified")]), unread))
    add(464, "U04", "control: a member typealias's target",
        "protocol TgtNNNN {}\nstruct OwnNNNN { typealias Held = [any TgtNNNN] }", agreed, "d:738 s:1346 s:1686")

    item = End("OutNNNN.Mid.Item")
    uses = "\nstruct OwnNNNN { func run() { _ = %s.Item() } }"
    add(465, "Q15", "a nested type after a specialised middle part, in an expression",
        "enum OutNNNN { enum Mid<Kind> { struct Item {} } }" + uses % "OutNNNN.Mid<Int>",
        [index_only(OWN, "OutNNNN", "qualifierReference", HOME_QUALIFIER),
         index_only(OWN, "OutNNNN.Mid", "qualifierReference", HOME_QUALIFIER),
         agree(OWN, item, HOME_PLAIN, CALL_BITS)], "d:544 d:723 s:3246",
        limit=Limit("Q15", answer([
            index_only(OWN, "OutNNNN", "qualifierReference", HOME_QUALIFIER),
            agree(OWN, "OutNNNN.Mid", HOME_QUALIFIER),
            index_only(OWN, item, "unclassified", HOME_PLAIN, CALL_BITS)]),
                    "SwiftCodeMetrics issue 41"))
    add(466, "Q15", "control: the outermost part is the specialised one",
        "enum OutNNNN<Kind> { struct Item {} }" + uses % "OutNNNN<Int>",
        [index_only(OWN, "OutNNNN", "qualifierReference", HOME_QUALIFIER),
         agree(OWN, "OutNNNN.Item", HOME_PLAIN, CALL_BITS)], "d:544 d:723 s:3246")


# --------------------------------------------------------------------------
# The cover: numbers 501 to 749, generated
#
# A form is a way to write a type, a place is where the text goes, and a
# holder is the type or function around it. The cover holds every two of them
# that can stand together at least once. A second pass puts the type named in
# another type, makes it private, and moves it to another module.
#
# In a text, `TARGET` stands for the type's name as it is written there, and
# `MENTION` for a whole form. Helpers are written `public`, for a module that
# others import; `closed` takes that out where no other module needs them.


class Trace(NamedTuple):
    """What one mention tells the two sides of one type. `bits` are those it
    sets in the index's row, without the bits that `row_of` works out from
    where the two types are, and `may` those left open. `bits` is empty when
    the index has nothing. `read` says how SwiftCodeMetrics gets the type:
    "direct", "alias" or "inactive" (in an inactive `#if`). It is empty when
    SwiftCodeMetrics doesn't."""
    target: End
    bits: str
    may: str = ""
    read: str = ""


# --- The answers

# Where a mention stands: in the owner's own code, in an extension of it in
# another module, in the declaration of its local type, or in a function of
# that local type. The index credits the third to the owner and the fourth to
# the local type (d:722, d:823).
HOME, ABROAD, DECLARED, USED = "home", "abroad", "declared", "used"


def row_of(home, abroad=(), far=False):
    """The mask of the index's row for these traces of one type, or None.
    `far` says that the type is in another module than the owner."""
    must, may = set(), set()
    for trace in home:
        if trace.bits:
            must.update(("edge", "ownerTarget", "otherTarget" if far else "sameTarget"), trace.bits.split())
            may.update(trace.may.split())
    for trace in abroad:
        if trace.bits:
            bits = trace.bits.replace("sitePlain", "siteForeignPlain").split()
            must.update(("edge", "foreignTarget", "otherTarget"), bits)
            may.update(trace.may.split())
    return Mask(frozenset(must), frozenset(may - must)) if must else None


def index_kind(bits, far, local_read, local_row):
    """The kind of an edge only the index has, and the design's line for it.
    The first that fits counts. `local_read` and `local_row` say whether
    SwiftCodeMetrics and the index have an edge to the same type from the
    owner's local type."""
    if far:
        return "crossModule", "d:716"
    if "foreignTarget" in bits and "ownerTarget" not in bits:
        return "extensionPlacement", "d:720"
    if "siteForeignPlain" in bits and "sitePlain" not in bits:
        return "extensionPlacement", "d:720"
    if local_read and (not local_row or "sitePlain" in bits or "siteAttributeName" in bits):
        return "localTypePlacement", "d:722"
    if "sitePlain" in bits:
        return "unclassified", "d:738"
    if "siteAttributeName" in bits:
        return "attributeName", "d:725"
    if "siteSignature" in bits or "siteExtensionHead" in bits:
        return "signatureExpression", "d:724"
    if "siteQualifier" in bits:
        return "qualifierReference", "d:723"
    if "member" in bits:
        return "inferredReceiver", "d:730"
    if "memberCase" in bits:
        return "implicitMemberCase", "d:731"
    return "implicitOnly", "d:736"


def syntax_kind(reads, owner_row):
    """The kind of an edge only SwiftCodeMetrics has, and the design's line for
    it. `owner_row` says that the edge is a local type's and that the index has
    one to the same type from its owner."""
    if owner_row:
        return "localTypePlacement", "d:722"
    if all(read == "alias" for read in reads):
        return "typealiasExpansion", "d:734"
    if all(read == "inactive" for read in reads):
        return "buildConfiguration", "d:802"
    return "unclassified", "d:738"


def joined(source, target, row, reads, kind):
    """One link and the design's line for it. `kind` is a kind and its line,
    for when only one side has the edge."""
    if row and reads:
        both = Link(source, target, row, True, None, None)
        # The edge agrees. But without `sameTarget` the index has no referrer (d:667), and one that only
        # SwiftCodeMetrics has takes the kind of its edge's item (d:833), of which there is none here.
        return (both, "d:662") if both.index_referrer else (both._replace(referrer="unclassified"), "d:833")
    if row:
        referrer = kind[0] if "sameTarget" in row.must else None
        return Link(source, target, row, False, kind[0], referrer), kind[1]
    if reads:
        return syntax_only(source, target, kind[0]), kind[1]
    return nothing(source, target), ""


def links_of(owner, local, spots, far=False):
    """The links from `owner` and from its local type `local`, and the design's
    lines for them. `spots` are pairs of where a mention stands and a trace."""
    links, cites = [], []
    for target in dict.fromkeys(trace.target for _, trace in spots):
        def at(place):
            return [trace for spot, trace in spots if spot == place and trace.target == target]

        def reads(*places):
            return [trace.read for place in places for trace in at(place) if trace.read and not far]

        own_row = row_of(at(HOME) + at(DECLARED), at(ABROAD), far)
        local_row, local_reads = row_of(at(USED), (), far), reads(DECLARED, USED)
        # SwiftCodeMetrics has no edge for a mention abroad, where `target` is a type of another module.
        own_reads = reads(HOME)
        found = []
        if at(HOME) or at(DECLARED) or at(ABROAD):
            kind = (index_kind(own_row.must, far, local_reads, local_row) if own_row
                    else syntax_kind(own_reads, False))
            found.append(joined(owner, target, own_row, own_reads, kind))
        if at(DECLARED) or at(USED):
            kind = (index_kind(local_row.must, far, (), None) if local_row
                    else syntax_kind(local_reads, own_row))
            found.append(joined(local, target, local_row, local_reads, kind))
        for link, cite in found:
            links.append(link)
            cites.append(cite)
    return links, cites


def indented(text, depth=1):
    return "\n".join("    " * depth + line if line else line for line in text.split("\n"))


def closed(text, keyword=""):
    """`text` with no `public`; `keyword` takes its place at the top level."""
    return "\n".join(line.replace("public ", keyword if line.startswith("public ") else "")
                     for line in text.split("\n"))


def once(texts):
    """`texts` joined by spaces, each word once."""
    return " ".join(dict.fromkeys(" ".join(texts).split()))


# --- Forms


class Form(NamedTuple):
    """A way to write a type. `helper` declares what the form needs, and
    `links` are those the helper gives. `spelled` maps a sort of slot to the
    text of the form there. In the bits of `traces`, `SITE` stands for the
    place's site bit."""
    helper: str
    spelled: dict
    traces: tuple
    cites: str
    links: tuple = ()


PLAIN = "public struct TgtNNNN {}"
MADE = """public struct TgtNNNN {
    public init() {}
}"""
ALIAS = "\n\npublic typealias AliNNNN = TgtNNNN"
DEPOT = """

public enum DepotNNNN {
    public typealias Away = TgtNNNN
}"""
FAILURE = """public enum TgtNNNN: Error {
    case gone
}"""
NAMED = "typeMention SITE"
QUALIFIED = "typeMention siteQualifier"
SEEN = Trace(End(TGT), NAMED, "", "direct")
OUTER = Trace(End("OuterNNNN"), QUALIFIED)
# A nested typealias is a member of the type around it (d:523).
AWAY = Trace(End("DepotNNNN"), QUALIFIED + " member")
UNSEEN = Trace(End(TGT), "", "", "alias")
CALLED = Trace(End(TGT), NAMED, CALL_BITS, "direct")
CALLED_ALIAS = Trace(End(TGT), "member", "implicit", "alias")
PATTERN = Trace(End(TGT), NAMED + " memberCase", "", "direct")
DEPOT_LINK = agree("DepotNNNN", TGT, HOME_PLAIN)

# `away` is a typealias nested in another type. In the forms named `Call` the typealias is called, which names
# a member of the target. Without the call the index stops at the typealias.
FORMS = {
    "plain": Form(PLAIN, {"type": TGT, "head": TGT}, (SEEN,), "d:521"),
    "call": Form(MADE, {"expression": "TgtNNNN()"}, (CALLED,), "d:521"),
    "init": Form(MADE, {"expression": "TgtNNNN.init()"}, (CALLED,), "d:554"),
    "shared": Form(
        """public struct TgtNNNN {
    public static let shared = TgtNNNN()
    public init() {}
}""",
        {"expression": "TgtNNNN.shared"},
        (Trace(End(TGT), NAMED + " member", "implicit", "direct"),), "d:535"),
    "self": Form(PLAIN, {"expression": "TgtNNNN.self"}, (SEEN,), "d:521"),
    "nested": Form(
        """public enum OuterNNNN {
    public struct TgtNNNN {}
}""",
        {"type": "OuterNNNN.TgtNNNN", "head": "OuterNNNN.TgtNNNN", "expression": "OuterNNNN.TgtNNNN.self"},
        (OUTER, SEEN._replace(target=End("OuterNNNN.TgtNNNN"))), "d:535 d:723"),
    "chain": Form(
        """public enum PortNNNN {
    public enum OuterNNNN {
        public struct TgtNNNN {}
    }
}""",
        {"type": "PortNNNN.OuterNNNN.TgtNNNN", "expression": "PortNNNN.OuterNNNN.TgtNNNN.self"},
        (Trace(End("PortNNNN"), QUALIFIED), Trace(End("PortNNNN.OuterNNNN"), QUALIFIED),
         SEEN._replace(target=End("PortNNNN.OuterNNNN.TgtNNNN"))), "d:543 d:544"),
    "alias": Form(PLAIN + ALIAS, {"type": "AliNNNN", "expression": "AliNNNN.self"}, (UNSEEN,), "d:734",
                  (alias_row(TGT),)),
    "aliasCall": Form(MADE + ALIAS, {"expression": "AliNNNN()"}, (CALLED_ALIAS,), "d:523", (alias_row(TGT),)),
    "away": Form(PLAIN + DEPOT, {"type": "DepotNNNN.Away", "expression": "DepotNNNN.Away.self"}, (AWAY, UNSEEN),
                 "d:556", (DEPOT_LINK,)),
    "awayCall": Form(MADE + DEPOT, {"expression": "DepotNNNN.Away()"}, (AWAY, CALLED_ALIAS), "d:556",
                     (DEPOT_LINK,)),
    "generic": Form(PLAIN + "\n\npublic struct BoxNNNN<Item> {}",
                    {"type": "BoxNNNN<TgtNNNN>", "expression": "BoxNNNN<TgtNNNN>.self"},
                    (SEEN._replace(target=End("BoxNNNN")), SEEN), "d:521 s:1348"),
    "sugar": Form(PLAIN, {"type": "[TgtNNNN?]", "expression": "[TgtNNNN?].self"}, (SEEN,), "d:521 s:3296"),
    "module": Form(PLAIN, {"type": "Core.TgtNNNN", "expression": "Core.TgtNNNN.self"}, (SEEN,), "d:521 s:1380"),
    "selector": Form(PLAIN, {"type": "Core::TgtNNNN", "expression": "Core::TgtNNNN.self"}, (SEEN,), "d:534 d:754"),
    "escaped": Form(PLAIN, {"type": "`TgtNNNN`", "expression": "`TgtNNNN`.self"}, (SEEN,), "d:521 s:3224"),
    "case": Form(FAILURE, {"pattern": "TgtNNNN.gone"}, (PATTERN,), "d:550"),
    "genericCase": Form(FAILURE.replace(":", "<Item>:"), {"pattern": "TgtNNNN<Int>.gone"}, (PATTERN,), "d:555"),
    "aliasCase": Form(FAILURE + ALIAS, {"pattern": "AliNNNN.gone"}, (PATTERN,), "d:555", (alias_row(TGT),)),
    "nestedCase": Form("public enum OuterNNNN {\n%s\n}" % indented(FAILURE), {"pattern": "OuterNNNN.TgtNNNN.gone"},
                       (OUTER, PATTERN._replace(target=End("OuterNNNN.TgtNNNN"))), "d:548 d:550"),
    # The place declares the target: a result builder for a function, a wrapper for a variable.
    "attribute": Form("", {"attribute": TGT}, (SEEN,), "d:563"),
    "member": Form(
        """public struct TgtNNNN {
    public var total: Int { 1 }
}

public func makeNNNN() -> TgtNNNN { fatalError() }""",
        {"expression": "makeNNNN().total"}, (Trace(End(TGT), "member", "implicit"),), "d:523",
        (container_row("makeNNNN", TGT),)),
    "dotCase": Form(
        """public enum TgtNNNN {
    case fast
}

public func takeNNNN(_ item: TgtNNNN) -> Int { 1 }""",
        {"expression": "takeNNNN(.fast)"}, (Trace(End(TGT), "memberCase", "implicit"),), "d:522",
        (container_row("takeNNNN", TGT),)),
    "literal": Form(
        """public struct TgtNNNN: ExpressibleByBooleanLiteral {
    public init(booleanLiteral value: Bool) {}
}

public func takeNNNN(_ item: TgtNNNN) -> Int { 1 }""",
        {"expression": "takeNNNN(true)"}, (Trace(End(TGT), "implicit"),), "d:516",
        (container_row("takeNNNN", TGT),)),
}


# --- Places and holders


class Place(NamedTuple):
    """Where a form is written. `slot` is the sort of text that goes there,
    `text` a member of the holder, and `site` the mask's bit. `read` says
    whether SwiftCodeMetrics looks there, and `used` whether it is in a
    function, so that a local type's mention there is the local type's own.
    `helper` and `traces` are of what the place itself names, and `may` holds
    bits that the place leaves open. `free` is the text of a free function,
    where that isn't `text` with another name."""
    slot: str
    text: str
    site: str
    read: bool
    used: bool
    cites: str
    helper: str = ""
    traces: tuple = ()
    free: str = ""
    may: str = ""


CAP = """@propertyWrapper
public struct CapNNNN {
    public init(wrappedValue: Int, _ value: Any) {}
    public var wrappedValue: Int { 1 }
}"""
WRAPPER = """@propertyWrapper
public struct TgtNNNN {
    public init(wrappedValue: Int) {}
    public var wrappedValue: Int { 1 }
}"""
BUILDER = """@resultBuilder
public struct TgtNNNN {
    public static func buildBlock(_ part: Int) -> Int { part }
}"""
FAIL = "public func failNNNN() throws {}"
CATCH = """do {
    try failNNNN()
} catch MENTION {
} catch {
}"""
CAPPED = Trace(End("CapNNNN"), "typeMention siteAttributeName", CALL_BITS, "direct")

# A stored property in an extension must be static. In every other holder `static` is taken out.
PLACES = {
    "stored": Place("type", "var held: MENTION?", "sitePlain", True, False, "s:1684"),
    "parameter": Place("type", "func run(_ item: MENTION) -> MENTION? { nil }", "sitePlain", True, True, "s:1687"),
    "payload": Place("type", "case one(MENTION)", "sitePlain", True, False, "s:1685"),
    "typealias": Place("type", "typealias Held = MENTION", "sitePlain", True, False, "s:1686"),
    "variable": Place("type", "func run() {\n    let item: MENTION? = nil\n    _ = item\n}", "sitePlain", True, True,
                      "s:1689"),
    "body": Place("expression", "func run() {\n    _ = MENTION\n}", "sitePlain", True, True, "s:1689"),
    "initial": Place("expression", "static let made: Any? = MENTION", "sitePlain", True, False, "s:1684 s:3239",
                     free="func run() {\n    let made: Any? = MENTION\n    _ = made\n}"),
    "default": Place("expression", "func run(_ item: Any? = MENTION) {}", "siteSignature", False, True, "d:536 d:724"),
    "argument": Place("expression", "@CapNNNN(MENTION) static var level = 1", "siteSignature", False, False,
                      "d:536 d:724", CAP, (CAPPED,),
                      "func run() {\n    @CapNNNN(MENTION) var level = 1\n    _ = level\n}"),
    "pattern": Place("pattern", "func run() {\n%s\n}" % indented(CATCH), "sitePlain", True, True, "s:1689", FAIL),
    "defaultPattern": Place("pattern", "func run(\n    _ work: () -> Void = {\n%s\n    }\n) {}" % indented(CATCH, 2),
                            "siteSignature", False, True, "d:536 d:724", FAIL),
    "where": Place("head", "func run() {}", "siteExtensionHead", True, False, "d:537 s:1681"),
    "onFunction": Place("attribute", "@MENTION func run() -> Int { 1 }", "siteAttributeName implicit", False, True,
                        "d:749 d:516", BUILDER),
    "onVariable": Place("attribute", "func run() {\n    @MENTION var level = 1\n    _ = level\n}",
                        "siteAttributeName", False, True, "d:749", WRAPPER, may=CALL_BITS),
    "onStored": Place("attribute", "@MENTION var level = 1", "siteAttributeName", True, False, "d:749 s:1688",
                      WRAPPER, may=CALL_BITS),
}

# `KIND` stands for struct or enum, and `BODY` for the place's text.
HOLDERS = {
    "itself": "KIND OwnNNNN {\nBODY\n}",
    "extension": "struct OwnNNNN {}\n\nextension OwnNNNN {\nBODY\n}",
    "abroad": "extension OwnNNNN {\nBODY\n}",
    "nested": "enum HallNNNN {\n    KIND OwnNNNN {\nBODY\n    }\n}",
    "private": "private KIND OwnNNNN {\nBODY\n}",
    "method": "struct OwnNNNN {\n    func run() {\n        KIND LocNNNN {\nBODY\n        }\n"
              "        _ = LocNNNN.self\n    }\n}",
    "initializer": "struct OwnNNNN {\n    let size: Int = {\n        KIND LocNNNN {\nBODY\n        }\n"
                   "        return 1\n    }()\n}",
}
# How deep a holder indents `BODY`, where that isn't once.
DEPTHS = {"nested": 2, "method": 3, "initializer": 3}
OWNERS = {"nested": End("HallNNNN.OwnNNNN"), "private": End(OWN, file=CORE_FILE)}
LOCALS = {"method": End(LOC, within="run"), "initializer": End(LOC, within="size")}

# Each line has a form and a place, then a number and a holder for each case. A case keeps its number for good.
COVER_CELLS = """
plain stored: 501 nested
plain parameter: 502 initializer
plain payload: 503 method
plain typealias: 504 itself
plain variable: 505 private, 506 free
plain where: 507 extension, 508 abroad
call body: 509 method
call initial: 510 extension
call default: 511 abroad
call argument: 512 itself, 513 nested, 514 private, 515 initializer, 516 free
init body: 517 extension
init initial: 518 method
init default: 519 free
init argument: 520 itself, 521 abroad, 522 nested, 523 private, 524 initializer
shared body: 525 extension
shared initial: 526 method
shared default: 527 free
shared argument: 528 itself, 529 abroad, 530 nested, 531 private, 532 initializer
self body: 533 abroad
self initial: 534 free
self default: 535 method
self argument: 536 itself, 537 extension, 538 nested, 539 private, 540 initializer
nested stored: 541 nested
nested parameter: 542 extension
nested payload: 543 itself
nested typealias: 544 initializer
nested variable: 545 method
nested body: 546 private
nested initial: 547 abroad
nested default: 548 abroad
nested argument: 549 free
nested where: 550 abroad
chain stored: 551 method
chain parameter: 552 itself
chain payload: 553 initializer
chain typealias: 554 private
chain variable: 555 nested
chain body: 556 free
chain initial: 557 abroad
chain default: 558 extension
chain argument: 559 method
alias stored: 560 method
alias parameter: 561 itself
alias payload: 562 method
alias typealias: 563 private
alias variable: 564 nested
alias body: 565 extension
alias initial: 566 initializer
alias default: 567 free
alias argument: 568 abroad
aliasCall body: 569 extension
aliasCall initial: 570 method
aliasCall default: 571 free
aliasCall argument: 572 itself, 573 abroad, 574 nested, 575 private, 576 initializer
away stored: 577 method
away parameter: 578 private
away payload: 579 itself
away typealias: 580 nested
away variable: 581 initializer
away body: 582 extension
away initial: 583 abroad
away default: 584 free
away argument: 585 abroad
awayCall body: 586 extension
awayCall initial: 587 method
awayCall default: 588 free
awayCall argument: 589 itself, 590 abroad, 591 nested, 592 private, 593 initializer
generic stored: 594 method
generic parameter: 595 method
generic payload: 596 private
generic typealias: 597 abroad
generic variable: 598 extension
generic body: 599 initializer
generic initial: 600 free
generic default: 601 itself
generic argument: 602 nested
sugar stored: 603 itself
sugar parameter: 604 abroad
sugar payload: 605 method
sugar typealias: 606 private
sugar variable: 607 nested
sugar body: 608 extension
sugar initial: 609 initializer
sugar default: 610 free
sugar argument: 611 abroad
module stored: 612 initializer
module parameter: 613 abroad
module payload: 614 nested
module typealias: 615 method
module variable: 616 free
module body: 617 private
module initial: 618 abroad
module default: 619 itself
module argument: 620 extension
selector stored: 621 private
selector parameter: 622 nested
selector payload: 623 method
selector typealias: 624 abroad
selector variable: 625 itself
selector body: 626 extension
selector initial: 627 initializer
selector default: 628 free
selector argument: 629 abroad
escaped stored: 630 method
escaped parameter: 631 free
escaped payload: 632 method
escaped typealias: 633 extension
escaped variable: 634 abroad
escaped body: 635 nested
escaped initial: 636 itself
escaped default: 637 private
escaped argument: 638 initializer
case pattern: 639 itself, 640 abroad, 641 nested, 642 private, 643 method, 644 initializer, 645 free
case defaultPattern: 646 extension
genericCase pattern: 647 extension, 648 method, 649 free
genericCase defaultPattern: 650 itself, 651 abroad, 652 nested, 653 private, 654 initializer
aliasCase pattern: 655 itself, 656 extension, 657 abroad, 658 nested, 659 private, 660 method, 661 initializer
aliasCase defaultPattern: 662 free
nestedCase pattern: 663 itself, 664 extension, 665 abroad, 666 nested, 667 private, 668 initializer, 669 free
nestedCase defaultPattern: 670 method
attribute onFunction: 671 itself, 672 extension, 673 abroad, 674 nested
attribute onFunction: 675 private, 676 method, 677 initializer, 678 free
attribute onVariable: 679 itself, 680 extension, 681 abroad, 682 nested
attribute onVariable: 683 private, 684 method, 685 initializer, 686 free
attribute onStored: 687 itself, 688 nested, 689 private, 690 method, 691 initializer
member body: 692 itself
member initial: 693 nested
member default: 694 initializer
member argument: 695 extension, 696 abroad, 697 private, 698 method, 699 free
dotCase body: 700 private
dotCase initial: 701 initializer
dotCase default: 702 nested
dotCase argument: 703 itself, 704 extension, 705 abroad, 706 method, 707 free
literal body: 708 extension
literal initial: 709 private
literal default: 710 free
literal argument: 711 itself, 712 abroad, 713 nested, 714 method, 715 initializer
"""


def cover_cells():
    """`COVER_CELLS` as tuples of number, form, place and holder."""
    cells = []
    for line in COVER_CELLS.strip().split("\n"):
        pair, holders = line.split(": ")
        form, place = pair.split()
        for entry in holders.split(", "):
            number, holder = entry.split()
            cells.append((int(number), form, place, holder))
    return cells


def cover_text(form, place, holder):
    """The text of one cell: one file's, or several by path."""
    helper = "\n\n".join(part for part in (form.helper, place.helper) if part)
    mention = form.spelled[place.slot]
    if holder == "free":
        body = (place.free or place.text).replace("func run(", "func freeNNNN(")
        return closed(helper) + "\n\n" + body.replace("MENTION", mention)
    body = place.text if holder in ("extension", "abroad") else place.text.replace("static ", "")
    text = HOLDERS[holder].replace("KIND", "enum" if body.startswith("case ") else "struct")
    text = text.replace("BODY", indented(body, DEPTHS.get(holder, 1)))
    parameters = "<Item>" if place.slot == "head" else ""
    if parameters:
        text = text.replace("struct OwnNNNN", "struct OwnNNNN" + parameters)
        text = text.replace("extension OwnNNNN", "extension OwnNNNN where Item == MENTION")
    text = text.replace("MENTION", mention)
    if holder == "abroad":
        return {CORE_FILE: "%s\n\npublic struct OwnNNNN%s {}" % (helper, parameters), EXT_FILE: text}
    return closed(helper) + "\n\n" + text


def cover_case(number, form_name, place_name, holder):
    form, place = FORMS[form_name], PLACES[place_name]
    traces = [trace._replace(bits=trace.bits.replace("SITE", place.site), may=trace.may or place.may,
                             read=trace.read if place.read else "") for trace in form.traces]
    traces += place.traces
    if holder == "free":
        links = [container_row("freeNNNN", trace.target, "sameTarget " + trace.bits, trace.may) if trace.bits
                 else nothing(Box("record", "freeNNNN"), trace.target) for trace in traces]
        cites = ["d:726"]
    else:
        spot = ABROAD if holder == "abroad" else HOME
        if holder in LOCALS:
            spot = USED if place.used else DECLARED
        links, cites = links_of(OWNERS.get(holder, End(OWN)), LOCALS.get(holder), [(spot, each) for each in traces])
    links = links + list(form.links)
    if holder == "method":
        links.append(local_link(OWN, LOCALS["method"]))
    in_value = holder == "initializer"
    labels = (form_name, place_name, holder)
    return case(number, "cover", "cover", "%s, %s, %s" % labels, cover_text(form, place, holder), links,
                once(cites + [form.cites, place.cites] + ["d:378"] * in_value), labels=labels,
                warnings=[no_record(LOC)] * in_value)


# --- Classes of mention


class Mention(NamedTuple):
    """A class of mention. `stored` is a property that makes one, `method` a
    function, and `at_home` says which of the two stands in an owner's own
    code. `traces` are those of either, and `stored_traces` the property's
    where they differ. `part` is a member the target needs for it, and
    `helper` what stands beside the target."""
    stored: str
    method: str
    at_home: str
    traces: tuple
    cites: str
    part: str = ""
    helper: str = ""
    stored_traces: tuple = ()


ALIAS_OF_TARGET = "public typealias AliNNNN = TARGET"
MAKE = "public func makeNNNN() -> TARGET { fatalError() }"
TAKE = "public func takeNNNN(_ item: TARGET) -> Int { 1 }"
WRAPPER_MEMBERS = """public init(wrappedValue: Int) { self = .fast }
public var wrappedValue: Int { 1 }"""
LITERAL_INIT = "public init(booleanLiteral value: Bool) { self = .fast }"

CLASSES = {
    "plain": Mention("var held: TARGET?", "func hold(_ item: TARGET) {}", "stored",
                     (Trace(End(TGT), "typeMention sitePlain", "", "direct"),), "d:521"),
    "qualifier": Mention("var part: TARGET.Part?", "func fit(_ item: TARGET.Part) {}", "stored",
                         (Trace(End(TGT), QUALIFIED),
                          Trace(End("TgtNNNN.Part"), "typeMention sitePlain", "", "direct")),
                         "d:535", part="public struct Part {}"),
    "default": Mention("@CapNNNN(TARGET.self) var level = 1", "func grade(_ kind: Any.Type = TARGET.self) {}",
                       "method", (Trace(End(TGT), "typeMention siteSignature"),), "d:536",
                       stored_traces=(Trace(End(TGT), "typeMention siteSignature"), CAPPED)),
    "attribute": Mention("@TARGET var clamped = 1", "func clamp() {\n    @TARGET var inner = 1\n    _ = inner\n}",
                         "method", (Trace(End(TGT), "typeMention siteAttributeName", CALL_BITS),), "d:749",
                         part=WRAPPER_MEMBERS, stored_traces=(CAPPED._replace(target=End(TGT)),)),
    "member": Mention("let total: Int = makeNNNN().total", "func sum() {\n    _ = makeNNNN().total\n}", "method",
                      (Trace(End(TGT), "member", "implicit"),), "d:523", part="public var total: Int { 1 }",
                      helper=MAKE),
    "case": Mention("let picked: Int = takeNNNN(.fast)", "func pick() {\n    _ = takeNNNN(.fast)\n}", "method",
                    (Trace(End(TGT), "memberCase", "implicit"),), "d:522", helper=TAKE),
    "implicit": Mention("let filled: Int = takeNNNN(true)", "func fill() {\n    _ = takeNNNN(true)\n}", "method",
                        (Trace(End(TGT), "implicit"),), "d:516", part=LITERAL_INIT, helper=TAKE),
    "alias": Mention("var other: AliNNNN?", "func swap(_ item: AliNNNN) {}", "stored", (UNSEEN,), "d:734",
                     helper=ALIAS_OF_TARGET),
    "inactive": Mention("#if NEVER\nvar gone: TARGET?\n#endif", "#if NEVER\nfunc drop(_ item: TARGET) {}\n#endif",
                        "stored", (Trace(End(TGT), "", "", "inactive"),), "d:802"),
}


def target_text(names):
    """The target that the classes `names` need, and what stands beside it."""
    classes = [CLASSES[name] for name in names]
    parts = [each.part for each in classes if each.part]
    text = "public enum TgtNNNN%s {\n%s\n}" % (
        ": ExpressibleByBooleanLiteral" if "implicit" in names else "",
        indented("\n".join(dict.fromkeys(["case fast"] + parts))))
    if "attribute" in names:
        text = "@propertyWrapper\n" + text
    return text, "\n\n".join(dict.fromkeys(each.helper for each in classes if each.helper))


def helper_rows(names, target=End(TGT), path=CORE_FILE):
    """The rows of what stands beside the target."""
    found = []
    if "alias" in names:
        found.append(alias_row(target, path=path))
    if "member" in names:
        found.append(container_row("makeNNNN", target))
    if "case" in names or "implicit" in names:
        found.append(container_row("takeNNNN", target))
    if target.path.startswith("HallNNNN."):
        hall = End("HallNNNN", target.module)
        found += [link._replace(target=hall, mask=mask("sameTarget " + QUALIFIED)) for link in found]
    return found


# --- The second pass

# Where the target is, and the number of that place's first case.
TARGETS = {"nested": 721, "private": 731, "far": 741}


def private_members(text):
    """`text` with its member made private, as it must be to name a private type."""
    return "\n".join("private " + line if line.startswith(("var ", "func ")) else line for line in text.split("\n"))


def target_case(number, name, where):
    """The class `name` with its target at `where`."""
    each = CLASSES[name]
    own = getattr(each, each.at_home)
    target, helper = target_text([name])
    spelled, traces = TGT, list(each.traces)
    path = BASE_FILE if where == "far" else CORE_FILE
    if where == "nested":
        spelled = "HallNNNN.TgtNNNN"
        target = "public enum HallNNNN {\n%s\n}" % indented(target)
        traces = [trace._replace(target=End("HallNNNN." + trace.target.path)) for trace in traces]
        if "typeMention" in traces[0].bits:
            traces.append(Trace(End("HallNNNN"), QUALIFIED))
    elif where == "private":
        own = private_members(own)
        traces = [trace._replace(target=trace.target._replace(file=CORE_FILE)) for trace in traces]
    else:
        traces = [trace._replace(target=trace.target._replace(module="Base")) for trace in traces]
    helper = "\n\n".join(part for part in (target, helper.replace("TARGET", spelled)) if part)
    own = "struct OwnNNNN {\n%s\n}" % indented(own.replace("TARGET", spelled))
    if where == "far":
        text = {path: helper, CORE_FILE: own}
    else:
        text = closed(helper, "private " if where == "private" else "") + "\n\n" + own
    links, cites = links_of(End(OWN), None, [(HOME, trace) for trace in traces], where == "far")
    links += helper_rows([name], traces[0].target, path)
    labels = (name, where)
    return case(number, "cover", "targets", "%s, target %s" % labels, text, links, once(cites + [each.cites]),
                labels=labels)


def cover():
    cases = [cover_case(*cell) for cell in cover_cells()]
    for where, first in TARGETS.items():
        cases += [target_case(first + step, name, where) for step, name in enumerate(CLASSES)]
    return cases


# --------------------------------------------------------------------------
# The pairs: numbers 801 to 1081, generated
#
# One type named twice, in two different ways or places. The first mention is
# in the owner's own code. The second is there too, or abroad, or in a local
# type's declaration, or in a local type's function; that is the pair's block.

# The number of each block's first pair.
BLOCKS = {HOME: 801, ABROAD: 841, DECLARED: 911, USED: 1001}


def pair_cells():
    """Every pair: its number, its two classes and its block. `pairs` leaves
    some out only after they have their numbers, so that no number changes
    when the design answers one of them."""
    names = list(CLASSES)
    cells = [(one, two, HOME) for step, one in enumerate(names) for two in names[step + 1:]]
    # Neither side has anything of an alias or an inactive `#if` abroad.
    cells += [(one, two, ABROAD) for one in names for two in names if two not in ("alias", "inactive")]
    cells += [(one, two, block) for block in (DECLARED, USED) for one in names for two in names]
    counts, found = dict(BLOCKS), []
    for one, two, block in cells:
        found.append((counts[block], one, two, block))
        counts[block] += 1
    return found


def pair_case(number, one, two, block):
    """The class `one` in the owner's own code and the class `two` at `block`."""
    first, second = CLASSES[one], CLASSES[two]
    in_property = second.at_home == "stored" if block == HOME else block == DECLARED
    own = [getattr(first, first.at_home)]
    other = second.stored if in_property else second.method
    others = (second.stored_traces if in_property else ()) or second.traces
    names = [name for name in CLASSES if name in (one, two)]
    helper = "\n\n".join(part for part in target_text(names) if part)
    if CAPPED in others:
        helper += "\n\n" + CAP
    if block == HOME:
        own.append(other)
    elif block in (DECLARED, USED):
        own.append("func run() {\n    struct LocNNNN {\n%s\n    }\n    _ = LocNNNN.self\n}" % indented(other, 2))
    text = "struct OwnNNNN {\n%s\n}" % indented("\n".join(own))
    if block == ABROAD:
        abroad = "extension OwnNNNN {\n%s\n}" % indented(other)
        text = {CORE_FILE: (helper + "\n\npublic " + text).replace("TARGET", TGT),
                EXT_FILE: abroad.replace("TARGET", TGT)}
    else:
        text = (closed(helper) + "\n\n" + text).replace("TARGET", TGT)
    spots = [(HOME, trace) for trace in first.traces] + [(block, trace) for trace in others]
    links, cites = links_of(End(OWN), LOCALS["method"], spots)
    links += helper_rows(names)
    if block in (DECLARED, USED):
        links.append(local_link(OWN, LOCALS["method"]))
    labels = (one, two, block)
    return case(number, "pairs", "pairs", "%s at home, %s %s" % labels, text, links,
                once(cites + [first.cites, second.cites]), labels=labels)


def is_a_limit(each):
    """Whether the case has the shape of a known limit: a difference the
    design has no kind for (A3, A19), or a name in a local type that is taken
    for one its owner is credited with (A20)."""
    _, second, block = each.labels
    kinds = {item.kind for link in each.answer.links for item in link.items()}
    # The owner is credited with a local type's property, but not with one through an alias or in an inactive `#if`.
    is_the_owners = block == DECLARED and second not in ("alias", "inactive")
    return "unclassified" in kinds or ("localTypePlacement" in kinds and block in (DECLARED, USED)
                                       and not is_the_owners)


def pairs():
    """Every pair but the 44 that have the shape of a known limit."""
    return [each for each in (pair_case(*cell) for cell in pair_cells()) if not is_a_limit(each)]


# --------------------------------------------------------------------------
# The packages

# How many cases an ordinary package holds: few enough to read when it fails.
PACKED = 40


def packed(name, cases):
    """`cases` in as many ordinary packages as they need."""
    parts = [cases[start:start + PACKED] for start in range(0, len(cases), PACKED)]
    return [ordinary("%s%d" % (name, index + 1), part) for index, part in enumerate(parts)]


def packages():
    """Every package, in the order they are scanned."""
    # Case 421's classes inherit from NSObject.
    limited = ordinary("Limits", limits())._replace(
        pairs=(ModulePair("Core", "Foundation", "syntax", "systemModule"),),
        values=(ModuleValue("Core", "ceAll", "systemModule"),))
    return packed("Rows", hand_rows()) + layouts() + [limited] + packed("Cover", cover()) + packed("Pairs", pairs())


# What the cases hold in all. The self-check counts again, so that a case or a
# kind can't go missing unseen.
COUNTS = {
    "packages": 31,
    "cases": 778,
    "limits": 34,
    "sources": {"rows": 255, "cover": 242, "pairs": 217, "limits": 64},
    "rows": {"rows": 191, "limits": 24, "cover": 2, "pairs": 1},
    "labels": {"abroad": 80, "attribute": 77, "default": 75, "declared": 67, "used": 66, "case": 65, "member": 65,
        "plain": 64, "implicit": 57, "qualifier": 57, "argument": 54, "nested": 45, "alias": 41, "home": 35,
        "private": 35, "inactive": 32, "method": 30, "initializer": 26, "itself": 26, "extension": 25, "free": 25,
        "pattern": 24, "body": 18, "initial": 18, "variable": 11, "parameter": 10, "payload": 10, "stored": 10,
        "typealias": 10, "away": 9, "chain": 9, "escaped": 9, "far": 9, "generic": 9, "module": 9, "selector": 9,
        "sugar": 9, "aliasCall": 8, "aliasCase": 8, "awayCall": 8, "call": 8, "defaultPattern": 8, "dotCase": 8,
        "genericCase": 8, "init": 8, "literal": 8, "nestedCase": 8, "onFunction": 8, "onVariable": 8, "self": 8,
        "shared": 8, "onStored": 5, "where": 3},
    "kinds": {"localTypePlacement": 457, "nestingFamily": 448, "ownerlessReferrer": 342,
        "qualifierReference": 229, "signatureExpression": 197, "attributeName": 143, "inferredReceiver": 113,
        "typealiasExpansion": 110, "extensionPlacement": 106, "buildConfiguration": 71, "implicitMemberCase": 69,
        "implicitOnly": 67, "crossModule": 39, "identityShared": 32, "systemModule": 22, "pluginTarget": 12,
        "reexport": 10, "crossModuleCycle": 2, "testScope": 2},
    "must": {"sameTarget": 1495, "typeMention": 1422, "edge": 1234, "ownerTarget": 1174, "sitePlain": 939,
        "siteAttributeName": 166, "siteQualifier": 160, "otherTarget": 152, "member": 150, "siteSignature": 138,
        "foreignTarget": 127, "memberCase": 117, "implicit": 89, "siteForeignPlain": 47, "siteExtensionHead": 12,
        "nested": 6},
    "may": {"implicit": 356, "member": 182},
}
