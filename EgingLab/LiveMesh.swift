import RealityKit

/// A mesh that is reshaped while it is on screen: the sea, the foam on it, the rod, the line, whatever is alive.
/// Its points are written over where they lie. Making the whole mesh again for every frame, as `MeshResource.replace`
/// does, was the dearest thing the game did.
struct LiveMesh: Component {
    fileprivate let mesh: LowLevelMesh
    fileprivate let vertices: Int, indices: Int
    fileprivate var bounds: BoundingBox

    fileprivate struct Vertex {
        var position: SIMD3<Float>, normal: SIMD3<Float>, uv: SIMD2<Float>
    }
}

extension ModelEntity {
    /// Takes the shape of `geometry`, keeping its materials. As long as the number of points stays what it was,
    /// nothing is made anew.
    func reshape(_ geometry: MeshGeometry) {
        let count = geometry.positions.count
        guard count > 0, geometry.normals.count == count, geometry.uvs.count == count else { return }
        var live = components[LiveMesh.self]
        if live?.vertices != count || live?.indices != geometry.indices.count {
            guard let made = LiveMesh(geometry), let resource = try? MeshResource(from: made.mesh) else { return }
            model = ModelComponent(mesh: resource, materials: model?.materials ?? [])
            live = made
        }
        guard var live else { return }
        live.mesh.withUnsafeMutableBytes(bufferIndex: 0) { bytes in
            let out = bytes.bindMemory(to: LiveMesh.Vertex.self)
            for i in 0..<count {
                out[i] = LiveMesh.Vertex(position: geometry.positions[i], normal: geometry.normals[i], uv: geometry.uvs[i])
            }
        }
        // What it may be seen within is only widened, and then with room to spare, so that it is seldom told again.
        let now = LiveMesh.bounds(of: geometry.positions)
        if !live.bounds.contains(now.min) || !live.bounds.contains(now.max) {
            let room = SIMD3<Float>(repeating: 0.2 * max(0.05, simd_length(now.extents)))
            live.bounds = BoundingBox(min: now.min - room, max: now.max + room)
            live.mesh.parts.replaceAll([LowLevelMesh.Part(indexCount: live.indices, topology: .triangle, bounds: live.bounds)])
        }
        components.set(live)
    }
}

private extension LiveMesh {
    @MainActor init?(_ geometry: MeshGeometry) {
        var descriptor = LowLevelMesh.Descriptor()
        descriptor.vertexAttributes = [
            .init(semantic: .position, format: .float3, offset: MemoryLayout<Vertex>.offset(of: \.position)!),
            .init(semantic: .normal, format: .float3, offset: MemoryLayout<Vertex>.offset(of: \.normal)!),
            .init(semantic: .uv0, format: .float2, offset: MemoryLayout<Vertex>.offset(of: \.uv)!),
        ]
        descriptor.vertexLayouts = [.init(bufferIndex: 0, bufferStride: MemoryLayout<Vertex>.stride)]
        descriptor.vertexCapacity = geometry.positions.count
        descriptor.indexCapacity = geometry.indices.count
        descriptor.indexType = .uint32
        guard let mesh = try? LowLevelMesh(descriptor: descriptor) else { return nil }
        mesh.withUnsafeMutableIndices { bytes in
            bytes.copyBytes(from: geometry.indices.withUnsafeBytes { Array($0) })
        }
        self.mesh = mesh
        vertices = geometry.positions.count
        indices = geometry.indices.count
        bounds = BoundingBox()     // empty, so the first shape sets it
    }

    static func bounds(of points: [SIMD3<Float>]) -> BoundingBox {
        var low = points[0], high = points[0]
        for point in points { low = simd_min(low, point); high = simd_max(high, point) }
        return BoundingBox(min: low, max: high)
    }
}
