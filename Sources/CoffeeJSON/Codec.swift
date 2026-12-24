import Foundation

/// Decodes and validates a CoffeeJSON document into an `ImportedDocument`.
///
/// The wire format is specified at <https://coffeejson.org>. Structural decoding
/// lives in the DTO layer (`Document`); this type owns the *format semantics*:
/// the version gate, required fields, unit conversion, and step/grind mapping.
/// Consumer-specific concerns — representable-range bounds, rescaling pours to a
/// storage model — live with the consumer.
public enum Codec {
    /// The one CoffeeJSON **major** version this build understands.
    public static let supportedMajorVersion = 1

    /// The version this build **emits**, stamped into every document `encode`
    /// produces. Its major is ``supportedMajorVersion``.
    public static let currentVersion = "1.4"

    /// The format's reserved media type — the `Content-Type` and `Accept` a
    /// CoffeeJSON document travels under. Registration awaits publication; until
    /// then it is the recommended type for headers and file associations.
    public static let mediaType = "application/vnd.coffeejson+json"

    /// Serialize a document to CoffeeJSON bytes with canonical **units** — the
    /// inverse of ``decodeDocument(_:)``. Nil fields are omitted, so no `null`s
    /// reach the wire.
    ///
    /// There is **no canonical byte form**. Neither this path nor the overlay
    /// re-emit promises a key order, so encoding one document twice in one process
    /// can produce two different byte strings.
    /// A content hash of these bytes identifies a *mint*, not a recipe — do not
    /// build a dedupe or identity contract on byte equality. Canonicalize first
    /// if you need one.
    public static func encode(_ document: Document) throws -> Data {
        var document = document
        // An emit states what *this* producer wrote, never what a decoded
        // envelope once said.
        document.version = currentVersion
        document.beans = document.beans?.map { normalizingLinkKeys($0, LinkingKeys.bean) }
        document.recipes = document.recipes?.map {
            labelingRegisteredGear(normalizingLinkKeys($0, LinkingKeys.recipe))
        }
        document.tastings = document.tastings?.map { normalizingLinkKeys($0, LinkingKeys.tasting) }
        do {
            return try JSONEncoder().encode(document)
        } catch let error as EncodingError {
            // A `Double` JSON cannot write is the only way this fails. Rethrown
            // in this package's vocabulary: a caller matching on `ImportError`
            // cannot see an `EncodingError`.
            guard case let .invalidValue(_, context) = error else { throw ImportError.decode(.notJSON) }
            throw ImportError.validation(.nonRepresentableValue(field: leafFieldName(context.codingPath)))
        }
    }

    /// Decode a whole document into an `ImportedDocument`. Each collection is an
    /// array and an absent one reads as empty. A member of the wrong JSON type
    /// is ignored, as an unknown member is, and so is an element of a
    /// collection that is not an object.
    ///
    /// A recipe this model cannot hold, one left without its dose, without both
    /// its brew water and its ratio on a water basis, or without its yield on a
    /// yield basis, is left out and listed in
    /// ``ImportedDocument/skippedRecipes``, and the rest of the document is
    /// read. When that leaves no bean and no recipe, this throws the first such
    /// recipe's error.
    ///
    /// Throws `.emptyDocument` when neither `beans` nor `recipes` holds an
    /// object — tastings alone do not make a document, because a tasting
    /// evaluates something.
    public static func decodeDocument(_ data: Data) throws -> ImportedDocument {
        let document = try decodedAndGated(data)
        // One untyped parse for every collection's raw slices. Best-effort:
        // the raw bytes are never a condition of import, so a failure here
        // leaves `rawJSON` nil and nothing else.
        let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        let wireBeans = document.beans ?? []
        let rawBeanSlices = rawObjects(in: root, key: "beans", pairedWith: wireBeans.count)
        let beans = wireBeans.enumerated().map { index, wire -> ImportedBean in
            var imported = importedBean(from: wire)
            imported.rawJSON = index < rawBeanSlices.count ? rawBeanSlices[index] : nil   // nil-in-place preserves alignment
            return imported
        }
        let wireRecipes = document.recipes ?? []
        let rawSlices = rawObjects(in: root, key: "recipes", pairedWith: wireRecipes.count)
        var recipes: [ImportedRecipe] = []
        var skipped: [SkippedRecipe] = []
        for (index, wire) in wireRecipes.enumerated() {
            do {
                var imported = try importedRecipe(from: wire)
                imported.rawJSON = index < rawSlices.count ? rawSlices[index] : nil
                recipes.append(imported)
            } catch {
                skipped.append(SkippedRecipe(index: index, id: wire.id, reason: error))
            }
        }
        guard !beans.isEmpty || !recipes.isEmpty else {
            // One recipe that cannot be read is the whole fault, and its own
            // error says what to fix where "empty" would not.
            throw skipped.first?.reason ?? .decode(.emptyDocument)
        }
        // Tastings carry no raw slice, because nothing re-emits one.
        let recipeIndex = ReferenceIndex(recipes, withoutIDs: skipped.compactMap(\.id))
        let wireTastings = document.tastings ?? []
        let statedYields = yieldMembers(in: root, pairedWith: wireTastings.count)
        let tastings = wireTastings.enumerated().map { index, wire in
            importedTasting(
                from: wire,
                statesYield: index < statedYields.count ? statedYields[index] : wire.measured?.yield != nil,
                recipes: recipeIndex)
        }
        return ImportedDocument(
            beans: beans, recipes: recipes, tastings: tastings, generator: importedGenerator(from: document.generator),
            skippedRecipes: skipped)
    }

