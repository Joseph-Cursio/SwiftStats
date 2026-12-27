## Coupling (T0)

SwiftCodeMetrics: coupling coupling-4, platform table fixture, swift-syntax 603.0.2.

Modules:

| Module | Ce (all) | Ce (package) | Ca | Ca (tests) | I |
| --- | --- | --- | --- | --- | --- |
| CouplingCore | 3 | 1 | 3 | 1 | 0.25 |
| CouplingExt | 1 | 1 | 0 | 0 | 1.00 |
| CouplingPlugin | 1 | 0 | 0 | 0 | — |
| CouplingUI | 2 | 1 | 0 | 0 | 1.00 |
| coupling-base | 0 | 0 | 1 | 0 | 0.00 |
| coupling-tool | 2 | 1 | 0 | 0 | 1.00 |
| CouplingCoreTests | 2 | 1 | 0 | 0 | 1.00 |

- conditional: `CouplingCore → Darwin` (`canImport(Darwin)`)
- conditional: `coupling-tool → Glibc` (`canImport(Glibc)`)

Type cycles (syntax):

| Cycle | Size | Types |
| --- | --- | --- |
| 1 | 3 | `CouplingCore::Lead`, `CouplingCore::Middle`, `CouplingCore::Trail` |
| 2 | 2 | `CouplingCore::Ping`, `CouplingCore::Pong` |
| 3 | 2 | `CouplingCore::Tick`, `CouplingCore::Tock` |

(cycles left out, not wholly of production types: 1 of 4; the JSON lists all)

Most coupled types:

| Type | ce | Concrete / protocol / view / namespace | Ca (module) |
| --- | --- | --- | --- |
| `CouplingUI::Dashboard` | 10 | 4 / 3 / 2 / 1 | 0 |
| `CouplingCore::Receivers` | 5 | 4 / 0 / 0 / 1 | 0 |
| `CouplingCore::SharedState` | 4 | 3 / 0 / 0 / 1 | 0 |
| `CouplingPlugin::CouplingPlugin` | 2 | 2 / 0 / 0 / 0 | 0 |
| `CouplingCore::Archive` | 1 | 1 / 0 / 0 / 0 | 0 |
| `CouplingCore::BOMType` | 1 | 1 / 0 / 0 / 0 | 0 |
| `CouplingCore::Checkout` | 1 | 1 / 0 / 0 / 0 | 0 |
| `CouplingCore::CheckoutTwo` | 1 | 1 / 0 / 0 / 0 | 0 |
| `CouplingCore::Collector` (local to `CouplingCore::Locals::func first() -> Int`) | 1 | 1 / 0 / 0 / 0 | 0 |
| `CouplingCore::Collector` (local to `CouplingCore::Locals::func second() -> Int`) | 1 | 1 / 0 / 0 / 0 | 0 |

(first 10 of 28; the JSON lists all)

Heaviest types:

| Type | WMC (cognitive) | WMC (decisions) | NOM |
| --- | --- | --- | --- |
| `CouplingCore::Locals` | 2 | 1 | 3 |
| `CouplingCore::Engine` | 1 | 1 | 1 |
| `CouplingCore::Gearbox` | 1 | 1 | 1 |

Types with LCOM4 > 1:

| Type | LCOM4 | NOM | Stored properties |
| --- | --- | --- | --- |
| `CouplingCore::Split` | 2 | 4 | 2 |

LCOM4 not defined: 12 not_applicable_kind, 33 no_stored_properties, 35 fewer_than_two_members, 1 no_state_use.

Totals over production types: type edges 45, unresolved type names (distinct) 0, ambiguous names (distinct) 0, unresolved extensions 1.

### Syntax and index

Agreements: modulePairs 5, moduleValues 29, edges 38, referrers 38, cycles 3.

