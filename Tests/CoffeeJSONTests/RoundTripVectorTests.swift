import Foundation
import Testing
@testable import CoffeeJSON
import CoffeeJSONSchemaTesting

/// The format's round-trip vectors, through the export seam: a consumer stores
/// what it imported and shares it again, and the written document still states
/// what each vector preserves. Absent a spec checkout the suite skips, on
/// ``SchemaSource``'s terms.
@Suite("Shared round-trip vectors")
struct RoundTripVectorTests {
    static let path = "fixtures/round-trip/round-trip-vectors.json"

    struct Vector: Sendable, CustomTestStringConvertible {
        let name: String
        let json: Data
        var testDescription: String { name }
    }

    static let vectors: [Vector] = {
        guard let url = SchemaSource.file(at: path),
              let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = root["vectors"] as? [[String: Any]] else { return [] }
        return list.compactMap { vector in
            guard let name = vector["name"] as? String,
                  let json = try? JSONSerialization.data(withJSONObject: vector) else { return nil }
            return Vector(name: name, json: json)
        }
    }()

    private struct StoredRecipe: RecipeConvertible {
        var imported: ImportedRecipe
        var storedWater: Quantity?

        var wireRecipe: Recipe {
            Recipe(title: imported.title, coffee: .grams(imported.coffeeGrams), water: storedWater)
        }
        var carriedRecipeJSON: Data? { imported.rawJSON }
        var ownedRecipeKeys: Set<Recipe.WireKey> { [.title, .coffee, .water] }
    }

    private func value(at pointer: String, in node: Any) -> Any? {
        pointer.split(separator: "/", omittingEmptySubsequences: false).dropFirst()
            .map { $0.replacingOccurrences(of: "~1", with: "/").replacingOccurrences(of: "~0", with: "~") }
            .reduce(Optional(node)) { node, token in
                if let object = node as? [String: Any] { return object[token] }
                if let array = node as? [Any], let i = Int(token), array.indices.contains(i) { return array[i] }
                return nil
            }
    }

    /// The preserved brew water each recipe states in milliliters.
    private func volumeWaterPointers(_ vector: Vector) throws -> [String] {
        let root = try #require(try JSONSerialization.jsonObject(with: vector.json) as? [String: Any])
        return (root["preserve"] as? [[String: Any]] ?? []).compactMap { entry in
            guard let pointer = entry["pointer"] as? String,
                  pointer.wholeMatch(of: /\/recipes\/\d+\/water/) != nil,
                  (entry["value"] as? [String: Any])?["unit"] as? String == "milliliter" else { return nil }
            return pointer
        }
    }

    /// Each preserved pointer the written document no longer holds.
    private func lost(_ vector: Vector, storing water: (ImportedRecipe) -> Quantity?) throws -> [String] {
        let root = try #require(try JSONSerialization.jsonObject(with: vector.json) as? [String: Any])
        let document = try JSONSerialization.data(withJSONObject: try #require(root["document"]))
        let preserve = try #require(root["preserve"] as? [[String: Any]])
        let imported = try Codec.decodeDocument(document)
        let written = try Codec.encode(recipes: imported.recipes.map {
            StoredRecipe(imported: $0, storedWater: water($0))
        })
        let tree = try JSONSerialization.jsonObject(with: written)
        return preserve.compactMap { entry in
            let pointer = entry["pointer"] as? String ?? ""
            let held = value(at: pointer, in: tree) as? NSObject
            return held?.isEqual(entry["value"]) == true ? nil : pointer
        }
    }

    @Test("the corpus is present and non-empty", .enabled(if: SchemaSource.file(at: path) != nil))
    func corpusLoads() {
        #expect(!Self.vectors.isEmpty)
    }

    @Test("storing the stated water keeps every preserved value",
          .enabled(if: !vectors.isEmpty), arguments: vectors)
    func storedAsStated(_ vector: Vector) throws {
        #expect(try lost(vector, storing: \.water) == [])
    }

    @Test("storing the nominal mass as grams fails the vector",
          .enabled(if: !vectors.isEmpty), arguments: vectors)
    func storedAsNominalGrams(_ vector: Vector) throws {
        #expect(try lost(vector, storing: { $0.waterNominalGrams.map(Quantity.grams) }) == volumeWaterPointers(vector))
    }
}
