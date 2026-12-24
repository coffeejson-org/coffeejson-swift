import Testing
import Foundation
import CoffeeJSON
import CoffeeJSONSchemaTesting

/// Every Swift sample the README prints, compiled and run. A sample that cannot
/// compile teaches a stranger a call that does not exist, and a README is the
/// one place nothing else catches that. Manifest fragments are the exception:
/// `.package`, `.product` and `.testTarget` are `Package.swift` syntax and
/// cannot run in a test.
///
/// A plain import, like the sample a reader writes.
@Suite("README samples")
struct ReadmeSamplesTests {
    /// The document behind "A scanned link, end to end".
    private static let source = CoffeeJSON.Document(
        version: "1.0",
        beans: [CoffeeJSON.Bean(id: "lot-1", name: "Nano Challa", roastDate: "2026-06-20")],
        recipes: [CoffeeJSON.Recipe(
            title: "Tetsu Kasuya 4:6",
            method: "pour_over",
            coffee: .grams(20),
            water: .grams(300),
            steps: [CoffeeJSON.Step(atSeconds: 0, toWater: .grams(60)),
                    CoffeeJSON.Step(atSeconds: 45, toWater: .grams(120))],
            beanRef: "lot-1")])

    @Test("a scanned link decodes into the fields the sample prints")
    func scannedLinkEndToEnd() throws {
        let scannedText = try CoffeeJSON.ShareLink.shareURL(
            for: Self.source, host: "apps.example").absoluteString

        let imported = try CoffeeJSON.ShareLink.importDocument(fromScanned: scannedText)
        let recipe = try #require(imported.recipes.first)

        #expect(recipe.title == "Tetsu Kasuya 4:6")
        #expect(recipe.methodSlug == "pour_over")
        #expect(recipe.coffeeGrams == 20)
        #expect(recipe.waterNominalGrams == 300)
        #expect(recipe.ratio == 15)
        #expect(recipe.pourSteps.map(\.atSeconds) == [0, 45])
        #expect(recipe.pourSteps.map(\.cumulativeWater) == [.grams(60), .grams(120)])
    }

