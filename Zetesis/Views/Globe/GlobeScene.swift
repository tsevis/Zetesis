import AppKit
import SceneKit
import simd

/// The globe and the books on it, as SceneKit draws them. What stands where is reckoned elsewhere (Model/Globe).
@MainActor
final class GlobeScene {
    let scene = SCNScene()
    let eye = SCNNode()
    private let globe = SCNNode(), books = SCNNode(), others = SCNNode(), veil = SCNNode(), held = SCNNode(), pulled = SCNNode(), shades = SCNNode()
    private let sun = SCNLight(), sky = SCNLight()
    private let shoulder = SCNNode()
    private var isDark: Bool?
    /// The books that throw a shade.
    private var standing: [GlobeBook] = []

    /// Meridians and parallels of the globe's body.
    private static let columns = 240, rows = 120
    /// How much is seen of the books that are not looked for.
    private static let faded = 0.36

    init() {
        globe.geometry = Self.sphere()
        for node in [globe, shades, books, pulled, veil, others, held, eye] { scene.rootNode.addChildNode(node) }
        let camera = SCNCamera()
        camera.projectionDirection = .vertical
        camera.fieldOfView = GlobeCamera.opening * 180 / .pi
        (camera.zNear, camera.zFar) = (0.02, 12)
        eye.camera = camera
        // The light stands behind a shoulder of whoever looks, so that the side one sees is never dark.
        (sun.type, sky.type) = (.directional, .ambient)
        let all = SCNNode()
        (shoulder.light, all.light) = (sun, sky)
        eye.addChildNode(shoulder)
        scene.rootNode.addChildNode(all)
        // The shades go over the land and under no book: the books are there before them.
        shades.renderingOrder = 1
        held.renderingOrder = 2
        // Of the books that are only hinted at, those behind others are not seen through them.
        veil.renderingOrder = 3
        others.renderingOrder = 4
    }

    func look(from camera: GlobeCamera) {
        let (right, up, back) = camera.axes
        eye.simdTransform = simd_float4x4(SIMD4(SIMD3<Float>(right), 0), SIMD4(SIMD3<Float>(up), 0), SIMD4(SIMD3<Float>(back), 0),
                                          SIMD4(SIMD3<Float>(camera.eye), 1))
    }

    func paint(_ map: CGImage?, isDark: Bool) {
        guard self.isDark != isDark, let map else { return }
        self.isDark = isDark
        let wood = Self.material(map)
        wood.shaderModifiers = [.fragment: Self.polish]
        globe.geometry?.materials = [wood]
        (sun.intensity, sky.intensity) = isDark ? (640, 420) : (620, 560)
        (sun.color, sky.color) = isDark ? (Self.lamplight, Self.lamplight) : (Self.daylight, NSColor.white)
        // By day the window is at the left, by night the lamp at the right.
        shoulder.eulerAngles = SCNVector3(-0.62, isDark ? 0.6 : -0.6, 0)
        shade()
    }

    private func shade() {
        shades.geometry = Self.shades(standing, side: isDark == true ? 1 : -1)
    }

    /// - Parameter shown: the books that are looked for; the others are only hinted at. Nil for all.
    func put(_ all: [GlobeBook], shown: Set<Int64>?, sheet: GlobeSheet, colour: (Int64) -> RGB) {
        standing = all.filter { shown?.contains($0.id) ?? true }
        books.geometry = Self.geometry(standing, sheet, colour)
        shade()
        let rest = Self.geometry(shown.map { shown in all.filter { !shown.contains($0.id) } } ?? [], .empty, colour)
        veil.geometry = rest?.copy() as? SCNGeometry
        veil.geometry?.materials = [Self.unseen]
        others.geometry = rest
        others.geometry?.materials.forEach { ($0.transparency, $0.shaderModifiers) = (Self.faded, [.fragment: Self.overWall]) }
    }

    /// The book in the hand, off its pile.
    func hold(_ book: GlobeBook?, sheet: GlobeSheet, colour: RGB) {
        held.geometry = Self.geometry(book.map { [$0] } ?? [], sheet) { _ in colour }
    }

    /// The book under the pointer, a little out of its pile.
    func pull(_ book: GlobeBook?, sheet: GlobeSheet, colour: RGB) {
        pulled.geometry = Self.geometry(book.map { [$0.pulled] } ?? [], sheet) { _ in colour }
    }

    // MARK: - Light

    private static let daylight = NSColor(srgbRed: 1, green: 0.985, blue: 0.955, alpha: 1), lamplight = NSColor(srgbRed: 1, green: 0.945, blue: 0.88, alpha: 1)
    /// Waxed wood: it darkens where it turns away and towards the bench.
    private static let polish = """
    float3 outward = normalize(_surface.normal);
    float faced = saturate(dot(outward, normalize(_surface.view)));
    _output.color.rgb *= mix(0.62, 1.0, smoothstep(0.0, 0.62, faced)) * mix(0.72, 1.0, smoothstep(-1.0, 0.0, outward.y));
    """

    /// Beside the globe there is nothing under a book but the photograph, which is laid under the light as it is written and
    /// not as it is: unless it is made darker, what is faded shines white there.
    private static let overWall = """
    float3 middle = (scn_frame.viewTransform * float4(0.0, 0.0, 0.0, 1.0)).xyz;
    float along = dot(normalize(_surface.position), middle);
    if (dot(middle, middle) - along * along > 1.0) { _output.color.rgb *= \(pow(faded, 1.2)); }
    """

    /// Only says how far the books are, a hair behind where they are drawn.
    private static let unseen: SCNMaterial = {
        let material = SCNMaterial()
        material.lightingModel = .lambert
        material.colorBufferWriteMask = []
        material.shaderModifiers = [.geometry: """
        float3 eye = (scn_frame.inverseViewTransform * float4(0.0, 0.0, 0.0, 1.0)).xyz;
        _geometry.position.xyz += normalize(_geometry.position.xyz - eye) * 0.0003;
        """]
        return material
    }()

    private static func shades(_ books: [GlobeBook], side: Double) -> SCNGeometry? {
        guard !books.isEmpty else { return nil }
        let body = GlobeShades(books, side: side)
        let geometry = SCNGeometry(sources: [source(body.points, .vertex), source(body.places, .texcoord)],
                                   elements: [SCNGeometryElement(indices: body.corners, primitiveType: .triangles)])
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = softPatch
        material.diffuse.mipFilter = .linear
        material.blendMode = .alpha
        material.writesToDepthBuffer = false
        material.isDoubleSided = true
        geometry.materials = [material]
        return geometry
    }

    /// Dark in the middle, and nothing at its edges.
    private static let softPatch: CGImage? = {
        let side = 128, middle = 0.5 * Double(side - 1)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let points = context.data?.bindMemory(to: UInt8.self, capacity: side * side * 4) else { return nil }
        func fade(_ n: Int) -> Double {
            let left = min(max((1 - abs(Double(n) - middle) / middle) / 0.62, 0), 1)
            return left * left * (3 - 2 * left)
        }
        for y in 0..<side {
            for x in 0..<side { points[(y * side + x) * 4 + 3] = UInt8(fade(x) * fade(y) * 0.46 * 255) }
        }
        return context.makeImage()
    }()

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
