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
        let document = try decodeWireDocument(#"{"coffeejson":"1.1","recipes":[{"title":"V60","brewer":{"id":"hario-v60","variant":"02"}}]}"#)
        let brewer = try #require(document.recipes?.first?.brewer)
        #expect(brewer == Gear(id: "hario-v60", variant: "02"))

        let emitted = try JSONEncoder().encode(brewer)
        let object = try #require(try JSONSerialization.jsonObject(with: emitted) as? [String: Any])
        #expect(object as? [String: String] == ["id": "hario-v60", "variant": "02"])
    }

    @Test("a document understating its version still yields the variant")
    func variantOnAnUnderstatedVersion() throws {
        // `variant` arrived in 1.1, so a 1.0 stamp here is wrong at the source. A
        // consumer is lenient about the stamp and reads the member anyway.
        let document = try decodeWireDocument(#"{"coffeejson":"1.0","recipes":[{"title":"V60","brewer":{"id":"hario-v60","variant":"02"}}]}"#)
        #expect(document.recipes?.first?.brewer?.variant == "02")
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

    @Test("registered gear resolves to the registry's label, with the variant beside it")
    func registeredGearResolvesItsLabel() throws {
        let r = try decodeRecipe(#"""
        {"coffeejson":"1.1","recipes":[{"title":"V60","coffee":{"value":20,"unit":"gram"},"water":{"value":300,"unit":"gram"},
          "brewer":{"id":"hario-v60","variant":"02"},"grind":{"grinder":{"id":"varia-vs3","variant":"Gen 2"},"setting":"4.5"}}]}
        """#)
        #expect(r.brewer == Gear(id: "hario-v60", variant: "02"))
        #expect(r.grinder == Gear(id: "varia-vs3", variant: "Gen 2"))
        #expect(r.brewerLabel == "Hario V60 02")
        #expect(r.grindDescription == "Varia VS3 Gen 2, 4.5")
    }

    @Test("a stated label takes the variant only when it does not name it")
    func fallbackLabelCarriesVariant() throws {
        let r = try decodeRecipe(#"""
        {"coffeejson":"1.0","recipes":[{"title":"x","coffee":{"value":15,"unit":"gram"},"water":{"value":250,"unit":"gram"},
          "brewer":{"id":"custom","label":"Bench dripper","variant":"185"},
          "grind":{"grinder":{"id":"custom","brand":"Acme","model":"Mill","variant":"Gen 2"},"setting":"12"}}]}
        """#)
        #expect(r.brewerLabel == "Bench dripper 185")
        #expect(r.grindDescription == "Acme Mill Gen 2, 12")
    }

    @Test("a stated label that already names the variant is not doubled")
    func statedLabelIsNotDoubled() throws {
        let r = try decodeRecipe(#"""
        {"coffeejson":"1.1","recipes":[{"title":"x","coffee":{"value":15,"unit":"gram"},"water":{"value":250,"unit":"gram"},
          "brewer":{"id":"custom","label":"Hario V60 02","variant":"02"}}]}
        """#)
        #expect(r.brewerLabel == "Hario V60 02")
    }

    @Test("a known id takes the registry's label over the producer's own")
    func registryLabelWinsForAKnownId() throws {
        // Two corpus documents state a label beside a known id. The id is the wire
        // form and the label is what a person reads, so the consumer's own name
        // wins.
        let r = try decodeRecipe(#"""
        {"coffeejson":"1.1","recipes":[{"title":"x","coffee":{"value":13,"unit":"gram"},"water":{"value":225,"unit":"gram"},
          "brewer":{"id":"hario-v60","variant":"01","label":"ドリッパー01（V60）"}}]}
        """#)
        #expect(r.brewerLabel == "Hario V60 01")
        #expect(r.brewer == Gear(id: "hario-v60", variant: "01", label: "ドリッパー01（V60）"))
    }

    @Test("an unrecognized id falls back to the id itself")
    func unrecognizedIdFallsBackToTheId() throws {
        let r = try decodeRecipe(#"""
        {"coffeejson":"1.1","recipes":[{"title":"x","coffee":{"value":15,"unit":"gram"},"water":{"value":250,"unit":"gram"},
          "brewer":{"id":"acme-x","variant":"Gen 2"},"grind":{"grinder":{"id":"acme-x"},"setting":"12"}}]}
        """#)
        #expect(r.brewerLabel == "acme-x Gen 2")
        #expect(r.grindDescription == "acme-x, 12")
    }

    @Test("an id that is no registry slug imports, and shows as the document wrote it")
    func idOutsideTheSlugGrammarImports() throws {
        let document = try Codec.decodeDocument(Data(#"""
        {"coffeejson":"1.3","recipes":[{"title":"x","brewer":{"id":"Hario V60"},
          "coffee":{"value":15,"unit":"gram"},"water":{"value":250,"unit":"gram"}}]}
        """#.utf8))
        #expect(document.recipes.first?.brewerLabel == "Hario V60")
    }

    @Test("an unrecognized id is the whole grind description when nothing else is stated")
    func unrecognizedIdAloneIsTheGrindDescription() throws {
        let r = try decodeRecipe(#"""
        {"coffeejson":"1.0","recipes":[{"title":"x","coffee":{"value":15,"unit":"gram"},"water":{"value":250,"unit":"gram"},
          "grind":{"grinder":{"id":"acme-x"}}}]}
        """#)
        #expect(r.grindDescription == "acme-x")
    }

    @Test("the variant is added only when the label does not name it, bounded by word")
    func variantMatchIsBounded() {
        // The `S` inside "Switch" is not the variant `S`.
        #expect(Gear(id: "custom", variant: "S", label: "Switch dripper")
            .displayLabel() == "Switch dripper S")
        #expect(Gear(id: "x-unknown", variant: "01", label: "ドリッパー01（V60）")
            .displayLabel() == "ドリッパー01（V60）")
        #expect(Gear(id: "custom", variant: "185", label: "Bench 185B")
            .displayLabel() == "Bench 185B 185")
    }

    @Test("`custom` is a sentinel, so it is never shown as a name")
    func customIsNeverAName() {
        #expect(Gear(id: "custom", variant: "02").displayLabel() == nil)
        #expect(Gear(id: "custom").displayLabel() == nil)
        // A blank label states nothing, so brand and model still answer.
        for blank in ["", " ", "\u{3000}\n"] {
            #expect(Gear(id: "custom", brand: "Acme", model: "Mill", label: blank)
                .displayLabel() == "Acme Mill")
            #expect(Gear(id: "custom", label: blank).displayLabel() == nil)
        }
        #expect(Gear(id: "not-registered", variant: "02").displayLabel() == "not-registered 02")
    }

    @Test("an encode fills a blank label beside a registry id, and keeps a stated one")
    func encodeFillsABlankLabel() throws {
        func written(_ label: String?) throws -> String? {
            let data = try Codec.encode(Document(version: "1.3", recipes: [Recipe(
                title: "V60", brewer: Gear(id: "hario-v60", label: label),
                coffee: .grams(15), water: .grams(250))]))
            return try decodeWireDocument(String(decoding: data, as: UTF8.self))
                .recipes?.first?.brewer?.label
        }
        for blank in [nil, "", " "] { #expect(try written(blank) == "Hario V60") }
        #expect(try written("ドリッパー") == "ドリッパー")
    }

    @Test("a consumer's own labels replace the registry's for a known id")
    func consumerLabelsOverrideTheRegistry() {
        let gear = Gear(id: "hario-v60", variant: "02")
        #expect(gear.displayLabel() == "Hario V60 02")
        #expect(gear.displayLabel(using: ["hario-v60": "ハリオ V60"]) == "ハリオ V60 02")
        // Labels that do not carry the id leave the gear with the id it stated.
        #expect(gear.displayLabel(using: [:]) == "hario-v60 02")
    }

    @Test("an encode writes the registry's label beside a registered id that states none")
    func encodeLabelsRegisteredGear() throws {
        let recipe = Recipe(
            title: "V60",
            brewer: Gear(id: "hario-v60", variant: "02"),
            grind: Grind(grinder: Gear(id: "custom", label: "Bench mill"), setting: "12"),
            basket: Gear(id: "vst-precision", label: "My basket"))
        let data = try Codec.encode(Document(version: Codec.currentVersion, recipes: [recipe]))
        let emitted = try #require(try JSONDecoder().decode(Document.self, from: data).recipes?.first)
        #expect(emitted.brewer == Gear(id: "hario-v60", variant: "02", label: "Hario V60"))
        #expect(emitted.basket == Gear(id: "vst-precision", label: "My basket"))
        #expect(emitted.grind?.grinder == Gear(id: "custom", label: "Bench mill"))

        let unregistered = Recipe(title: "x", brewer: Gear(id: "not-registered"))
        let other = try Codec.encode(Document(version: Codec.currentVersion, recipes: [unregistered]))
        #expect(try JSONDecoder().decode(Document.self, from: other).recipes?.first?.brewer
            == Gear(id: "not-registered"))
    }

    @Test("an alias resolves to the label of the id it names, and a tag narrows")
    func aliasesResolveAndTagsNarrow() {
        #expect(Gear(id: "sage-bambino").displayLabel() == "Breville Bambino")
        #expect(GearLabels.forLanguage("ja-JP") == GearLabels.forLanguage("ja"))
        #expect(GearLabels.forLanguage() == GearLabels.forLanguage("en"))
        #expect(GearLabels.forLanguage("fr") == GearLabels.forLanguage("en"))
    }

    @Test("a language tag shows the maker's own name where the registry has one, and the label elsewhere")
    func makerNamesForALanguage() {
        let ja = GearLabels.forLanguage("ja")
        #expect(ja["hario-v60"] == "V60透過ドリッパー")
        #expect(ja["hario-v60-switch"] == "浸漬式ドリッパー スイッチ")
        #expect(ja["comandante-c40"] == "Comandante C40")
        #expect(ja.count == GearLabels.forLanguage().count)

        #expect(Gear(id: "hario-v60", variant: "02").displayLabel(forLanguage: "ja-JP") == "V60透過ドリッパー 02")
        #expect(Gear(id: "hario-v60", variant: "02").displayLabel(forLanguage: "en") == "Hario V60 02")
        #expect(Gear(id: "hario-v60", label: "Hario V60").displayLabel(forLanguage: "ja") == "V60透過ドリッパー")
        #expect(Gear(id: "comandante-c40").displayLabel(forLanguage: "ja") == "Comandante C40")
    }

    @Test("gear the registry does not name falls back in order under a language tag")
    func unregisteredGearFallsBackUnderATag() {
        #expect(Gear(id: "custom", brand: "Acme", model: "Mill", label: "Bench mill")
            .displayLabel(forLanguage: "ja") == "Bench mill")
        #expect(Gear(id: "custom", brand: "Acme", model: "Mill").displayLabel(forLanguage: "ja") == "Acme Mill")
        #expect(Gear(id: "not-registered", variant: "02").displayLabel(forLanguage: "ja") == "not-registered 02")
        #expect(Gear(id: "custom").displayLabel(forLanguage: "ja") == nil)
    }

    @Test("an imported recipe composes its brewer and grind lines for a tag when drawn")
    func importedRecipeComposesForATag() throws {
        let r = try decodeRecipe(#"""
        {"coffeejson":"1.3","recipes":[{"title":"V60","coffee":{"value":20,"unit":"gram"},"water":{"value":300,"unit":"gram"},
          "brewer":{"id":"hario-v60","variant":"02"},"grind":{"grinder":{"id":"comandante-c40"},"setting":"22 clicks","microns_approx":700}}]}
        """#)
        #expect(r.grindSetting == "22 clicks")
        #expect(r.brewerLabel(forLanguage: "ja") == "V60透過ドリッパー 02")
        #expect(r.brewerLabel(forLanguage: nil) == "Hario V60 02")
        #expect(r.grindDescription(forLanguage: "ja") == "Comandante C40, 22 clicks (~700µm)")
        #expect(r.grindDescription(forLanguage: nil) == r.grindDescription)
    }

    @Test("with no tag, the composed lines equal the decoded ones for every valid fixture",
          .enabled(if: SchemaSource.file(at: "fixtures/valid") != nil))
    func noTagParityOverFixtures() throws {
        let dir = try #require(SchemaSource.file(at: "fixtures/valid"))
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path)
            .filter { $0.hasSuffix(".json") }
        var recipes = 0
        for file in files {
            guard let document = try? Codec.decodeDocument(Data(contentsOf: dir.appendingPathComponent(file)))
            else { continue }
            for recipe in document.recipes {
                recipes += 1
                #expect(recipe.brewerLabel(forLanguage: nil) == recipe.brewerLabel, "\(file)")
                #expect(recipe.grindDescription(forLanguage: nil) == recipe.grindDescription, "\(file)")
            }
        }
        #expect(recipes > 0)
    }
}
