import SwiftUI
import simd

extension SceneBox.Kind {
    var color: Color {
        switch self {
        case .post: Theme.scenePost
        case .beam: Theme.sceneBeam
        case .target: Theme.route
        case .carton: Theme.sceneCarton
        }
    }

    var shade: Double {
        if case .carton(let index) = self { return Theme.sceneCartonShades[index] }
        return 1
    }
}

extension IsoProjection {
    func polygon(_ corners: SIMD3<Double>...) -> Path {
        Path {
            $0.addLines(corners.map(point))
            $0.closeSubpath()
        }
    }

    // Screen area of a box, with some room for outlines.
    func frame(of box: SceneBox) -> CGRect {
        let left = point([box.low.x, box.low.y, 0]).x
        let right = point([box.high.x, box.high.y, 0]).x
        let top = point([box.low.x, box.high.y, box.high.z]).y
        let bottom = point([box.high.x, box.low.y, box.low.z]).y
        return CGRect(x: left, y: top, width: right - left, height: bottom - top).insetBy(dx: -2, dy: -2)
    }
}

extension GraphicsContext {
    // Only three faces can be seen from this side. One light: top is the brightest, right is the darkest.
    func fill(_ box: SceneBox, color: Color, projection: IsoProjection) {
        let l = box.low
        let h = box.high
        let resolved = color.resolve(in: environment)
        let faces: [(light: Double, path: Path)] = [
            (Theme.sceneLight.top, projection.polygon(
                [l.x, l.y, h.z], [h.x, l.y, h.z], [h.x, h.y, h.z], [l.x, h.y, h.z]
            )),
            (Theme.sceneLight.left, projection.polygon(
                [l.x, l.y, l.z], [h.x, l.y, l.z], [h.x, l.y, h.z], [l.x, l.y, h.z]
            )),
            (Theme.sceneLight.right, projection.polygon(
                [h.x, l.y, l.z], [h.x, h.y, l.z], [h.x, h.y, h.z], [h.x, l.y, h.z]
            ))
        ]
        for face in faces {
            let factor = Float(face.light * box.kind.shade)
            fill(face.path, with: .color(Color(
                .sRGB,
                red: Double(min(resolved.red * factor, 1)),
                green: Double(min(resolved.green * factor, 1)),
                blue: Double(min(resolved.blue * factor, 1))
            )))
        }
    }
}