    /// Decode a single **recipe object**, not a document envelope — e.g. to read
    /// a stored raw payload on demand. No version gate, since there is no
    /// envelope; `rawJSON` is set to the input. Throws ``ImportError`` only,
    /// never a Foundation `DecodingError`.
    public static func importedRecipe(from data: Data) throws -> ImportedRecipe {
        var imported = try importedRecipe(from: decodeObject(Recipe.self, from: data))
        imported.rawJSON = data
        return imported
    }

    /// The bean counterpart of ``importedRecipe(from:)``, on the same terms.
    public static func importedBean(from data: Data) throws -> ImportedBean {
        var imported = importedBean(from: try decodeObject(Bean.self, from: data))
        imported.rawJSON = data
        return imported
    }

    /// JSON-decode a bare `recipe` or `bean` object, reporting failures as
    /// ``ImportError``.
    private static func decodeObject<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        // Before parsing, for the reason ``decodedAndGated(_:)`` gives.
        guard String(data: data, encoding: .utf8) != nil else { throw ImportError.decode(.notUTF8) }
        try rejectTrailingComma(in: data)
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch let error as DecodingError {
            throw importError(from: error)
        } catch {
            throw ImportError.decode(.notJSON)
        }
    }

    /// The document's already-parsed root, sliced per object of one collection.
    ///
    /// Takes the parsed root rather than the bytes, so three collections cost one
    /// parse. The transport caps a share link, but this decoder is public and
    /// uncapped, and a document read from a file can be any size.
    private static func rawObjects(in root: [String: Any], key: String, pairedWith count: Int) -> [Data?] {
        // A slice that fails to re-serialize maps to nil in place. Each object
        // is passed on as it was parsed: cast to a Swift dictionary, its keys
        // come back in another order on each read.
        objects(in: root, key: key, pairedWith: count).map { try? shortestNumberData(withJSONObject: $0) }
    }

    /// One collection's parsed objects, in step with the typed read, or none
    /// where the two do not pair.
    private static func objects(in root: [String: Any], key: String, pairedWith count: Int) -> [Any] {
        // The objects alone, as the typed read keeps them: an element that is
        // not an object is ignored there, and kept here it would give every
        // later element its neighbor's place. An object the typed read could
        // not take would shift them the same way, so then none is given.
        guard let elements = (root[key] as? [Any])?.filter({ $0 is [String: Any] }),
              elements.count == count else { return [] }
        return elements
    }

    /// Whether each tasting has a `measured.yield` member, whatever it holds.
    ///
    /// Why not a flag on ``MeasuredCup``, set as it decodes: the type is public
    /// and `Equatable`, and two cups with the same members would differ by it.
    private static func yieldMembers(in root: [String: Any], pairedWith count: Int) -> [Bool] {
        objects(in: root, key: "tastings", pairedWith: count).map {
            (($0 as? [String: Any])?["measured"] as? [String: Any])?["yield"] != nil
        }
    }

    /// JSON-decode the envelope and apply the version gate.
    ///
    /// Three failures, not one, matching the names the scan-vector corpus uses:
    /// `.notUTF8` for bytes that are not text, `.notJSON` for text that is not
    /// JSON, `.notADocument` for JSON that is not this format. A reader told only
    /// "malformed" cannot tell which of the three to fix. A recipe that lacks a
    /// quantity it needs is a fourth thing, and names the quantity.
    private static func decodedAndGated(_ data: Data) throws -> Document {
        // Before parsing: JSONDecoder reports a UTF-8 fault and a syntax fault
        // through one case, and they are different defects.
        guard String(data: data, encoding: .utf8) != nil else { throw ImportError.decode(.notUTF8) }
        try rejectTrailingComma(in: data)
        // The version member alone first: another major may reshape any field,
        // so its collections are never read under this major's types.
        let envelope = try decodeEnvelope(VersionMarker.self, from: data)
        // Support is decided by the MAJOR component; forward-compat handles
        // minors. Equality, not a ceiling: a build implements the majors it
        // carries, and it carries exactly one. An older major is a different set
        // of rules, not a subset of this one.
        let major = majorVersion(envelope.version)
        guard major == supportedMajorVersion else {
            throw ImportError.decode(.unsupportedVersion(
                documentMajor: major, supportedMajor: supportedMajorVersion))
        }
        return try decodeEnvelope(Document.self, from: data)
    }

    /// A comma before a closing bracket is not JSON. Foundation's parser takes it
    /// on every platform and has no option to refuse it (`allowsJSON5` only
    /// widens what it accepts), so this reads the bytes first, in step with the
    /// string and escape rules that decide which commas count.
    private static func rejectTrailingComma(in data: Data) throws {
        var inString = false
        var escaped = false
        var afterComma = false
        for byte in data {
            if inString {
                if escaped { escaped = false } else if byte == UInt8(ascii: "\\") { escaped = true } else if byte == UInt8(ascii: "\"") { inString = false }
                continue
            }
            switch byte {
            case UInt8(ascii: ","): afterComma = true
            case UInt8(ascii: " "), UInt8(ascii: "\t"), UInt8(ascii: "\n"), UInt8(ascii: "\r"): break
            case UInt8(ascii: "}"), UInt8(ascii: "]"):
                if afterComma { throw ImportError.decode(.notJSON) }
            case UInt8(ascii: "\""): inString = true; afterComma = false
            case 0: throw ImportError.decode(.notJSON)
            default: afterComma = false
            }
        }
    }

    private struct VersionMarker: Decodable {
        let version: String
        enum CodingKeys: String, CodingKey { case version = "coffeejson" }
    }

    private static func decodeEnvelope<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch let error as DecodingError {
            throw importError(from: error)
        } catch {
            throw ImportError.decode(.notJSON)
        }
    }

    /// Translate a `DecodingError` into this package's vocabulary.
    ///
    /// A member of the wrong type is ignored where it is read and never arrives
    /// here. What does is a fault of the root or, for a document, of its
    /// `coffeejson` member: JSON that is not an object, or a member that is
    /// missing, `null` or not a string. Each is JSON that is not this format.
    ///
    /// `dataCorrupted` stays `.notJSON`: Foundation reports a number or string
    /// it cannot hold the same way as a syntax fault, with no path to tell them
    /// apart by.
    private static func importError(from error: DecodingError) -> ImportError {
        switch error {
        case .keyNotFound, .typeMismatch, .valueNotFound: .decode(.notADocument)
        default: .decode(.notJSON)
        }
    }

    /// The leaf of a coding path, or the empty string when it names none. The
    /// leaf and not the path: an array index is where a fault sat, not what is
    /// wrong with it, and the wire key is the name the document itself uses.
    private static func leafFieldName(_ codingPath: [any CodingKey]) -> String {
        codingPath.filter { $0.intValue == nil }.last?.stringValue ?? ""
    }

    /// The major of the wire's `MAJOR.MINOR` version, or `nil` for a string
    /// outside that grammar.
    ///
    /// The spec states two components and no patch, so `"1"` and `"1.0.0"` are
    /// both unreadable rather than generously rounded to 1. ASCII digits only —
    /// `Int` would otherwise accept other scripts' digits and a `+`/`-` sign —
    /// and no leading zero on the major, which would be a second spelling of one
    /// number.
    private static func majorVersion(_ version: String) -> Int? {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2, parts.allSatisfy(isASCIIDigits),
              parts[0] == "0" || !parts[0].hasPrefix("0")
        else { return nil }
        return Int(parts[0])
    }

    private static func isASCIIDigits(_ text: Substring) -> Bool {
        !text.isEmpty && text.utf8.allSatisfy { (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0) }
    }
}

