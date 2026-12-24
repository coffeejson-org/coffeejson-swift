import Foundation

// A member of the wrong JSON type reads as absent, at any depth, and the rest
// of the document is read (the format's versioning chapter, § Repairs).
//
// The compiler writes each wire type's `init(from:)`, and that code calls
// `decodeIfPresent`. Declared here, inside the module, these overloads are the
// ones it finds, so the wire types keep one list of members and an app that
// decodes one with its own `JSONDecoder` reads as `Codec` does. Why not a
// hand-written decoder per type: each would name every member a second time,
// and a member left out of one reads as absent with no test failing. The suite
// "A member of the wrong type" fails if a toolchain stops choosing these.
extension KeyedDecodingContainer {
    private func lenient<T: Decodable>(_ key: Key) throws -> T? {
        try ignoringItsType { try decode(T.self, forKey: key) }
    }

    func decodeIfPresent(_ type: String.Type, forKey key: Key) throws -> String? { try lenient(key) }
    func decodeIfPresent(_ type: Double.Type, forKey key: Key) throws -> Double? { try lenient(key) }
    func decodeIfPresent(_ type: Bool.Type, forKey key: Key) throws -> Bool? { try lenient(key) }
    func decodeIfPresent<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T? { try lenient(key) }

    /// A number with a fraction is a number, the right JSON type, and no whole
    /// number: it reads as absent. Read as an `Int` it would be reported as
    /// corrupted data, and the document lost.
    func decodeIfPresent(_ type: Int.Type, forKey key: Key) throws -> Int? {
        try decodeIfPresent(Double.self, forKey: key).flatMap(Int.init(exactly:))
    }

    /// An element of the wrong type is ignored, and the array keeps its other
    /// elements in their order.
    func decodeIfPresent<T: Decodable>(_ type: [T].Type, forKey key: Key) throws -> [T]? {
        guard var elements = try? nestedUnkeyedContainer(forKey: key) else { return nil }
        var read: [T] = []
        while !elements.isAtEnd {
            let index = elements.currentIndex
            if let element = try ignoringItsType({ try elements.decode(T.self) }) {
                read.append(element)
            } else if elements.currentIndex == index {
                // A failed decode leaves the container on the same element.
                if (try? elements.decodeNil()) != true { _ = try? elements.decode(Ignored.self) }
                if elements.currentIndex == index { break }
            }
        }
        return read
    }

    /// An entry of the wrong type is ignored, and the map keeps its others.
    func decodeIfPresent<T: Decodable>(_ type: [String: T].Type, forKey key: Key) throws -> [String: T]? {
        guard let entries = try? nestedContainer(keyedBy: EntryKey.self, forKey: key) else { return nil }
        var read: [String: T] = [:]
        for entry in entries.allKeys {
            if let value = try ignoringItsType({ try entries.decode(T.self, forKey: entry) }) {
                read[entry.stringValue] = value
            }
        }
        return read
    }
}

/// `nil` for a value of the wrong type, a `null`, or one that lacks a member it
/// needs. Corrupted data is thrown on: Foundation reports a number written with
/// a leading zero that way, and that text is not JSON.
func ignoringItsType<T>(_ read: () throws -> T) throws -> T? {
    do {
        return try read()
    } catch let error as DecodingError {
        if case .dataCorrupted = error { throw error }
        return nil
    }
}

private struct Ignored: Decodable {
    init(from decoder: any Decoder) throws {}
}

private struct EntryKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}

/// A number as a plain decimal, the shortest that reads back as it, with no
/// exponent: 22 as "22", 6.5 as "6.5", 1e21 as a 1 and 21 zeros.
func plainDecimal(_ number: Double) -> String {
    // `description` is the shortest text that reads back, with ".0" on a whole
    // number and an exponent at either end of the range.
    let parts = number.magnitude.description.split(separator: "e")
    let digits = parts[0].split(separator: ".", omittingEmptySubsequences: false)
    let whole = String(digits[0])
    let fraction = digits.count > 1 && digits[1] != "0" ? String(digits[1]) : ""
    let shift = parts.count > 1 ? Int(parts[1]) ?? 0 : 0
    let sign = number < 0 ? "-" : ""
    if shift < 0 {
        return "\(sign)0.\(String(repeating: "0", count: -shift - 1))\(whole)\(fraction)"
    }
    if shift > 0 {
        return "\(sign)\(whole)\(fraction)\(String(repeating: "0", count: max(0, shift - fraction.count)))"
    }
    return fraction.isEmpty ? "\(sign)\(whole)" : "\(sign)\(whole).\(fraction)"
}