| Kind | Side | Group | Meaning | Family | Count |
| --- | --- | --- | --- | --- | --- |
| buildConfiguration | syntax | A | under an `#if`: SwiftCodeMetrics reads every branch, the index only the active one | modulePairs | 1 |
| buildConfiguration | — | A | under an `#if`: SwiftCodeMetrics reads every branch, the index only the active one | moduleValues | 1 |
| buildConfiguration | syntax | A | under an `#if`: SwiftCodeMetrics reads every branch, the index only the active one | edges | 1 |
| buildConfiguration | syntax | A | under an `#if`: SwiftCodeMetrics reads every branch, the index only the active one | referrers | 1 |
| pluginTarget | syntax | A | in a plugin target, whose units the index doesn't read | modulePairs | 1 |
| pluginTarget | — | A | in a plugin target, whose units the index doesn't read | moduleValues | 1 |
| pluginTarget | syntax | A | in a plugin target, whose units the index doesn't read | edges | 3 |
| pluginTarget | syntax | A | in a plugin target, whose units the index doesn't read | referrers | 3 |
| identityShared | index | A | several syntax types or USRs share M7's identity | edges | 1 |
| identityShared | index | A | several syntax types or USRs share M7's identity | referrers | 1 |
| crossModuleCycle | index | B | an index cycle across modules, closed by an extension of another module's type | cycles | 1 |
| crossModule | index | B | across modules; SwiftCodeMetrics' `ce` is module-local | edges | 3 |
| crossModule | index | B | across modules; SwiftCodeMetrics' `ce` is module-local | referrers | 1 |
| systemModule | syntax | B | an import of a system module, which the index keeps no edge for | modulePairs | 4 |
| systemModule | — | B | an import of a system module, which the index keeps no edge for | moduleValues | 2 |
| reexport | index | B | reached through `@_exported import`, with no importing file | modulePairs | 1 |
| reexport | — | B | reached through `@_exported import`, with no importing file | moduleValues | 2 |
| testScope | syntax | B | a test target's type edges, outside the index's production scope | testModules | 1 |
| extensionPlacement | index | C | an extension's members: SwiftCodeMetrics credits the extension group, the index the extended type | edges | 1 |
| extensionPlacement | syntax | C | an extension's members: SwiftCodeMetrics credits the extension group, the index the extended type | edges | 3 |
| extensionPlacement | syntax | C | an extension's members: SwiftCodeMetrics credits the extension group, the index the extended type | referrers | 3 |
| nestingFamily | index | C | one nesting family: SwiftCodeMetrics leaves the whole family out, M7 only ancestor and descendant | edges | 4 |
| nestingFamily | index | C | one nesting family: SwiftCodeMetrics leaves the whole family out, M7 only ancestor and descendant | referrers | 4 |
| nestingFamily | index | C | one nesting family: SwiftCodeMetrics leaves the whole family out, M7 only ancestor and descendant | cycles | 1 |
| localTypePlacement | index | C | a local type's stored properties: SwiftCodeMetrics credits the local type, M7 its enclosing type | edges | 1 |
| localTypePlacement | syntax | C | a local type's stored properties: SwiftCodeMetrics credits the local type, M7 its enclosing type | edges | 2 |
| localTypePlacement | index | C | a local type's stored properties: SwiftCodeMetrics credits the local type, M7 its enclosing type | referrers | 1 |
| localTypePlacement | syntax | C | a local type's stored properties: SwiftCodeMetrics credits the local type, M7 its enclosing type | referrers | 2 |
| qualifierReference | index | C | named only as a qualifier (`A` in `A.B`) | edges | 4 |
| qualifierReference | index | C | named only as a qualifier (`A` in `A.B`) | referrers | 4 |
| signatureExpression | index | C | named in a default argument, an attribute argument or an extension's generic arguments, which SwiftCodeMetrics doesn't walk | edges | 2 |
| signatureExpression | index | C | named in a default argument, an attribute argument or an extension's generic arguments, which SwiftCodeMetrics doesn't walk | referrers | 2 |
| attributeName | index | C | named as an attribute (a result builder, a global actor, a property wrapper on a local variable or parameter), for which SwiftCodeMetrics makes no type edge | edges | 3 |
| attributeName | index | C | named as an attribute (a result builder, a global actor, a property wrapper on a local variable or parameter), for which SwiftCodeMetrics makes no type edge | referrers | 3 |
| ownerlessReferrer | index | C | a free function, global or file that M7 counts as a referrer | referrers | 6 |
| inferredReceiver | index | D | a member of a value whose type is never named: the index resolves it, syntax can't | edges | 1 |
| inferredReceiver | index | D | a member of a value whose type is never named: the index resolves it, syntax can't | referrers | 1 |
| implicitMemberCase | index | D | an enum case reached as `.case` or in a pattern, the type never named | edges | 1 |
| implicitMemberCase | index | D | an enum case reached as `.case` or in a pattern, the type never named | referrers | 1 |
| typealiasExpansion | syntax | D | spelled through a typealias: SwiftCodeMetrics expands it, the index stops at the alias | edges | 1 |
| typealiasExpansion | syntax | D | spelled through a typealias: SwiftCodeMetrics expands it, the index stops at the alias | referrers | 1 |
| implicitOnly | index | D | only implicit references (literal initialisers, `for … in` iterators) | edges | 1 |
| implicitOnly | index | D | only implicit references (literal initialisers, `for … in` iterators) | referrers | 1 |

