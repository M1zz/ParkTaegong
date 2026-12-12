import Foundation
import simd

/// Triangles ready for a renderer. No rendering code in here.
struct MeshGeometry {
    var positions: [SIMD3<Float>]
    var normals: [SIMD3<Float>]
    var uvs: [SIMD2<Float>]
    var indices: [UInt32]

    /// Triangulates a rows x cols grid and computes smooth normals.
    static func grid(rows: Int, cols: Int, _ positions: [SIMD3<Float>], _ uvs: [SIMD2<Float>],
                     closedAround: Bool, flip: Bool = false) -> MeshGeometry {
        var indices: [UInt32] = []
        indices.reserveCapacity((rows - 1) * (cols - 1) * 6)
        for i in 0..<(rows - 1) {
            for j in 0..<(cols - 1) {
                let a = UInt32(i * cols + j), b = a + UInt32(cols)
                indices += flip ? [a, a + 1, b, a + 1, b + 1, b] : [a, b, a + 1, a + 1, b, b + 1]
            }
        }
        var normals = [SIMD3<Float>](repeating: .zero, count: positions.count)
        for t in stride(from: 0, to: indices.count, by: 3) {
            let a = Int(indices[t]), b = Int(indices[t + 1]), c = Int(indices[t + 2])
            let face = simd_cross(positions[c] - positions[b], positions[a] - positions[b])
            normals[a] += face
            normals[b] += face
            normals[c] += face
        }
        if closedAround {
            // First and last columns are the same seam; share their normals.
            for i in 0..<rows {
                let a = i * cols, b = a + cols - 1
                let sum = normals[a] + normals[b]
                normals[a] = sum
                normals[b] = sum
            }
        }
        for i in normals.indices {
            let length = simd_length(normals[i])
            normals[i] = length > 0 ? normals[i] / length : SIMD3(0, 1, 0)
        }
        return MeshGeometry(positions: positions, normals: normals, uvs: uvs, indices: indices)
    }

    /// A tube swept along `points`; `radius` gives its thickness at each point.
    static func tube(_ points: [SIMD3<Double>], sides: Int, radius: (Int) -> Double, flatten: Double = 1,
                     toward: SIMD3<Double> = SIMD3(0, 1, 0),
                     uv: (Double, Double) -> SIMD2<Float> = { _, _ in .zero }) -> MeshGeometry {
        let count = points.count
        var positions: [SIMD3<Float>] = []
        var uvs: [SIMD2<Float>] = []
        var normal = toward
        for i in 0..<count {
            var tangent = points[min(count - 1, i + 1)] - points[max(0, i - 1)]
            tangent = simd_length_squared(tangent) < 1e-12 ? SIMD3(0, 0, 1) : simd_normalize(tangent)
            normal -= tangent * simd_dot(normal, tangent)
            if simd_length_squared(normal) < 1e-10 { normal = SIMD3(1, 0, 0) - tangent * tangent.x }
            normal = simd_normalize(normal)
            let binormal = simd_cross(tangent, normal)
            for j in 0...sides {
                let angle = Double(j) / Double(sides) * 2 * Double.pi
                let offset = normal * (cos(angle) * flatten) + binormal * sin(angle)
                positions.append(SIMD3<Float>(points[i] + offset * radius(i)))
                uvs.append(uv(Double(i) / Double(count - 1), angle))
            }
        }
        return grid(rows: count, cols: sides + 1, positions, uvs, closedAround: true, flip: true)
    }

    /// Joins meshes that share a material into one.
    static func merged(_ meshes: [MeshGeometry]) -> MeshGeometry {
        var result = MeshGeometry(positions: [], normals: [], uvs: [], indices: [])
        for mesh in meshes {
            let base = UInt32(result.positions.count)
            result.positions += mesh.positions
            result.normals += mesh.normals
            result.uvs += mesh.uvs
            result.indices += mesh.indices.map { $0 + base }
        }
        return result
    }
}
