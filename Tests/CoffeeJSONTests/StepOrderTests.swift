import Foundation
import Testing
@testable import CoffeeJSON

/// A recipe's steps in the order its author gave them, whichever of the two
/// lists each one is in.
@Suite("Steps in the author's order")
struct StepOrderTests {
    private func recipe(steps: String) throws -> ImportedRecipe {
        try decodeRecipe(#"""
            {"coffeejson":"1.0","recipes":[{"title":"x","coffee":{"value":15,"unit":"gram"},
              "water":{"value":250,"unit":"gram"},"steps":\#(steps)}]}
            """#)
    }

    @Test("an untimed step between two pours keeps its place")
    func anUntimedStepKeepsItsPlace() throws {
        let r = try recipe(steps: #"""
            [{"kind":"prep","instruction":"Rinse the filter."},
             {"kind":"bloom","at_s":0,"to_water":{"value":50,"unit":"gram"}},
             {"kind":"stir","instruction":"Swirl."},
             {"at_s":45,"to_water":{"value":250,"unit":"gram"}},
             {"kind":"drawdown"}]
            """#)
        #expect(r.steps == [
            .readOnly(ImportedReadOnlyStep(kind: "prep", instruction: "Rinse the filter.")),
            .pour(ImportedPourStep(atSeconds: 0, cumulativeWater: .grams(50), kind: "bloom")),
            .readOnly(ImportedReadOnlyStep(kind: "stir", instruction: "Swirl.")),
            .pour(ImportedPourStep(atSeconds: 45, cumulativeWater: .grams(250))),
            .readOnly(ImportedReadOnlyStep(kind: "drawdown")),
        ])
        #expect(r.pourSteps.count == 2)
        #expect(r.readOnlySteps.count == 3)
    }

    @Test("a place counts the steps that were read, so an ignored element moves none")
    func aPlaceCountsTheStepsRead() throws {
        let stated = #"{"kind":"bloom","at_s":0},{"at_s":45,"to_water":{"value":250,"unit":"gram"}}"#
        let withIgnored = try recipe(steps: "[17,\(stated),null,{}]")
        #expect(withIgnored.steps == (try recipe(steps: "[\(stated)]")).steps)
        #expect(withIgnored.steps.count == 2)
    }

    @Test("a step whose target is 0 g keeps its place among the pours")
    func aStepWithNoTargetKeepsItsPlace() throws {
        let r = try recipe(steps: #"""
            [{"kind":"bloom","at_s":0,"to_water":{"value":50,"unit":"gram"}},
             {"at_s":30,"to_water":{"value":0,"unit":"gram"}},
             {"at_s":60,"to_water":{"value":250,"unit":"gram"}}]
            """#)
        #expect(r.steps == [
            .pour(ImportedPourStep(atSeconds: 0, cumulativeWater: .grams(50), kind: "bloom")),
            .readOnly(ImportedReadOnlyStep(atSeconds: 30)),
            .pour(ImportedPourStep(atSeconds: 60, cumulativeWater: .grams(250))),
        ])
    }

    @Test("a recipe whose pours all come first equals the same recipe built by hand")
    func aRecipeInTheUsualOrderEqualsOneBuiltByHand() throws {
        let pour = ImportedPourStep(atSeconds: 0, cumulativeWater: .grams(250))
        var read = try recipe(steps: #"[{"at_s":0,"to_water":{"value":250,"unit":"gram"}},{"kind":"drawdown"}]"#)
        read.rawJSON = nil
        let built = ImportedRecipe(
            title: "x", coffeeGrams: 15, waterGrams: 250, ratio: 250.0 / 15, pourSteps: [pour],
            readOnlySteps: [ImportedReadOnlyStep(kind: "drawdown")])
        #expect(read == built)
        #expect(read.hashValue == built.hashValue)
        #expect(read.steps == built.steps)
    }

    @Test("a recipe built or edited by hand lists its pours, then its read-only steps")
    func aRecipeBuiltByHand() throws {
        let pour = ImportedPourStep(atSeconds: 0, cumulativeWater: .grams(250))
        let shown = ImportedReadOnlyStep(kind: "stir")
        let built = ImportedRecipe(
            title: "x", coffeeGrams: 15, waterGrams: 250, ratio: nil, pourSteps: [pour], readOnlySteps: [shown])
        #expect(built.steps == [.pour(pour), .readOnly(shown)])

        var edited = try recipe(steps: #"[{"kind":"stir"},{"at_s":0,"to_water":{"value":250,"unit":"gram"}}]"#)
        #expect(edited.steps == [.readOnly(shown), .pour(pour)])
        edited.readOnlySteps.append(ImportedReadOnlyStep(kind: "drawdown"))
        #expect(edited.steps == [.pour(pour), .readOnly(shown), .readOnly(ImportedReadOnlyStep(kind: "drawdown"))])
    }
}
