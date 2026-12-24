import Foundation
import Testing
@testable import CoffeeJSON

/// Volume-stated brew water (`milliliter`, legal on `water` and on a step's
/// `to_water`). The format counts 1 mL of brew water as 1 g, so such a recipe
/// has the mass and the ratio a recipe in grams has, and the codec still says
/// the water was stated by volume and carries the stated volume. The conversion
/// is for brew water alone: a dose, a yield and an addition stay a mass.
struct VolumeWaterTests {
    private func recipe(
        _ waterJSON: String, coffee: String = #"{"value":15,"unit":"gram"}"#, extra: String = ""
    ) throws -> ImportedRecipe {
        let json = """
        {"coffeejson":"1.0","recipes":[{"title":"Switch","method":"pour_over",
         "coffee":\(coffee),"water":\(waterJSON)\(extra)}]}
        """
        let document = try Codec.decodeDocument(Data(json.utf8))
        return try #require(document.recipes.first)
    }

    @Test func pointVolumeCountsAsItsNominalMass() throws {
        let r = try recipe(#"{"value":225,"unit":"milliliter"}"#)
        #expect(r.waterStatedByVolume)
        #expect(r.waterMilliliters == 225)
        #expect(r.waterNominalGrams == 225)
        #expect(r.ratio == 15)
        // A stated point is the author's number — nothing was derived.
        #expect(r.derivedQuantities == [])
    }

    @Test func windowedVolumeMidpointsAndRecordsDerivation() throws {
        let r = try recipe(#"{"min":200,"max":250,"unit":"milliliter"}"#)
        #expect(r.waterStatedByVolume)
        #expect(r.waterMilliliters == 225)
        #expect(r.waterNominalGrams == 225)
        #expect(r.ratio == 15)
        #expect(r.derivedQuantities == [.water, .ratio])
    }

    // The measurements are authoritative, by volume as by mass: a stated ratio
    // they contradict is recomputed, and one they bear out reads the same.
    @Test func statedRatioBesideAVolumeIsReadAsOneBesideAMass() throws {
        let water = #"{"value":225,"unit":"milliliter"}"#
        #expect(try recipe(water, extra: #","ratio":15"#).ratio == 15)
        let contradicted = try recipe(water, extra: #","ratio":16"#)
        #expect(contradicted.ratio == 15)
        #expect(contradicted.waterMilliliters == 225)
        #expect(!contradicted.derivedQuantities.contains(.ratio))
    }

    // Each recipe in milliliters reads as its twin in grams does, in its ratio,
    // its water mass and what it marks as derived.
    @Test(arguments: [
        (#"{"value":225,"unit":"%@"}"#, #"{"value":15,"unit":"gram"}"#, ""),
        (#"{"min":200,"max":250,"unit":"%@"}"#, #"{"value":15,"unit":"gram"}"#, ""),
        (#"{"value":225,"unit":"%@"}"#, #"{"min":14,"max":16,"unit":"gram"}"#, ""),
        (#"{"min":375,"max":675,"unit":"%@"}"#, #"{"min":25,"max":45,"unit":"gram"}"#, #","ratio":15"#),
        (#"{"value":225,"unit":"%@"}"#, #"{"value":15,"unit":"gram"}"#, #","ratio":16"#),
        (#"{"value":225,"unit":"%@"}"#, #"{"value":0.5,"unit":"ounce"}"#, ""),
    ])
    func aVolumeReadsAsItsTwinByMass(water: String, coffee: String, extra: String) throws {
        let byVolume = try recipe(
            water.replacingOccurrences(of: "%@", with: "milliliter"), coffee: coffee, extra: extra)
        let byMass = try recipe(
            water.replacingOccurrences(of: "%@", with: "gram"), coffee: coffee, extra: extra)
        #expect(byVolume.ratio == byMass.ratio)
        #expect(byVolume.waterNominalGrams == byMass.waterNominalGrams)
        #expect(byVolume.derivedQuantities == byMass.derivedQuantities)
        #expect(byVolume.waterStatedByVolume)
        #expect(!byMass.waterStatedByVolume)
    }

    // A dose is ground coffee, a yield is beverage and an addition can be milk
    // or ice: milliliters on one is a unit this reader does not recognize there.
    @Test func aDoseByVolumeDerivesNothing() throws {
        let dose = #"{"value":15,"unit":"milliliter"}"#
        for water in [#"{"value":225,"unit":"gram"}"#, #"{"value":225,"unit":"milliliter"}"#] {
            #expect(throws: ImportError.validation(.missingRequiredField("coffee"))) {
                try recipe(water, coffee: dose)
            }
        }
        #expect(Quantity(value: 15, unit: "milliliter").effectiveGrams == nil)
    }

    @Test func aYieldByVolumeDerivesNothing() throws {
        let shot = """
        {"coffeejson":"1.0","recipes":[{"title":"Shot","method":"espresso","basis":"yield",
         "coffee":{"value":18,"unit":"gram"},"yield":{"value":36,"unit":"milliliter"}}]}
        """
        #expect(throws: ImportError.validation(.missingRequiredField("yield"))) {
            try Codec.decodeDocument(Data(shot.utf8))
        }
        let measured = try recipe(
            #"{"value":225,"unit":"gram"}"#, extra: #","yield":{"value":200,"unit":"milliliter"}"#)
        #expect(measured.yieldGrams == nil)
        #expect(measured.ratio == 15)
    }

    @Test func anAdditionByVolumeDerivesNothing() throws {
        let r = try recipe(
            #"{"value":225,"unit":"milliliter"}"#,
            extra: #","additions":[{"type":"milk","amount":{"value":100,"unit":"milliliter"}}]"#)
        #expect(r.additions.first?.amountGrams == nil)
        #expect(r.waterNominalGrams == 225)
    }

    @Test func gramWaterIsNotVolumeStated() throws {
        let r = try recipe(#"{"value":250,"unit":"gram"}"#)
        #expect(!r.waterStatedByVolume)
        #expect(r.waterMilliliters == nil)
        #expect(r.waterNominalGrams == 250)
    }

    @Test func windowedGramWaterStaysMassAndDerived() throws {
        let r = try recipe(#"{"min":240,"max":260,"unit":"gram"}"#)
        #expect(!r.waterStatedByVolume)
        #expect(r.waterMilliliters == nil)
        #expect(r.waterNominalGrams == 250)
        #expect(r.derivedQuantities.contains(.water))
    }

    // An unrecognized unit reads as absent, so it is neither a mass nor a
    // volume: the recipe has no water, exactly as it would with none stated.
    @Test func unrecognizedWaterUnitIsAbsentNotVolume() throws {
        #expect(throws: ImportError.validation(.missingRequiredField("water"))) {
            try recipe(#"{"value":250,"unit":"g"}"#)
        }
        let r = try recipe(#"{"value":250,"unit":"g"}"#, extra: #","ratio":16"#)
        #expect(!r.waterStatedByVolume)
        #expect(r.waterMilliliters == nil)
        #expect(r.waterNominalGrams == 240)
        #expect(r.ratio == 16)
    }

    @Test func yieldBasisIsNeverVolumeStated() throws {
        let json = """
        {"coffeejson":"1.0","recipes":[{"title":"Shot","method":"espresso","basis":"yield",
         "coffee":{"value":18,"unit":"gram"},"yield":{"value":36,"unit":"gram"}}]}
        """
        let document = try Codec.decodeDocument(Data(json.utf8))
        let r = try #require(document.recipes.first)
        #expect(!r.waterStatedByVolume)
        #expect(r.waterMilliliters == nil)
    }

    // The two readings a consumer chooses between: the nominal mass, to brew and
    // scale with, and the stated quantity, to store and to share again.
    @Test(arguments: ["milliliter", "gram"])
    func theNominalMassIsTheStatedNumberInEitherUnit(unit: String) throws {
        let r = try recipe(#"{"value":225,"unit":"\#(unit)"}"#)
        #expect(r.waterNominalGrams == 225)
        #expect(r.water == Quantity(value: 225, unit: unit))
        #expect(r.ratio == 15)
    }

    @Test func aWindowIsKeptAsTheWindow() throws {
        let r = try recipe(#"{"min":200,"max":250,"unit":"milliliter"}"#)
        #expect(r.water == Quantity(min: 200, max: 250, unit: "milliliter"))
        #expect(r.waterNominalGrams == 225)
    }

    @Test func ouncesAreKeptAsOunces() throws {
        let r = try recipe(#"{"value":8,"unit":"ounce"}"#)
        #expect(r.water == Quantity(value: 8, unit: "ounce"))
        #expect(abs(try #require(r.waterNominalGrams) - 226.796) < 0.01)
    }

    @Test func aRatioAloneGivesWaterInTheDoseUnit() throws {
        let point = try decodeRecipe("""
            {"coffeejson":"1.0","recipes":[{"title":"V60",
             "coffee":{"value":20,"unit":"gram"},"ratio":15}]}
            """)
        #expect(point.water == Quantity(value: 300, unit: "gram"))
        #expect(point.waterNominalGrams == 300)
        let window = try decodeRecipe("""
            {"coffeejson":"1.0","recipes":[{"title":"Press",
             "coffee":{"min":20,"max":30,"unit":"gram"},"ratio":15}]}
            """)
        #expect(window.water == Quantity(min: 300, max: 450, unit: "gram"))
        #expect(window.waterNominalGrams == 375)
    }

    @Test func aShotHasNoBrewWater() throws {
        let r = try decodeRecipe("""
            {"coffeejson":"1.0","recipes":[{"title":"Shot","basis":"yield",
             "coffee":{"value":18,"unit":"gram"},"yield":{"value":36,"unit":"gram"}}]}
            """)
        #expect(r.water == nil)
        #expect(r.waterNominalGrams == nil)
    }

    @available(*, deprecated, message: "Reads the deprecated waterGrams on purpose.")
    @Test func theDeprecatedMassIsTheStatedMassAndNilForAVolume() throws {
        #expect(try recipe(#"{"value":225,"unit":"milliliter"}"#).waterGrams == nil)
        #expect(try recipe(#"{"min":200,"max":250,"unit":"milliliter"}"#).waterGrams == nil)
        #expect(try recipe(#"{"value":225,"unit":"gram"}"#).waterGrams == 225)
        #expect(try recipe(#"{"value":250,"unit":"g"}"#, extra: #","ratio":16"#).waterGrams == 240)
    }

    @Test func effectiveMillilitersMirrorsEffectiveGrams() {
        #expect(Quantity.milliliters(225).effectiveMilliliters == 225)
        #expect(Quantity(min: 200, max: 250, unit: "milliliter").effectiveMilliliters == 225)
        #expect(Quantity.grams(250).effectiveMilliliters == nil)
    }

    @Test func midpointMillilitersMirrorsMidpointGrams() {
        // The volume set vends the midpoint its three siblings do, so a
        // consumer labeling a derived volume reads it instead of recomputing.
        #expect(Quantity(min: 200, max: 250, unit: "milliliter").midpointMilliliters == 225)
        #expect(Quantity.milliliters(225).midpointMilliliters == nil)
        #expect(Quantity(min: 200, max: 250, unit: "gram").midpointMilliliters == nil)
    }
}

@Suite("The water as stated cannot be set")
struct StatedWaterIsReadOnlyTests {
    // Set alone, `water` would leave the mass to brew with as it was.
    @Test("a recipe's stated water is read-only outside the package's own files")
    func statedWaterIsReadOnly() {
        let water: PartialKeyPath<ImportedRecipe> = \.water
        #expect(!(water is WritableKeyPath<ImportedRecipe, Quantity?>))
        let ratio: PartialKeyPath<ImportedRecipe> = \.ratio
        #expect(ratio is WritableKeyPath<ImportedRecipe, Double?>)
    }
}
