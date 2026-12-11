//
//  OptionOrderTests.swift
//  SwiftStatsCoreTests
//
//  The configuration's, the collectors' and Sitrep's orders compare texts
//  in NFC by their bytes (decided 2026-12-08): the keys the configuration
//  reader names, SwiftStats' own glob options, SwiftEffectInference's
//  universe and the `via` reasons kept, and Sitrep's name ties. Each
//  example lists both pairs of `NFCPairs` both ways round, at the end of
//  the texts compared, and compares UTF-8 bytes. A respelled prefix shows
//  an order that followed the listing; the Hangul pair shows `String <`'s
//  wrong way round. Keys the reader names in flow style end in a bracket,
//  and a suggestion's test keys in a parenthesis, past which `String <`
//  already agrees, so no example can show those. The universe is shown
//  through the collector's own run, by which file's witness refutes a
//  type. A `via` reason ends in a signature's parenthesis or a backtick,
//  so through the run no reason can show the order; that example calls
//  `firstReasons`, the helper `via(for:calls:)` keeps its reasons with.
//

@testable import SwiftStatsCore
import Testing

/// Configuration, collector and Sitrep orders, in NFC.
@Suite("Option orders in NFC")
struct OptionOrderTests {
    /// Each pair of `NFCPairs`, with both listings of it.
    private static var listings: [M4OrderTests.Listing] {
        M4OrderTests.listings
    }

    /// The UTF-8 bytes of each of `texts`.
    private static func bytes(_ texts: [String]) -> [[UInt8]] {
        M4OrderTests.bytes(texts)
    }

    /// Why reading `text` as `.swiftstats.yml` fails, as UTF-8 bytes;
    /// empty when it doesn't.
    private static func refusal(_ text: String) -> [UInt8] {
        do {
            _ = try SwiftStatsConfiguration.parse(text, path: "c.yml")
            return []
        } catch let ScanError.configurationInvalid(_, reason) {
            return Array(reason.utf8)
        } catch {
            return Array("\(error)".utf8)
        }
    }

    @Test("the configuration names unknown, repeated and unused keys in NFC bytes")
    func configurationKeys() throws {
        for listing in Self.listings {
            let names = "\(listing.first), \(listing.second)"
            for texts in listing.listed {
                let unknown = texts.map { "\($0): 1\n" }.joined()
                let repeated = texts.map { "\($0): 1\n!t \($0): 2\n" }.joined()
                let unused = "collectors:\n" + texts.map { "  \($0): {}\n" }.joined()

                #expect(Self.refusal(unknown) == Array("unknown key(s): \(names)".utf8))
                #expect(Self.refusal(repeated) == Array("key(s) given more than once: \(names)".utf8))
                let configuration = try SwiftStatsConfiguration.parse(unused, path: "c.yml")
                #expect(Self.bytes(configuration.unusedKeys)
                    == Self.bytes(["collectors." + listing.first, "collectors." + listing.second]))
            }
        }
    }

    @Test("SwiftStats' own options list its excluded and generated globs in NFC bytes")
    func globOptions() {
        let metrics = ComplexityScorer.metricsInfo(ignoresCaseStatements: false, platformTable: "fixture")
        for listing in Self.listings {
            for texts in listing.listed {
                let configuration = SwiftStatsConfiguration(
                    excluded: texts,
                    generated: texts.reversed(),
                    collectors: [:],
                    store: nil,
                    history: .standard,
                    signals: SignalThresholds(),
                    unusedKeys: [],
                    source: nil
                )

                let options = SwiftStatsCollector.options(configuration: configuration, metrics: metrics)

                #expect(Self.bytes(options) == Self.bytes([
                    "excluded: \(listing.first)", "excluded: \(listing.second)",
                    "generated: \(listing.first)", "generated: \(listing.second)",
                    "swiftlint ignores case statements: false",
                    "coupling platform table: fixture"
                ]))
            }
        }
    }

    @Test("SwiftEffectInference's universe goes by path in NFC bytes, and its options say so")
    func effectUniverse() {
        for listing in Self.listings {
            for texts in listing.listed {
                let files = texts.map { EffectHarness.parsed("", path: $0) }

                #expect(Self.bytes(EffectCollector.universe(files).map(\.path))
                    == Self.bytes([listing.first, listing.second]))
            }
        }
        #expect(EffectCollector.options.last == "universe: production files after exclusion, plugin targets excluded, "
            + "sorted by path in NFC, by its bytes")
    }

    @Test("the collector's run takes its files by path in NFC bytes, whichever order it is given them in")
    func effectRunOrder() throws {
        let maxPasses = StrictBodyInference.defaultMaxPasses
        for listing in Self.listings {
            let paths = [listing.first, listing.second].map { "Sources/Effects/\($0)" }
            let files = zip(EffectHarness.clockSources, paths).map { source, path in
                EffectHarness.parsed(source, path: path)
            }
            let records = EffectHarness.records(of: files)
            let inOrder = try EffectCollector.run(universe: files, records: records, maxPasses: maxPasses)
            let reversed = try EffectCollector.run(universe: files.reversed(), records: records, maxPasses: maxPasses)
            // Which file comes first shows in the refuted types.
            #expect(inOrder.summary.refutedTypes != reversed.summary.refutedTypes)
            for given in [files, files.reversed()] {
                let run = try EffectCollector.run(files: given, records: records)

                #expect(run.summary.refutedTypes == inOrder.summary.refutedTypes)
            }
        }
    }

    @Test("via keeps the first three reasons in NFC bytes")
    func viaReasons() {
        let all = NFCPairs.pairs.flatMap { [$0.first, $0.second] }
        for reasons in [all, all.reversed()] {
            // The cut drops the syllable's text, which `String <` puts
            // before the jamo.
            #expect(Self.bytes(StrictBodyInference.firstReasons(reasons)) == Self.bytes(Array(all.prefix(3))))
        }
    }

    @Test("Sitrep's longest type, import and conflicting name ties go by name in NFC bytes")
    func sitrepTies() {
        for listing in Self.listings {
            for texts in listing.listed {
                let files = texts.enumerated().map { offset, name in
                    SitrepFileFacts(
                        path: "S\(offset).swift",
                        newlineCount: 1,
                        nonEmptyLineCount: 1,
                        types: [
                            SitrepTypeFact(kind: "class", name: name, inheritance: ["UIView"], lineCount: 1),
                            SitrepTypeFact(kind: "class", name: name, inheritance: ["Base"], lineCount: 1)
                        ],
                        imports: [name]
                    )
                }

                let report = SitrepCounter.report(for: files)

                #expect(report.scanStats.longestType.map { Array($0.name.utf8) } == Array(listing.first.utf8))
                #expect(Self.bytes(report.imports.map(\.name)) == Self.bytes([listing.first, listing.second]))
                #expect(Self.bytes(SitrepCounter.namesWithConflictingParents(in: files))
                    == Self.bytes([listing.first, listing.second]))
            }
        }
    }
}
