import Foundation
import Testing
import CoffeeJSONSchemaTesting
@testable import CoffeeJSON

/// A share writes each number as the shortest decimal that reads back to the
/// same value. These tests read the bytes: `93.200000000000003` and `93.2` are
/// one `Double`, so a comparison of parsed values passes either way.
@Suite("Number spelling")
struct NumberSpellingTests {
    private struct Carried: RecipeConvertible, BeanConvertible {
        var raw: Data?
        var recipe = Recipe(title: "unused")
        var ownedRecipeKeys: Set<Recipe.WireKey> = []

        var wireRecipe: Recipe { recipe }
        var carriedRecipeJSON: Data? { raw }
        var wireBean: Bean { Bean(name: "unused") }
        var carriedBeanJSON: Data? { raw }
        var ownedBeanKeys: Set<Bean.WireKey> { [] }
    }

    private static func recipe(ext: String) -> String {
        #"{"title":"T","coffee":{"value":15,"unit":"gram"},"water":{"value":250,"unit":"gram"},"ext":{"n":\#(ext)}}"#
    }

    private static func sharedAgain(_ document: Data) throws -> Data {
        let imported = try Codec.decodeDocument(document)
        return try Codec.encode(
            beans: imported.beans.map { Carried(raw: $0.rawJSON) },
            recipes: imported.recipes.map { Carried(raw: $0.rawJSON) })
    }

