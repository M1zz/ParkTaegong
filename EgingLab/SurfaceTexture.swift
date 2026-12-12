import RealityKit
import UIKit

/// Tiling color and bump textures made in code, so sand, rock, and concrete do not look like flat paint.
struct SurfaceTexture {
    let color: TextureResource
    let normal: TextureResource

    /// - Parameters:
    ///   - cells: how many noise cells across one tile; more is finer grain.
    ///   - ripples: wave crests across one tile (sand ripples); 0 for none.
    ///   - relief: how deep the bumps look.
    @MainActor
    static func make(light: SIMD3<Float>, dark: SIMD3<Float>, cells: Int, ripples: Float = 0,
                     relief: Float, seed: Int) -> SurfaceTexture? {
        let size = 256
        var height = [Float](repeating: 0, count: size * size)
        var shade = [Float](repeating: 0, count: size * size)
        for y in 0..<size {
            for x in 0..<size {
                let u = Float(x) / Float(size), v = Float(y) / Float(size)
                let p = SIMD3<Float>(u, v, 0) * Float(cells)
                let grain = Noise.layered(p, octaves: 4, period: cells, seed: seed)
                var h = grain
                if ripples > 0 {
                    // Crests wander a little, as wave-made sand ripples do.
                    let wander = Noise.layered(SIMD3(u, v, 0) * 4, octaves: 2, period: 4, seed: seed + 50)
                    h = 0.35 * grain + 0.65 * (0.5 + 0.5 * sin(2 * .pi * (ripples * u + 1.2 * wander)))
                }
                height[y * size + x] = h
                shade[y * size + x] = 0.6 * h + 0.4 * Noise.layered(p * 0.5, octaves: 3, period: cells / 2, seed: seed + 100)
            }
        }
        var colors = [UInt8](repeating: 255, count: size * size * 4)
        var normals = [UInt8](repeating: 255, count: size * size * 4)
        func byte(_ value: Float) -> UInt8 { UInt8(max(0, min(255, value * 255))) }
        for y in 0..<size {
            for x in 0..<size {
                let i = y * size + x
                let rgb = dark + (light - dark) * shade[i]
                colors[i * 4] = byte(rgb.x); colors[i * 4 + 1] = byte(rgb.y); colors[i * 4 + 2] = byte(rgb.z)
                let dx = height[y * size + (x + 1) % size] - height[y * size + (x + size - 1) % size]
                let dy = height[((y + 1) % size) * size + x] - height[((y + size - 1) % size) * size + x]
                let n = simd_normalize(SIMD3<Float>(-dx * relief, dy * relief, 1 / Float(size) * 16))
                normals[i * 4] = byte(n.x * 0.5 + 0.5); normals[i * 4 + 1] = byte(n.y * 0.5 + 0.5); normals[i * 4 + 2] = byte(n.z * 0.5 + 0.5)
            }
        }
        guard let colorImage = image(colors, size), let normalImage = image(normals, size),
              let color = try? TextureResource.generate(from: colorImage, options: .init(semantic: .color)),
              let normal = try? TextureResource.generate(from: normalImage, options: .init(semantic: .normal)) else { return nil }
        return SurfaceTexture(color: color, normal: normal)
    }

    private static func image(_ bytes: [UInt8], _ size: Int) -> CGImage? {
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: size * 4,
                       space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    @MainActor
    func material(roughness: Float, tint: UIColor = .white) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: tint, texture: .init(color))
        material.normal = .init(texture: .init(normal))
        material.roughness = .init(floatLiteral: roughness)
        material.metallic = .init(floatLiteral: 0)
        return material
    }
}
