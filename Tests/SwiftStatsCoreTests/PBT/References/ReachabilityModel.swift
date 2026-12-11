//
//  ReachabilityModel.swift
//  SwiftStatsCoreTests
//
//  The strongly connected components of a small graph, from their
//  definition (M7b, design §9.4, `cyclesAreSCCs`): two nodes share a
//  component when each reaches the other. Reachability is Floyd and
//  Warshall's transitive closure over a boolean matrix, written apart from
//  the product's Tarjan walk (`TypeCycles.components`) and SwiftCodeMetrics'
//  `StronglyConnected`, so a fault shared by those can't pass here. Cubic
//  in the nodes: the graphs it is given hold under a hundred.
//

/// Strongly connected components by transitive closure.
enum ReachabilityModel {
    /// The components of two or more of `nodes` under `edges` (an edge
    /// naming a node outside `nodes` is ignored), each a set; no order.
    static func components<Node: Hashable>(nodes: [Node], edges: [(Node, Node)]) -> [Set<Node>] {
        let listed = Array(Set(nodes))
        let place = Dictionary(uniqueKeysWithValues: listed.enumerated().map { ($1, $0) })
        let count = listed.count
        var reaches = Array(repeating: Array(repeating: false, count: count), count: count)
        for (source, target) in edges {
            if let from = place[source], let destination = place[target] {
                reaches[from][destination] = true
            }
        }
        for middle in 0..<count {
            for from in 0..<count where reaches[from][middle] {
                for destination in 0..<count where reaches[middle][destination] {
                    reaches[from][destination] = true
                }
            }
        }
        var seen = Array(repeating: false, count: count)
        var found: [Set<Node>] = []
        for node in 0..<count where seen[node] == false {
            let members = (0..<count).filter { other in
                other == node || (reaches[node][other] && reaches[other][node])
            }
            for member in members {
                seen[member] = true
            }
            if members.count > 1 {
                found.append(Set(members.map { listed[$0] }))
            }
        }
        return found
    }
}