/// Unicode NFC on the format's linking keys, for both producer paths.
extension Codec {
    /// Every key association matches on, paired with the wire name it carries.
    ///
    /// A reference matches byte for byte, so a producer emits all of these in
    /// NFC — two normalization forms of one visible string otherwise fail to
    /// link, silently (spec envelope § Association). One table for both producer
    /// paths, because a key only one path normalizes fails to link the same way.
    struct LinkingKey<Element> {
        let property: WritableKeyPath<Element, String?>
        let wireName: String
    }

    // Computed, because a `WritableKeyPath` is not `Sendable` and a stored
    // static would be shared mutable state to the compiler. Three literals.
    enum LinkingKeys {
        static var bean: [LinkingKey<Bean>] {
            [.init(property: \.id, wireName: Bean.WireKey.id.rawValue)]
        }
        static var recipe: [LinkingKey<Recipe>] {
            [.init(property: \.id, wireName: Recipe.WireKey.id.rawValue),
             .init(property: \.beanRef, wireName: Recipe.WireKey.beanRef.rawValue)]
        }
        static var tasting: [LinkingKey<Tasting>] {
            [.init(property: \.id, wireName: Tasting.CodingKeys.id.rawValue),
             .init(property: \.recipeRef, wireName: Tasting.CodingKeys.recipeRef.rawValue),
             .init(property: \.beanRef, wireName: Tasting.CodingKeys.beanRef.rawValue)]
        }
    }

