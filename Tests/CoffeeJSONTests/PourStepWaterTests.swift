import Foundation
import Testing
@testable import CoffeeJSON
import CoffeeJSONSchemaTesting

/// A pour step's water keeps the unit the author stated it in: a step stated in
/// milliliters is scheduled as milliliters and never dropped. The format counts
/// 1 mL of brew water as 1 g, so targets in either unit compare on one scale.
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

    @Test("steps that mix mass and volume each keep their own unit")
    func mixedUnitsKeepTheirOwn() throws {
        let r = try recipe(steps: #"""
        [{"at_s":0,"to_water":{"value":30,"unit":"gram"}},
         {"at_s":40,"to_water":{"value":120,"unit":"milliliter"}}]
        """#)
        #expect(r.pourSteps.map(\.cumulativeWater) == [.grams(30), .milliliters(120)])
    }

    @Test("a target by volume and one by mass compare on one scale, at 1 mL to 1 g")
    func targetsCompareOnOneScale() throws {
        #expect(WaterTarget.grams(45).nominalGrams == 45)
        #expect(WaterTarget.milliliters(225).nominalGrams == 225)
        #expect(WaterTarget.milliliters(150).nominalGrams < WaterTarget.grams(225).nominalGrams)

        let r = try recipe(steps: #"""
        [{"at_s":0,"to_water":{"value":45,"unit":"gram"}},
         {"at_s":45,"to_water":{"value":225,"unit":"milliliter"}},
         {"at_s":90,"to_water":{"value":9,"unit":"ounce"}}]
        """#)
        let targets = r.pourSteps.map(\.cumulativeWater.nominalGrams)
        #expect(targets[1] - targets[0] == 180)
        #expect(targets[2] == 9 * 28.349523125)
    }

    @Test("a step whose unit is unrecognized has no usable water and stays read-only")
    func unrecognizedUnitIsReadOnly() throws {
        let r = try recipe(steps: #"[{"at_s":0,"to_water":{"value":30,"unit":"mL"},"label":"Bloom"}]"#)
        #expect(r.pourSteps.isEmpty)
        #expect(r.readOnlySteps.map(\.label) == ["Bloom"])
    }

    @Test("a step with water and no time is not scheduled, and keeps its target")
    func untimedStepKeepsItsWater() throws {
        let r = try recipe(steps: #"""
        [{"kind":"bloom","to_water":{"value":30,"unit":"gram"},"instruction":"wet the bed"},
         {"to_water":{"value":225,"unit":"milliliter"}}]
        """#)
        #expect(r.pourSteps.isEmpty)
        #expect(r.readOnlySteps == [
            ImportedReadOnlyStep(kind: "bloom", cumulativeWater: .grams(30), instruction: "wet the bed"),
            ImportedReadOnlyStep(cumulativeWater: .milliliters(225)),
        ])
        #expect(!r.derivedQuantities.contains(.steps))
    }

    @Test("an untimed step's window reads as its midpoint and records the derivation")
    func untimedWindowMidpoints() throws {
        let r = try recipe(steps: #"[{"to_water":{"min":20,"max":40,"unit":"gram"}}]"#)
        #expect(r.readOnlySteps.map(\.cumulativeWater) == [.grams(30)])
        #expect(r.derivedQuantities.contains(.steps))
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
        #expect(r.waterMilliliters == 225)
        #expect(r.ratio == 225.0 / 13)
    }

    static let ratioFixturePath = "fixtures/valid/water-by-volume-with-ratio.json"

    @Test("the format's fixture of a ratio beside a volume reads 1:15, and its second pour is 180",
          .enabled(if: SchemaSource.file(at: PourStepWaterTests.ratioFixturePath) != nil))
    func volumeWithRatioFixture() throws {
        let data = try Data(contentsOf: try #require(SchemaSource.file(at: Self.ratioFixturePath)))
        let r = try #require(try Codec.decodeDocument(data).recipes.first)
        #expect(r.ratio == 15)
        #expect(r.waterStatedByVolume)
        #expect(r.waterMilliliters == 225)
        #expect(r.waterNominalGrams == 225)
        #expect(r.derivedQuantities == [])
        #expect(r.pourSteps.map(\.cumulativeWater) == [.grams(45), .milliliters(225)])
        let targets = r.pourSteps.map(\.cumulativeWater.nominalGrams)
        #expect(targets[1] - targets[0] == 180)
    }
}
