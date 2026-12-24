import Foundation

/// Something a document-scoped reference can name. The format gives `beans`,
/// `recipes` and `tastings` each an optional `id`, and every reference between
/// them resolves by the same rule.
protocol DocumentScopedIdentifiable {
    var id: String? { get }
}

extension ImportedBean: DocumentScopedIdentifiable {}
extension ImportedRecipe: DocumentScopedIdentifiable {}
extension ImportedTasting: DocumentScopedIdentifiable {}

extension Collection where Element: DocumentScopedIdentifiable {
    /// The one element `ref` names, or `nil`.
    ///
    /// Byte-exact on the UTF-8 view, deliberately NOT Swift's `==`: String
    /// equality is canonical-equivalence, which would link two normalization
    /// forms the spec says do not match. (Emit-side NFC makes honest producers
    /// converge; the read side stays exact.)
    ///
    /// Exactly one match resolves. A duplicated id makes the document malformed
    /// there, so it resolves to none rather than a guess — an unlinked entity is
    /// honest where a picked winner is not.
    func referenced(by ref: String?) -> Element? {
        guard let ref else { return nil }
        var found: Index?
        // `==` first: it is several times faster, and true of any two strings
        // whose bytes are equal.
        for index in indices
        where self[index].id == ref && self[index].id?.utf8.elementsEqual(ref.utf8) == true {
            if found != nil { return nil }
            found = index
        }
        return found.map { self[$0] }
    }
}

/// ``Collection/referenced(by:)`` for many references into one collection: the
/// same rule and the same answers, with the collection read once.
struct ReferenceIndex<Element: DocumentScopedIdentifiable> {
    private let elements: [Element]
    /// Keyed on the UTF-8 bytes, because a `String` key would compare by
    /// canonical equivalence. A nil position is an id that two elements carry.
    private let positions: [[UInt8]: Int?]

    /// `withoutIDs` are ids the document states on elements that are not among
    /// `elements`. Each counts as a holder of its id, so a reference to an id
    /// that such an element shares resolves to none, as for any id stated twice.
    init(_ elements: [Element], withoutIDs absent: [String] = []) {
        var positions: [[UInt8]: Int?] = [:]
        for id in absent { positions.updateValue(nil, forKey: Array(id.utf8)) }
        for index in elements.indices {
            guard let id = elements[index].id else { continue }
            let key = Array(id.utf8)
            positions.updateValue(positions.keys.contains(key) ? nil : index, forKey: key)
        }
        self.elements = elements
        self.positions = positions
    }

    func referenced(by ref: String?) -> Element? {
        guard let ref, let position = positions[Array(ref.utf8)] ?? nil else { return nil }
        return elements[position]
    }
}