    /// A typed element with its linking keys in NFC — the ``encode(_:)`` path,
    /// where each key is a property.
    static func normalizingLinkKeys<Element>(
        _ element: Element, _ links: [LinkingKey<Element>]
    ) -> Element {
        var element = element
        for link in links {
            element[keyPath: link.property] =
                element[keyPath: link.property]?.precomposedStringWithCanonicalMapping
        }
        return element
    }

    /// A recipe whose registered gear carries the registry's `label` where the
    /// caller wrote none, so a reader whose registry lacks the `id` still shows a
    /// name. A stated label is the producer's and is left as written.
    static func labelingRegisteredGear(_ recipe: Recipe) -> Recipe {
        let labels = GearLabels.forLanguage()
        func labeled(_ gear: Gear?) -> Gear? {
            guard var gear,
                  isBlank(gear.label),
                  let id = gear.id, let label = labels[id] else { return gear }
            gear.label = label
            return gear
        }
        var recipe = recipe
        recipe.brewer = labeled(recipe.brewer)
        recipe.basket = labeled(recipe.basket)
        if var grind = recipe.grind {
            grind.grinder = labeled(grind.grinder)
            recipe.grind = grind
        }
        return recipe
    }

    /// A merged element with its linking keys in NFC — the overlay path, where
    /// each key is a wire name and a non-string value is left alone, because
    /// coercing one would destroy the caller's data.
    static func normalizingLinkKeys<Element>(
        _ links: [LinkingKey<Element>], in element: [String: Any]
    ) -> [String: Any] {
        var element = element
        for link in links {
            guard let value = element[link.wireName] as? String else { continue }
            element[link.wireName] = value.precomposedStringWithCanonicalMapping
        }
        return element
    }
}
