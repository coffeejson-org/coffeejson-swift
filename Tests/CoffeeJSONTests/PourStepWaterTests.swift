import Foundation
import Testing
@testable import CoffeeJSON
import CoffeeJSONSchemaTesting

/// A pour step's water keeps the dimension the author stated it in. The format
/// defines no mass⇄volume conversion, so a step stated in milliliters is
/// scheduled as milliliters, never read as grams and never dropped.
@Suite("Pour step water")
struct PourStepWaterTests {
    private func recipe(steps: String) throws -> ImportedRecipe {
        let json = """
        {"coffeejson":"1.0","recipes":[{"title":"x","method":"pour_over",
         "coffee":{"value":13,"unit":"gram"},"water":{"value":225,"unit":"milliliter"},
         "steps":\(steps)}]}
        """
        let document = try Codec.decodeDocument(Data(json.utf8))
        return try #require(document.recipes.first)
    }

    @Test("a step stated in milliliters is scheduled in milliliters")
    func millilitersAreScheduled() throws {
        let r = try recipe(steps: #"""
        [{"at_s":0,"to_water":{"value":30,"unit":"milliliter"}},
         {"at_s":40,"to_water":{"value":120,"unit":"milliliter"}}]
        """#)
        #expect(r.pourSteps.map(\.atSeconds) == [0, 40])
        #expect(r.pourSteps.map(\.cumulativeWater) == [.milliliters(30), .milliliters(120)])
        #expect(r.readOnlySteps.isEmpty)
        #expect(!r.derivedQuantities.contains(.steps))
    }

    @Test("a milliliter window schedules on its midpoint and records the derivation")
    func millilitersWindowMidpoints() throws {
        let r = try recipe(steps: #"[{"at_s":0,"to_water":{"min":20,"max":40,"unit":"milliliter"}}]"#)
        #expect(r.pourSteps.map(\.cumulativeWater) == [.milliliters(30)])
        #expect(r.derivedQuantities.contains(.steps))
    }

    @Test("an ounce step is a mass, in canonical grams")
    func ouncesAreGrams() throws {
        let r = try recipe(steps: #"[{"at_s":0,"to_water":{"value":1,"unit":"ounce"}}]"#)
        let water = try #require(r.pourSteps.first?.cumulativeWater)
        guard case .grams(let grams) = water else {
            Issue.record("expected grams, got \(water)")
            return
        }
        let ounce = try #require(Quantity(value: 1, unit: "ounce").effectiveGrams)
        #expect(grams == ounce)
    }

    @Test("steps that mix mass and volume each keep their own dimension")
    func mixedDimensionsKeepTheirOwn() throws {
        let r = try recipe(steps: #"""
        [{"at_s":0,"to_water":{"value":30,"unit":"gram"}},
         {"at_s":40,"to_water":{"value":120,"unit":"milliliter"}}]
        """#)
        #expect(r.pourSteps.map(\.cumulativeWater) == [.grams(30), .milliliters(120)])
    }

    @Test("a step whose unit is unrecognized has no usable water and stays read-only")
    func unrecognizedUnitIsReadOnly() throws {
        let r = try recipe(steps: #"[{"at_s":0,"to_water":{"value":30,"unit":"mL"},"label":"Bloom"}]"#)
        #expect(r.pourSteps.isEmpty)
        #expect(r.readOnlySteps.map(\.label) == ["Bloom"])
    }

    static let fixturePath = "fixtures/valid/water-by-volume.json"

    @Test("the format's volume fixture schedules its three pours in milliliters",
          .enabled(if: SchemaSource.file(at: PourStepWaterTests.fixturePath) != nil))
    func volumeFixture() throws {
        let data = try Data(contentsOf: try #require(SchemaSource.file(at: Self.fixturePath)))
        let r = try #require(try Codec.decodeDocument(data).recipes.first)
        #expect(r.pourSteps.map(\.atSeconds) == [0, 40, 90])
        #expect(r.pourSteps.map(\.cumulativeWater)
                == [.milliliters(30), .milliliters(120), .milliliters(225)])
    }
}
