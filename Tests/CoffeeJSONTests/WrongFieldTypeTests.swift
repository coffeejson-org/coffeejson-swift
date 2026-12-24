import Testing
import Foundation
@testable import CoffeeJSON

/// A member of the wrong JSON type is ignored and the rest of the document is
/// read, as an unknown member is. `.notADocument` still means one thing: the
/// envelope could not be read.
///
/// The second half of this suite matters most. Reading past a wrong type is
/// safe only if the inputs that are not documents still report
/// `.notADocument`, so those inputs are pinned here.
@Suite("Wrong field type")
struct WrongFieldTypeTests {
    @Test("a bean's roaster written as a bare string is ignored, and the bean is read")
    func bareStringRoasterIsIgnored() throws {
        let bean = try decodeBean(#"{"coffeejson":"1.0","beans":[{"name":"Nano Challa","roaster":"Example Roastery"}]}"#)
        #expect(bean.name == "Nano Challa")
        #expect(bean.roaster == nil)
    }

    @Test("a wrong type deep in a collection is ignored, and its neighbors are read")
    func deepWrongTypeIsIgnored() throws {
        let bean = try decodeBean(#"{"coffeejson":"1.0","beans":[{"name":"Nano Challa","roast_level":"light","roast_agtron":"sixty-five"}]}"#)
        #expect(bean.roastAgtron == nil)
        #expect(bean.roastLevel == "light")
    }

    private static let validRecipe = #"""
        {"title":"V60","coffee":{"value":15,"unit":"gram"},"water":{"value":250,"unit":"gram"}}
        """#

    @Test("an envelope collection written as a scalar is ignored, and the other collection is read")
    func wrongTypeOnAnEnvelopeCollection() throws {
        let document = try decodeDocument(#"{"coffeejson":"1.0","beans":[{"name":"Nano Challa"}],"recipes":"nope"}"#)
        #expect(document.beans.map(\.name) == ["Nano Challa"])
        #expect(document.recipes.isEmpty)
        #expect(throws: ImportError.decode(.emptyDocument)) {
            try decodeDocument(#"{"coffeejson":"1.0","recipes":"nope"}"#)
        }
    }

    // Envelope § Fields: an element that is not an object is ignored and does
    // not count. All three collections, because the rule is the envelope's and
    // not one collection's.
    @Test("a collection element that is not an object is ignored, and the rest is read",
          arguments: ["17", "null", #""V60""#, "[]", "true"])
    func nonObjectCollectionElementIsIgnored(_ element: String) throws {
        let document = try decodeDocument(#"""
            {"coffeejson":"1.0","beans":[\#(element),{"name":"Nano Challa"}],
             "recipes":[\#(element),\#(Self.validRecipe),\#(element)],
             "tastings":[{"rating":4},\#(element)]}
            """#)
        #expect(document.beans.map(\.name) == ["Nano Challa"])
        #expect(document.recipes.map(\.title) == ["V60"])
        #expect(document.tastings.map(\.rating) == [4])
    }

    @Test("an element that is ignored does not count, so the single bean beside it is the recipe's")
    func anIgnoredElementDoesNotCount() throws {
        let document = try decodeDocument(
            #"{"coffeejson":"1.0","beans":[null,{"name":"Nano Challa"}],"recipes":[\#(Self.validRecipe)]}"#)
        #expect(document.recipesShareSingleBean)
        #expect(document.associatedBean(forRecipeAt: 0)?.name == "Nano Challa")
    }

    @Test("each object keeps its own carried bytes beside an element that is ignored")
    func carriedBytesStayWithTheirObject() throws {
        let document = try decodeDocument(#"""
            {"coffeejson":"1.0","beans":[17,{"name":"First","x":1},null,{"name":"Second","x":2}],
             "recipes":["V60",{"title":"A","coffee":{"value":15,"unit":"gram"},"ratio":16,"x":1},
                        17,{"title":"B","coffee":{"value":15,"unit":"gram"},"ratio":16,"x":2}]}
            """#)
        func carried(_ data: Data?) throws -> Int? {
            (try JSONSerialization.jsonObject(with: try #require(data)) as? [String: Any])?["x"] as? Int
        }
        #expect(try document.beans.map { try carried($0.rawJSON) } == [1, 2])
        #expect(try document.recipes.map { try carried($0.rawJSON) } == [1, 2])
    }

    @Test("a collection of nothing but such elements is empty",
          arguments: [
            #"{"coffeejson":"1.0","recipes":[17]}"#,
            #"{"coffeejson":"1.0","recipes":[null]}"#,
            #"{"coffeejson":"1.0","beans":[null],"recipes":[17,"Sunday V60"]}"#,
            #"{"coffeejson":"1.0","beans":[[]],"tastings":[{"rating":4}]}"#,
          ])
    func nothingButSuchElementsIsEmpty(_ json: String) {
        #expect(throws: ImportError.decode(.emptyDocument)) {
            try decodeDocument(json)
        }
    }

    @Test("a member of the wrong type in a recipe is ignored, and the recipe is read")
    func wrongTypedRecipeMemberIsIgnored() throws {
        let recipe = try decodeRecipe(#"""
            {"coffeejson":"1.0","recipes":[{"title":"V60","coffee":{"value":15,"unit":"gram"},
              "water":{"value":250,"unit":"gram"},"water_temp":"hot"}]}
            """#)
        #expect(recipe.waterTemperatureCelsius == nil)
        #expect(recipe.waterNominalGrams == 250)
    }

    @Test("JSON with no envelope member is still not a document")
    func noEnvelopeMemberIsStillNotADocument() {
        #expect(throws: ImportError.decode(.notADocument)) {
            try decodeDocument(#"{"beans":[{"name":"Nano Challa"}]}"#)
        }
    }

    // A string is the member's declared type, so the envelope is this format's
    // and the fault is the version it states — not the identity of the document.
    @Test("an envelope member that states no version is unsupported, not undocumented")
    func unparseableVersionIsUnsupported() {
        #expect(throws: ImportError.decode(.unsupportedVersion(documentMajor: nil, supportedMajor: 1))) {
            try decodeDocument(#"{"coffeejson":"banana","beans":[{"name":"Nano Challa"}]}"#)
        }
    }

    @Test("an envelope member that is not a string is still not a document, not a named field")
    func nonStringEnvelopeMemberIsStillNotADocument() {
        // The envelope member is the format's identity rather than a field a
        // document merely got wrong, so it keeps the format-level verdict — the
        // same reading the spec's own reference reader takes.
        #expect(throws: ImportError.decode(.notADocument)) {
            try decodeDocument(#"{"coffeejson":1.0,"beans":[{"name":"Nano Challa"}]}"#)
        }
    }

    @Test("JSON that is not an object at all is still not a document")
    func nonObjectRootIsStillNotADocument() {
        #expect(throws: ImportError.decode(.notADocument)) {
            try decodeDocument("[1,2,3]")
        }
    }

    @Test("an envelope member that is null is not a document")
    func nullEnvelopeMemberIsNotADocument() {
        #expect(throws: ImportError.decode(.notADocument)) {
            try decodeDocument(#"{"coffeejson":null,"recipes":[\#(Self.validRecipe)]}"#)
        }
    }

    @Test("a null root is not a document")
    func nullRootIsNotADocument() {
        #expect(throws: ImportError.decode(.notADocument)) {
            try decodeDocument("null")
        }
    }

    @Test("a null among a recipe's steps is ignored, and the other steps keep their order")
    func nestedNullIsIgnored() throws {
        let recipe = try decodeRecipe(#"""
            {"coffeejson":"1.0","recipes":[{"title":"V60","coffee":{"value":15,"unit":"gram"},
              "water":{"value":250,"unit":"gram"},
              "steps":[null,{"at_s":0,"to_water":{"value":50,"unit":"gram"}},17,{"at_s":45,"to_water":{"value":250,"unit":"gram"}}]}]}
            """#)
        #expect(recipe.pourSteps.map(\.atSeconds) == [0, 45])
    }

    @Test("a bare null read as a recipe or a bean is not a document, as a bare array is not")
    func bareNullObjectIsNotADocument() {
        #expect(throws: ImportError.decode(.notADocument)) {
            try Codec.importedRecipe(from: Data("null".utf8))
        }
        #expect(throws: ImportError.decode(.notADocument)) {
            try Codec.importedBean(from: Data("null".utf8))
        }
        #expect(throws: ImportError.decode(.notADocument)) {
            try Codec.importedRecipe(from: Data("[1,2,3]".utf8))
        }
    }

    @Test("a missing required field still reports that field, not a wrong type")
    func missingRequiredFieldIsUnchanged() {
        #expect(throws: ImportError.validation(.missingRequiredField("coffee"))) {
            try decodeDocument(#"{"coffeejson":"1.0","recipes":[{"title":"V60","water":{"value":250,"unit":"gram"}}]}"#)
        }
    }

    @Test("text that is not JSON at all still reports notJSON")
    func notJSONIsUnchanged() {
        #expect(throws: ImportError.decode(.notJSON)) {
            try decodeDocument("not json at all")
        }
    }
}
