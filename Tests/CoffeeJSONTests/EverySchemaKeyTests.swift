import Foundation
import Testing
@testable import CoffeeJSON
import CoffeeJSONSchemaTesting

/// One document that states every key the schema declares, read into the wire
/// types and written back. A key the types name with the wrong Swift type does
/// not come back as it went in, which a search for the key's name cannot see.
@Suite("Every schema key goes in and comes back")
struct EverySchemaKeyTests {
    // Every number that the schema lets carry a fraction carries one: an
    // integer reads into a `Double` and an `Int` alike.
    static let document = Data(#"""
    {
      "coffeejson": "1.4",
      "generator": { "name": "Example Writer", "version": "2.5", "url": "https://example.com/writer" },
      "beans": [{
        "id": "nano-challa",
        "name": "Nano Challa",
        "roaster": { "name": "Example Roasters", "url": "https://example.com", "type": "organization", "role": "exporter" },
        "url": "https://example.com/nano-challa",
        "images": ["https://example.com/bag.jpg"],
        "origin": {
          "type": "single",
          "items": [{
            "name": "Lot 7",
            "country": "ET",
            "region": "Jimma",
            "producers": [{ "name": "Nano Challa Cooperative", "role": "cooperative" }],
            "altitude": { "value": 1950.5, "min": 1900.5, "max": 2000.5, "unit": "meter" },
            "varietals": ["Heirloom"],
            "process": ["washed"],
            "harvest_time": "2026",
            "percentage": 62.5
          }]
        },
        "process": ["washed"],
        "drying_method": "raised_bed",
        "varietals": ["Heirloom"],
        "roast_level": "light",
        "roast_agtron": 62.5,
        "rest_days": { "min": 7.5, "max": 30.5 },
        "roast_date": "2026-12-01",
        "production_roaster": "Example CR-70",
        "decaf": false,
        "form": "bean",
        "preferred_extraction": "filter",
        "certifications": ["organic"],
        "roaster_notes": ["peach"],
        "description": "A washed lot.",
        "lang": "en",
        "localizations": { "ja": { "name": "ナノ・チャラ", "description": "水洗式。", "roaster_notes": ["桃"] } }
      }],
      "recipes": [{
        "id": "sunday",
        "title": "Sunday V60",
        "description": "A slow morning cup.",
        "method": "pour_over",
        "basis": "water",
        "brewer": { "id": "custom", "brand": "Example", "model": "Dripper", "variant": "02", "label": "Example Dripper 02" },
        "coffee": { "value": 15.5, "min": 15.25, "max": 15.75, "unit": "gram" },
        "water": { "value": 250.5, "min": 250.25, "max": 250.75, "unit": "milliliter" },
        "yield": { "value": 220.5, "unit": "gram" },
        "ratio": 16.5,
        "water_temp": { "value": 93.5, "min": 92.5, "max": 94.5, "unit": "celsius" },
        "grind": { "grinder": { "id": "comandante-c40" }, "setting": "22 clicks", "microns_approx": 700.5, "size": "medium_fine" },
        "pressure": { "value": 9.5, "min": 8.5, "max": 9.75, "unit": "bar" },
        "preinfusion_s": 5.5,
        "basket": { "id": "vst-precision" },
        "filter": { "material": "paper", "label": "Tabbed 02" },
        "steps": [{
          "kind": "bloom",
          "at_s": 0.5,
          "to_water": { "value": 50.5, "unit": "gram" },
          "instruction": "Wet the bed.",
          "label": "Bloom",
          "action_duration_s": 10.5
        }],
        "finish_s": 180.5,
        "finish_window_s": { "min": 170.5, "max": 190.5 },
        "lang": "en",
        "bean_ref": "nano-challa",
        "author": { "name": "A. Brewer", "url": "https://example.com/a", "type": "person" },
        "based_on": "https://example.com/recipes/sunday",
        "images": ["https://example.com/cup.jpg"],
        "date_published": "2026-12-01",
        "recommended": true,
        "notes": "Swirl once.",
        "additions": [{
          "type": "ice",
          "amount": { "value": 80.5, "unit": "gram" },
          "temperature": { "value": 0.5, "unit": "celsius" },
          "note": "In the server."
        }],
        "localizations": {
          "ja": {
            "title": "日曜のV60",
            "description": "ゆっくりの一杯。",
            "notes": "一度まわす。",
            "steps": [{ "instruction": "粉を湿らせる。", "label": "蒸らし" }]
          }
        }
      }],
      "tastings": [{
        "id": "monday",
        "recipe_ref": "sunday",
        "bean_ref": "nano-challa",
        "rating": 4,
        "perceived": { "extraction": -0.25, "strength": 0.25 },
        "descriptors": ["peach"],
        "note": "Sweet.",
        "lang": "en",
        "measured": { "tds": 1.35, "yield": { "value": 221.5, "unit": "gram" } }
      }]
    }
    """#.utf8)

    @Test("the wire types write back every member as they read it")
    func everyMemberComesBack() throws {
        let read = try JSONDecoder().decode(Document.self, from: Self.document)
        let written = try JSONSerialization.jsonObject(with: JSONEncoder().encode(read)) as? NSDictionary
        let stated = try JSONSerialization.jsonObject(with: Self.document) as? NSDictionary
        #expect(written == stated)
    }

    /// Every key the schema declares, as `<owning definition>.<key>`: an inline
    /// object is its own owner, so `generator`'s members are not the document's.
    private static func declaredKeys(_ schema: [String: Any]) -> Set<String> {
        var keys: Set<String> = []
        func walk(_ node: Any?, _ owner: String) {
            guard let node = node as? [String: Any] else { return }
            for (key, sub) in node["properties"] as? [String: Any] ?? [:] {
                keys.insert("\(owner).\(key)")
                walk(sub, inlineObject(sub) != nil ? "\(owner).\(key)" : owner)
            }
            walk(node["items"], owner)
            for word in ["allOf", "anyOf", "oneOf"] {
                for branch in node[word] as? [Any] ?? [] { walk(branch, owner) }
            }
            for word in ["if", "then", "else"] { walk(node[word], owner) }
            for (name, definition) in node["$defs"] as? [String: Any] ?? [:] { walk(definition, name) }
        }
        walk(schema, "document")
        return keys
    }

    private static func inlineObject(_ node: Any?) -> [String: Any]? {
        guard let node = node as? [String: Any] else { return nil }
        if node["properties"] != nil { return node }
        if let items = node["items"] as? [String: Any], items["properties"] != nil { return node }
        return nil
    }

    /// The keys `value` states, named as ``declaredKeys(_:)`` names them.
    private static func statedKeys(in value: Any, schema: [String: Any]) -> Set<String> {
        let definitions = schema["$defs"] as? [String: Any] ?? [:]
        var keys: Set<String> = []
        func walk(_ node: Any?, _ value: Any, _ owner: String) {
            guard let node = node as? [String: Any] else { return }
            if let reference = node["$ref"] as? String, let name = reference.split(separator: "/").last {
                return walk(definitions[String(name)], value, String(name))
            }
            if let elements = value as? [Any] {
                for element in elements { walk(node["items"], element, owner) }
            }
            guard let object = value as? [String: Any] else { return }
            if let properties = node["properties"] as? [String: Any] {
                for (key, member) in object {
                    guard let sub = properties[key] else { continue }
                    keys.insert("\(owner).\(key)")
                    walk(sub, member, inlineObject(sub) != nil ? "\(owner).\(key)" : owner)
                }
            } else if let entry = node["additionalProperties"] {
                for member in object.values { walk(entry, member, owner) }
            }
        }
        walk(schema, value, "document")
        return keys
    }

    @Test("the document states every key the schema declares", .enabled(if: SchemaSource.isAvailable))
    func theDocumentStatesEveryKey() throws {
        let schema = try #require(SchemaSource.root)
        let stated = Self.statedKeys(in: try JSONSerialization.jsonObject(with: Self.document), schema: schema)
        let declared = Self.declaredKeys(schema)
        #expect(declared.subtracting(stated).sorted() == [])
        #expect(stated.subtracting(declared).sorted() == [])
        #expect(declared.count >= 141)
    }
}
