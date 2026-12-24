import Foundation
import Testing
import CoffeeJSONSchemaTesting
@testable import CoffeeJSON

@Suite("Reference index")
struct ReferenceIndexTests {
    /// The rule as the specification words it, kept apart from the package's own
    /// lookups so neither can drift with the other.
    private static func linear(_ ids: [String?], _ ref: String?) -> Int? {
        guard let ref else { return nil }
        let hits = ids.indices.filter { ids[$0].map { Array($0.utf8) } == Array(ref.utf8) }
        return hits.count == 1 ? hits[0] : nil
    }

    private static func bean(_ id: String?, _ position: Int) throws -> ImportedBean {
        Codec.importedBean(from: Bean(id: id, name: "\(position)"))
    }

    private static func expectAgreement(ids: [String?], refs: [String?]) throws {
        let beans = try ids.enumerated().map { try bean($1, $0) }
        let index = ReferenceIndex(beans)
        for ref in refs {
            let want = linear(ids, ref).map { "\($0)" }
            #expect(index.referenced(by: ref)?.name == want)
            #expect(beans.referenced(by: ref)?.name == want)
        }
    }

    @Test("an id in another normalization form is another id")
    func normalizationForms() throws {
        let composed = "caf\u{00E9}", decomposed = "cafe\u{0301}"
        #expect(composed == decomposed)   // canonically equal, so a String key would link them
        try Self.expectAgreement(ids: [composed], refs: [composed, decomposed])
        try Self.expectAgreement(ids: [composed, decomposed], refs: [composed, decomposed])
        #expect(ReferenceIndex([try Self.bean(composed, 0)]).referenced(by: decomposed) == nil)
    }

    @Test("an id two elements carry, or three, names none of them")
    func duplicates() throws {
        try Self.expectAgreement(ids: ["a", "b", "a"], refs: ["a", "b"])
        try Self.expectAgreement(ids: ["a", "a", "a"], refs: ["a"])
        #expect(ReferenceIndex([try Self.bean("a", 0), try Self.bean("a", 1), try Self.bean("a", 2)])
            .referenced(by: "a") == nil)
    }

    @Test("generated collections with missing, empty, repeated and unmatched ids agree with the rule")
    func generated() throws {
        var random = SplitMix64(state: 20_261_211)
        let pool: [String?] = [
            nil, "", " ", "a", "A", "a ", "caf\u{00E9}", "cafe\u{0301}", "\u{212B}", "\u{00C5}",
            "bean-1", "bean-10", "\u{1F1EF}\u{1F1F5}", "custom",
        ]
        for _ in 0..<500 {
            let ids = (0..<Int.random(in: 0...12, using: &random)).map { _ in pool.randomElement(using: &random)! }
            try Self.expectAgreement(ids: ids, refs: pool)
        }
    }

    private static let corpus: [URL] = ["recipes", "fixtures/valid"].flatMap { path -> [URL] in
        guard let directory = SchemaSource.file(at: path),
              let files = try? FileManager.default.contentsOfDirectory(
                  at: directory, includingPropertiesForKeys: nil) else { return [] }
        return files.filter { $0.pathExtension == "json" && $0.lastPathComponent != "catalog.json" }
    }

    @Test("every tasting of the published documents decodes as the rule alone would decode it",
          .enabled(if: !corpus.isEmpty))
    func corpusAgrees() throws {
        var compared = 0
        for file in Self.corpus {
            let data = try Data(contentsOf: file)
            guard let document = try? Codec.decodeDocument(data) else { continue }
            let wire = try JSONDecoder().decode(Document.self, from: data).tastings ?? []
            #expect(document.tastings.count == wire.count)
            for (tasting, imported) in zip(wire, document.tastings) {
                let named = Self.linear(document.recipes.map(\.id), tasting.recipeRef)
                let alone = named.map { [document.recipes[$0]] } ?? []
                #expect(imported == Codec.importedTasting(
                    from: tasting, statesYield: tasting.measured?.yield != nil, recipes: ReferenceIndex(alone)))
                compared += 1
            }
        }
        #expect(compared > 0)
    }

    /// A ratio and not a time, so the machine's load cancels out. It is under 8
    /// with the index, and over 130 when each tasting scans every recipe.
    @Test("a library's tastings cost about what reading them costs")
    func libraryScale() throws {
        let (beans, recipes, tastings) = (200, 1_000, 2_000)
        let data = Data("""
        {"coffeejson":"1.0",
         "beans":[\((0..<beans).map { #"{"id":"bean-\#($0)","name":"B"}"# }.joined(separator: ","))],
         "recipes":[\((0..<recipes).map { #"{"id":"recipe-\#($0)","title":"T","coffee":{"value":15,"unit":"gram"},"water":{"value":250,"unit":"gram"},"yield":{"value":220,"unit":"gram"},"bean_ref":"bean-\#($0 % beans)"}"# }.joined(separator: ","))],
         "tastings":[\((0..<tastings).map { #"{"id":"tasting-\#($0)","recipe_ref":"recipe-\#($0 % recipes)","measured":{"tds":1.5}}"# }.joined(separator: ","))]}
        """.utf8)
        func fastest(_ work: () throws -> Void) rethrows -> Duration {
            let clock = ContinuousClock()
            return try (0..<3).map { _ in try clock.measure(work) }.min()!
        }
        let typed = try fastest { _ = try JSONDecoder().decode(Document.self, from: data) }
        let whole = try fastest { _ = try Codec.decodeDocument(data) }
        #expect(whole / typed < 40)
        let document = try Codec.decodeDocument(data)
        #expect(document.tastings.allSatisfy { $0.extractionYieldPercent == 22 })
    }
}

/// Seeded, so a failure is the same failure on the next run.
private struct SplitMix64: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
