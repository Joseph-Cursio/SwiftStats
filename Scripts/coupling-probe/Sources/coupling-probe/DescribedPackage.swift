//
//  DescribedPackage.swift
//  coupling-probe
//
//  The part of `swift package describe --type json` the probe reads.
//

/// A described package: its name and targets.
struct DescribedPackage: Decodable {
    /// The package's name.
    let name: String
    /// Every target, as describe lists them.
    let targets: [DescribedTarget]
}
