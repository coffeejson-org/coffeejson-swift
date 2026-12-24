import Foundation
import Testing
@testable import CoffeeJSON

/// What this reader makes of a document that breaks a producer rule, where the
/// format names the reading (its versioning chapter, § Repairs).
@Suite("Repairs of a broken producer rule")
struct ProducerRuleRepairTests {
    private func recipe(_ members: String) throws -> ImportedRecipe {
        try decodeRecipe(#"{"coffeejson":"1.0","recipes":[{\#(members)}]}"#)
    }

    private static let dose = #""coffee":{"value":15,"unit":"gram"}"#
    private static let water = #""water":{"value":250,"unit":"gram"}"#
    private static let sunday = #""title":"Sunday V60",\#(dose),\#(water)"#

    // MARK: A quantity at or below 0

    @Test("a step whose target is 0 g keeps its place and is not scheduled")
    func aTargetOfZeroIsNotScheduled() throws {
        let r = try recipe(#"""
            \#(Self.sunday),"steps":[{"kind":"bloom","at_s":0,"to_water":{"value":0,"unit":"gram"}},
                                    {"at_s":45,"to_water":{"value":250,"unit":"gram"}}]
            """#)
        #expect(r.pourSteps == [ImportedPourStep(atSeconds: 45, cumulativeWater: .grams(250))])
        #expect(r.readOnlySteps == [ImportedReadOnlyStep(kind: "bloom", atSeconds: 0)])
    }

    @Test("a target below 0, or a window with a bound at 0, is no target",
          arguments: [#"{"value":-10,"unit":"gram"}"#, #"{"min":0,"max":50,"unit":"gram"}"#,
                      #"{"max":0,"unit":"milliliter"}"#, #"{"min":-5,"unit":"gram"}"#])
    func aTargetAtOrBelowZeroIsNoTarget(_ target: String) throws {
        let r = try recipe(#"\#(Self.sunday),"steps":[{"at_s":30,"to_water":\#(target)}]"#)
        #expect(r.pourSteps.isEmpty)
        #expect(r.readOnlySteps == [ImportedReadOnlyStep(atSeconds: 30)])
        #expect(!r.derivedQuantities.contains(.steps))
    }

    @Test("a dose at or below 0 is no dose", arguments: ["0", "-15"])
    func aDoseAtOrBelowZeroIsNoDose(_ value: String) {
        #expect(throws: ImportError.validation(.missingRequiredField("coffee"))) {
            try recipe(#""title":"x","coffee":{"value":\#(value),"unit":"gram"},\#(Self.water)"#)
        }
    }

    @Test("brew water at or below 0 is no water, so a stated ratio fixes it")
    func waterAtOrBelowZeroIsNoWater() throws {
        #expect(throws: ImportError.validation(.missingRequiredField("water"))) {
            try recipe(#""title":"x",\#(Self.dose),"water":{"value":0,"unit":"gram"}"#)
        }
        let r = try recipe(#""title":"x",\#(Self.dose),"water":{"min":0,"max":300,"unit":"milliliter"},"ratio":16"#)
        #expect(r.waterNominalGrams == 240)
        #expect(r.water == .grams(240))
    }

    @Test("a yield at or below 0 is no yield")
    func aYieldAtOrBelowZeroIsNoYield() throws {
        #expect(throws: ImportError.validation(.missingRequiredField("yield"))) {
            try recipe(#""title":"Shot","basis":"yield","coffee":{"value":18,"unit":"gram"},"yield":{"value":0,"unit":"gram"}"#)
        }
        #expect(try recipe(#"\#(Self.sunday),"yield":{"value":-1,"unit":"gram"}"#).yieldGrams == nil)
    }

    @Test("a pressure at or below 0 is no pressure")
    func aPressureAtOrBelowZeroIsNoPressure() throws {
        #expect(try recipe(#"\#(Self.sunday),"pressure":{"value":0,"unit":"bar"}"#).pressureBar == nil)
        #expect(try recipe(#"\#(Self.sunday),"pressure":{"min":0,"max":9,"unit":"bar"}"#).pressureBar == nil)
        #expect(try recipe(#"\#(Self.sunday),"pressure":{"value":9,"unit":"bar"}"#).pressureBar == 9)
    }

    @Test("an addition's amount at or below 0 is no amount, and the addition stays")
    func anAmountAtOrBelowZeroIsNoAmount() throws {
        let r = try recipe(#"""
            \#(Self.sunday),"additions":[{"type":"ice","amount":{"value":0,"unit":"gram"},"temperature":{"value":0,"unit":"celsius"}}]
            """#)
        #expect(r.additions == [Addition(type: "ice", temperature: .celsius(0))])
    }

    @Test("a tasting's measured yield at or below 0 is none")
    func aMeasuredYieldAtOrBelowZeroIsNone() throws {
        let document = try decodeDocument(#"""
            {"coffeejson":"1.0","recipes":[{"id":"r","yield":{"value":220,"unit":"gram"},\#(Self.sunday)}],
             "tastings":[{"recipe_ref":"r","measured":{"tds":1.5,"yield":{"value":0,"unit":"gram"}}}]}
            """#)
        #expect(document.tastings.first?.measuredYieldGrams == nil)
        #expect(document.tastings.first?.extractionYieldPercent == nil)
    }

    @Test("a weighed yield that cannot be used gives no extraction yield, and the recipe's yield stands in only where none is stated",
          arguments: [(#""yield":{"value":180,"unit":"gram"}"#, 18 as Double?), (#""other":1"#, 22),
                      (#""yield":{"value":-1,"unit":"gram"}"#, nil), (#""yield":{"value":180,"unit":"g"}"#, nil),
                      (#""yield":{"unit":"gram"}"#, nil), (#""yield":{"value":180}"#, nil),
                      (#""yield":"180 g""#, nil), (#""yield":180"#, nil), (#""yield":null"#, nil)])
    func anUnusableWeighedYieldGivesNoFigure(_ testCase: (member: String, percent: Double?)) throws {
        // The first two elements are not tastings, so they shift no later one.
        let document = try decodeDocument(#"""
            {"coffeejson":"1.0","recipes":[{"id":"r","yield":{"value":220,"unit":"gram"},\#(Self.sunday)}],
             "tastings":[17,null,{"recipe_ref":"r","measured":{"tds":1.5,\#(testCase.member)}},
                         {"recipe_ref":"r","measured":{"tds":1.5}}]}
            """#)
        #expect(document.tastings.map(\.extractionYieldPercent) == [testCase.percent, 22])
    }

    @Test("a temperature and an altitude at or below 0 are read as written")
    func aTemperatureAndAnAltitudeCanBeZeroOrBelow() throws {
        #expect(try recipe(#"\#(Self.sunday),"water_temp":{"value":0,"unit":"celsius"}"#).waterTemperatureCelsius == 0)
        #expect(try recipe(#"\#(Self.sunday),"water_temp":{"value":-4,"unit":"celsius"}"#).waterTemperatureCelsius == -4)
        let bean = try decodeBean(#"""
            {"coffeejson":"1.0","beans":[{"origin":{"items":[{"altitude":{"value":-10,"unit":"meter"}},{"altitude":{"value":0,"unit":"meter"}}]}}]}
            """#)
        #expect(bean.origin?.items.map(\.altitude?.valueMeters) == [-10, 0])
    }

    // MARK: A value beside a window

    @Test("a value beside a window is read alone")
    func aValueBesideAWindowIsReadAlone() throws {
        let r = try recipe(#"""
            "title":"x","coffee":{"value":15,"min":14,"max":16,"unit":"gram"},
            "water":{"value":250,"min":200,"max":300,"unit":"gram"},
            "water_temp":{"value":93,"min":90,"max":96,"unit":"celsius"},
            "additions":[{"type":"ice","amount":{"value":80,"min":70,"max":90,"unit":"gram"},
                          "temperature":{"value":0,"min":-2,"max":2,"unit":"celsius"}}]
            """#)
        #expect(r.coffeeGrams == 15)
        #expect(r.water == .grams(250))
        #expect(r.waterTemperatureCelsius == 93)
        #expect(r.derivedQuantities == [])
        #expect(r.additions == [Addition(type: "ice", amount: .grams(80), temperature: .celsius(0))])
    }

    @Test("a value beside a window is read before the test for 0 or below, so its bounds do not count")
    func aValueIsReadBeforeTheTestForZero() throws {
        let r = try recipe(#"\#(Self.sunday),"steps":[{"at_s":0,"to_water":{"value":250,"min":0,"max":300,"unit":"gram"}}]"#)
        #expect(r.pourSteps == [ImportedPourStep(atSeconds: 0, cumulativeWater: .grams(250))])
        #expect(throws: ImportError.validation(.missingRequiredField("coffee"))) {
            try recipe(#""title":"x","coffee":{"value":0,"min":14,"unit":"gram"},\#(Self.water)"#)
        }
    }

    @Test("a value of the wrong type is ignored first, so its window is read")
    func aValueOfTheWrongTypeLeavesItsWindow() throws {
        let r = try recipe(#""title":"x","coffee":{"value":"15","min":14,"max":16,"unit":"gram"},\#(Self.water)"#)
        #expect(r.coffeeGrams == 15)
        #expect(r.derivedQuantities.contains(.coffee))
    }

    @Test("an altitude's value beside a window is read alone, and a value of the wrong type leaves the window")
    func anAltitudesValueIsReadAlone() throws {
        #expect(try originItem(#""altitude":{"value":1950,"min":1900,"max":2000,"unit":"meter"}"#).altitude
            == ImportedAltitude(valueMeters: 1950))
        #expect(try originItem(#""altitude":{"value":0,"min":-5,"unit":"meter"}"#).altitude
            == ImportedAltitude(valueMeters: 0))
        #expect(try originItem(#""altitude":{"value":"1950","min":1900,"max":2000,"unit":"meter"}"#).altitude
            == ImportedAltitude(minMeters: 1900, maxMeters: 2000))
    }

    // MARK: A number where a grind setting's text belongs

    @Test("a number in a grind's setting reads as a plain decimal",
          arguments: [("22", "22"), ("22.0", "22"), ("6.5", "6.5"), ("-0.0", "0"), ("0", "0"), ("100.0", "100"),
                      ("0.1", "0.1"), ("-6.5", "-6.5"), ("1E+21", "1000000000000000000000"),
                      ("1.5e22", "15000000000000000000000"), ("1E-7", "0.0000001"), ("1.25e-7", "0.000000125"),
                      ("123456789012345680000", "123456789012345680000"), ("0.000001", "0.000001")])
    func aNumberSettingReadsAsText(_ testCase: (written: String, read: String)) throws {
        let r = try recipe(#"\#(Self.sunday),"grind":{"setting":\#(testCase.written)}"#)
        #expect(r.grindSetting == testCase.read)
        #expect(r.grindDescription == testCase.read)
    }

    @Test("a setting written as text stays as written")
    func aTextSettingStays() throws {
        #expect(try recipe(#"\#(Self.sunday),"grind":{"setting":"22.0"}"#).grindSetting == "22.0")
        #expect(try recipe(#"\#(Self.sunday),"grind":{"setting":true}"#).grindSetting == nil)
    }

    @Test("a very large microns figure is read and written out", arguments: [
        ("700", "~700µm"), ("699.6", "~700µm"), ("9300000000000000000", "~9300000000000000000µm"),
        ("1e19", "~10000000000000000000µm"), ("-1e19", "~-10000000000000000000µm"),
    ])
    func aVeryLargeMicronsFigureIsRead(_ testCase: (written: String, shown: String)) throws {
        let r = try recipe(#"\#(Self.sunday),"grind":{"microns_approx":\#(testCase.written)}"#)
        #expect(r.micronsApprox == Double(testCase.written))
        #expect(r.grindDescription == testCase.shown)
        #expect(r.grindDescription(forLanguage: "ja") == testCase.shown)
    }

    @Test("a microns figure that is no number is not shown", arguments: [Double.infinity, -.infinity, .nan])
    func aMicronsFigureThatIsNoNumberIsNotShown(_ microns: Double) {
        #expect(Grind(setting: "22", micronsApprox: microns).displayDescription() == "22")
    }

    @Test("an app's own decoder reads a number setting as the codec does")
    func anAppsOwnDecoderReadsTheRepair() throws {
        #expect(try JSONDecoder().decode(Grind.self, from: Data(#"{"setting":6.5}"#.utf8)).setting == "6.5")
    }

    // MARK: Members of the wrong type on an origin item

    private func originItem(_ members: String) throws -> ImportedOriginItem {
        try #require(try decodeBean(
            #"{"coffeejson":"1.0","beans":[{"name":"Guji","origin":{"items":[{\#(members)}]}}]}"#).origin?.items.first)
    }

    @Test("producers that are not a list of parties, and an altitude that is not an object, read as absent",
          arguments: [#""producers":"Tesfaye Bekele""#, #""producers":["Tesfaye Bekele","Ato Ayana"]"#,
                      #""producers":7"#, #""altitude":1950"#, #""altitude":"1,900 m""#])
    func originMembersOfTheWrongTypeAreAbsent(_ member: String) throws {
        #expect(try originItem(#""country":"ET","region":"Guji",\#(member)"#)
            == ImportedOriginItem(country: "ET", region: "Guji"))
        let item = try JSONDecoder().decode(OriginItem.self, from: Data(#"{"country":"ET",\#(member)}"#.utf8))
        #expect(item.altitude == nil)
        #expect((item.producers ?? []) == [])
    }

    @Test("a bean's own producer, altitude or variety is an unknown member, and is not moved to an origin item")
    func flatBeanMembersStayUnknown() throws {
        let bean = try decodeBean(#"""
            {"coffeejson":"1.0","beans":[{"name":"Guji","producer":"Tesfaye Bekele","altitude":1950,"variety":"Heirloom",
              "origin":{"items":[{"country":"ET"}]}}]}
            """#)
        #expect(bean.origin?.items == [ImportedOriginItem(country: "ET")])
        #expect(bean.varietals == [])
    }

    // MARK: A recipe with no title

    @Test("a recipe whose title is missing, blank or of the wrong type is read with an empty title",
          arguments: ["", #""title":" ","#, #""title":"\t\u00a0\u3000\ufeff","#, #""title":5,"#, #""title":null,"#,
                      #""title":"","#])
    func aRecipeWithNoTitleIsRead(_ title: String) throws {
        let r = try recipe(#"\#(title)\#(Self.dose),\#(Self.water)"#)
        #expect(r.title == "")
        #expect(r.coffeeGrams == 15)
    }

    @Test("a single recipe read from its own bytes has an empty title too")
    func aBareRecipeWithNoTitleIsRead() throws {
        #expect(try Codec.importedRecipe(from: Data(#"{\#(Self.dose),\#(Self.water)}"#.utf8)).title == "")
    }

    // MARK: A recipe this model cannot hold

    private static let twoRecipes = #"""
        {"coffeejson":"1.0","recipes":[
          {"id":"sunday","title":"Sunday V60","coffee":"15 g","water":{"value":250,"unit":"gram"}},
          {"id":"iced","title":"Iced V60","coffee":{"value":20,"unit":"gram"},"water":{"value":160,"unit":"gram"}}]}
        """#

    @Test("a recipe left without its dose is skipped and listed, and the rest of the document is read")
    func aRecipeWithoutItsDoseIsSkipped() throws {
        let document = try decodeDocument(Self.twoRecipes)
        #expect(document.recipes.map(\.title) == ["Iced V60"])
        #expect(document.skippedRecipes == [
            SkippedRecipe(index: 0, id: "sunday", reason: .validation(.missingRequiredField("coffee"))),
        ])
    }

    @Test("each recipe that is read keeps its own carried bytes beside one that is skipped")
    func carriedBytesStayWithTheirRecipe() throws {
        let raw = try #require(try decodeDocument(Self.twoRecipes).recipes.first?.rawJSON)
        #expect((try JSONSerialization.jsonObject(with: raw) as? [String: Any])?["id"] as? String == "iced")
    }

    @Test("a skipped recipe's place counts the recipes that are objects")
    func aSkippedRecipesPlace() throws {
        let document = try decodeDocument(#"""
            {"coffeejson":"1.0","beans":[{"name":"Guji"}],
             "recipes":[17,{"title":"a","coffee":{"value":15,"unit":"gram"},"ratio":16},null,{"title":"b"}]}
            """#)
        #expect(document.recipes.map(\.title) == ["a"])
        #expect(document.skippedRecipes.map(\.index) == [1])
    }

    @Test("with no recipe and no bean left, the first skipped recipe's error is thrown")
    func nothingLeftThrowsTheFirstReason() {
        #expect(throws: ImportError.validation(.missingRequiredField("coffee"))) {
            try decodeDocument(#"""
                {"coffeejson":"1.0","recipes":[{"title":"Sunday V60","coffee":"15 g","water":{"value":250,"unit":"gram"}},
                                               {"title":"No water","coffee":{"value":15,"unit":"gram"}}]}
                """#)
        }
    }

    @Test("a bean beside a recipe that is skipped is read")
    func aBeanBesideASkippedRecipeIsRead() throws {
        let document = try decodeDocument(#"""
            {"coffeejson":"1.0","beans":[{"name":"Guji"}],"recipes":[{"title":"No dose","water":{"value":250,"unit":"gram"}}]}
            """#)
        #expect(document.beans.map(\.name) == ["Guji"])
        #expect(document.recipes.isEmpty)
        #expect(document.skippedRecipes.map(\.reason) == [.validation(.missingRequiredField("coffee"))])
        #expect(!document.recipesShareSingleBean)
    }

    @Test("a tasting that names a skipped recipe is unresolved, also where a recipe that was read shares the id")
    func aTastingOfASkippedRecipeIsUnresolved() throws {
        let document = try decodeDocument(#"""
            {"coffeejson":"1.0","recipes":[
              {"id":"a","title":"No dose","water":{"value":250,"unit":"gram"}},
              {"id":"a","title":"Read","coffee":{"value":20,"unit":"gram"},"yield":{"value":300,"unit":"gram"},"ratio":16},
              {"id":"b","title":"Read too","coffee":{"value":20,"unit":"gram"},"yield":{"value":300,"unit":"gram"},"ratio":16}],
             "tastings":[{"recipe_ref":"a","measured":{"tds":1.5}},{"recipe_ref":"b","measured":{"tds":1.5}}]}
            """#)
        #expect(document.associatedRecipe(forTastingAt: 0) == nil)
        #expect(document.tastings[0].extractionYieldPercent == nil)
        #expect(document.associatedRecipe(forTastingAt: 1)?.title == "Read too")
        #expect(document.tastings[1].extractionYieldPercent == 22.5)
    }

    @Test("a recipe read again from its own carried bytes is the recipe the document gave")
    func aRecipeReadsAlikeFromItsOwnBytes() throws {
        let fromDocument = try decodeRecipe(#"""
            {"coffeejson":"1.0","recipes":[{"title":5,"coffee":{"value":15,"min":14,"unit":"gram"},"water":{"value":250,"unit":"gram"},
              "water_temp":"hot","grind":{"grinder":{"id":"comandante-c40"},"setting":22},
              "steps":[17,{"at_s":0,"to_water":{"value":0,"unit":"gram"}},{"at_s":45,"to_water":{"value":250,"unit":"gram"}}]}]}
            """#)
        let alone = try Codec.importedRecipe(from: try #require(fromDocument.rawJSON))
        #expect(alone == fromDocument)
        #expect(alone.grindSetting == "22")
    }

    @Test("an import error is hashable, so a document that lists one is")
    func anImportErrorIsHashable() {
        let errors: Set<ImportError> = [
            .validation(.missingRequiredField("coffee")), .validation(.missingRequiredField("coffee")),
            .decode(.emptyDocument), .transport(.notHTTP(scheme: "data")),
        ]
        #expect(errors.count == 3)
    }
}
