//
//  CrossCheckWorldGen+Bounds.swift
//  SwiftStatsCoreTests
//
//  Where a cause can be planted. `CrossCheckSite.holds(_:in:)` keeps a cause
//  off facts another entry is about; these bounds keep the facts ones a scan
//  could give, and off shapes the design doesn't decide.
//
//  A scan could give:
//  - code of a target that names another target's type only where the one
//    imports the other, and imports that make no circle;
//  - an extension of another target's type only where the target has no type
//    of that name itself (which one is meant then hangs on how it is
//    spelled, and a type record doesn't say);
//  - a private type named only in its own file;
//  - a type one side lacks only where nothing stands in the type or on its
//    line that would be missing too;
//  - two local types of one name in one type on different lines.
//
//  Synthetic all the same, since nothing a scan does gives them:
//  - `unfedValue`, `halfFedValue` and `valueBesidePair`: a stored value that
//    the stored imports don't give;
//  - `strayStoredCycle` and `strayCycleBesideUnmeasured`: a stored cycle that
//    no edges give;
//  - `strayImport`, `partlyConditionalImport`, `strayModuleEdge`,
//    `plainMention` with its four mixed forms, `straySyntaxEdge`,
//    `partlyConditionalReferences`, `unreferencedEdge`,
//    `nestedTypeOfNamingType`, `plainMentionCycle`, `plainMentionInCycle` and
//    `cycleBesidePlainMention`: one side lacks what it should have read. They
//    are the shapes `unclassified` is for. Until issue 54's fix an import in a
//    file that `excluded:` leaves out gave `strayModuleEdge` in a scan;
//  - `sharedIndexKey` and `sharedIndexKeyCycle`: two USRs of one declared
//    type. M7 gives several to two local types of one name in one function;
//  - `sharedSyntaxKey` and `sharedSyntaxKeyCycle`: a local type M7 has no row
//    of. Where a scan gives that, the function's code is in an inactive `#if`
//    branch;
//  - a local type's entry on one item with one that says how M7's references
//    are written: M7 has a stored property's type as a plain mention. The rule
//    reads "no mask bit" (`localNamedAbroad`), so the item is decided;
//  - `localOfUnmeasuredOwner`: a scan gives it only where another type has
//    the owner's key, or SwiftCodeMetrics has the owner under another name
//    (`extension Core.Frame`);
//  - `localMissedByIndex`: M7 lacks a property it should have read. Where a
//    scan gives that, the method's code is in an inactive `#if` branch;
//  - `typeInConditionalType`: a scan writes the condition on the nested
//    type's record too;
//  - `typeInConditionalExtension`: no `#if` begins in the middle of a line, so
//    a scan has the type before the extension under it too;
//  - `localOnTwoTypesRecord`: the compiler takes no two such types that it
//    sees together;
//  - `uncountedConditionalReferences`: a store written before the count was;
//  - a function whose record has no USR, though the index has the types in it:
//    some of a world's own functions, and those of `localsOfUnnamedFunctions`,
//    `unnamedLocalsNamedByTheirOwner`, `localBesideUnnamedNamesake`,
//    `cyclesOfUnnamedLocals` and `localsOfUnnamedNestedFunction`. For all but
//    the last a scan gives the same items where the function is an `@objc`
//    method or has a C name (`@_cdecl`), since no local type's USR begins with
//    its USR then. A nested function can be neither;
//  - `reexportedModule` gives the pair to one importer alone, where a scan
//    could give it to every importer of the re-exporting target.
//
//  Undecided, so never drawn: a value moved by itself where the pairs or
//  the other values would explain the item, or where two moves cancel
//  (`isDecided`). `CrossCheckCauses` lists the shapes with no entry.
//

@testable import SwiftStatsCore

extension CrossCheckWorldGen {
    /// Which target's code a cause about two targets puts where.
    private enum Travel: Sendable {
        /// The first production target that imports the site's first type's
        /// extends that type.
        case elsewhere
        /// The second type's target extends the first type.
        case extending
        /// The first type's target names the second type.
        case using
    }

    /// The causes about two targets.
    private static let travels: [String: Travel] = [
        "crossModuleUse": .using,
        "foreignExtension": .extending,
        "localInExtensionAbroad": .extending,
        "foreignExtensionAtHome": .elsewhere,
        "siblingsNamedAbroad": .elsewhere,
        "localNamedAbroad": .elsewhere,
        "groupSiblings": .elsewhere,
        "crossModuleCycle": .elsewhere
    ]
    /// The causes that take a type from one side, or put it under an `#if`.
    private static let removals: Set<String> = [
        "conditionalType", "conditionalTypeOnFullLine", "conditionalExtensionOnly", "unindexedType",
        "unmeasuredType", "localOfUnmeasuredOwner", "localInMethodOfUnmeasuredOwner"
    ]
    /// The ones among them that take the first type, whatever the site's end.
    private static let ownerRemovals: Set<String> = ["localOfUnmeasuredOwner", "localInMethodOfUnmeasuredOwner"]
    /// The causes that put two local types or more in the first type.
    private static let needingLines = Set(
        ["localsOfOneName", "localInLocalType"]
            + CrossCheckCauses.localNames.map(\.name)
    )
    /// The causes that give a type's key to a second one.
    private static let sharings: Set<String> = ["sharedSyntaxKey", "sharedIndexKey"]
    /// The places whose code can stand in the second type's own file.
    private static let ownPlaces: Set<CrossCheckSite.Place> = [.agreed, .owner, .slot]

