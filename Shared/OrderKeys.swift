import Foundation

/// Keys that order the tasks of a list: a key between two others is always there, so a move changes one task. The keys
/// compare as plain strings, byte by byte. A port of fractional-indexing 3.2.0 by Rocicorp (CC0), the back end uses the
/// same algorithm: https://github.com/rocicorp/fractional-indexing
nonisolated enum OrderKeys {
    struct Invalid: Error, Equatable, CustomStringConvertible {
        let description: String
    }

    private static let digits = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz".utf8)
    private static let zero = UInt8(ascii: "0")
    private static let smallestInteger = [UInt8(ascii: "A")] + Array(repeating: zero, count: 26)

    /// The order of the keys, the same as in the back end's database
    static func less(_ a: String, _ b: String) -> Bool { a.utf8.lexicographicallyPrecedes(b.utf8) }

    /// A key after a and before b, nil means the start or the end.
    static func between(_ a: String?, _ b: String?) throws(Invalid) -> String {
        String(decoding: try between(a.map { Array($0.utf8) }, b.map { Array($0.utf8) }), as: UTF8.self)
    }

    /// n keys in order after a and before b, short ones if both are given.
    static func between(_ a: String?, _ b: String?, count n: Int) throws(Invalid) -> [String] {
        if n == 0 { return [] }
        if n == 1 { return [try between(a, b)] }
        if b == nil {
            var keys = [try between(a, nil)]
            while keys.count < n { keys.append(try between(keys.last, nil)) }
            return keys
        }
        if a == nil {
            var keys = [try between(nil, b)]
            while keys.count < n { keys.append(try between(nil, keys.last)) }
            return keys.reversed()
        }
        let middle = n / 2
        let c = try between(a, b)
        return try between(a, c, count: middle) + [c] + between(c, b, count: n - middle - 1)
    }

    static func isValid(_ key: String) -> Bool { (try? validate(Array(key.utf8))) != nil }

    private static func between(_ a: [UInt8]?, _ b: [UInt8]?) throws(Invalid) -> [UInt8] {
        if let a { try validate(a) }
        if let b { try validate(b) }
        if let a, let b, !a.lexicographicallyPrecedes(b) { throw Invalid(description: "\(text(a)) >= \(text(b))") }
        guard let a else {
            guard let b else { return [UInt8(ascii: "a"), zero] }
            let ib = try integerPart(b)
            let fb = Array(b[ib.count...])
            if ib == smallestInteger { return ib + (try midpoint([], fb)) }
            if ib.lexicographicallyPrecedes(b) { return ib }
            guard let decremented = try decrement(ib) else { throw Invalid(description: "cannot decrement any more") }
            return decremented
        }
        let ia = try integerPart(a)
        let fa = Array(a[ia.count...])
        guard let b else {
            if let i = try increment(ia) { return i }
            return ia + (try midpoint(fa, nil))
        }
        let ib = try integerPart(b)
        let fb = Array(b[ib.count...])
        if ia == ib { return ia + (try midpoint(fa, fb)) }
        guard let i = try increment(ia) else { throw Invalid(description: "cannot increment any more") }
        return i.lexicographicallyPrecedes(b) ? i : ia + (try midpoint(fa, nil))
    }

    private static func midpoint(_ a: [UInt8], _ b: [UInt8]?) throws(Invalid) -> [UInt8] {
        if let b, !a.lexicographicallyPrecedes(b) { throw Invalid(description: "\(text(a)) >= \(text(b))") }
        if a.last == zero || b?.last == zero { throw Invalid(description: "trailing zero") }
        if let b {
            var n = 0
            while (n < a.count ? a[n] : zero) == b[n] { n += 1 }
            if n > 0 { return Array(b[..<n]) + (try midpoint(Array(a.dropFirst(n)), Array(b[n...]))) }
        }
        let digitA = a.first.map(index) ?? 0
        let digitB = b.map { index(of: $0[0]) } ?? digits.count
        if digitB - digitA > 1 { return [digits[(digitA + digitB + 1) / 2]] }
        if let b, b.count > 1 { return [b[0]] }
        return [digits[digitA]] + (try midpoint(Array(a.dropFirst()), nil))
    }

    private static func index(of digit: UInt8) -> Int { digits.firstIndex(of: digit) ?? -1 }

    private static func integerLength(_ head: UInt8) throws(Invalid) -> Int {
        switch head {
        case UInt8(ascii: "a")...UInt8(ascii: "z"): Int(head - UInt8(ascii: "a")) + 2
        case UInt8(ascii: "A")...UInt8(ascii: "Z"): Int(UInt8(ascii: "Z") - head) + 2
        default: throw Invalid(description: "invalid order key head: \(text([head]))")
        }
    }

    private static func integerPart(_ key: [UInt8]) throws(Invalid) -> [UInt8] {
        let length = try integerLength(key[0])
        if length > key.count { throw Invalid(description: "invalid order key: \(text(key))") }
        return Array(key[..<length])
    }

    private static func validate(_ key: [UInt8]) throws(Invalid) {
        if key.isEmpty || key == smallestInteger || !key.allSatisfy(digits.contains) { throw Invalid(description: "invalid order key: \(text(key))") }
        let i = try integerPart(key)
        if key.count > i.count && key.last == zero { throw Invalid(description: "invalid order key: \(text(key))") }
    }

    private static func validateInteger(_ x: [UInt8]) throws(Invalid) {
        if x.count != (try integerLength(x[0])) { throw Invalid(description: "invalid integer part of order key: \(text(x))") }
    }

    private static func increment(_ x: [UInt8]) throws(Invalid) -> [UInt8]? {
        try validateInteger(x)
        let head = x[0]
        var rest = Array(x.dropFirst())
        var carry = true
        var i = rest.count - 1
        while carry && i >= 0 {
            let d = index(of: rest[i]) + 1
            if d == digits.count { rest[i] = zero } else { rest[i] = digits[d]; carry = false }
            i -= 1
        }
        if !carry { return [head] + rest }
        if head == UInt8(ascii: "Z") { return [UInt8(ascii: "a"), zero] }
        if head == UInt8(ascii: "z") { return nil }
        let h = head + 1
        if h > UInt8(ascii: "a") { rest.append(zero) } else { rest.removeLast() }
        return [h] + rest
    }

    private static func decrement(_ x: [UInt8]) throws(Invalid) -> [UInt8]? {
        try validateInteger(x)
        let head = x[0]
        var rest = Array(x.dropFirst())
        var borrow = true
        var i = rest.count - 1
        while borrow && i >= 0 {
            let d = index(of: rest[i]) - 1
            if d == -1 { rest[i] = digits.last! } else { rest[i] = digits[d]; borrow = false }
            i -= 1
        }
        if !borrow { return [head] + rest }
        if head == UInt8(ascii: "a") { return [UInt8(ascii: "Z"), digits.last!] }
        if head == UInt8(ascii: "A") { return nil }
        let h = head - 1
        if h < UInt8(ascii: "Z") { rest.append(digits.last!) } else { rest.removeLast() }
        return [h] + rest
    }

    private static func text(_ bytes: [UInt8]) -> String { String(decoding: bytes, as: UTF8.self) }
}
