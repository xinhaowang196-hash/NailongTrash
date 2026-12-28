import CoreGraphics
import Foundation
import ImageIO

func limit(_ v: CGFloat, _ lower: CGFloat = 0, _ upper: CGFloat = 1) -> CGFloat {
    min(upper, max(lower, v))
}
func ease(_ value: CGFloat, _ start: CGFloat = 0, _ end: CGFloat = 1) -> CGFloat {
    let p = limit((value - start) / (end - start))
    return p * p * (3 - 2 * p)
}

extension CGPoint {
    static func mix(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
        CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }
    func plus(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: self.x + x, y: self.y + y) }
    func box(_ size: CGFloat) -> CGRect { CGRect(x: x - size / 2, y: y - size / 2, width: size, height: size) }
}

func color(_ rgb: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
        blue: CGFloat(rgb & 255) / 255, alpha: alpha)
}

extension CGContext {
    func paint(_ path: CGPath, _ fill: CGColor) {
        addPath(path)
        setFillColor(fill)
        fillPath()
    }
    func gradient(_ path: CGPath, _ top: CGPoint, _ bottom: CGPoint, _ palette: [CGColor]) {
        saveGState()
        addPath(path)
        clip()
        let blend = CGGradient(
            colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: palette as CFArray, locations: nil)!
        drawLinearGradient(
            blend, start: top, end: bottom, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        restoreGState()
    }
    func star(_ p: CGPoint, _ r: CGFloat, _ tint: CGColor) {
        let path = CGMutablePath()
        path.move(to: p.plus(0, r))
        for (x, y) in [(0.85, 0.0), (0.0, -1.0), (-0.85, 0.0), (0.0, 1.0)] {
            path.addQuadCurve(to: p.plus(x * r, y * r), control: p)
        }
        path.closeSubpath()
        paint(path, tint)
    }
}

struct Pose: Codable {
    let frame: Int
    let x, y: CGFloat
}

struct Action {
    var open: CGFloat = 0  // 0 = smile, 1 = waiting for drop
    var elapsed: CGFloat?  // time since a successful drop
    var startPoint: CGPoint?
    var icon: CGImage?

    static let duration: CGFloat = 3
    var amount: CGFloat {
        guard let t = elapsed else { return open * 0.57 }
        let anticipation = 0.57 * open
        let growth = ease(t, 0, 0.225)
        let spring = 0.055 * sin(.pi * ease(t, 0.13, 0.37))
        return (anticipation + (1 - anticipation) * growth + spring) * (1 - ease(t, 2.63, 3.0))
    }
    var index: Int {
        let t = elapsed ?? 0
        if t < 0.18 {
            let p = open + (1 - open) * ease(t, 0, 0.18)
            if p < 0.86 { return 103 + Int((p * 9.25).rounded()) }
            return 2 + Int(((p - 0.86) * 14).rounded())
        }
        // Align the supplied recording with the inhale at 0.335 s. Close the smile a little
        // sooner after the last voiced beat, so the pose at three seconds equals the idle pose.
        let seconds = t - 0.05 + max(0, t - 2.49) * 0.952
        return min(103, Int((seconds * 30).rounded()))
    }
}

final class Scene {
    private let directory: URL
    private let poses: [Pose]
    private let cache = NSCache<NSNumber, CGImage>()

    init(url: URL) throws {
        directory = url.appendingPathComponent("Poses")
        poses = try JSONDecoder().decode([Pose].self, from: Data(contentsOf: url.appendingPathComponent("Timing.json")))
        guard poses.count == 114 else { throw CocoaError(.fileReadCorruptFile) }
        cache.totalCostLimit = 16 * 1024 * 1024
        guard sprite(103) != nil else { throw CocoaError(.fileReadCorruptFile) }
    }

