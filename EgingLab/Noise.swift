import Foundation
import simd

/// Smooth random values for textures and lumpy shapes. Same inputs always give the same output.
enum Noise {
    private static func hash(_ x: Int, _ y: Int, _ z: Int, _ seed: Int) -> Float {
        var h = UInt32(truncatingIfNeeded: x &* 374761393 &+ y &* 668265263 &+ z &* 2147483647 &+ seed &* 974634467)
        h = (h ^ (h >> 13)) &* 1274126177
        h ^= h >> 16
        return Float(h & 0xFFFF) / 65535
    }

    private static func fade(_ t: Float) -> Float { t * t * (3 - 2 * t) }

    private static func wrap(_ i: Int, _ period: Int) -> Int {
        period > 0 ? ((i % period) + period) % period : i
    }

    /// 0...1. With `period` > 0 the pattern repeats every `period` units, so it tiles.
    static func value(_ p: SIMD3<Float>, period: Int = 0, seed: Int = 0) -> Float {
        let floorP = p.rounded(.down)
        let x = Int(floorP.x), y = Int(floorP.y), z = Int(floorP.z)
        let f = p - floorP
        let u = fade(f.x), v = fade(f.y), w = fade(f.z)
        func corner(_ dx: Int, _ dy: Int, _ dz: Int) -> Float {
            hash(wrap(x + dx, period), wrap(y + dy, period), wrap(z + dz, period), seed)
        }
        func mix(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
        let near = mix(mix(corner(0, 0, 0), corner(1, 0, 0), u), mix(corner(0, 1, 0), corner(1, 1, 0), u), v)
        let far = mix(mix(corner(0, 0, 1), corner(1, 0, 1), u), mix(corner(0, 1, 1), corner(1, 1, 1), u), v)
        return mix(near, far, w)
    }

    /// Several layers of `value`, each finer and fainter. 0...1.
    static func layered(_ p: SIMD3<Float>, octaves: Int, period: Int = 0, seed: Int = 0) -> Float {
        var sum: Float = 0, weight: Float = 0.5, total: Float = 0
        var scale: Float = 1
        for octave in 0..<octaves {
            sum += weight * value(p * scale, period: period * Int(scale), seed: seed + octave)
            total += weight
            weight *= 0.5
            scale *= 2
        }
        return sum / total
    }
}
