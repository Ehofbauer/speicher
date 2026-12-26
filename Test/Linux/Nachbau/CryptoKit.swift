import Foundation
/// SHA-256 in reinem Swift, nur für den Test unter Linux.
public struct SHA256 {
    static let k: [UInt32] = {
        var aus: [UInt32] = []; var n = 2
        while aus.count < 64 {
            var prim = true; var t = 2
            while t * t <= n { if n % t == 0 { prim = false; break }; t += 1 }
            if prim { let w = cbrt(Double(n)); aus.append(UInt32((w - floor(w)) * 4294967296.0)) }
            n += 1
        }
        return aus
    }()
    var h: [UInt32] = [0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19]
    var rest: [UInt8] = []; var n: UInt64 = 0
    public init() {}
    public mutating func update(data: Data) {
        n += UInt64(data.count); rest += data
        let b = rest.count / 64 * 64
        if b > 0 { let r = rest; r.withUnsafeBufferPointer { p in var i = 0; while i < b { block(p.baseAddress! + i); i += 64 } }; rest = Array(rest[b...]) }
    }
    mutating func block(_ p: UnsafePointer<UInt8>) {
        withUnsafeTemporaryAllocation(of: UInt32.self, capacity: 64) { w in
            for i in 0..<16 { let a = UInt32(p[i*4]) << 24, b = UInt32(p[i*4+1]) << 16, c = UInt32(p[i*4+2]) << 8; w[i] = a | b | c | UInt32(p[i*4+3]) }
            func r(_ x: UInt32, _ n: UInt32) -> UInt32 { x >> n | x << (32 - n) }
            for i in 16..<64 { let a = w[i-15], b = w[i-2]; let s0: UInt32 = r(a,7) ^ r(a,18) ^ (a >> 3); let s1: UInt32 = r(b,17) ^ r(b,19) ^ (b >> 10); w[i] = w[i-16] &+ s0 &+ w[i-7] &+ s1 }
            var (a,b,c,d,e,f,g,x) = (h[0],h[1],h[2],h[3],h[4],h[5],h[6],h[7])
            Self.k.withUnsafeBufferPointer { k in for i in 0..<64 {
                let s1: UInt32 = r(e,6) ^ r(e,11) ^ r(e,25); let ch: UInt32 = (e & f) ^ (~e & g); let t: UInt32 = x &+ s1 &+ ch &+ k[i] &+ w[i]
                let s0: UInt32 = r(a,2) ^ r(a,13) ^ r(a,22); let ma: UInt32 = (a & b) ^ (a & c) ^ (b & c); let u: UInt32 = s0 &+ ma
                (x,g,f,e,d,c,b,a) = (g,f,e,d &+ t,c,b,a,t &+ u) } }
            for (i, v) in [a,b,c,d,e,f,g,x].enumerated() { h[i] = h[i] &+ v }
        }
    }
    public mutating func finalize() -> [UInt8] {
        let l = n * 8; update(data: Data([0x80])); while rest.count != 56 { update(data: Data([0])) }
        var ende = Data(); for i in 0..<8 { ende.append(UInt8(truncatingIfNeeded: l >> UInt64(56 - 8 * i))) }; update(data: ende); var aus: [UInt8] = []; for v in h { for i in 0..<4 { aus.append(UInt8(truncatingIfNeeded: v >> UInt32(24 - 8 * i))) } }; return aus
    }
}
