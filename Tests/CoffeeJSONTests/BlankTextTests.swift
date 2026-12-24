import Foundation
import Testing
@testable import CoffeeJSON

/// Text a person reads is blank by one test, the schema's whitespace, wherever
/// this package shows it.
@Suite("Blank text states nothing")
struct BlankTextTests {
    private func recipe(_ members: String) throws -> ImportedRecipe {
        try decodeRecipe(#"""
            {"coffeejson":"1.2","recipes":[{"title":"x","coffee":{"value":15,"unit":"gram"},
              "water":{"value":250,"unit":"gram"},\#(members)}]}
            """#)
    }

    @Test("a blank brand, model or variant is not shown", arguments: [" ", "\\u3000", "\\uFEFF", "\\t"])
    func blankGearTextIsNotShown(_ blank: String) throws {
        #expect(try recipe(#""brewer":{"id":"acme-x","brand":"\#(blank)"}"#).brewerLabel == "acme-x")
        #expect(try recipe(#""brewer":{"id":"custom","brand":"\#(blank)","model":"\#(blank)"}"#).brewerLabel == nil)
        #expect(try recipe(#""brewer":{"id":"custom","brand":"\#(blank)","model":"Mill"}"#).brewerLabel == "Mill")
        #expect(try recipe(#""brewer":{"id":"hario-v60","variant":"\#(blank)"}"#).brewerLabel == "Hario V60")
        #expect(try recipe(#""brewer":{"id":"custom","label":"Bench dripper","variant":"\#(blank)"}"#).brewerLabel
            == "Bench dripper")
    }

    @Test("a label that is not blank stays as written, and an id is never trimmed")
    func textThatIsNotBlankStays() throws {
        let r = try recipe(#""brewer":{"id":"custom","label":" Bench dripper "},"bean_ref":" lot 7 ""#)
        #expect(r.brewerLabel == " Bench dripper ")
        #expect(r.beanRef == " lot 7 ")
    }

    private static let blanks = ["", " ", "\\u3000", "\\uFEFF", "\\t"]

    @Test("a recipe's blank text is absent, and one that is not blank keeps its spaces", arguments: blanks)
    func aRecipesBlankTextIsAbsent(_ blank: String) throws {
        func read(_ text: String) throws -> ImportedRecipe {
            try recipe(#"""
                "notes":"\#(text)","description":"\#(text)",
                "author":{"name":"Ato Ayana","role":"\#(text)"},
                "filter":{"material":"paper","label":"\#(text)"},
                "brewer":{"id":"hario-v60","brand":"\#(text)","model":"\#(text)","variant":"\#(text)","label":"\#(text)"},
                "basket":{"id":"custom","label":"\#(text)"},
                "grind":{"grinder":{"id":"custom","brand":"\#(text)"},"setting":"\#(text)"},
                "steps":[{"kind":"stir","label":"\#(text)","instruction":"\#(text)"}],
                "additions":[{"type":"ice","note":"\#(text)"}]
                """#)
        }
        let r = try read(blank)
        #expect(r.notes == nil)
        #expect(r.description == nil)
        #expect(r.author == ImportedParty(name: "Ato Ayana"))
        #expect(r.filter == Filter(material: "paper"))
        #expect(r.brewer == Gear(id: "hario-v60"))
        #expect(r.basket == Gear(id: "custom"))
        #expect(r.grinder == Gear(id: "custom"))
        #expect(r.grindSetting == nil)
        #expect(r.grindDescription == nil)
        #expect(r.readOnlySteps == [ImportedReadOnlyStep(kind: "stir")])
        #expect(r.additions == [Addition(type: "ice")])

        let spaced = try read(" a ")
        #expect(spaced.notes == " a ")
        #expect(spaced.description == " a ")
        #expect(spaced.author?.role == " a ")
        #expect(spaced.filter?.label == " a ")
        #expect(spaced.brewer == Gear(id: "hario-v60", brand: " a ", model: " a ", variant: " a ", label: " a "))
        #expect(spaced.grindSetting == " a ")
        #expect(spaced.additions == [Addition(type: "ice", note: " a ")])
    }

    @Test("an addition whose type is blank is kept, with an empty type", arguments: blanks)
    func anAdditionWithABlankTypeIsKept(_ blank: String) throws {
        let r = try recipe(#""additions":[{"type":"\#(blank)","amount":{"value":80,"unit":"gram"},"note":"cubes"}]"#)
        #expect(r.additions == [Addition(type: "", amount: .grams(80), note: "cubes")])
    }

    @Test("a bean's blank text is absent, a list drops its blank entries, and other text keeps its spaces",
          arguments: blanks)
    func aBeansBlankTextIsAbsent(_ blank: String) throws {
        func read(_ text: String) throws -> ImportedBean {
            try decodeBean(#"""
                {"coffeejson":"1.0","beans":[{"id":" lot 7 ","name":"\#(text)","description":"\#(text)",
                  "drying_method":"\#(text)","production_roaster":"\#(text)",
                  "varietals":["\#(text)","74110"],"roaster_notes":["\#(text)","Bergamot"],
                  "certifications":["\#(text)","organic"],"roaster":{"name":"Example","role":"\#(text)"},
                  "origin":{"items":[{"name":"\#(text)","country":"ET","region":"\#(text)","harvest_time":"\#(text)",
                    "varietals":["\#(text)","74112"],"producers":[{"name":"\#(text)"},{"name":"Ato Ayana","role":"\#(text)"}]}]}}]}
                """#)
        }
        var bean = try read(blank)
        bean.rawJSON = nil
        #expect(bean == ImportedBean(
            id: " lot 7 ", roaster: ImportedParty(name: "Example"),
            origin: ImportedOrigin(items: [ImportedOriginItem(
                country: "ET", producers: [ImportedParty(name: "Ato Ayana")], varietals: ["74112"])]),
            varietals: ["74110"], certifications: ["organic"], roasterNotes: ["Bergamot"]))

        let spaced = try read(" a ")
        #expect(spaced.name == " a ")
        #expect(spaced.description == " a ")
        #expect(spaced.dryingMethod == " a ")
        #expect(spaced.productionRoaster == " a ")
        #expect(spaced.varietals == [" a ", "74110"])
        #expect(spaced.roasterNotes == [" a ", "Bergamot"])
        #expect(spaced.certifications == [" a ", "organic"])
        #expect(spaced.origin?.items.first?.name == " a ")
        #expect(spaced.origin?.items.first?.region == " a ")
        #expect(spaced.origin?.items.first?.harvestTime == " a ")
        #expect(spaced.origin?.items.first?.varietals == [" a ", "74112"])
    }

    @Test("a tasting's and a generator's blank text is absent", arguments: blanks)
    func aTastingsAndAGeneratorsBlankTextIsAbsent(_ blank: String) throws {
        func read(generator: String) throws -> ImportedDocument {
            try decodeDocument(#"""
                {"coffeejson":"1.0","generator":\#(generator),"beans":[{"name":"Guji"}],
                 "tastings":[{"rating":4,"note":"\#(blank)","descriptors":["\#(blank)"," Bergamot "]}]}
                """#)
        }
        let document = try read(generator: #"{"name":"ExampleBrewApp","version":"\#(blank)"}"#)
        #expect(document.tastings == [ImportedTasting(rating: 4, descriptors: [" Bergamot "])])
        #expect(document.generator == Generator(name: "ExampleBrewApp"))
        #expect(try read(generator: #"{"name":"\#(blank)","version":"2.3.0"}"#).generator == nil)
    }

    @Test("blank text stays in the wire types and the carried bytes, so sharing again loses nothing")
    func blankTextStaysOnTheWire() throws {
        let bean = try JSONDecoder().decode(Bean.self, from: Data(#"{"name":" ","roaster_notes":[" "]}"#.utf8))
        #expect(bean == Bean(name: " ", roasterNotes: [" "]))
        let raw = try #require(try recipe(#""notes":" ""#).rawJSON)
        #expect((try JSONSerialization.jsonObject(with: raw) as? [String: Any])?["notes"] as? String == " ")
    }

    @Test("a timed pour's blank label is no label, and one that is not blank stays as written",
          arguments: [(" ", nil as String?), ("\\uFEFF", nil), (" Bloom ", " Bloom ")])
    func aPoursBlankLabelIsNone(_ testCase: (written: String, read: String?)) throws {
        let r = try recipe(#""steps":[{"at_s":0,"to_water":{"value":50,"unit":"gram"},"label":"\#(testCase.written)"}]"#)
        #expect(r.pourSteps.first?.label == testCase.read)
    }
}
