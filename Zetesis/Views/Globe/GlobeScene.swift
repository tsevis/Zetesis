import AppKit
import SceneKit
import simd

/// The globe and the books on it, as SceneKit draws them. What stands where is reckoned elsewhere (Model/Globe).
@MainActor
final class GlobeScene {
    let scene = SCNScene()
    let eye = SCNNode()
    private let globe = SCNNode(), books = SCNNode(), others = SCNNode(), held = SCNNode()
    private let sun = SCNLight(), sky = SCNLight()
    private var isDark: Bool?

    /// Meridians and parallels of the globe's body.
    private static let columns = 240, rows = 120
    /// How much is seen of the books that are not looked for.
    private static let faded = 0.16

    init() {
        globe.geometry = Self.sphere()
        for node in [globe, books, others, held, eye] { scene.rootNode.addChildNode(node) }
        let camera = SCNCamera()
        camera.projectionDirection = .vertical
        camera.fieldOfView = GlobeCamera.opening * 180 / .pi
        (camera.zNear, camera.zFar) = (0.02, 12)
        eye.camera = camera
        // The sun stands behind the left shoulder of whoever looks, so that the side one sees is never dark.
        (sun.type, sky.type) = (.directional, .ambient)
        let shoulder = SCNNode(), all = SCNNode()
        (shoulder.light, all.light) = (sun, sky)
        shoulder.eulerAngles = SCNVector3(-0.62, -0.55, 0)
        eye.addChildNode(shoulder)
        scene.rootNode.addChildNode(all)
        others.renderingOrder = 2
        held.renderingOrder = 1
    }

    func look(from camera: GlobeCamera) {
        let (right, up, back) = camera.axes
        eye.simdTransform = simd_float4x4(SIMD4(SIMD3<Float>(right), 0), SIMD4(SIMD3<Float>(up), 0), SIMD4(SIMD3<Float>(back), 0),
                                          SIMD4(SIMD3<Float>(camera.eye), 1))
    }

    func paint(_ map: CGImage?, isDark: Bool) {
        guard self.isDark != isDark, let map else { return }
        self.isDark = isDark
        globe.geometry?.materials = [Self.material(map)]
        (sun.intensity, sky.intensity) = isDark ? (620, 560) : (560, 600)
    }

    /// - Parameter shown: the books that are looked for; the others are only hinted at. Nil for all.
    func put(_ all: [GlobeBook], shown: Set<Int64>?, sheet: GlobeSheet, colour: (Int64) -> RGB) {
        books.geometry = Self.geometry(all.filter { shown?.contains($0.id) ?? true }, sheet, colour)
        others.geometry = Self.geometry(shown.map { shown in all.filter { !shown.contains($0.id) } } ?? [], .empty, colour)
        others.geometry?.materials.forEach { $0.transparency = Self.faded }
    }

    /// The book in the hand, off its pile.
    func hold(_ book: GlobeBook?, sheet: GlobeSheet, colour: RGB) {
        held.geometry = Self.geometry(book.map { [$0] } ?? [], sheet) { _ in colour }
    }

    // MARK: - Bodies

    private static func geometry(_ books: [GlobeBook], _ sheet: GlobeSheet, _ colour: (Int64) -> RGB) -> SCNGeometry? {
        guard !books.isEmpty else { return nil }
        let mesh = GlobeMesh(books, blank: sheet.blank) { .init(cover: sheet.places[$0], colour: linear(colour($0))) }
        let geometry = SCNGeometry(sources: [source(mesh.points, .vertex), source(mesh.normals, .normal),
                                             source(mesh.sheet, .texcoord), source(mesh.colours, .color)],
                                   elements: [SCNGeometryElement(indices: mesh.corners, primitiveType: .triangles)])
        geometry.materials = [material(sheet.image)]
        return geometry
    }

    private static func source<Value: SIMD>(_ values: [Value], _ semantic: SCNGeometrySource.Semantic) -> SCNGeometrySource where Value.Scalar == Float {
        let data = values.withUnsafeBytes { Data($0) }
        // Three numbers take the room of four.
        return SCNGeometrySource(data: data, semantic: semantic, vectorCount: values.count, usesFloatComponents: true,
                                 componentsPerVector: Value.scalarCount, bytesPerComponent: MemoryLayout<Float>.size, dataOffset: 0,
                                 dataStride: MemoryLayout<Value>.stride)
    }

    private static func material(_ image: CGImage?) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .lambert
        material.diffuse.contents = image ?? NSColor.white
        (material.diffuse.mipFilter, material.diffuse.maxAnisotropy) = (.linear, 16)
        return material
    }

    /// SceneKit takes the colours of corners as light, not as they are written.
    private static func linear(_ colour: RGB) -> SIMD3<Float> {
        func light(_ value: Double) -> Float { Float(value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)) }
        return SIMD3(light(colour.r), light(colour.g), light(colour.b))
    }

    private static func sphere() -> SCNGeometry {
        var points: [SIMD3<Float>] = [], places: [SIMD2<Float>] = [], corners: [UInt32] = []
        for row in 0...rows {
            for column in 0...columns {
                let (x, y) = (Double(column) / Double(columns), Double(row) / Double(rows))
                points.append(SIMD3<Float>(GlobePlace(latitude: (0.5 - y) * .pi, longitude: (x - 0.5) * 2 * .pi).up))
                places.append(SIMD2(Float(x), Float(y)))
            }
        }
        for row in 0..<rows {
            for column in 0..<columns {
                let a = UInt32(row * (columns + 1) + column), b = a + UInt32(columns + 1)
                corners += [a, b, b + 1, a, b + 1, a + 1]
            }
        }
        return SCNGeometry(sources: [source(points, .vertex), source(points, .normal), source(places, .texcoord)],
                           elements: [SCNGeometryElement(indices: corners, primitiveType: .triangles)])
    }
}