    func sprite(_ n: Int) -> CGImage? {
        let key = NSNumber(value: poses[n].frame)
        if let saved = cache.object(forKey: key) { return saved }
        let file = directory.appendingPathComponent(String(format: "%03d.png", key.intValue))
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
            let image = CGImageSourceCreateImageAtIndex(
                source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        else { return nil }
        cache.setObject(image, forKey: key, cost: image.height * image.bytesPerRow)
        return image
    }

    private func tile(_ c: CGContext, at center: CGPoint, size: CGFloat, active: CGFloat) {
        let box = center.box(size)
        let path = CGPath(roundedRect: box, cornerWidth: size * 0.265, cornerHeight: size * 0.265, transform: nil)
        c.saveGState()
        c.setShadow(offset: CGSize(width: 0, height: -size * 0.045), blur: size * 0.09, color: color(0x081321, 0.28))
        c.paint(path, color(0x97E4EB))
        c.restoreGState()
        c.gradient(
            path, center.plus(-size * 0.12, size * 0.5), center.plus(size * 0.14, -size * 0.5),
            [color(0xF0FFFA), color(0xA5E7E7), color(0x53B5C7)])
        c.addPath(path)
        c.setLineWidth(size * 0.019)
        c.setStrokeColor(color(0xFFFFFF, 0.82))
        c.strokePath()
        c.star(center.plus(-size * 0.317, size * 0.24), size * 0.092, color(0xFFFFFF, 1 - active))
        c.star(center.plus(size * 0.35, -size * 0.183), size * 0.057, color(0xFFFFFF, 1 - active))
    }

    // The artwork in the user's Dock is about 34 x 39 pt. Hide only that area, leaving the
    // enclosing glass and the Dock separator visible. The edges fade into the surrounding material.
    private func dockBackground(_ c: CGContext, center: CGPoint, size: CGFloat) {
        c.saveGState()
        for step in 0..<9 {
            let f = CGFloat(step) / 8
            let w = size * (0.90 - 0.20 * f)
            let h = size * (0.96 - 0.15 * f)
            let box = CGRect(x: center.x - w / 2, y: center.y - h / 2, width: w, height: h)
            let radius = size * 0.16
            let shape = CGPath(roundedRect: box, cornerWidth: radius, cornerHeight: radius, transform: nil)
            let a = 1 / CGFloat(9 - step)
            c.gradient(
                shape, center.plus(0, size / 2), center.plus(0, -size / 2),
                [color(0x111F27, a), color(0x101E25, a), color(0x101C23, a)])
        }
        c.restoreGState()
    }

    func draw(
        _ c: CGContext, center: CGPoint, size: CGFloat, action: Action, height: CGFloat, inDock: Bool = false,
        base: CGPoint? = nil
    ) {
        let p = action.amount
        let h = size * 0.98 + p * (height - size * 0.98)
        let w = h * 330 / 540
        let frame = CGRect(x: center.x - w / 2, y: center.y - size * 0.468, width: w, height: h)
        c.saveGState()
        c.interpolationQuality = .high
        if inDock {
            dockBackground(c, center: base ?? center, size: size)
        } else {
            tile(c, at: center, size: size, active: min(1, p))
        }
        c.saveGState()
        c.setShadow(offset: CGSize(width: 0, height: -size * 0.035), blur: size * 0.055, color: color(0x071E28, 0.6))
        c.setFillColor(color(0x1E5264, 0.28))
        c.fillEllipse(in: CGRect(x: center.x - h * 0.21, y: frame.minY + h * 0.019, width: h * 0.42, height: h * 0.045))
        c.restoreGState()
        let i = action.index
        if let image = sprite(i) {
            c.saveGState()
            c.setShadow(offset: CGSize(width: 0, height: -1.7), blur: h * 0.019, color: color(0x10131A, 0.31))
            c.draw(image, in: frame)
            c.restoreGState()
        }
        if let t = action.elapsed, t < 0.78 {
            let pose = poses[t < 0.18 ? 4 : i]
            let mouth = CGPoint(x: frame.minX + pose.x * w, y: frame.minY + pose.y * h)
            let start = action.startPoint ?? center.plus(-height * 0.54, height * 0.66)
            if t < 0.53 {
                let side: CGFloat = start.x <= center.x ? -1 : 1
                let u = ease(t, 0, 0.428)
                let tangent = center.plus(side * height * 0.54, height * 0.91)
                // The final control point follows the actual mouth in each frame, even as the head dips.
                let first = CGPoint.mix(start, tangent, u)
                let last = CGPoint.mix(tangent, mouth, u)
                let bite = ease(t, 0.392, 0.53)
                let point = CGPoint.mix(first, last, u).plus(0, -height * 0.051 * bite)
                let scale = 1 - ease(t, 0.25, 0.53)
                let radius = height * 0.275 * scale * (1 + 0.09 * sin(u * .pi))
                if radius > 0.3 {
                    c.saveGState()
                    if t > 0.387 {
                        // The lower lip occludes the bottom of the icon as it drops into the mouth.
                        c.clip(
                            to: CGRect(
                                x: mouth.x - height, y: mouth.y - height * (0.031 + 0.05 * (1 - ease(t, 0.383, 0.422))),
                                width: height * 2, height: height))
                    }
                    c.translateBy(x: point.x, y: point.y)
                    c.rotate(by: -side * (0.14 - u * 0.95))
                    c.setShadow(offset: CGSize(width: 0, height: -1.3), blur: 3, color: color(0x0B243E, 0.36))
                    if let icon = action.icon {
                        c.draw(icon, in: CGPoint.zero.box(radius))
                    } else {
                        Self.sampleFolder(c, radius)
                    }
                    c.restoreGState()
                }
            }
            if t > 0.465 {
                let pulse = limit((t - 0.465) / 0.315)
                c.saveGState()
                c.setAlpha(1 - ease(pulse, 0.42, 1))
                for k in 0..<7 {
                    let a = CGFloat(k) * 2 * .pi / 7 + 0.22
                    let r = (0.053 + 0.185 * (1 - pow(1 - pulse, 2))) * height
                    let xy = mouth.plus(cos(a) * r, sin(a) * r - height * 0.04 * pulse * pulse)
                    let s = (k % 2 == 0 ? 0.051 : 0.03) * height * sin(.pi * pulse)
                    c.star(xy, s, k % 2 == 0 ? color(0xFFFCDA) : color(0xFFBC39))
                }
                c.restoreGState()
            }
        }
        c.restoreGState()
    }

    static func sampleFolder(_ c: CGContext, _ size: CGFloat) {
        c.saveGState()
        c.scaleBy(x: size / 100, y: size / 100)
        let tab = CGPath(
            roundedRect: CGRect(x: -47, y: -30, width: 43, height: 68), cornerWidth: 7, cornerHeight: 7, transform: nil)
        c.paint(tab, color(0x2095EA))
        let shell = CGPath(
            roundedRect: CGRect(x: -47, y: -36, width: 94, height: 66), cornerWidth: 7, cornerHeight: 7, transform: nil)
        c.paint(shell, color(0x2070D0))
        c.setShadow(offset: .zero, blur: 0, color: nil)
        c.paint(
            CGPath(
                roundedRect: CGRect(x: -43, y: -23, width: 86, height: 47), cornerWidth: 4, cornerHeight: 4,
                transform: nil), color(0xEDF9FF))
        let front = CGPath(
            roundedRect: CGRect(x: -48, y: -36, width: 96, height: 54), cornerWidth: 7, cornerHeight: 7, transform: nil)
        c.gradient(front, CGPoint(x: 0, y: 18), CGPoint(x: 0, y: -36), [color(0x87E5FF), color(0x269FFF)])
        c.restoreGState()
    }
}
