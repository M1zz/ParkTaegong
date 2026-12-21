// Renders every lure on one sheet, from the side and from above and behind, to look the models over.
// Built for Mac Catalyst with the game's MeshGeometry, EgiMesh, LureMesh, EgiPaint and Gear sources (see build.sh);
// arguments: the PNG to write, the Assets folder, and optionally the ids to draw.
import UIKit
import SceneKit
let out = CommandLine.arguments[1], assets = CommandLine.arguments[2], only = Set(CommandLine.arguments.dropFirst(3))
MainActor.assumeIsolated {
    let outline = try! EgiShape.load(from: URL(fileURLWithPath: assets + "/egi.json"))
    let lures = GearCatalog.egis.filter { only.isEmpty || only.contains($0.id) }
    func node(_ g: MeshGeometry, _ m: SCNMaterial) -> SCNNode {
        let geo = SCNGeometry(sources: [SCNGeometrySource(vertices: g.positions.map { SCNVector3($0.x, $0.y, $0.z) }),
            SCNGeometrySource(normals: g.normals.map { SCNVector3($0.x, $0.y, $0.z) }),
            SCNGeometrySource(textureCoordinates: g.uvs.map { CGPoint(x: CGFloat($0.x), y: 1 - CGFloat($0.y)) })],
            elements: [SCNGeometryElement(indices: g.indices, primitiveType: .triangles)])
        geo.materials = [m]; return SCNNode(geometry: geo)
    }
    func material(_ c: Any, _ rough: CGFloat, _ metal: CGFloat, clear: CGFloat = 1) -> SCNMaterial {
        let m = SCNMaterial(); m.lightingModel = .physicallyBased; m.diffuse.contents = c; m.roughness.contents = rough; m.metalness.contents = metal
        m.transparency = clear; m.diffuse.mipFilter = .linear; m.diffuse.maxAnisotropy = 16; m.diffuse.wrapS = .repeat; m.diffuse.wrapT = .repeat; return m
    }
    @MainActor func lure(_ egi: Egi) -> SCNNode {
        let root = SCNNode()
        for part in LureMesh(egi, outline: outline).parts {
            let m: SCNMaterial
            switch part.finish {
            case .skin: m = material(UIImage(cgImage: egi.kind == .egi ? EgiPaint.cloth(egi)! : EgiPaint.lacquer(egi)!), egi.kind == .egi ? 0.7 : 0.25, egi.kind == .jig ? 0.65 : 0)
                if egi.kind == .egi, let relief = EgiPaint.relief { m.normal.contents = UIImage(cgImage: relief); m.normal.wrapS = .repeat; m.normal.wrapT = .repeat }
            case .iris: m = material(egi.glow > 0.8 ? UIColor(red: 0.7, green: 1, blue: 0.55, alpha: 1) : UIColor(red: 1, green: 0.78, blue: 0.22, alpha: 1), 0.25, 0.5)
            case .pupil: m = material(UIColor(white: 0.02, alpha: 1), 0.1, 0)
            case .steel: m = material(UIColor(white: 0.82, alpha: 1), 0.2, 0.95)
            case .lead: m = material(UIColor(white: 0.52, alpha: 1), 0.45, 0.6)
            case .clear: m = material(UIColor(red: 0.85, green: 0.95, blue: 1, alpha: 1), 0.05, 0, clear: 0.45)
            case .rubber: m = material(egi.belly.ui, 0.35, 0)
            case .feather: m = material(egi.belly.ui.mixed(with: egi.body.ui, 0.35), 0.9, 0)
            }
            root.addChildNode(node(part.geometry, m))
        }
        return root
    }
    let scene = SCNScene()
    scene.lightingEnvironment.contents = UIGraphicsImageRenderer(size: CGSize(width: 512, height: 256)).image { c in
        let g = CGGradient(colorsSpace: nil, colors: [UIColor.white.cgColor, UIColor(white: 0.8, alpha: 1).cgColor, UIColor(red: 0.2, green: 0.22, blue: 0.27, alpha: 1).cgColor] as CFArray, locations: [0, 0.45, 1])!
        c.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: 256), options: [])
    }
    for (p, i) in [(SCNVector3(-0.5, 1, 0.8), CGFloat(1100)), (SCNVector3(0.8, 0.1, 0.6), 250)] {
        let l = SCNNode(); l.light = SCNLight(); l.light!.type = .directional; l.light!.intensity = i; l.position = p; l.look(at: SCNVector3(0, 0, 0)); scene.rootNode.addChildNode(l)
    }
    // Each lure twice: side on, and turned to show its back and one flank.
    let columns = min(3, lures.count), rows = (lures.count + columns - 1) / columns, cell = 0.3, tall = 0.085
    for (n, egi) in lures.enumerated() {
        for view in 0..<2 {
            let hold = SCNNode(), model = lure(egi)
            model.eulerAngles = SCNVector3(0, -Float.pi / 2, 0)
            hold.addChildNode(model)
            if view == 1 { hold.eulerAngles = SCNVector3(0.55, 0.6, 0) }
            hold.position = SCNVector3((Double(n % columns) - Double(columns - 1) / 2) * cell + (view == 0 ? -0.07 : 0.075),
                                       (Double(rows - 1) / 2 - Double(n / columns)) * tall, 0)
            scene.rootNode.addChildNode(hold)
        }
    }
    let cam = SCNNode(); cam.camera = SCNCamera(); cam.camera!.usesOrthographicProjection = true
    cam.camera!.orthographicScale = Double(rows) * tall / 2; cam.camera!.zNear = 0.01; cam.position = SCNVector3(0, 0, 1); scene.rootNode.addChildNode(cam)
    scene.background.contents = UIColor(white: 0.16, alpha: 1)
    let r = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil); r.scene = scene; r.pointOfView = cam
    let height = min(8000.0, Double(rows) * 300), width = height * Double(columns) * cell / (Double(rows) * tall)
    let shot = r.snapshot(atTime: 0, with: CGSize(width: width, height: height), antialiasingMode: .multisampling4X)
    try! shot.pngData()!.write(to: URL(fileURLWithPath: out))
}
