import Testing
import Foundation
@testable import CoffeeJSON

/// The listed text is refused as not JSON, however the reader's underlying
/// decoder is configured. A malformed number or string in a member the reader
/// never reads is not covered: the decoder checks a value only when it reads it.
@Suite("Non-JSON text")
struct NonJSONTextTests {
    private static let recipe = #"{"title":"V60","coffee":{"value":15,"unit":"gram"},"water":{"value":250,"unit":"gram"}}"#

    static let documents: [(name: String, text: String)] = [
        ("trailing comma in the root object", #"{"coffeejson":"1.0","recipes":[\#(recipe)],}"#),
        ("trailing comma in a nested object", #"{"coffeejson":"1.0","recipes":[{"title":"V60","coffee":{"value":15,"unit":"gram",},"water":{"value":250,"unit":"gram"}}]}"#),
        ("trailing comma in a nested array", #"{"coffeejson":"1.0","recipes":[\#(recipe),]}"#),
        ("trailing comma before a newline and the closing brace", "{\"coffeejson\":\"1.0\",\"recipes\":[\(recipe)],\n\t}"),
        ("trailing comma after a string holding an escaped quote", #"{"coffeejson":"1.0","beans":[{"name":"a \", b","roaster":{"name":"x"},}]}"#),
        ("trailing comma in an array of strings", #"{"coffeejson":"1.0","beans":[{"name":"Nano Challa","flavor_notes":["plum",]}]}"#),
        ("line comment", "{\"coffeejson\":\"1.0\",\"recipes\":[\(recipe)]} // note"),
        ("block comment", "{\"coffeejson\":\"1.0\", /* note */ \"recipes\":[\(recipe)]}"),
        ("single-quoted string", #"{'coffeejson':'1.0','recipes':[\#(recipe)]}"#),
        ("unquoted key", #"{coffeejson:"1.0","recipes":[\#(recipe)]}"#),
        ("leading plus on a number", #"{"coffeejson":"1.0","recipes":[{"title":"V60","coffee":{"value":+15,"unit":"gram"},"water":{"value":250,"unit":"gram"}}]}"#),
        ("NaN literal", #"{"coffeejson":"1.0","recipes":[{"title":"V60","coffee":{"value":NaN,"unit":"gram"},"water":{"value":250,"unit":"gram"}}]}"#),
        ("Infinity literal", #"{"coffeejson":"1.0","recipes":[{"title":"V60","coffee":{"value":Infinity,"unit":"gram"},"water":{"value":250,"unit":"gram"}}]}"#),
        ("hex number", #"{"coffeejson":"1.0","recipes":[{"title":"V60","coffee":{"value":0x0F,"unit":"gram"},"water":{"value":250,"unit":"gram"}}]}"#),
        ("leading zero", #"{"coffeejson":"1.0","recipes":[{"title":"V60","coffee":{"value":015,"unit":"gram"},"water":{"value":250,"unit":"gram"}}]}"#),
        ("trailing garbage after the root", #"{"coffeejson":"1.0","recipes":[\#(recipe)]} x"#),
    ]

    @Test("decodeDocument refuses it as not JSON", arguments: documents)
    func decodeDocumentRefuses(_ sample: (name: String, text: String)) {
        #expect(throws: ImportError.decode(.notJSON), "\(sample.name)") {
            try Codec.decodeDocument(Data(sample.text.utf8))
        }
    }

    @Test("a bare recipe with a trailing comma is refused as not JSON")
    func bareRecipeRefuses() {
        #expect(throws: ImportError.decode(.notJSON)) {
            try Codec.importedRecipe(from: Data(#"{"title":"V60","coffee":{"value":15,"unit":"gram"},"water":{"value":250,"unit":"gram"},}"#.utf8))
        }
    }

    @Test("a bare bean with a trailing comma is refused as not JSON")
    func bareBeanRefuses() {
        #expect(throws: ImportError.decode(.notJSON)) {
            try Codec.importedBean(from: Data(#"{"name":"Nano Challa",}"#.utf8))
        }
    }

    @Test("UTF-16 and UTF-32 text is not JSON, with or without a trailing comma",
          arguments: [String.Encoding.utf16LittleEndian, .utf16BigEndian, .utf32LittleEndian, .utf32BigEndian],
          ["{\"coffeejson\":\"1.0\",\"recipes\":[\(recipe)]}", "{\"coffeejson\":\"1.0\",\"recipes\":[\(recipe)],}"])
    func wideTextIsRefused(_ encoding: String.Encoding, _ text: String) throws {
        let data = try #require(text.data(using: encoding))
        #expect(throws: ImportError.decode(.notJSON)) { try Codec.decodeDocument(data) }
    }

    @Test("a comma, bracket or escaped quote inside a string is text, not structure")
    func commasInsideStringsAreText() throws {
        let json = #"{"coffeejson":"1.0","beans":[{"name":"a \", ,} b ,]","description":"\\"}]}"#
        let bean = try #require(try Codec.decodeDocument(Data(json.utf8)).beans.first)
        #expect(bean.name == #"a ", ,} b ,]"#)
    }
}
