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
# A container's plain mention of a type of its own target, which is no edge.
BOX_PLAIN = "sameTarget typeMention sitePlain"

SOURCES = ("rows", "limits", "cover", "pairs")
BASE_FILE = "Sources/Base/Base.swift"
CORE_FILE = "Sources/Core/Core.swift"
EXT_FILE = "Sources/Ext/Ext.swift"
# The usual type that names another, the usual local type and the usual type named.
OWN = "OwnNNNN"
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
# Rows by hand


def hand_rows():
    """The control: a plain mention, where the two sides agree."""
    return [case(1, "rows", "C01", "a stored property", """
struct TgtNNNN {}
struct OwnNNNN {
    var held: TgtNNNN?
}
""", [agree(OWN, TGT, HOME_PLAIN)], "d:521")]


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
    return packed("Rows", hand_rows())


# What the cases hold in all. The self-check counts again, so that a case or a
# kind can't go missing unseen.
COUNTS = {
    "packages": 1,
    "cases": 1,
    "limits": 0,
    "sources": {"rows": 1},
    "rows": {"rows": 1},
    "labels": {},
    "kinds": {},
    "must": {"edge": 1, "ownerTarget": 1, "sameTarget": 1, "sitePlain": 1, "typeMention": 1},
    "may": {},
}
