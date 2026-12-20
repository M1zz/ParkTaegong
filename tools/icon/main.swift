// Renders the app icon's lure. Built for Mac Catalyst together with the game's EgiMesh, EgiPaint and Gear sources;
// arguments: the PNG to write, the Assets folder.
import UIKit
import SceneKit
let out = CommandLine.arguments[1], assets = CommandLine.arguments[2]
MainActor.assumeIsolated {
    let mesh = EgiMesh(shape: try! EgiShape.load(from: URL(fileURLWithPath: assets + "/egi.json")))
    let egi = GearCatalog.egis.first { $0.id == "tg35n-orange" }!
    func node(_ g: MeshGeometry, _ m: SCNMaterial) -> SCNNode {
        let geo = SCNGeometry(sources: [SCNGeometrySource(vertices: g.positions.map { SCNVector3($0.x, $0.y, $0.z) }),
            SCNGeometrySource(normals: g.normals.map { SCNVector3($0.x, $0.y, $0.z) }),
            SCNGeometrySource(textureCoordinates: g.uvs.map { CGPoint(x: CGFloat($0.x), y: 1 - CGFloat($0.y)) })],
            elements: [SCNGeometryElement(indices: g.indices, primitiveType: .triangles)])
        geo.materials = [m]; return SCNNode(geometry: geo)
    }
    func material(_ c: Any, _ rough: CGFloat, _ metal: CGFloat) -> SCNMaterial {
        let m = SCNMaterial(); m.lightingModel = .physicallyBased; m.diffuse.contents = c; m.roughness.contents = rough; m.metalness.contents = metal; m.isDoubleSided = true
        m.diffuse.mipFilter = .linear; m.diffuse.maxAnisotropy = 16; return m
    }
    let cloth = EgiPaint.cloth(egi)!
    try! UIImage(cgImage: cloth).pngData()!.write(to: URL(fileURLWithPath: out + "/cloth.png"))
    let lure = SCNNode()
    lure.addChildNode(node(mesh.body, material(UIImage(cgImage: cloth), 0.6, 0)))
    lure.addChildNode(node(mesh.sinker, material(UIColor(white: 0.62, alpha: 1), 0.42, 0.7)))
    lure.addChildNode(node(mesh.hooks, material(UIColor(white: 0.9, alpha: 1), 0.2, 0.9)))
    let scene = SCNScene(), hold = SCNNode()
    lure.position = SCNVector3(0, 0, 0.008)
    lure.eulerAngles = SCNVector3(0, Float.pi / 2 - 0.28, 0)
    hold.addChildNode(lure); hold.eulerAngles = SCNVector3(0.12, 0, 0.5)
    scene.rootNode.addChildNode(hold)
    // Sky above, deep water below, for the metal to mirror.
    scene.lightingEnvironment.contents = UIGraphicsImageRenderer(size: CGSize(width: 512, height: 256)).image { c in
        let g = CGGradient(colorsSpace: nil, colors: [UIColor.white.cgColor, UIColor(white: 0.8, alpha: 1).cgColor, UIColor(red: 0.2, green: 0.22, blue: 0.27, alpha: 1).cgColor] as CFArray, locations: [0, 0.45, 1])!
        c.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: 256), options: [])
    }
    scene.lightingEnvironment.intensity = 1.05
    for (p, i) in [(SCNVector3(-0.5, 1, 0.8), CGFloat(1150)), (SCNVector3(0.8, 0.1, 0.6), 250)] {
        let l = SCNNode(); l.light = SCNLight(); l.light!.type = .directional; l.light!.intensity = i; l.position = p; l.look(at: SCNVector3(0, 0, 0)); scene.rootNode.addChildNode(l)
    }
    let cam = SCNNode(); cam.camera = SCNCamera(); cam.camera!.fieldOfView = 20; cam.camera!.zNear = 0.01; cam.position = SCNVector3(0, 0, 0.36); scene.rootNode.addChildNode(cam)
    scene.background.contents = UIColor.clear
    let r = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil); r.scene = scene; r.pointOfView = cam
    let shot = r.snapshot(atTime: 0, with: CGSize(width: 2048, height: 2048), antialiasingMode: .multisampling4X)
    try! shot.pngData()!.write(to: URL(fileURLWithPath: out + "/lure.png"))
}
