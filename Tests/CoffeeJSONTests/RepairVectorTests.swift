import Foundation
import Testing
@testable import CoffeeJSON
import CoffeeJSONSchemaTesting

/// The format's repair vectors: a document that breaks a producer rule or holds
/// blank text reads exactly as the document its vector pairs it with, gives
/// the extraction yields the vector states, or is refused for the reason the
/// vector names. Absent a spec checkout the suite skips, on
/// ``SchemaSource``'s terms.
@Suite("Shared repair vectors")
struct RepairVectorTests {
    static let path = "fixtures/repair/repair-vectors.json"

    struct Vector: Sendable, CustomTestStringConvertible {
        let name: String
        let document: Data
        let readsAs: Data?
        let refuse: String?
        /// In percent, one for each tasting; `nil` where the cup has none.
        let extractionYields: [Double?]?
        var testDescription: String { name }
    }

    static let vectors: [Vector] = {
        guard let url = SchemaSource.file(at: path),
              let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = root["vectors"] as? [[String: Any]] else { return [] }
        return list.compactMap { vector in
            guard let name = vector["name"] as? String,
                  let document = vector["document"].flatMap({ try? JSONSerialization.data(withJSONObject: $0) })
            else { return nil }
            return Vector(
                name: name, document: document,
                readsAs: vector["reads_as"].flatMap { try? JSONSerialization.data(withJSONObject: $0) },
                refuse: vector["refuse"] as? String,
                extractionYields: (vector["extraction_yields"] as? [Any])?.map { $0 as? Double })
        }
    }()

    /// What this reader makes of a document: the import, or the error it
    /// throws. A recipe with no dose has no place in this model, so a pair can
    /// read alike by being left out alike, or refused alike.
    static func reading(_ data: Data) -> Result<ImportedDocument, ImportError> {
        do {
            var document = try Codec.decodeDocument(data)
            for index in document.beans.indices { document.beans[index].rawJSON = nil }
            for index in document.recipes.indices { document.recipes[index].rawJSON = nil }
            return .success(document)
        } catch let error as ImportError {
            return .failure(error)
        } catch {
            return .failure(.decode(.notJSON))
        }
    }

    @Test("the corpus is present and non-empty", .enabled(if: SchemaSource.file(at: path) != nil))
    func corpusLoads() {
        #expect(Self.vectors.count >= 34)
    }

    @Test("a document reads as its vector says", .enabled(if: !vectors.isEmpty), arguments: vectors)
    func readsAsItsVectorSays(_ vector: Vector) throws {
        let read = Self.reading(vector.document)
        if let readsAs = vector.readsAs {
            #expect(read == Self.reading(readsAs))
        } else if let expected = vector.extractionYields {
            let computed = try read.get().tastings.map(\.extractionYieldPercent)
            #expect(computed == expected)
        } else {
            let refuse = try #require(vector.refuse)
            guard case let .failure(error) = read else {
                Issue.record("read, where the vector refuses it as \(refuse)")
                return
            }
            #expect(error.kind?.rawValue == refuse)
        }
    }
}
