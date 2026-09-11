import Testing
import Foundation
@testable import CoffeeJSON
import CoffeeJSONSchemaTesting

/// A registry id names a product family, and `variant` names one member of it.
@Suite("Gear")
struct GearTests {
    static let variantFixturePath = "fixtures/valid/gear-variant.json"

    @Test("a gear variant is read off the wire and emitted back")
    func variantRoundTrips() throws {
        let document = try decodeWireDocument(#"{"coffeejson":"1.0","recipes":[{"title":"V60","brewer":{"id":"hario-v60","variant":"02"}}]}"#)
        let brewer = try #require(document.recipes?.first?.brewer)
        #expect(brewer == Gear(id: "hario-v60", variant: "02"))

        let emitted = try JSONEncoder().encode(brewer)
        let object = try #require(try JSONSerialization.jsonObject(with: emitted) as? [String: Any])
        #expect(object as? [String: String] == ["id": "hario-v60", "variant": "02"])
    }

    @Test("the spec's gear-variant fixture keeps every variant",
          .enabled(if: SchemaSource.file(at: GearTests.variantFixturePath) != nil))
    func variantFixture() throws {
        let url = try #require(SchemaSource.file(at: Self.variantFixturePath))
        let document = try JSONDecoder().decode(Document.self, from: Data(contentsOf: url))
        let recipe = try #require(document.recipes?.first)
        #expect(recipe.brewer == Gear(id: "hario-v60", variant: "02"))
        #expect(recipe.basket == Gear(id: "vst-precision", variant: "18 g"))
        #expect(recipe.grind?.grinder == Gear(id: "varia-vs3", variant: "Gen 2"))
    }

    @Test("registered gear with no display string still reaches the import as its id")
    func registeredGearReachesTheImport() throws {
        let r = try decodeRecipe(#"""
        {"coffeejson":"1.0","recipes":[{"title":"V60","coffee":{"value":20,"unit":"gram"},"water":{"value":300,"unit":"gram"},
          "brewer":{"id":"hario-v60","variant":"02"},"grind":{"grinder":{"id":"varia-vs3","variant":"Gen 2"},"setting":"4.5"}}]}
        """#)
        #expect(r.brewer == Gear(id: "hario-v60", variant: "02"))
        #expect(r.grinder == Gear(id: "varia-vs3", variant: "Gen 2"))
        // The package has no registry, so it has no name for a known id.
        #expect(r.brewerLabel == nil)
        #expect(r.grindDescription == "4.5")
    }

    @Test("a stated label is shown verbatim, and only brand and model carry the variant")
    func fallbackLabelCarriesVariant() throws {
        let r = try decodeRecipe(#"""
        {"coffeejson":"1.0","recipes":[{"title":"x","coffee":{"value":15,"unit":"gram"},"water":{"value":250,"unit":"gram"},
          "brewer":{"id":"custom","label":"Bench dripper","variant":"185"},
          "grind":{"grinder":{"id":"custom","brand":"Acme","model":"Mill","variant":"Gen 2"},"setting":"12"}}]}
        """#)
        #expect(r.brewerLabel == "Bench dripper")
        #expect(r.grindDescription == "Acme Mill Gen 2, 12")
    }

    @Test("a source's own label that already names the variant is not doubled")
    func sourceLabelIsVerbatim() throws {
        // Two corpus documents have this shape. The label already contains "01".
        let r = try decodeRecipe(#"""
        {"coffeejson":"1.0","recipes":[{"title":"x","coffee":{"value":13,"unit":"gram"},"water":{"value":225,"unit":"gram"},
          "brewer":{"id":"hario-v60","variant":"01","label":"ドリッパー01（V60）"}}]}
        """#)
        #expect(r.brewerLabel == "ドリッパー01（V60）")
        #expect(r.brewer == Gear(id: "hario-v60", variant: "01", label: "ドリッパー01（V60）"))
    }
}
