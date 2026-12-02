import Foundation

/// Challenge–response used by Xiaomi / Redmi Buds before they accept commands.
///
/// It is Bluetooth's SAFER+-based authentication function (Ar′, 128-bit key, 8 rounds, the input added
/// back in before round 3) with one change: the last key byte is XORed with 6. The earbuds' 16-byte
/// challenge is the key and a fixed sequence is the plaintext. Written from the algorithm description
/// in Gadgetbridge's notes and the Bluetooth Core specification.
enum RedmiAuth {
    static let plaintext: [UInt8] = [0x11, 0x22, 0x33, 0x33, 0x22, 0x11, 0x11, 0x22, 0x33, 0x33, 0x22, 0x11, 0x11, 0x22, 0x33, 0x33]

    /// Byte positions that use XOR (and the exponent box); the rest use addition (and the log box).
    static func isXor(_ i: Int) -> Bool { [0, 3, 4, 7, 8, 11, 12, 15].contains(i) }

    static let expTab: [UInt8] = {
        var t = [UInt8](repeating: 0, count: 256)
        var v = 1
        for x in 0..<256 {
            t[x] = v == 256 ? 0 : UInt8(v)
            v = v * 45 % 257
        }
        return t
    }()

    static let logTab: [UInt8] = {
        var t = [UInt8](repeating: 0, count: 256)
        for x in 0..<256 { t[Int(expTab[x])] = UInt8(x) }
        return t
    }()

    /// 45^e mod 257.
    static func pow45(_ e: Int) -> Int {
        var r = 1
        for _ in 0..<e { r = r * 45 % 257 }
        return r
    }

    static let bias: [[UInt8]] = (0..<16).map { r in
        (0..<16).map { j in
            let v = pow45(pow45(17 * (r + 2) + (j + 1)))
            return v == 256 ? 0 : UInt8(v)
        }
    }

    /// Pseudo-Hadamard mixing matrix (applied as matrix × vector mod 256).
    static let mix: [[UInt8]] = [
        [2,1,1,1,4,2,1,1,2,2,4,2,4,4,16,8], [2,1,1,1,4,2,1,1,1,1,2,1,2,2,8,4],
        [1,1,4,2,2,2,4,2,16,8,4,4,2,1,1,1], [1,1,4,2,1,1,2,1,8,4,2,2,2,1,1,1],
        [16,8,2,2,4,2,4,4,1,1,4,2,1,1,2,1], [8,4,1,1,2,1,2,2,1,1,4,2,1,1,2,1],
        [2,2,4,2,4,4,16,8,2,1,1,1,4,2,1,1], [1,1,2,1,2,2,8,4,2,1,1,1,4,2,1,1],
        [4,2,4,4,16,8,2,2,1,1,2,1,1,1,4,2], [2,1,2,2,8,4,1,1,1,1,2,1,1,1,4,2],
        [4,4,16,8,1,1,2,1,4,2,1,1,4,2,2,2], [2,2,8,4,1,1,2,1,4,2,1,1,2,1,1,1],
        [1,1,2,1,1,1,4,2,4,4,16,8,2,2,4,2], [1,1,2,1,1,1,4,2,2,2,8,4,1,1,2,1],
        [4,2,1,1,2,1,1,1,4,2,2,2,16,8,4,4], [4,2,1,1,2,1,1,1,2,1,1,1,8,4,2,2],
    ]

    /// 17 round keys of 16 bytes.
    static func roundKeys(_ challenge: [UInt8]) -> [[UInt8]] {
        var k0 = challenge
        k0[15] ^= 6
        var reg = k0 + [k0.reduce(0, ^)]
        var keys = [k0]
        for p in 1...16 {
            reg = reg.map { ($0 << 3) | ($0 >> 5) }
            keys.append((0..<16).map { i in reg[(p + i) % 17] &+ bias[p - 1][i] })
        }
        return keys
    }

    static func response(to challenge: [UInt8]) -> [UInt8] {
        precondition(challenge.count == 16)
        let k = roundKeys(challenge)
        var c = plaintext
        for round in 0..<8 {
            if round == 2 {
                for i in 0..<16 { c[i] = isXor(i) ? c[i] ^ plaintext[i] : c[i] &+ plaintext[i] }
            }
            let a = k[2 * round], b = k[2 * round + 1]
            for i in 0..<16 {
                c[i] = isXor(i) ? c[i] ^ a[i] : c[i] &+ a[i]
                c[i] = isXor(i) ? expTab[Int(c[i])] : logTab[Int(c[i])]
                c[i] = isXor(i) ? c[i] &+ b[i] : c[i] ^ b[i]
            }
            let copy = c
            for i in 0..<16 {
                var sum: UInt8 = 0
                for j in 0..<16 { sum = sum &+ mix[i][j] &* copy[j] }
                c[i] = sum
            }
        }
        for i in 0..<16 { c[i] = isXor(i) ? c[i] ^ k[16][i] : c[i] &+ k[16][i] }
        return c
    }
}