Groups A–C are differences of definition; group D (resolution and visibility) is where the two readings disagree about the code.

Examples:

| Kind | Family | Side | Example |
| --- | --- | --- | --- |
| buildConfiguration | modulePairs | syntax | `coupling-tool → Glibc` |
| buildConfiguration | moduleValues | — | `coupling-tool` ceAll: syntax 2, index 1 |
| buildConfiguration | edges | syntax | `CouplingCore::Flagged` → `CouplingCore::Ledger` at Sources/CouplingCore/Ledger.swift:44 |
| pluginTarget | modulePairs | syntax | `CouplingPlugin → PackagePlugin` |
| pluginTarget | moduleValues | — | `CouplingPlugin` ceAll: syntax 1, index 0 |
| pluginTarget | edges | syntax | `CouplingPlugin::CouplingPlugin` → `CouplingPlugin::PluginConfig` at Plugins/CouplingPlugin/CouplingPlugin.swift:8 |
| identityShared | edges | index | `CouplingCore::Locals` → `CouplingCore::Probe` (local to `CouplingCore::Locals::func probe(_: Bool) -> Int`) (shared by 2) at Sources/CouplingCore/Locals.swift:26 |
| identityShared | referrers | index | `CouplingCore::Locals` → `CouplingCore::Probe` (local to `CouplingCore::Locals::func probe(_: Bool) -> Int`) (shared by 2) at Sources/CouplingCore/Locals.swift:26 |
| crossModuleCycle | cycles | index | `CouplingCore::Ledger`, `CouplingExt::Auditor` |
| crossModule | edges | index | `CouplingCore::Ledger` → `CouplingExt::Auditor` at Sources/CouplingExt/Ledger+Audit.swift:7 |
| crossModule | edges | index | `CouplingExt::Auditor` → `CouplingCore::Ledger` at Sources/CouplingExt/Auditor.swift:6 |
| crossModule | edges | index | `CouplingUI::TokenShelf` → `coupling-base::BaseToken` at Sources/CouplingUI/Shelf.swift:7 |
| systemModule | modulePairs | syntax | `CouplingCore → Darwin` |
| systemModule | modulePairs | syntax | `CouplingCore → Foundation` |
| systemModule | modulePairs | syntax | `CouplingCoreTests → Testing` |
| reexport | modulePairs | index | `CouplingUI → coupling-base` |
| reexport | moduleValues | — | `CouplingUI` cePackage: syntax 1, index 2 |
| reexport | moduleValues | — | `coupling-base` caDirect: syntax 1, index 2 |
| testScope | testModules | syntax | `CouplingCoreTests`: 4 syntax edges |
| extensionPlacement | edges | index | `CouplingCore::Ledger` → `CouplingCore::Shop` at Sources/CouplingExt/Ledger+Stock.swift:7 |
| extensionPlacement | edges | syntax | `CouplingCore::Array` (extension group) → `CouplingCore::Ledger` at Sources/CouplingCore/Extensions.swift:35 |
| extensionPlacement | edges | syntax | `CouplingExt::Ledger` (extension group) → `CouplingExt::Auditor` at Sources/CouplingExt/Ledger+Audit.swift:7 |
| nestingFamily | edges | index | `CouplingCore::Locals` → `CouplingCore::Collector` (local to `CouplingCore::Locals::func first() -> Int`) at Sources/CouplingCore/Locals.swift:9 |
| nestingFamily | edges | index | `CouplingCore::Locals` → `CouplingCore::Collector` (local to `CouplingCore::Locals::func second() -> Int`) at Sources/CouplingCore/Locals.swift:17 |
| nestingFamily | edges | index | `CouplingCore::Outer.InnerA` → `CouplingCore::Outer.InnerB` at Sources/CouplingCore/Edges.swift:6 |
| localTypePlacement | edges | index | `CouplingCore::Locals` → `CouplingCore::Ledger` at Sources/CouplingCore/Locals.swift:7 |
| localTypePlacement | edges | syntax | `CouplingCore::Collector` (local to `CouplingCore::Locals::func first() -> Int`) → `CouplingCore::Ledger` at Sources/CouplingCore/Locals.swift:7 |
| localTypePlacement | edges | syntax | `CouplingCore::Collector` (local to `CouplingCore::Locals::func second() -> Int`) → `CouplingCore::Ledger` at Sources/CouplingCore/Locals.swift:15 |
| qualifierReference | edges | index | `CouplingCore::Archive` → `CouplingCore::Registry` at Sources/CouplingCore/Edges.swift:98 |
| qualifierReference | edges | index | `CouplingCore::BOMType` → `CouplingCore::Shop` at Sources/CouplingCore/Bom.swift:1 |
| qualifierReference | edges | index | `CouplingCore::Checkout` → `CouplingCore::Shop` at Sources/CouplingCore/Edges.swift:19 |
| signatureExpression | edges | index | `CouplingCore::Gate` → `CouplingCore::Defaults` at Sources/CouplingCore/Edges.swift:50 |
| signatureExpression | edges | index | `CouplingCore::Holder` → `CouplingCore::Badge` at Sources/CouplingCore/Edges.swift:82 |
| signatureExpression | referrers | index | `CouplingCore::Holder` → `CouplingCore::Badge` at Sources/CouplingCore/Edges.swift:82 |
| attributeName | edges | index | `CouplingCore::Dial` → `CouplingCore::Clamped` at Sources/CouplingCore/Edges.swift:149 |
| attributeName | edges | index | `CouplingCore::Receipt` → `CouplingCore::LineBuilder` at Sources/CouplingCore/Edges.swift:113 |
| attributeName | edges | index | `CouplingCore::Teller` → `CouplingCore::DeskActor` at Sources/CouplingCore/Edges.swift:128 |
| ownerlessReferrer | referrers | index | `record:CouplingCore::func hiddenSize() -> Int` → `CouplingCore::Hidden` (Sources/CouplingCore/Extensions.swift) at Sources/CouplingCore/Extensions.swift:50 |
| ownerlessReferrer | referrers | index | `record:CouplingCore::Array where Element == Ledger::func totals() -> Int` → `CouplingCore::Ledger` at Sources/CouplingCore/Extensions.swift:38 |
| ownerlessReferrer | referrers | index | `record:CouplingCore::func makeLedger() -> Ledger` → `CouplingCore::Ledger` at Sources/CouplingCore/Ledger.swift:13 |
| inferredReceiver | edges | index | `CouplingCore::Report` → `CouplingCore::Ledger` at Sources/CouplingCore/Resolution.swift:6 |
| inferredReceiver | referrers | index | `CouplingCore::Report` → `CouplingCore::Ledger` at Sources/CouplingCore/Resolution.swift:6 |
| implicitMemberCase | edges | index | `CouplingCore::Engine` → `CouplingCore::Mode` at Sources/CouplingCore/Resolution.swift:35 |
| implicitMemberCase | referrers | index | `CouplingCore::Engine` → `CouplingCore::Mode` at Sources/CouplingCore/Resolution.swift:35 |
| typealiasExpansion | edges | syntax | `CouplingCore::Archive` → `CouplingCore::Ledger` at Sources/CouplingCore/Edges.swift:98 |
| typealiasExpansion | referrers | syntax | `CouplingCore::Archive` → `CouplingCore::Ledger` |
| implicitOnly | edges | index | `CouplingCore::Settings` → `CouplingCore::Flag` at Sources/CouplingCore/Resolution.swift:69 |
| implicitOnly | referrers | index | `CouplingCore::Settings` → `CouplingCore::Flag` at Sources/CouplingCore/Resolution.swift:69 |

Unclassified:

No difference is unclassified.

Values with no index counterpart: fanOut, fanOutImplicitMember, fanOutChained, byReceiver, distinctBaseNames, macroExpansions, defaultedParameters, variadicParameters, inoutParameters, closureParameters, escapingClosureParameters, globalRefs, mutableGlobalRefs, staticRefs, mutableStaticRefs, singletonRefs, nom, instanceMembers, staticMembers, initialisers, computedProperties, subscripts, noa, caseCount, wmcCognitive, wmcDecisions, wmcIsDefaults, lcom4, lcom4NullReason, ceConcrete, ceProtocol, ceView, ceNamespace, ceFamily, internalRefs, externalNameCount, platformNameCount, unresolvedTypeRefs, ambiguousTypeRefs, hasKnownAttachedMacro, ceWithReexports, caWithReexports, conditions.
