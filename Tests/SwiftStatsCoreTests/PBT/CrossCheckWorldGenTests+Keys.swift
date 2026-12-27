//
//  CrossCheckWorldGenTests+Keys.swift
//  SwiftStatsCoreTests
//
//  Which of a drawn world's types share a key. An entry states it where it
//  declares them, and a label says it; here it is worked out from the
//  functions' USRs by the design's sentence (M7b, §3.5), trying every stored
//  USR on every type. The cross-check isn't called.
//

@testable import SwiftStatsCore
import Testing

extension CrossCheckWorldGenTests {
    /// The label and the key of each of `world`'s types on either side, the
    /// key as a text: M7's three parts, and the function when that is
    /// compared too.
    private static func labelsAndKeys(_ world: CrossCheckWorld) -> [(label: String, key: String)] {
        let functions = world.functionUSRs.flatMap { entry in
            [entry.usr, entry.usrAccessor].compactMap(\.self).map { (usr: $0, key: entry.key) }
        }
        let named = world.indexNodes.map { node in
            let around = functions.filter { node.usr.hasPrefix($0.usr) }.max { $0.usr.count < $1.usr.count }
            return around.map { "\(CrossCheckWorld.label(node.identity)) of \($0.key)" }
        }
        let locals = Set(world.syntaxTypes.map(\.identity).filter { $0.localTo.isEmpty == false }.map { identity in
            "\(CrossCheckWorld.label(identity)) of \(identity.localTo)"
        })
        let apart = locals.filter { local in named.count { $0 == local } == 1 }
        let syntax = world.syntaxTypes.map { type in
            let local = "\(CrossCheckWorld.label(type.identity)) of \(type.identity.localTo)"
            let key = apart.contains(local) ? local : CrossCheckWorld.label(type.identity)
            return (world.label(of: type.identity), key)
        }
        let index = zip(world.indexNodes, named).map { node, local in
            (node.label, local.flatMap { apart.contains($0) ? $0 : nil } ?? CrossCheckWorld.label(node.identity))
        }
        return syntax + index
    }

    /// Two types have one label exactly when the design compares them under
    /// one key.
    @Test(
        "types share a label exactly when the functions' USRs leave them one key",
        arguments: CrossCheckCause.Group.allCases
    )
    func labelsAreKeys(_ group: CrossCheckCause.Group) throws {
        var shared = 0
        var apart = 0
        for planting in try Self.census(group) {
            let pairs = Self.labelsAndKeys(planting.world)
            let keys = Dictionary(grouping: pairs, by: \.label).mapValues { Set($0.map(\.key)) }
            let labels = Dictionary(grouping: pairs, by: \.key).mapValues { Set($0.map(\.label)) }
            #expect(keys.values.allSatisfy { $0.count == 1 }, "\(planting.causes)")
            #expect(labels.values.allSatisfy { $0.count == 1 }, "\(planting.causes)")
            shared += planting.world.shared.isEmpty ? 0 : 1
            apart += labels.keys.contains { $0.contains(" of ") } ? 1 : 0
        }
        #expect(shared > 0 && apart > 0)
    }
}
