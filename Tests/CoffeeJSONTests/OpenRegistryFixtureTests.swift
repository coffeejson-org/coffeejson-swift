import Testing
import Foundation
@testable import CoffeeJSON
import CoffeeJSONSchemaTesting

/// The spec fixture for unknown open-registry values in a document from a
/// later minor version. Each value arrives unchanged, and only the typed view
/// reads it as `nil`.
@Suite("Open registry values from a later minor")
struct OpenRegistryFixtureTests {
    static let path = "fixtures/valid/forward-compat-unknown-registry-values.json"

    private func fixture() throws -> Data {
        try Data(contentsOf: try #require(SchemaSource.file(at: Self.path)))
    }

    @Test("the fixture imports, carrying each unknown value verbatim",
          .enabled(if: SchemaSource.file(at: OpenRegistryFixtureTests.path) != nil))
    func importsVerbatim() throws {
        let document = try Codec.decodeDocument(try fixture())

        let recipe = try #require(document.recipes.first)
        #expect(recipe.pourSteps.map(\.cumulativeWater) == [.grams(320)])
        let addition = try #require(recipe.additions.first)
        #expect(addition.type == "oat_milk")
        #expect(KnownAdditionType(rawValue: addition.type) == nil)

        let producer = try #require(document.beans.first?.origin?.items.first?.producers.first)
        #expect(producer.name == "Example Washing Station")
        #expect(producer.role == "drying_yard_operator")
        #expect(KnownProducerRole(rawValue: try #require(producer.role)) == nil)
    }

    @Test("the vended validator agrees the fixture is valid",
          .enabled(if: SchemaSource.isAvailable
                   && SchemaSource.file(at: OpenRegistryFixtureTests.path) != nil))
    func validatorAccepts() throws {
        let validator = SchemaValidator(schema: try #require(SchemaSource.root))
        let object = try JSONSerialization.jsonObject(with: try fixture())
        #expect(validator.validate(object).isEmpty)
    }
}
