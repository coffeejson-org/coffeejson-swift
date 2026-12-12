import Foundation

/// A `JSONSerialization` tree's bytes, with each `Double` as the shortest
/// decimal that reads back to it. `JSONSerialization` alone writes 17 digits,
/// which turns 93.2 into 93.200000000000003.
///
/// The bytes are rewritten, rather than the tree encoded by `JSONEncoder`: that
/// takes several stack frames for each level, so a link's author could nest a
/// field deep enough to overflow a background thread's stack.
func shortestNumberData(withJSONObject object: Any) throws -> Data {
    let long = try [UInt8](JSONSerialization.data(withJSONObject: object))
    var short = Data(capacity: long.count)
    var copied = 0
    var index = 0
    while index < long.count {
        switch long[index] {
        case UInt8(ascii: "\""):
            index += 1
            while long[index] != UInt8(ascii: "\"") {
                index += long[index] == UInt8(ascii: "\\") ? 2 : 1
            }
            index += 1
        case UInt8(ascii: "-"), UInt8(ascii: "0") ... UInt8(ascii: "9"):
            let start = index
            while index < long.count, isNumberByte(long[index]) { index += 1 }
            guard let spelling = shorterSpelling(of: long[start ..< index]) else { continue }
            short.append(contentsOf: long[copied ..< start])
            short.append(contentsOf: spelling.utf8)
            copied = index
        default:
            index += 1
        }
    }
    short.append(contentsOf: long[copied...])
    return short
}

private func isNumberByte(_ byte: UInt8) -> Bool {
    switch byte {
    case UInt8(ascii: "0") ... UInt8(ascii: "9"), UInt8(ascii: "-"), UInt8(ascii: "+"),
         UInt8(ascii: "."), UInt8(ascii: "e"), UInt8(ascii: "E"): true
    default: false
    }
}

/// `nil` for a number that stays as it is: an integer, which is exact, and a
/// decimal of more than the 17 digits a `Double` takes, which
/// `JSONSerialization` reads and writes as a decimal.
private func shorterSpelling(of token: ArraySlice<UInt8>) -> String? {
    let mantissa = token.prefix { $0 != UInt8(ascii: "e") && $0 != UInt8(ascii: "E") }
    guard mantissa.count < token.count || mantissa.contains(UInt8(ascii: ".")) else { return nil }
    let digits = mantissa.filter { $0 >= UInt8(ascii: "0") && $0 <= UInt8(ascii: "9") }
        .drop { $0 == UInt8(ascii: "0") }
    // Below 16 digits the spelling is already the shortest.
    guard (16 ... 17).contains(digits.count),
          let value = Double(String(decoding: token, as: UTF8.self)) else { return nil }
    let text = "\(value)"
    return text.hasSuffix(".0") ? String(text.dropLast(2)) : text
}