    /// Whether a scan could give what `cause` plants at `site` of `world`,
    /// which holds its place.
    static func isPlausible(_ cause: CrossCheckCause, at site: CrossCheckSite, in world: CrossCheckWorld) -> Bool {
        if cause.group == .modules {
            let relay = cause.place == .reexport ? world.relay(from: site.from, to: site.into) : nil
            return [site.from, relay].compactMap(\.self).allSatisfy { isAcyclic($0, site.into, in: world) }
        }
        return canTravel(cause, site, world) && canSpell(cause, site, world) && canChange(cause, site, world)
            && hasRoom(cause, site, world)
    }

    /// Whether each value a cause moved is an `unclassified` item, as its
    /// entry says: "when no pair feeds the value". Where a pair or another
    /// value explains the item, the design's text doesn't say which counts;
    /// where two causes cancel, there is no item.
    static func isDecided(_ world: CrossCheckWorld) -> Bool {
        guard world.shifts.isEmpty == false else {
            return true
        }
        let items = world.valueItems(world.pairSides)
        return world.shifts.keys.allSatisfy { slot in
            items[CrossCheckSlot(.moduleValues, nil, [slot.module, slot.value])] == .unclassified
        }
    }

    /// Whether the module `imported` doesn't import `importer`, directly or
    /// through others, so that `importer` can import it.
    private static func isAcyclic(_ importer: String, _ imported: String, in world: CrossCheckWorld) -> Bool {
        CrossCheckWorld.reach(imported, world.syntaxPairs.union(world.indexPairs)).contains(importer) == false
    }

    /// Whether the targets of a cause about two of them can see each other.
    private static func canTravel(
        _ cause: CrossCheckCause,
        _ site: CrossCheckSite,
        _ world: CrossCheckWorld
    ) -> Bool {
        guard let travel = travels[cause.name] else {
            return true
        }
        let home = CrossCheckWorld.module(of: site.from)
        let other = travel == .elsewhere ? world.importer(of: home) : CrossCheckWorld.module(of: site.into)
        guard let other else {
            return false
        }
        if travel == .using {
            return world.syntaxPairs.contains(CrossCheckWorld.Arrow(source: home, target: other))
        }
        let names = [CrossCheckWorld.family(of: site.from), CrossCheckWorld.path(of: site.from)]
        return world.syntaxPairs.contains(CrossCheckWorld.Arrow(source: other, target: home))
            && world.records.contains { record in
                record.module == other && record.isExtension == false && names.contains(record.name)
            } == false
    }

    /// Whether the code a cause is about can name its types: a private one
    /// only in the file it is in.
    private static func canSpell(
        _ cause: CrossCheckCause,
        _ site: CrossCheckSite,
        _ world: CrossCheckWorld
    ) -> Bool {
        let isOutside = travels[cause.name] != nil || cause.name == "localInExtension"
        if isHidden(site.from), isOutside {
            return cause.name == "crossModuleUse"
        }
        guard isHidden(site.into) else {
            return true
        }
        return isOutside == false && ownPlaces.contains(cause.place)
            && world.record(of: site.from)?.file == world.record(of: site.into)?.file
    }

    /// Whether `label` names a private type.
    private static func isHidden(_ label: String) -> Bool {
        CrossCheckWorld.typeFile(of: label).isEmpty == false
    }

    /// Whether the type a cause changes can be changed by itself.
    private static func canChange(
        _ cause: CrossCheckCause,
        _ site: CrossCheckSite,
        _ world: CrossCheckWorld
    ) -> Bool {
        let label = ownerRemovals.contains(cause.name) ? site.from : site.changed
        if sharings.contains(cause.name) {
            let path = CrossCheckWorld.path(of: label)
            return isHidden(label) == false && world.records.contains { $0.name.hasPrefix(path + ".") } == false
                && (cause.name == "sharedIndexKey" || path.contains(".") == false)
        }
        guard removals.contains(cause.name), let own = world.record(of: label) else {
            return true
        }
        return own.range.start.line < own.range.end.line && world.records.contains { record in
            record != own && record.module == own.module
                && (record.name == own.name || (record.file == own.file && own.range.contains(record.range)))
        } == false
    }

    /// Whether a local type's owner has a line, or columns, for each local
    /// type in it.
    private static func hasRoom(
        _ cause: CrossCheckCause,
        _ site: CrossCheckSite,
        _ world: CrossCheckWorld
    ) -> Bool {
        guard cause.group == .locals, let own = world.record(of: site.from),
              own.range.start.line == own.range.end.line else {
            return true
        }
        return needingLines.contains(cause.name) == false && world.records.contains { record in
            record != own && record.file == own.file && own.range.contains(record.range)
        } == false
    }
}