    static let spellings: [(written: String, shared: String)] = [
        ("93.2", "93.2"),
        ("0.1", "0.1"),
        ("-0.7", "-0.7"),
        ("1.5e-7", "1.5e-07"),
        ("1e300", "1e+300"),
        // Two neighbors that 16 digits cannot tell apart from 0.3 and 93.2.
        ("0.30000000000000004", "0.30000000000000004"),
        ("93.20000000000002", "93.20000000000002"),
        // A trailing zero is not part of a number's value.
        ("93.20", "93.2"),
        ("18.0", "18"),
        ("94", "94"),
        // An integer or a decimal past a Double's precision stays exact.
        ("9007199254740993", "9007199254740993"),
        ("-9007199254740993", "-9007199254740993"),
        ("18446744073709551615", "18446744073709551615"),
        ("123456789012345678901234567890", "123456789012345678901234567890"),
        ("0.1234567890123456789", "0.1234567890123456789"),
        // `NSNumber` holds both, and `1` equals `true` there.
        ("[1,true,0,false,null]", "[1,true,0,false,null]"),
        (#"[{"a/b":"é \" 93.20"},[],{}]"#, #"[{"a\/b":"é \" 93.20"},[],{}]"#),
        (#"["93.200000000000003\\",0.1]"#, #"["93.200000000000003\\",0.1]"#),
    ]

    @Test("a number in a carried field keeps its value and loses any float noise", arguments: spellings)
    func carried(_ spelling: (written: String, shared: String)) throws {
        let document = Data(#"{"coffeejson":"1.3","recipes":[\#(Self.recipe(ext: spelling.written))]}"#.utf8)
        let expected = #""n":\#(spelling.shared)}"#

        let slice = try #require(try Codec.decodeDocument(document).recipes.first?.rawJSON)
        #expect(String(decoding: slice, as: UTF8.self).contains(expected))
        #expect(String(decoding: try Self.sharedAgain(document), as: UTF8.self).contains(expected))
    }

    @Test("one document decoded many times is one value, carried bytes included")
    func decodesAlike() throws {
        let document = Data(#"{"coffeejson":"1.3","recipes":[\#(Self.recipe(ext: "[93.2]"))]}"#.utf8)
        let first = try Codec.decodeDocument(document)
        for _ in 0 ..< 50 { #expect(try Codec.decodeDocument(document) == first) }
    }

    @Test("any Double is written in its shortest form")
    func anyDouble() throws {
        var bits: UInt64 = 1
        for _ in 0 ..< 20_000 {
            bits = bits &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            let value = Double(bitPattern: bits)
            guard value.isFinite else { continue }
            let text = String(decoding: try shortestNumberData(withJSONObject: [value]), as: UTF8.self)
            let token = text.dropFirst().dropLast()
            try #require(Double(token) == value)
            // A whole number may be spelled out in digits rather than as 1e+16.
            if token.contains(where: { ".e".contains($0) }) {
                try #require(String(token) == Self.shortest(value))
            }
        }
    }

    /// An app decodes a link on a background thread, whose stack is 512 KB, and
    /// the link's author chooses the depth. An overflow ends the process.
    @Test("a deeply nested carried field is shared from a background thread's stack")
    func deepNesting() async throws {
        let depth = 300
        let ext = String(repeating: #"{"a":"#, count: depth) + "93.2" + String(repeating: "}", count: depth)
        let document = Data(#"{"coffeejson":"1.3","recipes":[\#(Self.recipe(ext: ext))]}"#.utf8)
        let shared: Data? = await withCheckedContinuation { continuation in
            let thread = Thread { continuation.resume(returning: try? Self.sharedAgain(document)) }
            thread.stackSize = 512 * 1024
            thread.start()
        }
        #expect(String(decoding: try #require(shared), as: UTF8.self).contains(#""a":93.2}"#))
    }

    @Test("bytes a model stored with float noise are shared without it")
    func storedNoise() throws {
        let stored = Data(Self.recipe(ext: "[93.200000000000003,0.10000000000000001]").utf8)
        let shared = try Codec.encode(recipes: [Carried(raw: stored)])
        #expect(String(decoding: shared, as: UTF8.self).contains(#""n":[93.2,0.1]}"#))
    }

    @Test("an owned number is written as it was typed")
    func owned() throws {
        let typed = Recipe(title: "T", coffee: .grams(15.1), waterTemp: .celsius(93.2))
        let shared = try Codec.encode(recipes: [
            Carried(raw: Data(Self.recipe(ext: "0").utf8), recipe: typed, ownedRecipeKeys: [.coffee, .waterTemp]),
        ])
        let text = String(decoding: shared, as: UTF8.self)
        #expect(text.contains(":93.2") && text.contains(":15.1"))
        #expect(!text.contains("93.20") && !text.contains("15.10"))
    }

    @Test("a Fahrenheit temperature converts to the Celsius number the format's formula gives",
          arguments: [(203.0, 95.0), (212, 100), (32, 0), (200, 93.33333333333333)])
    func fahrenheit(_ written: Double, _ celsius: Double) {
        #expect(Quantity(value: written, unit: "fahrenheit").celsius == celsius)
    }

    /// The number tokens of a JSON text, each read as a `Double`, with every
    /// string taken out first.
    private static func numbers(in json: Data) -> [(token: String, value: Double)] {
        String(decoding: json, as: UTF8.self)
            .replacing(/"(?:\\.|[^"\\])*"/, with: "\"\"")
            .matches(of: /-?\d+(?:\.\d+)?(?:[eE][-+]?\d+)?/)
            .map { (String($0.output), Double($0.output)!) }
    }

    @Test("every number in every published recipe survives a share, in its shortest form",
          .enabled(if: SchemaSource.isAvailable))
    func corpus() throws {
        let directory = try #require(SchemaSource.file(at: "recipes"))
        let files = try FileManager.default
            .contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" && $0.lastPathComponent != "catalog.json" }
        try #require(files.count > 50)

        var noisy: [String] = []
        for file in files {
            let source = try Data(contentsOf: file)
            let shared = Self.numbers(in: try Self.sharedAgain(source))
            #expect(shared.map(\.value).sorted() == Self.numbers(in: source).map(\.value).sorted(),
                    "\(file.lastPathComponent)")
            if shared.contains(where: { $0.token != Self.shortest($0.value) }) {
                noisy.append(file.lastPathComponent)
            }
        }
        #expect(noisy.sorted() == [])
    }

    private static func shortest(_ value: Double) -> String {
        let text = "\(value)"
        return text.hasSuffix(".0") ? String(text.dropLast(2)) : text
    }
}
