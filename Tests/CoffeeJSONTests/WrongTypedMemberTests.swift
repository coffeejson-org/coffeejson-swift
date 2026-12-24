import Foundation
import Testing
@testable import CoffeeJSON

/// A member of the wrong JSON type reads as absent, at any depth, whoever
/// decodes: `Codec`, or an app's own `JSONDecoder` on a wire type.
@Suite("A member of the wrong type")
struct WrongTypedMemberTests {
    static let wrongValues = [
        "text": #""x""#, "a number": "7.5", "a boolean": "true", "null": "null",
        "an empty array": "[]", "an array of numbers": "[1, 2]", "an object": "{}",
    ]

    /// `tree` once for each value below the root, with that value replaced.
    static func eachReplacement(in tree: Any, with wrong: Any, path: String = "") -> [(path: String, tree: Any)] {
        var out: [(String, Any)] = []
        if let object = tree as? [String: Any] {
            for (key, member) in object {
                let here = "\(path)/\(key)"
                var replaced = object
                replaced[key] = wrong
                out.append((here, replaced))
                for (below, inner) in eachReplacement(in: member, with: wrong, path: here) {
                    var holder = object
                    holder[key] = inner
                    out.append((below, holder))
                }
            }
        } else if let array = tree as? [Any] {
            for (index, element) in array.enumerated() {
                let here = "\(path)/\(index)"
                var replaced = array
                replaced[index] = wrong
                out.append((here, replaced))
                for (below, inner) in eachReplacement(in: element, with: wrong, path: here) {
                    var holder = array
                    holder[index] = inner
                    out.append((below, holder))
                }
            }
        }
        return out
    }

    @Test("no member of any wire type refuses the document over its type",
          arguments: wrongValues.keys.sorted())
    func noMemberRefusesTheDocument(_ name: String) throws {
        let wrong = try JSONSerialization.jsonObject(
            with: Data(try #require(Self.wrongValues[name]).utf8), options: .fragmentsAllowed)
        let whole = try JSONSerialization.jsonObject(with: EverySchemaKeyTests.document)
        let replacements = Self.eachReplacement(in: whole, with: wrong).filter { $0.path != "/coffeejson" }
        #expect(replacements.count == 177)
        for (path, tree) in replacements {
            guard JSONSerialization.isValidJSONObject(tree) else { Issue.record("INVALID \(path) \(type(of: tree))"); continue }
            let data = try JSONSerialization.data(withJSONObject: tree)
            #expect(throws: Never.self, "\(path) as \(name), through JSONDecoder") {
                try JSONDecoder().decode(Document.self, from: data)
            }
            do {
                _ = try Codec.decodeDocument(data)
            } catch let error as ImportError {
                // Left without what it needs, a recipe can still be missing a
                // member, and a document can be empty: neither is a refusal
                // over a type.
                switch error {
                case .validation(.missingRequiredField), .decode(.emptyDocument): break
                default: Issue.record("\(path) as \(name): \(error)")
                }
            }
        }
    }

    @Test("an app's own decoder reads a recipe past its wrong-typed members, at any depth")
    func anAppsOwnDecoderReadsLeniently() throws {
        let recipe = try JSONDecoder().decode(Recipe.self, from: Data(#"""
        {"title": 5, "method": "pour_over", "ratio": "1:16", "recommended": "yes",
         "coffee": {"value": "15", "min": 14, "unit": "gram"},
         "water": {"value": 250},
         "grind": {"grinder": {"id": 7, "brand": "Example"}, "microns_approx": "700"},
         "steps": [17, null, {"at_s": "0", "label": "Bloom"}, "pour", {"at_s": 45}],
         "images": [1, "https://example.com/cup.jpg"],
         "additions": [{"amount": {"value": 80, "unit": "gram"}}, {"type": "ice", "note": 4}],
         "localizations": {"ja": 7, "de": {"title": "Sonntag", "steps": "keine"}}}
        """#.utf8))
        #expect(recipe.title == nil)
        #expect(recipe.method == "pour_over")
        #expect(recipe.ratio == nil)
        #expect(recipe.recommended == nil)
        #expect(recipe.coffee == Quantity(min: 14, unit: "gram"))
        #expect(recipe.water == nil)
        #expect(recipe.grind == Grind(grinder: Gear(brand: "Example")))
        #expect(recipe.steps == [Step(label: "Bloom"), Step(atSeconds: 45)])
        #expect(recipe.images == ["https://example.com/cup.jpg"])
        #expect(recipe.additions == [Addition(type: "ice")])
        #expect(recipe.localizations == ["de": RecipeLocalization(title: "Sonntag")])
    }
}