    @Test("the skipped-recipe sample prints the place and the reason")
    func skippedRecipeSample() throws {
        let data = Data(#"""
        {"coffeejson":"1.4","recipes":[{"title":"No dose","water":{"value":250,"unit":"gram"}},
          {"title":"V60","coffee":{"value":15,"unit":"gram"},"water":{"value":250,"unit":"gram"}}]}
        """#.utf8)
        let imported = try Codec.decodeDocument(data)
        var printed: [String] = []
        for skipped in imported.skippedRecipes {
            printed.append("\(skipped.index) \(skipped.reason)")
        }
        #expect(printed == [#"0 validation(CoffeeJSON.ImportError.Validation.missingRequiredField("coffee"))"#])
        #expect(imported.recipes.map(\.title) == ["V60"])
    }

    @Test("an import failure names its kind, and a validation fault names none")
    func failureKinds() {
        let thrown = #expect(throws: ImportError.self) {
            try CoffeeJSON.ShareLink.importDocument(fromScanned: "not a url at all")
        }
        #expect(thrown?.kind?.rawValue == "not_a_url")
        #expect(ImportError.validation(.missingRequiredField("title")).kind == nil)
    }

    @Test("the dated-field sample reads a day and crosses to an instant and back")
    func calendarDaySample() throws {
        let bean = try #require(
            try CoffeeJSON.Codec.decodeDocument(
                CoffeeJSON.Codec.encode(Self.source)).beans.first)
        let pickedDate = Date(timeIntervalSince1970: 1_781_000_000)

        #expect(bean.roastDate?.iso8601 == "2026-06-20")
        #expect(bean.roastDate?.date(in: .current) != nil)
        #expect(CalendarDay(pickedDate, in: .current) != nil)
        #expect(CalendarDay(year: 2026, month: 6, day: 20)?.iso8601 == "2026-06-20")
    }

    @Test("the gear sample hands over the family and its variant")
    func gearSample() throws {
        let recipe = try #require(try CoffeeJSON.Codec.decodeDocument(Data(#"""
        {"coffeejson":"1.1","recipes":[{"title":"V60","coffee":{"value":15,"unit":"gram"},
          "water":{"value":250,"unit":"gram"},"brewer":{"id":"hario-v60","variant":"02"}}]}
        """#.utf8)).recipes.first)

        #expect(recipe.brewer?.id == "hario-v60")
        #expect(recipe.brewer?.variant == "02")
        #expect(recipe.brewerLabel == "Hario V60 02")
    }

    @Test("the translation sample pairs wording with steps")
    func localizationSample() throws {
        let bytes = Data(#"""
        {"coffeejson":"1.0","recipes":[{"title":"V60","coffee":{"value":15,"unit":"gram"},
          "water":{"value":250,"unit":"gram"},
          "steps":[{"at_s":0,"to_water":{"value":50,"unit":"gram"}},
                   {"at_s":30,"to_water":{"value":250,"unit":"gram"}}],
          "localizations":{"en":{"steps":[{"instruction":"Bloom"},{"instruction":"Pour"}]}}}]}
        """#.utf8)

        let recipe = try JSONDecoder().decode(Document.self, from: bytes).recipes?.first
        let english = recipe?.localizations?["en"]

        #expect(english?.steps(pairedWith: recipe?.steps)?[1].instruction == "Pour")
    }

    @Test("the typed-view sample reads a token and a list of them")
    func tokenViewSample() throws {
        let recipe = CoffeeJSON.Recipe(title: "V60", method: "pour_over")
        let bean = CoffeeJSON.Bean(name: "Nano Challa", process: ["anaerobic", "koji_natural"])

        #expect(recipe.method.flatMap(KnownBrewMethod.init(rawValue:)) == .pourOver)
        #expect(bean.process?.map(KnownProcess.init(rawValue:)) == [.anaerobic, nil])
    }

    /// The carry-raw sample's conformer, verbatim.
    private struct StoredRecipe: RecipeConvertible {
        var title: String
        var grams: Double
        var rawJSON: Data?
        var isEditable: Bool

        var wireRecipe: Recipe { Recipe(title: title, coffee: .grams(grams), water: .grams(250)) }
        var carriedRecipeJSON: Data? { rawJSON }
        // Per instance: a row the user never edited owns nothing and emits its raw.
        var ownedRecipeKeys: Set<Recipe.WireKey> { isEditable ? [.title, .coffee] : [] }
    }

    @Test("the carry-raw sample encodes and then builds a link")
    func carryRawSample() throws {
        let rows = [StoredRecipe(
            title: "Edited", grams: 18,
            rawJSON: Data(#"""
                {"title":"Original","coffee":{"value":15,"unit":"gram"},
                 "water":{"value":250,"unit":"gram"},
                 "notes":"a field the model never modeled"}
                """#.utf8),
            isEditable: true)]

        let bytes = try Codec.encode(recipes: rows)      // beans: and tastings: too
        let url = try ShareLink.shareURL(forEncodedDocument: bytes, host: "apps.example")

        let round = try ShareLink.importDocument(from: url)
        #expect(round.recipes.first?.title == "Edited")
        #expect(round.recipes.first?.coffeeGrams == 18)   // owned: the typed value wins
        #expect(round.recipes.first?.waterNominalGrams == 250)   // unowned: the raw rides out
        let raw = try #require(round.recipes.first?.rawJSON)
        let object = try #require(try JSONSerialization.jsonObject(with: raw) as? [String: Any])
        #expect(object["notes"] as? String == "a field the model never modeled")
    }

    /// The change-one-value sample's two conformers, verbatim.
    private struct NewDose: RecipeConvertible {
        let grams: Double
        let carriedRecipeJSON: Data?
        var wireRecipe: Recipe { Recipe(coffee: .grams(grams)) }
        var ownedRecipeKeys: Set<Recipe.WireKey> { [.coffee] }
    }
    private struct Unchanged: BeanConvertible {
        let carriedBeanJSON: Data?
        var wireBean: Bean { Bean() }
        var ownedBeanKeys: Set<Bean.WireKey> { [] }
    }

    @Test("the change-one-value sample changes the dose and nothing else", arguments: [
        #""water":{"value":300,"unit":"gram"}"#,
        #""ratio":15"#,
        #""water":{"value":300,"unit":"gram"},"ratio":15"#,
    ])
    func changeOneValueSample(water: String) throws {
        func document(dose: Int) -> Data {
            Data(#"""
            {"coffeejson":"1.4",
             "beans":[{"name":"Nano Challa","from_a_later_minor":1}],
             "recipes":[{"title":"V60","coffee":{"value":\#(dose),"unit":"gram"},\#(water),
               "grind":{"grinder":{"id":"comandante-c40"}},"from_a_later_minor":1}]}
            """#.utf8)
        }
        let scannedText = try ShareLink.shareURL(
            forEncodedDocument: document(dose: 20), host: "apps.example").absoluteString

        let imported = try CoffeeJSON.ShareLink.importDocument(fromScanned: scannedText)
        let bytes = try Codec.encode(
            beans: imported.beans.map { Unchanged(carriedBeanJSON: $0.rawJSON) },
            recipes: imported.recipes.map { NewDose(grams: 18, carriedRecipeJSON: $0.rawJSON) })
        let url = try CoffeeJSON.ShareLink.shareURL(forEncodedDocument: bytes, host: "yourapp.example")

        let shared = try #require(ShareLink.payloadBytes(from: url))
        let after = try #require(try JSONSerialization.jsonObject(with: shared) as? NSDictionary)
        let expected = try #require(
            try JSONSerialization.jsonObject(with: document(dose: 18)) as? NSDictionary)
        #expect(after == expected)
    }

    @Test("what this package emits conforms", .enabled(if: SchemaSource.isAvailable))
    func emitConforms() throws {
        let bytes = try Codec.encode(Self.source)
        let validator = SchemaValidator(schema: try #require(SchemaSource.root))
        #expect(validator.validate(try JSONSerialization.jsonObject(with: bytes)).isEmpty)
    }

    @Test("the validator implements every keyword the schema uses",
          .enabled(if: SchemaSource.isAvailable))
    func subsetIsComplete() throws {
        #expect(SchemaValidator.unimplementedKeywords(in: try #require(SchemaSource.root)).isEmpty)
    }
}
