import Testing
import Foundation
@testable import CoffeeJSON

/// The format's unit tokens against Foundation's units.
///
/// The mapping is vended because every consumer rendering a quantity in a
/// reader's own units needs it, and a hand-rolled copy is a place for `ounce` to
/// become `UnitMass.pounds` in one app and nowhere else. These check each token
/// lands on the unit it names, and that this package's own canonical
/// conversions come out of the same mapping except for the ounce, whose factor
/// the format states more exactly than Foundation does.
@Suite("Foundation unit bridge")
struct UnitBridgeTests {
    @Test("every mass token names its Foundation unit")
    func massTokens() {
        #expect(KnownMassUnit.gram.foundationUnit == .grams)
        #expect(KnownMassUnit.ounce.foundationUnit == .ounces)
    }

    @Test("every temperature token names its Foundation unit")
    func temperatureTokens() {
        #expect(KnownTemperatureUnit.celsius.foundationUnit == .celsius)
        #expect(KnownTemperatureUnit.fahrenheit.foundationUnit == .fahrenheit)
    }

    @Test("every pressure token names its Foundation unit")
    func pressureTokens() {
        #expect(KnownPressureUnit.bar.foundationUnit == .bars)
    }

    @Test("every altitude token names its Foundation unit")
    func altitudeTokens() {
        #expect(KnownAltitudeUnit.meter.foundationUnit == .meters)
        #expect(KnownAltitudeUnit.foot.foundationUnit == .feet)
    }

    @Test("a water token names its unit and its dimension, which are two answers")
    func waterTokensCarryTheirDimension() {
        // The dimension is part of the answer because the format defines no
        // conversion between the two: a caller has to see which it holds.
        #expect(KnownWaterUnit.gram.foundationUnit == .mass(.grams))
        #expect(KnownWaterUnit.ounce.foundationUnit == .mass(.ounces))
        #expect(KnownWaterUnit.milliliter.foundationUnit == .volume(.milliliters))
    }

    @Test("an ounce converts at the format's exact factor, not Foundation's rounded one")
    func ounceUsesTheFormatFactor() throws {
        #expect(Quantity(value: 1, unit: "ounce").grams == 28.349523125)
        #expect(Quantity(min: 1, max: 2, unit: "ounce").maxGrams == 2 * 28.349523125)
        let recipe = try #require(try Codec.decodeDocument(Data(#"""
        {"coffeejson":"1.1","recipes":[{"title":"x","coffee":{"value":1,"unit":"ounce"},
          "water":{"value":15,"unit":"ounce"}}]}
        """#.utf8)).recipes.first)
        #expect(recipe.ratio == 15)
    }

    @Test("a non-canonical unit converts through the bridge")
    func conversionsReadThroughTheBridge() throws {
        let boiling = try #require(Quantity(value: 212, unit: "fahrenheit").celsius)
        #expect(abs(boiling - 100) < 1e-9)
    }

    @Test("a canonical unit comes back exactly as the author stated it")
    func canonicalUnitsAreUntouched() {
        // A round trip through the dimension's base unit can return a figure
        // the author did not write.
        #expect(Quantity(value: 18, unit: "gram").grams == 18)
        #expect(Quantity(value: 93.5, unit: "celsius").celsius == 93.5)
        #expect(Quantity(value: 9, unit: "bar").bar == 9)
        #expect(Quantity(value: 250, unit: "milliliter").milliliters == 250)
    }

    @Test("a quantity reads in its own dimension and no other")
    func dimensionsDoNotCross() {
        // Foundation converts milliliters to grams through base units and
        // returns a number. The format counts 1 mL as 1 g for brew water alone,
        // and `grams` also reads a dose and a yield, so it converts none.
        #expect(Quantity(value: 250, unit: "milliliter").grams == nil)
        #expect(Quantity(value: 250, unit: "gram").milliliters == nil)
        #expect(Quantity(value: 250, unit: "gram").celsius == nil)
        #expect(Quantity(value: 94, unit: "celsius").grams == nil)
    }

    @Test("a unit outside the set converts to nothing at all")
    func unknownUnitsConvertToNothing() {
        #expect(Quantity(value: 250, unit: "liter").milliliters == nil)
        #expect(Quantity(value: 18, unit: "g").grams == nil)
        #expect(Quantity(value: 9, unit: "psi").bar == nil)
    }
}
