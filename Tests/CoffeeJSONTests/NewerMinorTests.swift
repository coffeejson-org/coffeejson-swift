import Testing
import Foundation
@testable import CoffeeJSON
import CoffeeJSONSchemaTesting

/// A document that declares a minor this build does not know. The spec's
/// conformant consumer neither rejects it nor drops what it does model.
@Suite("Documents from a newer minor")
struct NewerMinorTests {
    private static func fixture(_ name: String) throws -> String {
        let url = try #require(SchemaSource.file(at: "fixtures/valid/\(name).json"))
        return try String(contentsOf: url, encoding: .utf8)
    }

    private static func declaring(_ minor: String, in json: String) throws -> Data {
        let stamped = json.replacingOccurrences(of: #""coffeejson": "1.0""#, with: #""coffeejson": "\#(minor)""#)
        try #require(stamped != json, "the fixture states 1.0 in the shape this helper rewrites")
        return Data(stamped.utf8)
    }

    /// The imported view with the verbatim bytes removed, so a document and its
    /// re-emit compare on what the package models.
    private static func modeled(_ document: ImportedDocument) -> ImportedDocument {
        var document = document
        document.beans = document.beans.map { var b = $0; b.rawJSON = nil; return b }
        document.recipes = document.recipes.map { var r = $0; r.rawJSON = nil; return r }
        return document
    }

    @Test("a valid fixture stamped 1.4 imports exactly as it does at 1.0",
          .enabled(if: SchemaSource.file(at: "fixtures/valid/full-bean-and-recipe.json") != nil))
    func fixtureAtNewerMinor() throws {
        let original = try Self.fixture("full-bean-and-recipe")
        let baseline = try Codec.decodeDocument(Data(original.utf8))
        let newer = try Codec.decodeDocument(try Self.declaring("1.4", in: original))
        #expect(newer == baseline)
        #expect(!newer.beans.isEmpty && !newer.recipes.isEmpty)
    }

    /// The imported view as an encode leaves it: registered gear gains the
    /// registry's label where the document stated none.
    private static func labeled(_ document: ImportedDocument) -> ImportedDocument {
        let labels = GearLabels.forLanguage()
        func label(_ gear: Gear?) -> Gear? {
            guard var gear, gear.label == nil, let id = gear.id, let name = labels[id] else { return gear }
            gear.label = name
            return gear
        }
        var document = document
        document.recipes = document.recipes.map {
            var r = $0
            r.brewer = label(r.brewer)
            r.basket = label(r.basket)
            r.grinder = label(r.grinder)
            return r
        }
        return document
    }

    @Test("a valid fixture stamped 1.4 survives an encode and a second decode",
          .enabled(if: SchemaSource.file(at: "fixtures/valid/full-bean-and-recipe.json") != nil))
    func fixtureAtNewerMinorRoundTrips() throws {
        let data = try Self.declaring("1.4", in: try Self.fixture("full-bean-and-recipe"))
        let first = try Codec.decodeDocument(data)
        let wire = try JSONDecoder().decode(Document.self, from: data)
        let emitted = try Codec.encode(wire)
        let second = try Codec.decodeDocument(emitted)
        #expect(Self.modeled(second) == Self.labeled(Self.modeled(first)))
    }

    @Test("a bag fixture stamped 1.4 imports with its form and origin",
          .enabled(if: SchemaSource.file(at: "fixtures/valid/form-drip-bag.json") != nil))
    func bagFixtureAtNewerMinor() throws {
        let document = try Codec.decodeDocument(
            try Self.declaring("1.4", in: try Self.fixture("form-drip-bag")))
        let bean = try #require(document.beans.first)
        #expect(bean.name == "Nano Challa")
        #expect(bean.form == "drip_bag")
        #expect(bean.roastLevel == "light_medium")
        #expect(bean.origin?.items.first?.country == "ET")
        #expect(bean.origin?.items.first?.altitude?.minMeters == 1900)
    }

    private static let future = """
    { "coffeejson": "1.99",
      "future_envelope_member": { "anything": [1, 2, 3] },
      "beans": [ { "name": "Future Lot", "roast_level": "light",
                   "future_bean_member": "kept in the raw bytes" } ],
      "recipes": [ { "title": "Future V60",
                     "coffee": { "value": 15, "unit": "gram" },
                     "water": { "value": 250, "unit": "gram" },
                     "future_recipe_member": { "nested": { "deeper": true } },
                     "steps": [ { "at_s": 0, "to_water": { "value": 60, "unit": "gram" },
                                  "future_step_member": 7 } ] } ] }
    """

    @Test("a 1.99 document with unknown members at every depth imports what the package models")
    func unknownMembersIgnored() throws {
        let document = try decodeDocument(Self.future)
        let bean = try #require(document.beans.first)
        #expect(bean.name == "Future Lot")
        #expect(bean.roastLevel == "light")
        let recipe = try #require(document.recipes.first)
        #expect(recipe.title == "Future V60")
        #expect(recipe.pourSteps.map(\.cumulativeWater) == [.grams(60)])
    }

    @Test("a 1.99 document's unknown members stay in each collection's verbatim bytes")
    func unknownMembersKeptVerbatim() throws {
        let document = try decodeDocument(Self.future)
        let bean = try #require(document.beans.first?.rawJSON)
        let recipe = try #require(document.recipes.first?.rawJSON)
        let beanObject = try #require(try JSONSerialization.jsonObject(with: bean) as? [String: Any])
        let recipeObject = try #require(try JSONSerialization.jsonObject(with: recipe) as? [String: Any])
        #expect(beanObject["future_bean_member"] as? String == "kept in the raw bytes")
        #expect(recipeObject["future_recipe_member"] != nil)
    }

    @Test("a 1.99 document re-emitted by this build reads back with the same modeled content")
    func newerMinorEncodeRoundTrip() throws {
        let data = Data(Self.future.utf8)
        let first = try Codec.decodeDocument(data)
        let emitted = try Codec.encode(try JSONDecoder().decode(Document.self, from: data))
        let second = try Codec.decodeDocument(emitted)
        #expect(Self.modeled(second) == Self.modeled(first))
    }
}
